from pathlib import Path
from io import BytesIO
import base64
import threading

import numpy as np
import tensorflow as tf
from PIL import Image, ImageDraw, ImageOps, UnidentifiedImageError
from ultralytics import YOLO
from tensorflow.keras.applications.mobilenet_v2 import preprocess_input
from app.services import apple_verifier

# ============================================================
# FRESH GRADE AI - YOLO26n + MobileNetV2
# ============================================================

ML_DIR = Path(__file__).resolve().parent.parent / "ml"

YOLO_PATH = (
    ML_DIR
    / "yolo_runs"
    / "apple_detection_fast"
    / "weights"
    / "best.pt"
)
CNN_PATH = ML_DIR / "fruit_model.keras"
LABELS_PATH = ML_DIR / "labels.txt"
# ./venv/Scripts/python.exe start_backend.py
YOLO_CONFIDENCE = 0.75 # Starting point; tune using real apple and non-apple tests
LIVE_YOLO_IMAGE_SIZE = 512
YOLO_IMAGE_SIZE = 640  # Higher resolution helps with smaller apples in group photos
YOLO_MAX_DETECTIONS = 300  # Allow crowded images; actual results depend on YOLO
YOLO_APPLE_CLASS_ID = 0  # Apple-only YOLO training dataset
CNN_IMAGE_SIZE = (224, 224)
MIN_BOX_SIDE = 24  # Reject tiny detections
MIN_BOX_AREA_RATIO = 0.002  # Reject tiny detections relative to image
MIN_ASPECT_RATIO = 0.45
MAX_ASPECT_RATIO = 2.2

# Protect the shared model instances when requests arrive concurrently.
YOLO_LOCK = threading.Lock()
CNN_LOCK = threading.Lock()

QUALITY_NAMES = {
    "A+": "Fresh",
    "B+": "Neutral",
    "C+": "Rotten",
}

QUALITY_STATUS = {
    "A+": "GOOD",
    "B+": "WARNING",
    "C+": "NOT GOOD",
}

QUALITY_EXPLANATIONS = {
    "A+": "The CNN classified this apple as fresh.",
    "B+": (
        "The CNN classified this apple as neutral. "
        "Inspect for bruises, scabs, or other defects."
    ),
    "C+": (
        "The CNN classified this apple as rotten. "
        "Physical inspection is recommended."
    ),
}


class NotFruitError(Exception):
    """Raised when YOLO does not detect an apple in a final prediction."""


# ============================================================
# LOAD TRAINED MODELS
# ============================================================

if not YOLO_PATH.is_file():
    raise FileNotFoundError(f"YOLO model not found: {YOLO_PATH}")

if not CNN_PATH.is_file():
    raise FileNotFoundError(f"CNN model not found: {CNN_PATH}")

if not LABELS_PATH.is_file():
    raise FileNotFoundError(f"Labels not found: {LABELS_PATH}")

print("Loading Fresh Grade AI models...")

yolo_model = YOLO(str(YOLO_PATH))
cnn_model = tf.keras.models.load_model(str(CNN_PATH))

labels = [
    label.strip()
    for label in LABELS_PATH.read_text(encoding="utf-8").splitlines()
    if label.strip()
]

if labels != ["A+", "B+", "C+"]:
    raise RuntimeError(f"Unexpected CNN labels or order: {labels}")

if cnn_model.output_shape[-1] != len(labels):
    raise RuntimeError("CNN output size does not match labels.txt.")

print("YOLO26n loaded successfully.")
print("MobileNetV2 loaded successfully.")
print("Classes:", labels)


# ============================================================
# IMAGE LOADING
# ============================================================

def _load_image(file_bytes: bytes) -> Image.Image:
    if not file_bytes:
        raise ValueError("Image file is empty.")

    try:
        with Image.open(BytesIO(file_bytes)) as source:
            # Respect camera orientation metadata before calculating boxes.
            return ImageOps.exif_transpose(source).convert("RGB")
    except (UnidentifiedImageError, OSError, ValueError) as exc:
        raise ValueError("Invalid image file.") from exc


# ============================================================
# YOLO DETECTION - SHARED BY LIVE AND FINAL PREDICTION
# ============================================================

