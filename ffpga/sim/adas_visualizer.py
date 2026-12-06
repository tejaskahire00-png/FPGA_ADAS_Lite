
import cv2
import numpy as np
from pathlib import Path
import base64
import webbrowser
import html
import re

# ==========================================
# PROJECT CONFIGURATION
# ==========================================

FOLDER = Path(__file__).resolve().parent
PROJECT = FOLDER.parent.parent

WIDTH = 160
HEIGHT = 120

STATES = {
    0: "INITIALIZING",
    1: "NORMAL DRIVING",
    2: "LEFT LANE DEPARTURE",
    3: "RIGHT LANE DEPARTURE",
    4: "COLLISION CAUTION",
    5: "CRITICAL COLLISION WARNING",
    6: "SYSTEM FAULT"
}

# ==========================================
# FIND RTL WAVEFORM
# ==========================================

def find_vcd():

    files = list(PROJECT.rglob("adas_top_tb.vcd"))

    if files:
        return max(
            files,
            key=lambda p: p.stat().st_mtime
        )

    from tkinter import Tk, filedialog

    root = Tk()
    root.withdraw()

    path = filedialog.askopenfilename(
        title="Select adas_top_tb.vcd",
        filetypes=[("VCD files", "*.vcd")]
    )

    root.destroy()

    if not path:
        raise FileNotFoundError("VCD file not selected")

    return Path(path)


# ==========================================
# READ ACTUAL FPGA SIGNALS
# ==========================================

def read_vcd(path):

    scope = []
    identifiers = {}
    widths = {}
    values = {}

    current_time = 0
    history = []
    timescale = "unknown"

    required = {
        "current_state",
        "left_boundary",
        "right_boundary",
        "lane_center",
        "center_offset",
        "left_lane_flag",
        "right_lane_flag",
        "risk_warning",
        "critical_risk",
        "range_value",
        "range_seen",
        "lane_seen",
        "threshold",
        "data_valid",
        "error_latched",
        "pixels_sent",
        "frame_sending",
        "status_response",
        "fsm_response",
        "status_data",
        "tx_data",
        "image_loaded",
        "checks",
        "errors",
        "IMAGE_CENTER",
        "DEPARTURE_THRESHOLD",
        "line_pixel_count"
    }

    with open(path, "r", errors="replace") as file:

        for line in file:

            line = line.strip()
            parts = line.split()

            if not parts:
                continue

            if parts[0] == "$scope":

                scope.append(parts[2])

            elif parts[0] == "$upscope":

                if scope:
                    scope.pop()

            elif parts[0] == "$timescale":

                if "$end" in line:
                    timescale = " ".join(parts[1:-1])
                else:
                    timescale = next(file).strip()

            elif parts[0] == "$var":

                name = parts[4]
                code = parts[3]
                width = int(parts[2])

                if name in required:

                    if scope == ["adas_top_tb"]:
                        key = "tb." + name

                    elif scope == ["adas_top_tb", "DUT"]:
                        key = "dut." + name

                    else:
                        continue

                    identifiers.setdefault(
                        code, []
                    ).append(key)

                    widths[key] = width

            elif parts[0] == "$enddefinitions":

                break

        # Read waveform values

        for line in file:

            line = line.strip()

            if not line:
                continue

            if line.startswith("#"):

                current_time = int(line[1:])
                continue

            if line[0] in "bB":

                parts = line[1:].split()

                if len(parts) != 2:
                    continue

                bits, code = parts

            elif line[0] in "01xXzZ":

                bits = line[0]
                code = line[1:]

            else:
                continue

            if code not in identifiers:
                continue

            try:
                value = int(bits, 2)
            except ValueError:
                value = None

            for key in identifiers[code]:

                v = value

                # Signed lane offset conversion

                if (
                    key == "dut.center_offset"
                    and v is not None
                ):

                    width = widths[key]

                    if v & (1 << (width - 1)):
                        v -= 1 << width

                if key == "dut.current_state":

                    if v is not None:

                        if not history or history[-1][1] != v:
                            history.append(
                                (current_time, v)
                            )

                values[key] = v

    return values, history, current_time, timescale


