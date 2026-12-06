
#include <Arduino.h>
#include <SPI.h>
#include <ShrikeFlash.h>
#include <cstdio>
#include <cstring>

ShrikeFlash fpga;

// ========================================
// HARDWARE CONFIGURATION
// ========================================

constexpr uint8_t CS = 1;
constexpr uint8_t RESET_ADAS = 14;

constexpr size_t N = 19200;

uint8_t pixels[N];

bool ready = false;

// Serial command parser variables
char commandLine[100];
size_t commandPos = 0;
bool commandOverflow = false;

// ========================================
// START SPI TRANSACTION
// ========================================

void startSPI() {

    SPI.beginTransaction(
        SPISettings(500000, MSBFIRST, SPI_MODE0)
    );

    digitalWrite(CS, LOW);

    delayMicroseconds(2);
}

// ========================================
// END SPI TRANSACTION
// ========================================

void endSPI() {

    delayMicroseconds(2);

    digitalWrite(CS, HIGH);

    SPI.endTransaction();

    delayMicroseconds(2);
}

// ========================================
// SEND SPI PACKET
// ========================================

void sendPacket(const uint8_t* p, size_t n) {

    startSPI();

    for (size_t i = 0; i < n; i++) {

        SPI.transfer(p[i]);
    }

    endSPI();
}

// ========================================
// READ FPGA SNAPSHOT
// ========================================

uint8_t snapshot(uint8_t cmd) {

    sendPacket(&cmd, 1);

    startSPI();

    uint8_t response = SPI.transfer(0xA5);

    endSPI();

    return response;
}

// ========================================
// RESET ADAS LOGIC
// ========================================

void resetADAS() {

    digitalWrite(CS, HIGH);

    digitalWrite(RESET_ADAS, LOW);

    delay(10);

    digitalWrite(RESET_ADAS, HIGH);

    delay(100);
}

// ========================================
// CRC-32 VERIFICATION
// Compatible with Python zlib.crc32()
// ========================================

uint32_t calculateCRC32(
    const uint8_t* p,
    size_t n
) {

    uint32_t c = 0xffffffffu;

    for (size_t i = 0; i < n; i++) {

        c ^= p[i];

        for (int j = 0; j < 8; j++) {

            c = (c >> 1) ^
                ((c & 1) ? 0xedb88320u : 0u);
        }
    }

    return ~c;
}

// ========================================
// RECEIVE IMAGE FROM PYTHON
// ========================================

bool receivePixels() {

    size_t pos = 0;

    uint32_t last = millis();

    while (pos < N) {

        while (Serial.available() && pos < N) {

            int b = Serial.read();

            if (b >= 0) {

                pixels[pos++] = (uint8_t)b;

                last = millis();
            }
        }

        if (millis() - last > 5000) {

            return false;
        }

        delay(1);
    }

    return true;
}

// ========================================
// PROCESS IMAGE ON PHYSICAL FPGA
// ========================================

void processFrame(
    unsigned threshold,
    unsigned distance,
    unsigned long expectedCRC
) {

    // Tell Python that RP2040 is ready
    // to receive the complete image

    Serial.println("SEND 19200");

    // Receive grayscale image
    if (!receivePixels()) {

        Serial.println("ERR RX_TIMEOUT");

        return;
    }

    // Verify USB image integrity
    if (calculateCRC32(pixels, N) !=
        (uint32_t)expectedCRC) {

        Serial.println("ERR CRC");

        return;
    }

    // Reset FPGA logic
    resetADAS();

    // Verify initial state
    uint8_t initial = snapshot(0xA4);

    if (initial != 0x06) {

        Serial.printf(
            "ERR INITIAL_%02X\n",
            initial
        );

        return;
    }

    // Configure threshold
    uint8_t thresholdPacket[] = {

        0xA1,

        (uint8_t)threshold
    };

    sendPacket(thresholdPacket, 2);

    delay(10);

    // Configure simulated distance
    uint8_t distancePacket[] = {

        0xA3,

        (uint8_t)(distance >> 8),

        (uint8_t)distance
    };

    sendPacket(distancePacket, 3);

    delay(10);

    // Verify distance validity
    uint8_t range = snapshot(0xA4);

    if (range != 0x46) {

        Serial.printf(
            "ERR RANGE_%02X\n",
            range
        );

        return;
    }

    // ====================================
    // TRANSMIT IMAGE TO FPGA
    // ====================================

    uint32_t startTime = micros();

    startSPI();

    // Frame-start command
    SPI.transfer(0xA0);

    // Send all 19200 grayscale pixels
    for (size_t i = 0; i < N; i++) {

        SPI.transfer(pixels[i]);
    }

    endSPI();

    uint32_t elapsed = micros() - startTime;

    delay(20);

    // ====================================
    // READ ACTUAL FPGA RESULTS
    // ====================================

    uint8_t status = snapshot(0xA2);

    uint8_t fsm = snapshot(0xA4);

    // Return results to Python GUI
    Serial.printf(
        "RESULT %02X %02X %lu %lu\n",
        status,
        fsm,
        (unsigned long)elapsed,
        (unsigned long)N
    );
}