def _detect_boxes(image: Image.Image, *, live: bool = False):
    width, height = image.size

    with YOLO_LOCK:
        results = yolo_model.predict(
            source=image,
            imgsz=LIVE_YOLO_IMAGE_SIZE if live else YOLO_IMAGE_SIZE,
            conf=YOLO_CONFIDENCE,
            classes=[YOLO_APPLE_CLASS_ID],
            max_det=YOLO_MAX_DETECTIONS,
            device="cpu",
            verbose=False,
        )

    if not results:
        return []

    detections = results[0].boxes
    if detections is None or len(detections) == 0:
        return []

    apples = []

    for box in detections:
        detection_confidence = float(box.conf[0])
        class_id = int(box.cls[0])
        print(
            f"[YOLO] candidate class={class_id} "
            f"confidence={detection_confidence:.4f} "
            f"threshold={YOLO_CONFIDENCE:.2f}"
        )
        if class_id != YOLO_APPLE_CLASS_ID or detection_confidence < YOLO_CONFIDENCE:
            continue

        x1, y1, x2, y2 = [
            int(round(value))
            for value in box.xyxy[0].tolist()
        ]

        x1 = max(0, min(x1, width))
        y1 = max(0, min(y1, height))
        x2 = max(0, min(x2, width))
        y2 = max(0, min(y2, height))

        if x2 <= x1 or y2 <= y1:
            continue

        box_width, box_height = x2 - x1, y2 - y1
        aspect_ratio = box_width / box_height
        area_ratio = (box_width * box_height) / (width * height)
        if (
            min(box_width, box_height) < MIN_BOX_SIDE
            or area_ratio < MIN_BOX_AREA_RATIO
            or not MIN_ASPECT_RATIO <= aspect_ratio <= MAX_ASPECT_RATIO
        ):
            print(
                f"[YOLO] rejected geometry: "
                f"aspect={aspect_ratio:.2f}, area={area_ratio:.4f}"
            )
            continue

        apples.append({
            "apple_id": len(apples) + 1,
            "label": "apple",
            "predicted_class": "apple",
            "detection_confidence": round(detection_confidence, 4),
            "bounding_box": {
                "x1": x1,
                "y1": y1,
                "x2": x2,
                "y2": y2,
            },
        })

    # Make apple numbering predictable across repeated calls.
    apples.sort(key=lambda item: (
        item["bounding_box"]["y1"],
        item["bounding_box"]["x1"],
    ))
    for index, apple in enumerate(apples, start=1):
        apple["apple_id"] = index

    return apples


# ============================================================
# SECOND-STAGE APPLE VERIFICATION (YOLO -> CLIP)
# Used by BOTH /predict/detect and /predict.
# ============================================================
def _verified_boxes(image: Image.Image):
    # Verify every YOLO candidate, not only the eight highest-confidence ones.
    candidates = _detect_boxes(image)
    if not candidates:
        return []

    crops = []
    for item in candidates:
        box = item["bounding_box"]
        crops.append(image.crop((
            box["x1"], box["y1"], box["x2"], box["y2"]
        )).convert("RGB"))

    # Batch CLIP across all candidates; batch_size controls memory usage.
    # Reuses the model, descriptions and lock from apple_verifier.py.
    with apple_verifier._lock:
        classifier = apple_verifier._get_classifier()
        outputs = classifier(
            crops,
            candidate_labels=list(apple_verifier.DESCRIPTIONS.values()),
            batch_size=min(4, len(crops)),
        )

    # Transformers returns a list of result-lists for multiple images.
    if len(crops) == 1 and outputs and isinstance(outputs[0], dict):
        outputs = [outputs]

    accepted = []
    min_score = getattr(apple_verifier, "MIN_APPLE_SCORE", 0.10)
    min_margin = getattr(apple_verifier, "MIN_MARGIN", 0.0)

    for candidate, output in zip(candidates, outputs):
        raw = {entry["label"]: float(entry["score"]) for entry in output}
        scores = {
            name: raw[description]
            for name, description in apple_verifier.DESCRIPTIONS.items()
        }
        apple_score = max(
            value for name, value in scores.items() if name.startswith("apple_")
        )
        other_score = max(
            value for name, value in scores.items() if not name.startswith("apple_")
        )
        margin = apple_score - other_score
        is_apple = apple_score >= min_score and margin >= min_margin
        print(
            f"[CLIP] apple_score={apple_score:.4f} "
            f"other_score={other_score:.4f} "
            f"margin={margin:.4f} accepted={is_apple}"
        )
        if is_apple:
            item = dict(candidate)
            item["verification_method"] = "clip_vit_b32"
            item["verification_score"] = round(apple_score, 4)
            accepted.append(item)

    accepted.sort(key=lambda item: (
        item["bounding_box"]["y1"], item["bounding_box"]["x1"]
    ))
    for index, item in enumerate(accepted, 1):
        item["apple_id"] = index
    return accepted


# ============================================================
# CNN PREPROCESSING - MATCHES THE ORIGINAL TRAINING PIPELINE
# ============================================================

def prepare_cnn_image(image: Image.Image):
    image_array = np.asarray(image.convert("RGB"), dtype=np.float32)

    resized = tf.image.resize(image_array, CNN_IMAGE_SIZE)
    processed = preprocess_input(resized)

    return np.expand_dims(
        np.asarray(processed, dtype=np.float32),
        axis=0,
    )


# ============================================================
# CNN QUALITY CLASSIFICATION
# ============================================================

