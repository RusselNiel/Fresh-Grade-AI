from pathlib import Path

import numpy as np
import tensorflow as tf

from tensorflow.keras.applications.mobilenet_v2 import preprocess_input
from sklearn.metrics import (
    accuracy_score,
    classification_report,
    confusion_matrix,
    ConfusionMatrixDisplay,
)

import matplotlib.pyplot as plt


# ==================================================
# PATH CONFIGURATION
# ==================================================

ML_DIR = Path(__file__).resolve().parent
BACKEND_DIR = ML_DIR.parents[1]

MODEL_PATH = ML_DIR / "fruit_model.keras"
LABELS_PATH = ML_DIR / "labels.txt"
TEST_DIR = BACKEND_DIR / "MY_data" / "test"

IMAGE_SIZE = (224, 224)


# ==================================================
# LOAD MODEL AND LABELS
# ==================================================

model = tf.keras.models.load_model(
    MODEL_PATH,
    compile=False
)

labels = [
    line.strip()
    for line in LABELS_PATH.read_text().splitlines()
    if line.strip()
]

y_true = []
y_pred = []


# ==================================================
# TEST IMAGES
# ==================================================

for class_name in labels:

    class_dir = TEST_DIR / class_name

    if not class_dir.is_dir():
        raise FileNotFoundError(class_dir)

    for image_path in sorted(class_dir.iterdir()):

        if image_path.suffix.lower() not in [
            ".jpg", ".jpeg", ".png", ".webp"
        ]:
            continue

        image = tf.keras.utils.load_img(
            image_path,
            target_size=IMAGE_SIZE
        )

        image = tf.keras.utils.img_to_array(image)
        image = preprocess_input(image)
        image = np.expand_dims(image, axis=0)

        prediction = model.predict(image, verbose=0)[0]

        predicted_index = int(np.argmax(prediction))
        predicted_class = labels[predicted_index]

        confidence = float(prediction[predicted_index])

        y_true.append(class_name)
        y_pred.append(predicted_class)

        status = (
            "CORRECT"
            if class_name == predicted_class
            else "WRONG"
        )

        print(
            f"{class_name}/{image_path.name} | "
            f"Actual: {class_name} | "
            f"Predicted: {predicted_class} | "
            f"Confidence: {confidence:.2%} | "
            f"{status}"
        )


# ==================================================
# EVALUATION RESULTS
# ==================================================

if not y_true:
    raise RuntimeError("No test images found.")

accuracy = accuracy_score(y_true, y_pred)

print("\n" + "=" * 60)
print("FRESH GRADE AI - CNN TEST RESULTS")
print("=" * 60)

print(f"Total Images: {len(y_true)}")
print(f"Correct: {sum(a == b for a, b in zip(y_true, y_pred))}")
print(f"Accuracy: {accuracy:.2%}")

print("\nCLASSIFICATION REPORT:\n")

print(
    classification_report(
        y_true,
        y_pred,
        labels=labels,
        digits=4,
        zero_division=0
    )
)


# ==================================================
# CONFUSION MATRIX
# ==================================================

cm = confusion_matrix(
    y_true,
    y_pred,
    labels=labels
)

print("\nCONFUSION MATRIX:\n")
print(cm)

display = ConfusionMatrixDisplay(
    confusion_matrix=cm,
    display_labels=labels
)

display.plot(cmap="Blues")

plt.title("Fresh Grade AI - CNN Confusion Matrix")
plt.tight_layout()

output_path = ML_DIR / "cnn_test_confusion_matrix.png"

plt.savefig(output_path, dpi=300)

print(f"\nConfusion matrix saved to: {output_path}")

plt.show()