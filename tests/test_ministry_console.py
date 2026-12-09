"""Ministry console: the PWA page, the summary and the register filters."""

from __future__ import annotations

import pytest
from fastapi.testclient import TestClient

from app.config import settings
from app.main import create_app


@pytest.fixture()
def api():
    app = create_app("sqlite://", seed=True)  # demo school TAD-0001, 3 teachers
    client = TestClient(app)
    yield client
    client.close()


def headers() -> dict[str, str]:
    return {"X-Ministry-Key": settings.ministry_key}


def test_the_console_page_is_served(api):
    response = api.get("/ministry/", follow_redirects=True)
    assert response.status_code == 200
    assert "Ministry of Education" in response.text
    assert "TRCN" in response.text


def test_the_json_api_is_not_shadowed_by_the_page_mount(api):
    # The page lives at /ministry/ and the data at /ministry/trcn: both must work.
    assert api.get("/ministry/trcn").status_code == 401
    response = api.get("/ministry/trcn", headers=headers())
    assert response.status_code == 200
    assert response.headers["content-type"].startswith("application/json")


def test_summary_counts_and_compliance(api):
    assert api.get("/ministry/summary").status_code == 401

    body = api.get("/ministry/summary", headers=headers()).json()
    assert body["schools"] == 1
    assert body["teachers"] == 3
    assert body["trcn_provided"] == 2
    assert body["trcn_missing"] == 1
    assert body["compliance_rate"] == 66.7


def test_the_register_can_be_filtered(api):
    everyone = api.get("/ministry/trcn", headers=headers()).json()
    assert len(everyone) == 3
    assert set(everyone[0]) == {"school_code", "school_name", "teacher_name", "trcn", "status"}

    missing = api.get("/ministry/trcn?status=missing", headers=headers()).json()
    assert [r["teacher_name"] for r in missing] == ["Grace Okafor"]

    provided = api.get("/ministry/trcn?status=provided", headers=headers()).json()
    assert {r["teacher_name"] for r in provided} == {"Alex Morgan", "Daniel Yusuf"}

    by_name = api.get("/ministry/trcn?q=alex", headers=headers()).json()
    assert [r["teacher_name"] for r in by_name] == ["Alex Morgan"]

    by_school = api.get("/ministry/trcn?school_code=TAD-0001", headers=headers()).json()
    assert len(by_school) == 3

    none = api.get("/ministry/trcn?school_code=NOPE-0001", headers=headers()).json()
    assert none == []


def test_a_bad_status_filter_is_rejected(api):
    response = api.get("/ministry/trcn?status=whatever", headers=headers())
    assert response.status_code == 422


def test_the_landing_page_links_both_consoles(api):
    response = api.get("/", follow_redirects=True)
    assert response.status_code == 200
    assert "/console/" in response.text
    assert "/ministry/" in response.text
