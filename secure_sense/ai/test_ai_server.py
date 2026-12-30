import pytest

from ai_server import app
from train_model import load_data


@pytest.fixture
def client():
    return app.test_client()


def test_health(client):
    assert client.get("/health").status_code == 200


def test_recognises_standing_and_lying(client):
    X, y, _ = load_data()
    for label in (0, 1):
        # The most typical frame of each class.
        row = X[y == label].median().tolist()
        result = client.post("/predict", json={"features": row}).get_json()
        assert result["is_fall"] is bool(label)
        assert 0 <= result["confidence"] <= 1


@pytest.mark.parametrize("body", [
    {}, [], {"features": None}, {"features": [1] * 7}, {"features": ["1"] * 8},
    {"features": [True] * 8}, {"features": [float("nan")] * 8},
])
def test_rejects_bad_input(client, body):
    assert client.post("/predict", json=body).status_code == 400


def test_rejects_non_json(client):
    assert client.post("/predict", data="nope").status_code == 400
