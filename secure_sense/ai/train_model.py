"""Train the depth-camera posture model.

fall_data.csv holds per-frame features extracted from a depth camera (it matches
the "urfall-features-cam0-falls" file of the UR Fall Detection dataset). It is
NOT phone accelerometer data, so this model cannot be used on phone sensors; the
app detects falls on-device in lib/ai/fall_detection_algorithm.dart.

    python train_model.py
"""
from pathlib import Path

import joblib
import pandas as pd
from sklearn.ensemble import RandomForestClassifier
from sklearn.metrics import classification_report
from sklearn.model_selection import GroupKFold, cross_val_predict

HERE = Path(__file__).resolve().parent
FEATURES = [
    "height_width_ratio",
    "major_minor_ratio",
    "bounding_box_occupancy",
    "max_std_xz",       # mm
    "height_ratio",     # current height / standing height
    "height",           # mm
    "floor_distance",   # mm, person's centre to the floor
    "p40",              # share of points within 40 cm of the floor
]


def load_data(path=HERE / "fall_data.csv"):
    """Return (X, y, groups): y is 1 when the person is lying on the ground."""
    df = pd.read_csv(path, header=None, names=["sequence", "frame", "posture", *FEATURES])
    # -1 = not lying, 1 = lying, 0 = in between (ambiguous, so not trained on).
    df = df[df["posture"] != 0]
    return df[FEATURES], (df["posture"] == 1).astype(int), df["sequence"]


def main():
    X, y, groups = load_data()
    model = RandomForestClassifier(
        n_estimators=100, min_samples_leaf=5, class_weight="balanced", random_state=42)
    # Frames of one recording are nearly identical, so keep each recording in one fold.
    predicted = cross_val_predict(model, X, y, groups=groups, cv=GroupKFold(5))
    print(classification_report(y, predicted, target_names=["not lying", "lying"], digits=3))

    model.fit(X, y)
    joblib.dump(model, HERE / "fall_detection_model.pkl", compress=3)
    print("Saved fall_detection_model.pkl")


if __name__ == "__main__":
    main()
