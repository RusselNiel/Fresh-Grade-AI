from pathlib import Path
import numpy as np
import tensorflow as tf

ML_DIR = Path(__file__).resolve().parent
DATA = ML_DIR.parents[1] / "MY_data"        # backend/MY_data
IMG = (224, 224)

model = tf.keras.models.load_model(ML_DIR / "fruit_model.keras")
labels = (ML_DIR / "labels.txt").read_text().splitlines()

test = tf.keras.utils.image_dataset_from_directory(
    DATA / "test", image_size=IMG, batch_size=32,
    shuffle=False, class_names=labels)       # gamiton ang parehas nga order

loss, acc = model.evaluate(test)
print(f"\nTest accuracy: {acc:.4f}  |  loss: {loss:.4f}")

# Confusion matrix (row = tinuod, column = gi-predict)
y_true = np.concatenate([y.numpy() for _, y in test])
y_pred = np.argmax(model.predict(test), axis=1)
cm = tf.math.confusion_matrix(y_true, y_pred, num_classes=len(labels)).numpy()

print("\nClasses:", labels)
print(cm)