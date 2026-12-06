# FPGA ADAS Lite

An FPGA-based Advanced Driver Assistance System implemented on the
Vicharak Shrike Lite development board using Verilog RTL, an RP2040
microcontroller, and a Python graphical user interface.

The project demonstrates hardware-based lane departure detection,
distance-based collision warnings, fault detection, and finite state
machine decision logic.

## Project Highlights

- Hardware-based grayscale pixel thresholding
- Lane boundary detection
- Lane centre and departure calculation
- Left and right lane departure warnings
- Collision caution and critical collision warnings
- FSM-based ADAS decision logic
- Invalid sensor and lane data detection
- Bidirectional SPI communication
- Automated Python desktop dashboard
- Dynamic image upload through USB serial
- CRC-32 image integrity verification
- 25 out of 25 functional hardware test assertions passed

## System Architecture

```mermaid
flowchart TD
    A[Road Image] --> B[Python GUI]
    B --> C[ROI and Grayscale Preprocessing]
    C --> D[160 x 120 Image]
    D -->|USB Serial| E[RP2040 MCU]
    E -->|SPI| F[Renesas FPGA]
    F --> G[Command Decoder]
    G --> H[Pixel Thresholding]
    H --> I[Lane Boundary Detection]
    I --> J[Lane Departure Detection]
    G --> K[Collision Warning]
    J --> L[ADAS FSM]
    K --> L
    L -->|SPI Response| E
    E -->|USB Serial| M[Hardware Results Dashboard]
```

## Hardware Specifications

| Parameter | Specification |
|---|---|
| Development board | Vicharak Shrike Lite |
| FPGA | Renesas SLG47910 |
| Microcontroller | RP2040 |
| Configured FPGA clock | 12.5 MHz |
| MCU clock | 120 MHz |
| SPI frequency | 500 kHz |
| SPI mode | Mode 0 |
| Bit order | MSB first |
| Image resolution | 160 x 120 |
| Pixel depth | 8-bit grayscale |
| Image payload | 19,200 bytes |
| FPGA bitstream size | 46,408 bytes |

## FPGA Implementation Results

| Parameter | Result |
|---|---:|
| LUT count | 345 |
| Flip-flop count | 231 |
| Logic CLBs | 70 / 140 |
| Reported LUT utilization | 46.6% |
| Reported flip-flop utilization | 33% |
| Logic CLB utilization | 50% |
| Block RAM usage | 0 |
| DSP usage | 0 |
| Setup timing slack | +66.775 ns |
| Estimated post-route Fmax | 75.62 MHz |

The FPGA operates at a configured clock frequency of 12.5 MHz.
The Fmax value is a post-route timing estimate, not a measured
operating frequency.

## Internal Hardware Connections

| Signal | FPGA port | RP2040 pin |
|---|---|---|
| System clock | PLL_CLK | Internal |
| Oscillator enable | OSC_EN | Internal |
| Reset | GPIO18_IN | GP14 |
| SPI SCK | GPIO3_IN | GP2 |
| SPI CS | GPIO4_IN | GP1 |
| SPI MOSI | GPIO5_IN | GP3 |
| SPI MISO | GPIO6_OUT | GP0 |
| MISO enable | GPIO6_OE | Internal |

## FPGA RTL Modules

| Module | Function |
|---|---|
| adas_top | Top-level system integration |
| spi_slave_rx | SPI byte reception |
| spi_slave_tx | SPI response transmission |
| command_decoder | Command and pixel decoding |
| pixel_coordinate_generator | Pixel coordinate tracking |
| pixel_threshold | Grayscale thresholding |
| line_pixel_counter | Bright pixel counting |
| lane_boundary_detector | Lane boundary detection |
| lane_departure | Lane offset and departure logic |
| collision_warning | Distance-based warning logic |
| adas_fsm | Central decision state machine |
| status_register | Hardware status reporting |

## SPI Communication Protocol

| Command | Function |
|---|---|
| 0xA0 | Start frame followed by 19,200 pixels |
| 0xA1 | Set pixel intensity threshold |
| 0xA2 | Request status snapshot |
| 0xA3 | Set 10-bit distance in centimetres |
| 0xA4 | Request FSM snapshot |
| 0xA5 | Read selected FPGA snapshot |

The response is received during the 0xA5 SPI transaction.
No additional dummy-byte transaction is required.

## ADAS Finite State Machine

| State | Binary | Description |
|---|---|---|
| INIT | 000 | Initialization |
| NORMAL | 001 | Normal operation |
| LEFT | 010 | Left lane departure |
| RIGHT | 011 | Right lane departure |
| CAUTION | 100 | Collision caution |
| CRITICAL | 101 | Critical collision warning |
| FAULT | 110 | Invalid or missing data |

Decision priority:

FAULT > CRITICAL > CAUTION > LEFT > RIGHT > NORMAL

## Functional Hardware Validation

The implementation was tested on physical Shrike Lite hardware
using prerecorded road images, synthetic lane images, and simulated
distance inputs.

| Scenario | Distance | FSM response | Result |
|---|---:|---|---|
| Normal driving | 300 cm | 0xC1 | PASS |
| Left lane departure | 300 cm | 0xC2 | PASS |
| Right lane departure | 300 cm | 0xC3 | PASS |
| Collision caution | 150 cm | 0xC4 | PASS |
| Critical collision | 50 cm | 0xC5 | PASS |
| Missing sensor data | Not supplied | 0x06 | PASS |
| Invalid lane image | 300 cm | 0x46 | PASS |

