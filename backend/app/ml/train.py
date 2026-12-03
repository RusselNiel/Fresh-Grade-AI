import json
from pathlib import Path

import numpy as np
import tensorflow as tf
from sklearn.model_selection import StratifiedKFold
from sklearn.metrics import (
    accuracy_score,
    precision_score,
    recall_score,
    f1_score,
    classification_report,
    confusion_matrix,
)
from tensorflow.keras.applications import MobileNetV2
from tensorflow.keras.applications.mobilenet_v2 import preprocess_input
from tensorflow.keras import layers, models
from tensorflow.keras.callbacks import EarlyStopping, ModelCheckpoint


# ============================================================
# FRESH GRADE AI - APPLE QUALITY CNN TRAINING
# Classes:
#   A+ = Fresh
#   B+ = Neutral (bruise_defect + scab_defect)
#   C+ = Rotten
#
# Expected folder structure:
# MY_data/
#   train/
#     A+/fresh_apple/...
#     B+/bruise_defect/...
#     B+/scab_defect/...
#     C+/rot_defect/...
#   test/  (optional, same A+/B+/C+ class folders)
#
# NOTE:
# - Only top-level folders A+, B+, C+ are treated as classes.
# - Subfolders under B+ are combined into one B+ class.
# - Do not put synthetic copies of validation/test images in training.
# ============================================================

IMG_SIZE = (224, 224)
BATCH_SIZE = 32
EPOCHS = 20
N_SPLITS = 5
SEED = 42

EXPECTED_CLASSES = ["A+", "B+", "C+"]
IMAGE_EXTENSIONS = {".jpg", ".jpeg", ".png", ".bmp", ".webp"}

tf.keras.utils.set_random_seed(SEED)

ML_DIR = Path(__file__).resolve().parent
BACKEND_DIR = ML_DIR.parent.parent

DATA_CANDIDATES = [
    BACKEND_DIR.parent / "MY_data",
    BACKEND_DIR / "MY_data",
]
DATA_DIR = next((path for path in DATA_CANDIDATES if path.is_dir()), None)

if DATA_DIR is None:
    raise FileNotFoundError(
        "MY_data folder not found. Expected it beside the project/backend "
        "folder or inside the backend folder. Update DATA_CANDIDATES if needed."
    )

TRAIN_DIR = DATA_DIR / "train"
TEST_DIR = DATA_DIR / "test"

if not TRAIN_DIR.is_dir():
    raise FileNotFoundError(f"Training folder not found: {TRAIN_DIR}")

# Use the intended order so labels.txt is always A+, B+, C+.
missing_class_folders = [
    name for name in EXPECTED_CLASSES if not (TRAIN_DIR / name).is_dir()
]
if missing_class_folders:
    raise FileNotFoundError(
        f"Missing class folder(s) in {TRAIN_DIR}: {missing_class_folders}"
    )

class_names = EXPECTED_CLASSES
class_to_index = {name: index for index, name in enumerate(class_names)}

def collect_images(root_dir, require_all_classes=True):
    """Collect image paths; top-level class folder determines the label."""
    paths = []
    labels = []
    counts = {name: 0 for name in class_names}

    for class_name in class_names:
        class_folder = root_dir / class_name
        if not class_folder.is_dir():
            if require_all_classes:
                raise FileNotFoundError(
                    f"Missing class folder: {class_folder}"
                )
            continue

        for image_path in sorted(class_folder.rglob("*")):
            if image_path.is_file() and image_path.suffix.lower() in IMAGE_EXTENSIONS:
                paths.append(str(image_path))
                labels.append(class_to_index[class_name])
                counts[class_name] += 1

    return np.asarray(paths), np.asarray(labels, dtype=np.int32), counts


image_paths, image_labels, train_counts = collect_images(TRAIN_DIR)

if len(image_paths) == 0:
    raise ValueError(f"No supported images found inside {TRAIN_DIR}")

if any(train_counts[name] == 0 for name in class_names):
    raise ValueError(f"Every class must contain images. Counts: {train_counts}")