def classify_apple(apple_image: Image.Image):
    image_array = prepare_cnn_image(apple_image)

    with CNN_LOCK:
        probabilities = cnn_model.predict(image_array, verbose=0)[0]

    if len(probabilities) != len(labels):
        raise RuntimeError("Invalid CNN output shape.")

    if not np.all(np.isfinite(probabilities)):
        raise RuntimeError("Invalid CNN probabilities.")

    class_index = int(np.argmax(probabilities))
    grade = labels[class_index]
    confidence = float(probabilities[class_index])

    return {
        "grade": grade,
        "quality": QUALITY_NAMES[grade],
        "quality_status": QUALITY_STATUS[grade],
        "quality_explanation": QUALITY_EXPLANATIONS[grade],
        "quality_confidence": round(confidence, 4),
        "class_probabilities": {
            label: round(float(probabilities[index]), 4)
            for index, label in enumerate(labels)
        },
    }


# ============================================================
# FINAL PREDICTION - YOLO + CNN
# USED FOR CAMERA CAPTURE AND GALLERY UPLOAD
# ============================================================

def predict_image(file_bytes: bytes):
    image = _load_image(file_bytes)
    width, height = image.size
    detected_apples = _verified_boxes(image)

    if not detected_apples:
        print("[VERIFY] Rejected final prediction: no verified apple found.")
        raise NotFruitError(
            "No verified apple detected. "
            "Please upload a clear image containing an apple."
        )

    annotated_image = image.copy()
    drawer = ImageDraw.Draw(annotated_image)
    apples = []

    # Classify all verified crops in one CNN inference call.
    cnn_batch = []
    for detected in detected_apples:
        box = detected["bounding_box"]
        crop = image.crop((box["x1"], box["y1"], box["x2"], box["y2"]))
        cnn_batch.append(prepare_cnn_image(crop)[0])
    with CNN_LOCK:
        all_probabilities = cnn_model.predict(np.stack(cnn_batch), verbose=0)

    for detected, probabilities in zip(detected_apples, all_probabilities):
        box = detected["bounding_box"]
        x1, y1, x2, y2 = (
            box["x1"], box["y1"], box["x2"], box["y2"]
        )

        if not np.all(np.isfinite(probabilities)):
            raise RuntimeError("Invalid CNN probabilities.")
        class_index = int(np.argmax(probabilities))
        grade = labels[class_index]
        confidence = float(probabilities[class_index])
        quality_result = {
            "grade": grade,
            "quality": QUALITY_NAMES[grade],
            "quality_status": QUALITY_STATUS[grade],
            "quality_explanation": QUALITY_EXPLANATIONS[grade],
            "quality_confidence": round(confidence, 4),
            "class_probabilities": {
                label: round(float(probabilities[i]), 4)
                for i, label in enumerate(labels)
            },
        }
        grade = quality_result["grade"]
        apple_number = detected["apple_id"]

        apple_result = {
            **detected,
            "confidence": quality_result["quality_confidence"],
            **quality_result,
        }
        apples.append(apple_result)

        color = {
            "A+": "green",
            "B+": "orange",
            "C+": "red",
        }[grade]

        drawer.rectangle((x1, y1, x2, y2), outline=color, width=4)
        label_text = (
            f"Apple {apple_number}: {grade} "
            f"{quality_result['quality_confidence'] * 100:.1f}%"
        )
        drawer.text(
            (x1 + 3, max(0, y1 - 18)),
            label_text,
            fill=color,
            stroke_width=1,
            stroke_fill="white",
        )

    counts = {
        "fresh": sum(item["grade"] == "A+" for item in apples),
        "neutral": sum(item["grade"] == "B+" for item in apples),
        "rotten": sum(item["grade"] == "C+" for item in apples),
    }

    output_buffer = BytesIO()
    annotated_image.save(output_buffer, format="JPEG", quality=85)
    encoded_image = base64.b64encode(
        output_buffer.getvalue()
    ).decode("ascii")

    # Backward-compatible fields represent the FIRST verified apple.
    first_apple = apples[0]

    return {
        "status": "success",
        "is_fruit": True,
        "label": "apple",
        "predicted_class": "apple",
        "confidence": first_apple["confidence"],
        "grade": first_apple["grade"],
        "quality_status": first_apple["quality_status"],
        "quality_explanation": first_apple["quality_explanation"],
        "all": first_apple["class_probabilities"],
        "total_apples": len(apples),
        "summary": counts,
        "apples": apples,
        "image_width": width,
        "image_height": height,
        "annotated_image_base64": encoded_image,
        "quality_method": "mobilenetv2_cnn",
        "detection_method": "yolo26n",
    }


# ============================================================
# LIVE CAMERA DETECTION - YOLO ONLY
# NO CNN CLASSIFICATION AND NO DATABASE SAVE
# ============================================================

def detect_apples(file_bytes: bytes):
    image = _load_image(file_bytes)
    width, height = image.size
    apples = _detect_boxes(image, live=True)

    return {
        "status": "success",
        "is_fruit": bool(apples),
        "total_apples": len(apples),
        "apples": apples,
        "image_width": width,
        "image_height": height,
        "detection_method": "yolo26n",
        "verification_pending": True,
    }
