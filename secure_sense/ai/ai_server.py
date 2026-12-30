"""HTTP inference for the depth-camera posture model (see train_model.py).

The mobile app does not use this server.

    POST /predict {"features": [8 numbers, in train_model.FEATURES order]}
    -> {"is_fall": bool, "confidence": probability of lying on the ground, 0-1}
"""
import logging
import math
import os

import joblib
import pandas as pd
from flask import Flask, jsonify, request

from train_model import FEATURES, HERE

app = Flask(__name__)
app.config["MAX_CONTENT_LENGTH"] = 16 * 1024
logging.basicConfig(level=logging.INFO)

model = joblib.load(HERE / "fall_detection_model.pkl")


def is_number(value):
    return isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value)


@app.post("/predict")
def predict():
    data = request.get_json(silent=True)
    features = data.get("features") if isinstance(data, dict) else None
    if not isinstance(features, list) or len(features) != len(FEATURES):
        return jsonify(error=f"'features' must be a list of {len(FEATURES)} numbers", order=FEATURES), 400
    if not all(is_number(v) for v in features):
        return jsonify(error="All features must be finite numbers"), 400

    probability = float(model.predict_proba(pd.DataFrame([features], columns=FEATURES))[0, 1])
    return jsonify(is_fall=probability >= 0.5, confidence=probability)


@app.get("/health")
def health():
    return jsonify(status="healthy")


if __name__ == "__main__":
    # Local only by default; set HOST=0.0.0.0 to expose it on the network.
    app.run(host=os.environ.get("HOST", "127.0.0.1"), port=int(os.environ.get("PORT", "5000")))