smallest_class_count = min(train_counts.values())
if smallest_class_count < N_SPLITS:
    raise ValueError(
        f"5-fold cross-validation needs at least {N_SPLITS} images per class. "
        f"Current counts: {train_counts}"
    )

print("\n========================================")
print("FRESH GRADE AI - APPLE QUALITY CNN")
print("========================================")
print("Dataset:", DATA_DIR)
print("Classes:", class_names)
print("Training image counts:", train_counts)
print("Total training images:", len(image_paths))
print(f"Cross-validation: {N_SPLITS}-fold")


def load_image(path, label):
    image_bytes = tf.io.read_file(path)
    image = tf.image.decode_image(
        image_bytes,
        channels=3,
        expand_animations=False,
    )
    image.set_shape([None, None, 3])
    image = tf.image.resize(image, IMG_SIZE)
    image = preprocess_input(image)
    return image, label


def create_dataset(paths, labels, training=False):
    dataset = tf.data.Dataset.from_tensor_slices((paths, labels))

    if training:
        dataset = dataset.shuffle(
            buffer_size=len(paths),
            seed=SEED,
            reshuffle_each_iteration=True,
        )

    dataset = dataset.map(load_image, num_parallel_calls=tf.data.AUTOTUNE)
    dataset = dataset.batch(BATCH_SIZE)
    dataset = dataset.prefetch(tf.data.AUTOTUNE)
    return dataset


def build_model(number_of_classes):
    augmentation = tf.keras.Sequential(
        [
            layers.RandomFlip("horizontal"),
            layers.RandomRotation(0.08),
            layers.RandomZoom(0.08),
            layers.RandomContrast(0.08),
        ],
        name="data_augmentation",
    )

    base_model = MobileNetV2(
        input_shape=(IMG_SIZE[0], IMG_SIZE[1], 3),
        include_top=False,
        weights="imagenet",
    )
    base_model.trainable = False

    inputs = layers.Input(shape=(IMG_SIZE[0], IMG_SIZE[1], 3))
    x = augmentation(inputs)
    x = base_model(x, training=False)
    x = layers.GlobalAveragePooling2D()(x)
    x = layers.Dropout(0.30)(x)
    outputs = layers.Dense(number_of_classes, activation="softmax")(x)

    model = models.Model(inputs, outputs)
    model.compile(
        optimizer=tf.keras.optimizers.Adam(learning_rate=1e-4),
        loss="sparse_categorical_crossentropy",
        metrics=["accuracy"],
    )
    return model


# ============================================================
# STRATIFIED 5-FOLD CROSS-VALIDATION
# ============================================================

skf = StratifiedKFold(
    n_splits=N_SPLITS,
    shuffle=True,
    random_state=SEED,
)

fold_results = []
best_epochs = []

print("\nStarting cross-validation...")

for fold, (train_indices, val_indices) in enumerate(
    skf.split(image_paths, image_labels),
    start=1,
):
    print(f"\n--------------- FOLD {fold}/{N_SPLITS} ---------------")

    fold_train_paths = image_paths[train_indices]
    fold_train_labels = image_labels[train_indices]
    fold_val_paths = image_paths[val_indices]
    fold_val_labels = image_labels[val_indices]

    train_ds = create_dataset(
        fold_train_paths, fold_train_labels, training=True
    )
    val_ds = create_dataset(fold_val_paths, fold_val_labels)

    tf.keras.backend.clear_session()
    model = build_model(len(class_names))

    early_stopping = EarlyStopping(
        monitor="val_loss",
        patience=4,
        restore_best_weights=True,
    )

    history = model.fit(
        train_ds,
        validation_data=val_ds,
        epochs=EPOCHS,
        callbacks=[early_stopping],
        verbose=1,
    )

    best_epoch = int(np.argmin(history.history["val_loss"]) + 1)
    best_epochs.append(best_epoch)

    probabilities = model.predict(val_ds, verbose=0)
    predictions = np.argmax(probabilities, axis=1)

    result = {
        "fold": fold,
        "accuracy": float(accuracy_score(fold_val_labels, predictions)),
        "precision_macro": float(
            precision_score(
                fold_val_labels, predictions, average="macro", zero_division=0
            )
        ),
        "recall_macro": float(
            recall_score(
                fold_val_labels, predictions, average="macro", zero_division=0
            )
        ),
        "f1_macro": float(
            f1_score(
                fold_val_labels, predictions, average="macro", zero_division=0
            )
        ),
        "best_epoch": best_epoch,
    }
    fold_results.append(result)

    print(f"Accuracy:  {result['accuracy'] * 100:.2f}%")
    print(f"Precision: {result['precision_macro'] * 100:.2f}%")
    print(f"Recall:    {result['recall_macro'] * 100:.2f}%")
    print(f"F1-score:  {result['f1_macro'] * 100:.2f}%")
    print("Best epoch:", best_epoch)

    del model
    tf.keras.backend.clear_session()