# ==========================================
# IMAGE UTILITIES
# ==========================================

def image_to_base64(image):

    success, buffer = cv2.imencode(".png", image)

    if not success:
        return ""

    encoded = base64.b64encode(
        buffer
    ).decode("utf-8")

    return "data:image/png;base64," + encoded


def load_image(name):

    path = FOLDER / name

    if path.exists():
        return cv2.imread(str(path))

    return None


def load_hex_image():

    path = FOLDER / "road_image.hex"

    if not path.exists():
        raise FileNotFoundError(path)

    pixels = [
        int(value, 16)
        for value in path.read_text().split()
    ]

    if len(pixels) != WIDTH * HEIGHT:
        raise ValueError("Incorrect image pixel count")

    if any(p < 0 or p > 255 for p in pixels):
        raise ValueError("Invalid grayscale pixel value")

    return np.array(
        pixels, dtype=np.uint8
    ).reshape(HEIGHT, WIDTH)


# ==========================================
# FPGA LANE MEASUREMENT VISUALIZATION
# ==========================================

def create_lane_overlay(
    gray, left, right, center, reference, valid
):

    scale = 4

    output = cv2.resize(
        gray,
        (WIDTH * scale, HEIGHT * scale),
        interpolation=cv2.INTER_NEAREST
    )

    output = cv2.cvtColor(
        output, cv2.COLOR_GRAY2BGR
    )

    h, w = output.shape[:2]

    # Vehicle reference centre

    cv2.line(
        output,
        (reference * scale, 0),
        (reference * scale, h - 1),
        (255, 180, 0),
        2
    )

    # Final scanline

    cv2.line(
        output,
        (0, h - 4),
        (w - 1, h - 4),
        (0, 200, 255),
        2
    )

    # Actual FPGA boundary measurements

    if valid:

        for position, color, label in [
            (left, (0, 255, 0), "LEFT"),
            (right, (0, 255, 0), "RIGHT"),
            (center, (0, 220, 255), "CENTRE")
        ]:

            if position is None:
                continue

            if not 0 <= position < WIDTH:
                continue

            px = position * scale

            cv2.circle(
                output,
                (px, h - 12),
                7,
                color,
                -1
            )

            cv2.line(
                output,
                (px, h - 75),
                (px, h - 10),
                color,
                2
            )

            cv2.putText(
                output,
                label,
                (max(0, min(px - 30, w - 90)), h - 85),
                cv2.FONT_HERSHEY_SIMPLEX,
                0.5,
                color,
                1
            )

    return output


# ==========================================
# GENERATE HTML DASHBOARD
# ==========================================

