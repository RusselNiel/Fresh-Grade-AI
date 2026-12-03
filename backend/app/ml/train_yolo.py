
from pathlib import Path
from ultralytics import YOLO


# ============================================================
# FRESH GRADE AI - RESUME YOLO26n APPLE DETECTION
#
# YOLO: Detects apples and bounding boxes.
# CNN MobileNetV2: Classifies apple quality.
# A+ = Fresh
# B+ = Neutral
# C+ = Rotten
# ============================================================

ML_DIR = Path(__file__).resolve().parent

LAST_MODEL = (
    ML_DIR
    / "yolo_runs"
    / "apple_detection_fast"
    / "weights"
    / "last.pt"
)


def resume_yolo():

    if not LAST_MODEL.is_file():
        raise FileNotFoundError(
            f"Checkpoint not found: {LAST_MODEL}"
        )

    print("Loading latest YOLO26n checkpoint...")

    model = YOLO(str(LAST_MODEL))

    print("Resuming previous training...")

    model.train(resume=True)

    print("YOLO training completed!")


if __name__ == "__main__":
    resume_yolo()