mean_accuracy = float(np.mean([item["accuracy"] for item in fold_results]))
mean_precision = float(
    np.mean([item["precision_macro"] for item in fold_results])
)
mean_recall = float(np.mean([item["recall_macro"] for item in fold_results]))
mean_f1 = float(np.mean([item["f1_macro"] for item in fold_results]))
std_accuracy = float(np.std([item["accuracy"] for item in fold_results]))

cv_summary = {
    "classes": class_names,
    "class_to_index": class_to_index,
    "training_image_counts": train_counts,
    "folds": fold_results,
    "mean_accuracy": mean_accuracy,
    "std_accuracy": std_accuracy,
    "mean_precision_macro": mean_precision,
    "mean_recall_macro": mean_recall,
    "mean_f1_macro": mean_f1,
}

results_path = ML_DIR / "cross_validation_results.json"
with open(results_path, "w", encoding="utf-8") as file:
    json.dump(cv_summary, file, indent=4)

print("\n========================================")
print("CROSS-VALIDATION SUMMARY")
print("========================================")
print(f"Mean accuracy:  {mean_accuracy * 100:.2f}%")
print(f"Std accuracy:   {std_accuracy * 100:.2f}%")
print(f"Mean precision: {mean_precision * 100:.2f}%")
print(f"Mean recall:    {mean_recall * 100:.2f}%")
print(f"Mean F1-score:  {mean_f1 * 100:.2f}%")
print("Saved:", results_path)


# ============================================================
# TRAIN FINAL MODEL ON ALL TRAINING IMAGES
# ============================================================

final_epochs = max(1, int(round(np.median(best_epochs))))
print("\nTraining final model for", final_epochs, "epochs...")

tf.keras.backend.clear_session()
final_model = build_model(len(class_names))

full_train_ds = create_dataset(image_paths, image_labels, training=True)
final_model.fit(full_train_ds, epochs=final_epochs, verbose=1)

model_path = ML_DIR / "fruit_model.keras"
labels_path = ML_DIR / "labels.txt"

final_model.save(model_path)
labels_path.write_text("\n".join(class_names), encoding="utf-8")

print("Saved CNN model:", model_path)
print("Saved labels:", labels_path)


# ============================================================
# OPTIONAL HELD-OUT TEST SET
# ============================================================

if TEST_DIR.is_dir():
    test_paths, test_labels, test_counts = collect_images(
        TEST_DIR, require_all_classes=False
    )

    if len(test_paths) > 0:
        test_ds = create_dataset(test_paths, test_labels)
        test_probabilities = final_model.predict(test_ds, verbose=1)
        test_predictions = np.argmax(test_probabilities, axis=1)

        print("\n========================================")
        print("HELD-OUT TEST RESULTS")
        print("========================================")
        print("Test image counts:", test_counts)
        print(
            "Test accuracy:",
            f"{accuracy_score(test_labels, test_predictions) * 100:.2f}%",
        )
        print(
            classification_report(
                test_labels,
                test_predictions,
                labels=list(range(len(class_names))),
                target_names=class_names,
                zero_division=0,
            )
        )
        print("Confusion matrix:")
        print(
            confusion_matrix(
                test_labels,
                test_predictions,
                labels=list(range(len(class_names))),
            )
        )
    else:
        print("\nTest folder exists, but no supported test images were found.")
else:
    print("\nNo separate test folder found; skipped held-out test evaluation.")

print("\nCNN TRAINING COMPLETED.")
