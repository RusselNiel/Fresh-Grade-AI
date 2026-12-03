"""CLIP zero-shot second opinion for YOLO apple candidates.

No retraining required. Scores are relative to the descriptions supplied,
not calibrated probabilities. Test with both genuine apples and hard negatives.
"""
import threading
from PIL import Image

MODEL_NAME = "openai/clip-vit-base-patch32"

# Include fresh, green, bruised and rotten apples so verification does not
# unnecessarily favor only bright red apples.
DESCRIPTIONS = {
    "apple_red": "a photo of a red apple fruit",
    "apple_green": "a photo of a green apple fruit",
    "apple_yellow": "a photo of a yellow apple fruit",
    "apple_bruised": "a photo of a bruised or scabbed apple fruit",
    "apple_rotten": "a photo of a rotten decaying apple fruit",
    "coconut": "a photo of a coconut fruit",
    "watermelon": "a photo of a watermelon fruit",
    "egg": "a photo of a chicken egg",
    "orange": "a photo of an orange fruit",
    "tomato": "a photo of a tomato",
    "mango": "a photo of a mango fruit",
    "ball": "a photo of a round toy ball",
    "other": "a photo of an everyday household object",
}

_lock = threading.Lock()
_classifier = None


def _get_classifier():
    global _classifier
    if _classifier is None:
        from transformers import pipeline
        _classifier = pipeline(
            task="zero-shot-image-classification",
            model=MODEL_NAME,
            device=-1,
        )
    return _classifier


def verify_apple(image: Image.Image) -> dict:
    with _lock:
        classifier = _get_classifier()
        output = classifier(
            image.convert("RGB"),
            candidate_labels=list(DESCRIPTIONS.values()),
        )

    scores_by_label = {entry["label"]: float(entry["score"]) for entry in output}
    scores = {name: scores_by_label[description] for name, description in DESCRIPTIONS.items()}

    # Compare the strongest apple description against the strongest non-apple.
    # Summing apple scores would unfairly favor apples (more apple prompts).
    apple_score = max(score for name, score in scores.items() if name.startswith("apple_"))
    other_score = max(score for name, score in scores.items() if not name.startswith("apple_"))
    best_match = max(scores, key=scores.get)
    margin = apple_score - other_score

    # Experimental thresholds: tune on real apple and non-apple examples.
    accepted = apple_score >= 0.20 and margin >= 0.05
    return {
        "is_apple": accepted,
        "best_match": best_match,
        "apple_score": round(apple_score, 4),
        "other_score": round(other_score, 4),
        "margin": round(margin, 4),
    }