def generate_dashboard(vcd):

    values, history, end_time, timescale = read_vcd(vcd)

    def d(name):
        return values.get("dut." + name)

    def t(name):
        return values.get("tb." + name)

    def fmt(value):

        if value is None:
            return "Unavailable"

        return str(value)

    def hex_value(value):

        if value is None:
            return "Unavailable"

        return f"0x{value:02X}"

    def escape(value):
        return html.escape(str(value))

    # Read FPGA measurements

    state = d("current_state")

    left = d("left_boundary")
    right = d("right_boundary")

    center = d("lane_center")
    offset = d("center_offset")

    threshold = d("threshold")
    distance = d("range_value")

    lane_valid = d("lane_seen") == 1
    range_valid = d("range_seen") == 1

    reference = d("IMAGE_CENTER")

    if reference is None:
        reference = 80

    state_name = STATES.get(
        state, "STATE UNAVAILABLE"
    )

    # Warning colour

    if state == 1:
        warning_color = "#22c55e"

    elif state in (2, 3, 4):
        warning_color = "#f59e0b"

    elif state in (5, 6):
        warning_color = "#ef4444"

    else:
        warning_color = "#94a3b8"

    # Read actual warning flags

    alerts = []

    if d("left_lane_flag") == 1:
        alerts.append("LEFT LANE DEPARTURE")

    if d("right_lane_flag") == 1:
        alerts.append("RIGHT LANE DEPARTURE")

    if d("risk_warning") == 1:
        alerts.append("COLLISION CAUTION")

    if d("critical_risk") == 1:
        alerts.append("CRITICAL COLLISION WARNING")

    if not lane_valid:
        alerts.append("LANE DATA UNAVAILABLE")

    if not range_valid:
        alerts.append("RANGE DATA UNAVAILABLE")

    if d("error_latched") == 1:
        alerts.append("SPI COMMAND ERROR")

    if not alerts:
        alerts.append("No asserted warning flags")

    # Load source images

    original = load_image("road_image.jpg")
    roi = load_image("road_roi.png")

    gray = load_hex_image()

    overlay = create_lane_overlay(
        gray,
        left,
        right,
        center,
        reference,
        lane_valid
    )

    binary = None

    if threshold is not None:

        binary = np.where(
            gray >= threshold,
            255,
            0
        ).astype(np.uint8)

    # Verify actual SPI response

    fsm_response = t("fsm_response")
    status_response = t("status_response")

    readback_ok = (
        fsm_response is not None
        and state is not None
        and (fsm_response & 7) == state
        and ((fsm_response >> 7) & 1) == d("lane_seen")
        and ((fsm_response >> 6) & 1) == d("range_seen")
    )

    passed = (
        t("errors") == 0
        and t("checks") == 6
        and t("image_loaded") == 1
        and t("pixels_sent") == 19200
        and t("frame_sending") == 0
        and readback_ok
        and status_response is not None
        and status_response == d("status_data")
    )

    if passed:
        test_result = "PASS"

    elif t("errors") not in (None, 0):
        test_result = "FAIL"

    else:
        test_result = "INCOMPLETE / UNVERIFIED"

    # Data consistency warnings

    notices = []

    hex_path = FOLDER / "road_image.hex"

    if hex_path.stat().st_mtime > vcd.stat().st_mtime:

        notices.append(
            "HEX file is newer than the waveform. "
            "Run RTL simulation again."
        )

    if not readback_ok:

        notices.append(
            "Final SPI FSM readback is missing "
            "or inconsistent."
        )

    # Simulation time conversion

    match = re.fullmatch(
        r"\s*(\d+)\s*(s|ms|us|ns|ps|fs)\s*",
        timescale
    )

    if match:

        units = {
            "s": 1,
            "ms": 1e-3,
            "us": 1e-6,
            "ns": 1e-9,
            "ps": 1e-12,
            "fs": 1e-15
        }

        factor = int(match[1]) * units[match[2]]

        duration = f"{end_time * factor * 1000:.4f} ms"

        def format_time(value):
            return f"{value * factor * 1000:.6f} ms"

    else:

        duration = f"{end_time} ticks"

        def format_time(value):
            return str(value) + " ticks"

    # Dashboard component functions

    def image_panel(title, image, description):

        if image is None:
            content = "<p>Image unavailable</p>"
        else:
            content = (
                f'<img src="{image_to_base64(image)}">'
            )

        return f"""
        <div class="panel">
            <h3>{escape(title)}</h3>
            {content}
            <p>{escape(description)}</p>
        </div>
        """

    def metric(title, value, detail=""):

        return f"""
        <div class="metric">
            <small>{escape(title)}</small>
            <h2>{escape(value)}</h2>
            <p>{escape(detail)}</p>
        </div>
        """

    def table(rows):

        return "<table>" + "".join(
            f"<tr><td>{escape(k)}</td>"
            f"<td>{escape(v)}</td></tr>"
            for k, v in rows
        ) + "</table>"

    # FSM transition history

    history_rows = [
        (
            format_time(time),
            STATES.get(s, "UNKNOWN")
        )
        for time, s in history[-100:]
    ]

    # ======================================
    # HTML AND CSS
    # ======================================

    page = f"""
<!DOCTYPE html>
<html>
<head>

<meta charset="UTF-8">
<meta name="viewport"
      content="width=device-width, initial-scale=1">

<title>ADAS Lite FPGA Dashboard</title>

<style>

* {{
    box-sizing: border-box;
}}

body {{
    background: #080f1c;
    color: #f1f5f9;
    font-family: Arial, sans-serif;
    margin: 0;
    padding: 30px;
}}

main {{
    max-width: 1400px;
    margin: auto;
}}

h1 {{
    font-size: 34px;
    margin-bottom: 5px;
}}

p, small {{
    color: #94a3b8;
}}

.hero {{
    background: #111c2e;
    border-left: 7px solid {warning_color};
    padding: 25px;
    border-radius: 12px;
    margin: 25px 0;
}}

.hero h1 {{
    color: {warning_color};
}}

.grid {{
    display: grid;
    grid-template-columns: repeat(2, 1fr);
    gap: 20px;
}}

.metrics {{
    display: grid;
    grid-template-columns: repeat(4, 1fr);
    gap: 15px;
}}

.metric, .panel {{
    background: #111c2e;
    border: 1px solid #25354a;
    padding: 20px;
    border-radius: 12px;
}}

.metric h2 {{
    font-size: 30px;
    margin: 10px 0;
}}

img {{
    width: 100%;
    max-height: 420px;
    object-fit: contain;
    background: #050a12;
    border-radius: 8px;
}}

table {{
    width: 100%;
    border-collapse: collapse;
}}

td {{
    padding: 11px;
    border-bottom: 1px solid #25354a;
}}

td:last-child {{
    text-align: right;
    font-weight: bold;
}}

.notice {{
    background: #422d12;
    color: #fcd34d;
    padding: 15px;
    margin: 10px 0;
    border-radius: 8px;
}}

footer {{
    color: #94a3b8;
    margin-top: 30px;
    overflow-wrap: anywhere;
}}

@media(max-width: 800px) {{

    .grid, .metrics {{
        grid-template-columns: repeat(2, 1fr);
    }}

}}

@media(max-width: 500px) {{

    .grid, .metrics {{
        grid-template-columns: 1fr;
    }}

}}

</style>
</head>

<body>
<main>

<h1>ADAS LITE</h1>

<p>Vicharak Shrike Lite | FPGA RTL Simulation</p>
<p>OFFLINE SIMULATION — NO HARDWARE CONNECTED</p>

<div class="hero">

    <small>FPGA DRIVING CONDITION</small>

    <h1>{escape(state_name)}</h1>

    <p>{escape(" | ".join(alerts))}</p>

    <h3>Verification: {escape(test_result)}</h3>

</div>

{"".join(
    '<div class="notice">' + escape(n) + '</div>'
    for n in notices
)}

<h2>System Overview</h2>

<div class="metrics">

{metric("FSM State",
        format(state, "03b")
        if state is not None else "Unavailable")}

{metric("Lane Centre",
        fmt(center) if lane_valid else "Unavailable",
        "Pixels")}

{metric("Lateral Offset",
        fmt(offset) if lane_valid else "Unavailable",
        "Positive = vehicle left")}

{metric("Vehicle Distance",
        fmt(distance) if range_valid else "Unavailable",
        "cm — simulated input")}

{metric("Pixels Transmitted", fmt(t("pixels_sent")))}

{metric("Status Byte", hex_value(status_response))}

{metric("FSM Response", hex_value(fsm_response))}

{metric("Simulation Duration", duration,
        "Not physical hardware latency")}

</div>

<h2>Road Image Processing</h2>

<div class="grid">

{image_panel(
    "Original Road Image",
    original,
    "Actual input photograph"
)}

{image_panel(
    "Region of Interest",
    roi,
    "Cropped road region"
)}

{image_panel(
    "FPGA Lane Measurements",
    overlay,
    "Green: boundary points. Amber: scanline and centre. "
    "Blue: vehicle reference."
)}

{image_panel(
    "Thresholded Image",
    binary,
    "Host-side preview using the FPGA threshold"
)}

</div>

<h2>Detailed FPGA Diagnostics</h2>

<div class="grid">

<div class="panel">

<h3>Lane Detection</h3>

{table([
    ("Left Boundary", fmt(left) if lane_valid else "Unavailable"),
    ("Right Boundary", fmt(right) if lane_valid else "Unavailable"),
    ("Lane Centre", fmt(center) if lane_valid else "Unavailable"),
    ("Vehicle Reference", reference),
    ("Lateral Offset", fmt(offset) if lane_valid else "Unavailable"),
    ("Pixel Threshold", fmt(threshold)),
    ("Departure Threshold", fmt(d("DEPARTURE_THRESHOLD"))),
    ("White Pixel Count", fmt(d("line_pixel_count"))),
    ("Left Warning", fmt(d("left_lane_flag"))),
    ("Right Warning", fmt(d("right_lane_flag"))),
    ("Lane Valid", fmt(d("lane_seen")))
])}

</div>

<div class="panel">

<h3>Collision and Communication</h3>

{table([
    ("Distance Input (cm)", fmt(distance)),
    ("Range Valid", fmt(d("range_seen"))),
    ("Collision Caution", fmt(d("risk_warning"))),
    ("Critical Collision", fmt(d("critical_risk"))),
    ("Data Valid", fmt(d("data_valid"))),
    ("Command Error", fmt(d("error_latched"))),
    ("Status Register", hex_value(d("status_data"))),
    ("SPI FSM Readback", hex_value(fsm_response)),
    ("Readback Verified", readback_ok),
    ("Total Checks", fmt(t("checks"))),
    ("Test Errors", fmt(t("errors")))
])}

</div>

<div class="panel">

<h3>FSM Transition History</h3>

{table(history_rows)}

</div>

<div class="panel">

<h3>Project Information</h3>

{table([
    ("FPGA Board", "Vicharak Shrike Lite"),
    ("Available LUTs", "1120"),
    ("Microcontroller", "RP2040"),
    ("Image Width", "160"),
    ("Image Height", "120"),
    ("Pixel Depth", "8-bit"),
    ("System Clock", "50 MHz"),
    ("Simulated SPI Clock", "5 MHz"),
    ("Operating Mode", "RTL Simulation")
])}

</div>

</div>

<footer>

<p>This dashboard displays recorded FPGA simulation
results. Collision distance is simulated, not
measured from the photograph. Lane markers represent
final-scanline measurements, not tracked lane curves.</p>

<p>Waveform: {escape(vcd)}</p>

<p>Academic prototype. Not validated for road use.</p>

</footer>

</main>
</body>
</html>
"""

    output = FOLDER / "adas_dashboard.html"

    output.write_text(
        page,
        encoding="utf-8"
    )

    print("--------------------------------")
    print("ADAS DASHBOARD GENERATED")
    print("--------------------------------")
    print("FPGA State:", state_name)
    print("Lane Centre:", center)
    print("Lateral Offset:", offset)
    print("Status:", hex_value(status_response))
    print("FSM Response:", hex_value(fsm_response))
    print("Verification:", test_result)
    print("Dashboard:", output)

    webbrowser.open(output.as_uri())


# ==========================================
# MAIN PROGRAM
# ==========================================

if __name__ == "__main__":

    print("Searching for FPGA waveform...")

    vcd_file = find_vcd()

    print("Reading waveform:")
    print(vcd_file)

    generate_dashboard(vcd_file)