// ========================================
// PROCESS PYTHON SERIAL COMMAND
// ========================================

void handleCommand(const char* line) {

    // Connection verification
    if (strcmp(line, "PING") == 0) {

        if (ready) {

            Serial.println("READY ADAS_GUI_V1");

        } else {

            Serial.println("ERR FPGA_LOAD");
        }

        return;
    }

    // FPGA must be programmed
    if (!ready) {

        Serial.println("ERR FPGA_LOAD");

        return;
    }

    unsigned threshold = 0;
    unsigned distance = 0;

    unsigned long crc = 0;

    char extra;

    int parsed = sscanf(
        line,
        "FRAME %u %u %lx %c",
        &threshold,
        &distance,
        &crc,
        &extra
    );

    // Validate incoming command
    if (
        parsed == 3 &&
        threshold <= 255 &&
        distance <= 1023
    ) {

        processFrame(
            threshold,
            distance,
            crc
        );

    } else {

        Serial.println("ERR COMMAND");
    }
}

// ========================================
// SYSTEM INITIALIZATION
// ========================================

void setup() {

    Serial.begin(115200);

    delay(1000);

    while (!Serial && millis() < 15000) {

        delay(10);
    }

    // Initialize ShrikeFlash library
    if (!fpga.begin()) {

        Serial.println("ERR FPGA_LOAD");

        return;
    }

    // Verify bitstream file
    if (!fpga.fileExists("/adas_lite.bin")) {

        Serial.println("ERR FPGA_LOAD");

        return;
    }

    // Verify bitstream size
    if (fpga.getFileSize("/adas_lite.bin")
        != 46408) {

        Serial.println("ERR FPGA_LOAD");

        return;
    }

    // Program physical FPGA
    if (!fpga.flash("/adas_lite.bin")) {

        Serial.println("ERR FPGA_LOAD");

        return;
    }

    delay(200);

    // Configure reset AFTER FPGA programming
    pinMode(RESET_ADAS, OUTPUT);

    digitalWrite(RESET_ADAS, HIGH);

    delay(100);

    // Initialize internal SPI connection
    SPI.end();

    SPI.setRX(0);
    SPI.setTX(3);
    SPI.setSCK(2);
    SPI.setCS(1);

    SPI.begin();

    pinMode(CS, OUTPUT);

    digitalWrite(CS, HIGH);

    delay(100);

    ready = true;

    Serial.println("READY ADAS_GUI_V1");
}

// ========================================
// MAIN LOOP - CORRECTED VERSION
// ========================================

void loop() {

    while (Serial.available()) {

        int c = Serial.read();

        if (c < 0) {

            continue;
        }

        if (c == '\r') {

            continue;
        }

        if (c == '\n') {

            commandLine[commandPos] = '\0';

            if (!commandOverflow) {

                handleCommand(commandLine);

            } else {

                Serial.println(
                    "ERR COMMAND_LENGTH"
                );
            }

            commandPos = 0;

            commandOverflow = false;

        } else {

            if (
                commandPos <
                sizeof(commandLine) - 1
            ) {

                commandLine[commandPos++] =
                    (char)c;

            } else {

                commandOverflow = true;
            }
        }
    }

    delay(2);
}
