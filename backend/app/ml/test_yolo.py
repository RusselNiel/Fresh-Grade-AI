
from pathlib import Path
from ultralytics import YOLO

# ============================================================
# FRESH GRADE AI - TEST YOLO26n APPLE DETECTION
# ============================================================

ML_DIR = Path(__file__).resolve().parent

MODEL_PATH = (
    ML_DIR
    / "yolo_runs"
    / "apple_detection_fast"
    / "weights"
    / "best.pt"
)

TEST_IMAGES = ML_DIR / "test_images"
OUTPUT_DIR = ML_DIR / "test_results"


def test_yolo():

    if not MODEL_PATH.is_file():
        raise FileNotFoundError(
            f"YOLO model not found: {MODEL_PATH}"
        )

    if not TEST_IMAGES.is_dir():
        raise FileNotFoundError(
            f"Test images folder not found: {TEST_IMAGES}"
        )

    print("Loading trained YOLO26n model...")

    model = YOLO(str(MODEL_PATH))

    image_extensions = {
        ".jpg", ".jpeg", ".png", ".webp"
    }

    images = [
        image
        for image in TEST_IMAGES.iterdir()
        if image.is_file()
        and image.suffix.lower() in image_extensions
    ]

    if not images:
        print("No test images found.")
        return

    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

    for image_path in images:

        print(f"\nTesting: {image_path.name}")

        results = model.predict(
            source=str(image_path),
            imgsz=512,
            conf=0.25,
            device="cpu",
            verbose=False,
        )

        for result in results:

            apple_count = len(result.boxes)

            print(f"Apples detected: {apple_count}")

            for box in result.boxes:

                confidence = float(box.conf[0])

                print(
                    f"Apple confidence: "
                    f"{confidence * 100:.2f}%"
                )

            output_path = OUTPUT_DIR / image_path.name

            result.save(filename=str(output_path))

            print(f"Saved result: {output_path}")

    print("\nYOLO testing completed!")


if __name__ == "__main__":
    test_yolo()