The Stage 5 hardware test suite completed with 25 passed assertions
and zero failures.

This result applies to the implemented test cases and does not
represent real-world automotive detection accuracy.

## Measured Communication Performance

One GUI-to-FPGA hardware test produced the following results:

| Metric | Observed value |
|---|---:|
| Pixels transmitted | 19,200 |
| SPI transfer time | 346.345 ms |
| SPI payload throughput | Approximately 443.5 kbps |
| Transfer-limited frame rate | Approximately 2.89 FPS |
| GUI hardware response time | 1.27 seconds |

The GUI response time includes USB communication overhead.
These are individual observed measurements, not statistical averages.

## Python GUI

The desktop application provides:

- Road image upload
- Clipboard image paste
- ROI selection
- Automatic grayscale conversion and resizing
- Threshold preview
- Adjustable pixel threshold
- Simulated distance input
- Dynamic USB image transmission
- Actual FPGA FSM and status responses
- Lane and range validity indicators
- Collision and lane departure warnings
- SPI transfer measurements

Numerical lane geometry shown by the host application is an
estimate for visualization, not direct FPGA telemetry.

## Repository Structure

```text
FPGA_ADAS_Lite/
|-- ERI-sem5.ffpga
|-- README.md
|-- requirements.txt
|-- adas_gui.py
|-- run_adas_sim.bat
|-- run_adas_sim.sh
|-- ffpga/
|   |-- src/
|   |-- sim/
|   |-- timing-constraints/
|   `-- adas_top_sources.f
|-- firmware/
|   `-- ADAS_Lite/
|       |-- ADAS_Lite.ino
|       `-- data/
|           |-- adas_lite.bin
|           `-- road_image.bin
`-- docs/
```

## Requirements

### Hardware

- Vicharak Shrike Lite development board
- USB data cable

### Software

- Renesas Go Configure Software Hub
- Arduino IDE 2.x
- Arduino-Pico RP2040 board package
- ShrikeFlash Arduino library
- LittleFS filesystem uploader
- Python 3 with Tkinter
- Pillow
- PySerial
- Icarus Verilog and GTKWave for simulation

## Getting Started

Clone the repository:

```bash
git clone https://github.com/tejaskahire00-png/FPGA_ADAS_Lite.git
cd FPGA_ADAS_Lite
```

Install Python dependencies:

```bash
python -m pip install -r requirements.txt
```

### FPGA and RP2040 Setup

1. Open firmware/ADAS_Lite/ADAS_Lite.ino in Arduino IDE.
2. Select Vicharak Shrike-Lite as the development board.
3. Configure the CPU frequency to 120 MHz.
4. Select 4 MB flash with 2 MB sketch and 2 MB filesystem.
5. Install the ShrikeFlash library.
6. Upload the data folder using the LittleFS uploader.
7. Compile and upload the Arduino firmware.
8. Open Serial Monitor at 115200 baud with New Line selected.
9. Send PING and verify the response READY ADAS_GUI_V1.
10. Close Arduino Serial Monitor.

### Launch the Python Application

```bash
python adas_gui.py
```

1. Select the appropriate serial port.
2. Upload or paste a road image.
3. Select a suitable region of interest.
4. Set the threshold and simulated obstacle distance.
5. Click Process on FPGA.
6. View the returned hardware results.

### FPGA Design and Simulation

Open ERI-sem5.ffpga in Renesas Go Configure Software Hub.

Keep the project descriptor and the ffpga directory together.
Inspect the source and simulation file assignments before rebuilding.

For standalone integrated RTL simulation, run the following commands
from the ffpga directory:

```bash
iverilog -g2012 -s adas_top_tb -o adas_top_tb.vvp -f adas_top_sources.f
vvp adas_top_tb.vvp
```

GTKWave can be used to inspect the generated simulation waveforms.

## Technology Stack

- Verilog HDL
- FPGA RTL design
- Finite State Machines
- Embedded C++
- Arduino
- Python
- Tkinter
- Pillow
- PySerial
- SPI
- USB Serial
- LittleFS
- CRC-32

## Current Limitations

- Lane detection evaluates the final scanline of the input image.
- Performance depends on image quality, threshold and ROI selection.
- Obstacle distance is simulated rather than measured by a live sensor.
- The prototype does not perform time-to-collision estimation.
- Live camera integration is not implemented.
- A sensor freshness watchdog is not implemented.
- The system is not validated for deployment in an actual vehicle.

## Future Scope

- Live camera integration
- Physical distance sensor integration
- Adaptive ROI selection
- Multi-row lane tracking
- Improved lane detection under variable lighting
- Higher SPI throughput
- Real-time warning display
- Extended hardware validation

## Academic Disclaimer

This project is an educational engineering prototype intended for
FPGA-based ADAS research and demonstration.

It is not a certified automotive safety system and must not be relied
upon for actual driving or collision avoidance.

## Contributors

Developed as an academic engineering project.

## Acknowledgements

- Vicharak Shrike Lite
- Renesas ForgeFPGA
- Arduino-Pico
- ShrikeFlash
- Icarus Verilog
- GTKWave

