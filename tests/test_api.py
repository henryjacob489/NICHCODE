"""End-to-end tests for the API, run against an in-memory SQLite database."""

from __future__ import annotations

from datetime import timedelta

import pytest
from fastapi.testclient import TestClient

from app.config import settings
from app.main import create_app
from app.models import School
from app.timeutil import utcnow


@pytest.fixture()
def api():
    app = create_app("sqlite://", seed=True)
    client = TestClient(app)
    yield client, app
    client.close()


def sign_in(client, username="admin", pin="admin123", role="admin", code="TAD-0001"):
    return client.post(
        "/auth/login",
        json={"school_code": code, "username": username, "pin": pin, "role": role},
    )


def bearer(token: str) -> dict[str, str]:
    return {"Authorization": f"Bearer {token}"}


def expire_licence(app) -> None:
    factory = app.state.session_factory
    db = factory()
    try:
        school = db.query(School).filter(School.code == "TAD-0001").first()
        school.license_expires_at = utcnow() - timedelta(days=1)
        db.commit()
    finally:
        db.close()


def test_health(api):
    client, _ = api
    response = client.get("/health")
    assert response.status_code == 200
    assert response.json()["status"] == "ok"


def test_admin_login_returns_token_and_licence(api):
    client, _ = api
    response = sign_in(client)
    assert response.status_code == 200, response.text
    body = response.json()
    assert body["role"] == "admin"
    assert body["school_code"] == "TAD-0001"
    assert body["license_valid"] is True
    assert body["token"]


def test_login_is_case_insensitive_on_school_code_and_username(api):
    client, _ = api
    response = sign_in(client, username="Admin", code="tad-0001")
    assert response.status_code == 200


def test_wrong_pin_is_refused_without_saying_what_was_wrong(api):
    client, _ = api
    response = sign_in(client, pin="0000")
    assert response.status_code == 401
    assert response.json()["detail"] == "Incorrect school code, username or PIN."


def test_unknown_school_is_refused(api):
    client, _ = api
    response = sign_in(client, code="NOPE-0001")
    assert response.status_code == 401


def test_teacher_login_and_me_reports_trcn(api):
    client, _ = api
    response = sign_in(client, username="alex.morgan", pin="1234", role="teacher")
    assert response.status_code == 200, response.text
    token = response.json()["token"]

    me = client.get("/auth/me", headers=bearer(token))
    assert me.status_code == 200
    body = me.json()
    assert body["role"] == "teacher"
    assert body["display_name"] == "Alex Morgan"
    assert body["trcn"] == "TRCN/2019/00123"
    assert body["trcn_status"] == "provided"
    assert body["sync_version"] == 0


def test_teacher_without_trcn_is_reported_as_missing(api):
    client, _ = api
    token = sign_in(client, username="grace.okafor", pin="5678", role="teacher").json()["token"]
    body = client.get("/auth/me", headers=bearer(token)).json()
    assert body["trcn_status"] == "missing"


def test_expired_licence_cannot_start_a_session(api):
    client, app = api
    expire_licence(app)
    response = sign_in(client)
    assert response.status_code == 403
    assert "licence has expired" in response.json()["detail"]


def test_sync_push_then_pull(api):
    client, _ = api
    token = sign_in(client).json()["token"]

    pushed = client.post(
        "/sync/push",
        headers=bearer(token),
        json={"device_id": "phone-a", "base_version": 0, "payload": {"students": [{"name": "Ada Obi"}]}},
    )
    assert pushed.status_code == 200, pushed.text
    assert pushed.json()["version"] == 1

    pulled = client.get("/sync/pull?since=0", headers=bearer(token))
    assert pulled.status_code == 200
    body = pulled.json()
    assert body["version"] == 1
    assert body["payload"]["students"][0]["name"] == "Ada Obi"

    unchanged = client.get("/sync/pull?since=1", headers=bearer(token)).json()
    assert unchanged["version"] == 1
    assert unchanged["payload"] is None


def test_a_stale_push_is_refused_so_devices_cannot_overwrite_each_other(api):
    client, _ = api
    token = sign_in(client).json()["token"]
    client.post(
        "/sync/push",
        headers=bearer(token),
        json={"device_id": "phone-a", "base_version": 0, "payload": {"v": 1}},
    )

    stale = client.post(
        "/sync/push",
        headers=bearer(token),
        json={"device_id": "phone-b", "base_version": 0, "payload": {"v": 2}},
    )
    assert stale.status_code == 409
    assert stale.json()["detail"]["current_version"] == 1

    fresh = client.post(
        "/sync/push",
        headers=bearer(token),
        json={"device_id": "phone-b", "base_version": 1, "payload": {"v": 2}},
    )
    assert fresh.status_code == 200
    assert fresh.json()["version"] == 2


def test_expired_licence_is_read_only(api):
    client, app = api
    token = sign_in(client).json()["token"]
    client.post(
        "/sync/push",
        headers=bearer(token),
        json={"device_id": "phone-a", "base_version": 0, "payload": {"v": 1}},
    )
    expire_licence(app)

    pull = client.get("/sync/pull?since=0", headers=bearer(token))
    assert pull.status_code == 200

    push = client.post(
        "/sync/push",
        headers=bearer(token),
        json={"device_id": "phone-a", "base_version": 1, "payload": {"v": 2}},
    )
    assert push.status_code == 403


def test_endpoints_require_a_token(api):
    client, _ = api
    assert client.get("/sync/pull").status_code == 401
    assert client.get("/auth/me").status_code == 401


def test_ministry_needs_its_key_and_sees_only_trcn_data(api):
    client, _ = api
    assert client.get("/ministry/trcn").status_code == 401
    assert client.get("/ministry/trcn", headers={"X-Ministry-Key": "wrong"}).status_code == 401

    response = client.get("/ministry/trcn", headers={"X-Ministry-Key": settings.ministry_key})
    assert response.status_code == 200
    rows = response.json()
    assert len(rows) == 3
    assert set(rows[0]) == {"school_code", "school_name", "teacher_name", "trcn", "status"}
    assert {r["teacher_name"] for r in rows} == {"Alex Morgan", "Grace Okafor", "Daniel Yusuf"}
    assert all("student" not in key for row in rows for key in row)

    filtered = client.get(
        "/ministry/trcn?school_code=NOPE-0001", headers={"X-Ministry-Key": settings.ministry_key}
    )
    assert filtered.json() == []
