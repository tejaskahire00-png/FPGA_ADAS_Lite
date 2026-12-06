
import cv2
from pathlib import Path

WIDTH = 160
HEIGHT = 120
THRESHOLD = 180

folder = Path(__file__).resolve().parent

# Load original road image
image = cv2.imread(str(folder / "road_image.jpg"))

if image is None:
    raise FileNotFoundError("road_image.jpg not found")

# Get original image dimensions
h, w = image.shape[:2]

# Select road Region of Interest
y_start = int(h * 0.67)
y_end = int(h * 0.80)

x_start = int(w * 0.275)
x_end = int(w * 0.725)

roi = image[y_start:y_end, x_start:x_end]

# Save cropped road image
cv2.imwrite(str(folder / "road_roi.png"), roi)

# Convert ROI to grayscale
gray = cv2.cvtColor(roi, cv2.COLOR_BGR2GRAY)

# Resize to FPGA resolution
resized = cv2.resize(
    gray,
    (WIDTH, HEIGHT),
    interpolation=cv2.INTER_AREA
)

# Generate HEX file
with open(folder / "road_image.hex", "w") as file:
    for row in resized:
        for pixel in row:
            file.write(f"{pixel:02X}\n")

# Save grayscale image
cv2.imwrite(
    str(folder / "road_grayscale.png"),
    resized
)

# Threshold for visual verification
_, binary = cv2.threshold(
    resized,
    THRESHOLD - 1,
    255,
    cv2.THRESH_BINARY
)

cv2.imwrite(
    str(folder / "road_threshold.png"),
    binary
)

print("Original resolution:", w, "x", h)
print("ROI coordinates:", x_start, y_start, x_end, y_end)
print("FPGA resolution: 160 x 120")
print("Total pixels: 19200")
print("Threshold:", THRESHOLD)
print("White pixels in final row:",
      cv2.countNonZero(binary[-1:, :]))
print("HEX file generated successfully!")
white_positions = [
    x for x in range(WIDTH)
    if resized[HEIGHT - 1, x] >= THRESHOLD
]

print("White pixel positions:", white_positions)
print("HEX file path:", (folder / "road_image.hex").as_posix())