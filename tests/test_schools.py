"""School-admin endpoints: staff management from the phone app."""

from __future__ import annotations

import pytest
from fastapi.testclient import TestClient

from app.main import create_app


@pytest.fixture()
def api():
    app = create_app("sqlite://", seed=True)  # demo school TAD-0001
    client = TestClient(app)
    yield client
    client.close()


def admin_token(client) -> str:
    response = client.post(
        "/auth/login",
        json={"school_code": "TAD-0001", "username": "admin", "pin": "admin123", "role": "admin"},
    )
    assert response.status_code == 200, response.text
    return response.json()["token"]


def teacher_token(client) -> str:
    response = client.post(
        "/auth/login",
        json={"school_code": "TAD-0001", "username": "alex.morgan", "pin": "1234", "role": "teacher"},
    )
    assert response.status_code == 200, response.text
    return response.json()["token"]


def bearer(token: str) -> dict[str, str]:
    return {"Authorization": f"Bearer {token}"}


def test_config_returns_the_school_and_its_staff(api):
    token = admin_token(api)
    response = api.get("/schools/config", headers=bearer(token))
    assert response.status_code == 200, response.text
    body = response.json()
    assert body["code"] == "TAD-0001"
    assert body["type"] == "secondary"
    assert body["license_valid"] is True
    assert {t["username"] for t in body["staff"]} == {"alex.morgan", "grace.okafor", "daniel.yusuf"}


def test_a_teacher_cannot_use_the_admin_endpoints(api):
    token = teacher_token(api)
    assert api.get("/schools/config", headers=bearer(token)).status_code == 403
    added = api.post(
        "/schools/staff",
        headers=bearer(token),
        json={"name": "Nope", "username": "nope", "pin": "1234"},
    )
    assert added.status_code == 403


def test_admin_can_add_staff_and_that_teacher_can_log_in(api):
    token = admin_token(api)
    added = api.post(
        "/schools/staff",
        headers=bearer(token),
        json={
            "name": "Mary Bello",
            "username": "mary.bello",
            "pin": "4321",
            "trcn": "trcn/2026/77777",
            "seat": "004",
        },
    )
    assert added.status_code == 200, added.text
    assert added.json()["trcn"] == "TRCN/2026/77777"
    assert added.json()["trcn_status"] == "provided"

    login = api.post(
        "/auth/login",
        json={"school_code": "TAD-0001", "username": "mary.bello", "pin": "4321", "role": "teacher"},
    )
    assert login.status_code == 200

    duplicate = api.post(
        "/schools/staff",
        headers=bearer(token),
        json={"name": "Impostor", "username": "mary.bello", "pin": "0000"},
    )
    assert duplicate.status_code == 409


def test_admin_can_reset_a_teacher_pin(api):
    token = admin_token(api)
    reset = api.post(
        "/schools/staff/grace.okafor/pin", headers=bearer(token), json={"pin": "9999"}
    )
    assert reset.status_code == 200, reset.text

    old = api.post(
        "/auth/login",
        json={"school_code": "TAD-0001", "username": "grace.okafor", "pin": "5678", "role": "teacher"},
    )
    assert old.status_code == 401

    new = api.post(
        "/auth/login",
        json={"school_code": "TAD-0001", "username": "grace.okafor", "pin": "9999", "role": "teacher"},
    )
    assert new.status_code == 200

    missing = api.post(
        "/schools/staff/nobody/pin", headers=bearer(token), json={"pin": "1111"}
    )
    assert missing.status_code == 404


def test_endpoints_need_a_token(api):
    assert api.get("/schools/config").status_code == 401
