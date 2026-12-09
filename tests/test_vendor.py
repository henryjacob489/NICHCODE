"""Vendor console API: school onboarding, codes, licences and staff."""

from __future__ import annotations

from datetime import datetime

import pytest
from fastapi.testclient import TestClient

from app.config import settings
from app.main import create_app
from app.models import School
from app.timeutil import utcnow


@pytest.fixture()
def api():
    # No demo seed: the vendor console starts from an empty register.
    app = create_app("sqlite://", seed=False)
    client = TestClient(app)
    yield client, app
    client.close()


def vendor_headers() -> dict[str, str]:
    return {"X-Vendor-Key": settings.vendor_key}


def create_school(client, **overrides):
    body = {
        "name": "Science Day Private Secondary School, Jos",
        "type": "secondary",
        "admin_username": "admin",
        "admin_pin": "boss-secret",
        "license_days": 365,
    }
    body.update(overrides)
    return client.post("/vendor/schools", headers=vendor_headers(), json=body)


def test_vendor_endpoints_need_the_vendor_key(api):
    client, _ = api
    assert client.get("/vendor/schools").status_code == 401
    assert (
        client.get("/vendor/schools", headers={"X-Vendor-Key": "wrong"}).status_code == 401
    )


def test_the_console_page_is_served(api):
    client, _ = api
    response = client.get("/console/", follow_redirects=True)
    assert response.status_code == 200
    assert "Vendor console" in response.text


def test_creating_a_secondary_school_issues_a_code_and_a_working_admin_login(api):
    client, _ = api
    response = create_school(client)
    assert response.status_code == 200, response.text
    created = response.json()
    assert len(created) == 1

    school = created[0]
    assert school["code"] == "SEC-0001"
    assert school["type"] == "secondary"
    assert school["license_valid"] is True
    assert school["teacher_count"] == 0

    # The issued admin PIN actually works on the teacher app's login endpoint.
    login = client.post(
        "/auth/login",
        json={
            "school_code": "SEC-0001",
            "username": "admin",
            "pin": "boss-secret",
            "role": "admin",
        },
    )
    assert login.status_code == 200, login.text
    assert login.json()["school_code"] == "SEC-0001"


def test_a_both_school_gets_two_codes_and_two_licences(api):
    client, _ = api
    created = create_school(client, type="both", name="Bright Future Schools").json()

    assert len(created) == 2
    codes = {s["code"]: s for s in created}
    assert set(codes) == {"BTH-0001-P", "BTH-0001-S"}
    assert codes["BTH-0001-P"]["type"] == "primary"
    assert codes["BTH-0001-S"]["type"] == "secondary"
    assert "Primary" in codes["BTH-0001-P"]["name"]
    assert "Secondary" in codes["BTH-0001-S"]["name"]

    # Each code logs in on its own and resolves to its own school.
    for code in codes:
        login = client.post(
            "/auth/login",
            json={"school_code": code, "username": "admin", "pin": "boss-secret", "role": "admin"},
        )
        assert login.status_code == 200
        assert login.json()["school_code"] == code


def test_a_duplicate_code_is_refused(api):
    client, _ = api
    assert create_school(client).status_code == 200
    second = create_school(client, name="Another school")
    assert second.status_code == 200  # auto-numbered, so no clash

    explicit = create_school(client, code="SEC-0001")
    assert explicit.status_code == 409


def test_renewing_extends_from_whichever_is_later(api):
    client, app = api
    create_school(client, license_days=10)

    first = client.post(
        "/vendor/schools/SEC-0001/renew", headers=vendor_headers(), json={"days": 30}
    )
    assert first.status_code == 200

    factory = app.state.session_factory
    db = factory()
    try:
        school = db.query(School).filter(School.code == "SEC-0001").first()
        remaining = (school.license_expires_at - utcnow()).days
        assert 38 <= remaining <= 40  # 10 + 30 days from creation
    finally:
        db.close()


def test_an_expired_school_is_flagged_and_cannot_log_in(api):
    client, app = api
    create_school(client, license_days=1)

    factory = app.state.session_factory
    db = factory()
    try:
        school = db.query(School).filter(School.code == "SEC-0001").first()
        school.license_expires_at = datetime(2020, 1, 1)
        db.commit()
    finally:
        db.close()

    listed = client.get("/vendor/schools", headers=vendor_headers()).json()
    assert listed[0]["license_valid"] is False

    login = client.post(
        "/auth/login",
        json={"school_code": "SEC-0001", "username": "admin", "pin": "boss-secret", "role": "admin"},
    )
    assert login.status_code == 403


def test_staff_created_by_the_vendor_can_log_in_and_reaches_the_ministry(api):
    client, _ = api
    create_school(client)

    added = client.post(
        "/vendor/schools/SEC-0001/teachers",
        headers=vendor_headers(),
        json={
            "name": "Alex Morgan",
            "username": "alex.morgan",
            "pin": "1234",
            "trcn": "TRCN/2019/00123",
        },
    )
    assert added.status_code == 200, added.text
    assert added.json()["trcn_status"] == "provided"

    duplicate = client.post(
        "/vendor/schools/SEC-0001/teachers",
        headers=vendor_headers(),
        json={"name": "Impostor", "username": "alex.morgan", "pin": "9999"},
    )
    assert duplicate.status_code == 409

    login = client.post(
        "/auth/login",
        json={
            "school_code": "SEC-0001",
            "username": "alex.morgan",
            "pin": "1234",
            "role": "teacher",
        },
    )
    assert login.status_code == 200
    token = login.json()["token"]
    me = client.get("/auth/me", headers={"Authorization": f"Bearer {token}"}).json()
    assert me["trcn"] == "TRCN/2019/00123"

    register = client.get(
        "/ministry/trcn", headers={"X-Ministry-Key": settings.ministry_key}
    ).json()
    assert register[0]["school_code"] == "SEC-0001"
    assert register[0]["trcn"] == "TRCN/2019/00123"


def test_the_vendor_can_reset_the_admin_pin(api):
    client, _ = api
    create_school(client)

    response = client.post(
        "/vendor/schools/SEC-0001/admin-pin",
        headers=vendor_headers(),
        json={"pin": "new-boss-pin"},
    )
    assert response.status_code == 200

    old = client.post(
        "/auth/login",
        json={"school_code": "SEC-0001", "username": "admin", "pin": "boss-secret", "role": "admin"},
    )
    assert old.status_code == 401

    new = client.post(
        "/auth/login",
        json={"school_code": "SEC-0001", "username": "admin", "pin": "new-boss-pin", "role": "admin"},
    )
    assert new.status_code == 200
