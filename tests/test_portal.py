"""Parent portal: publishing, parent login, scoping, announcements, timetables."""

from __future__ import annotations

import pytest
from fastapi.testclient import TestClient

from app.config import settings
from app.main import create_app


@pytest.fixture()
def api():
    app = create_app("sqlite://", seed=True)  # demo school TAD-0001
    client = TestClient(app)
    yield client, app
    client.close()


def admin_token(client) -> str:
    response = client.post(
        "/auth/login",
        json={"school_code": "TAD-0001", "username": "admin", "pin": "admin123", "role": "admin"},
    )
    assert response.status_code == 200, response.text
    return response.json()["token"]


def bearer(token: str) -> dict[str, str]:
    return {"Authorization": f"Bearer {token}"}


def publish_payload() -> dict:
    return {
        "session": "2025/2026",
        "term": "First Term",
        "students": [
            {
                "admission_no": "JSS/26/101",
                "name": "John Jacob",
                "class_name": "JSS 2A",
                "father_name": "Henry Jacob",
                "whatsapp": "0803 123 4567",
                "average": 72.4,
                "position": 2,
                "remarks": {"form_master": "Good result, keep it up."},
                "subjects": [
                    {
                        "subject": "Mathematics",
                        "scores": {"a1": 8, "a2": 7, "t1": 13, "t2": 15, "exam": 23},
                        "total": 66,
                        "grade": "B",
                        "remark": "Very Good",
                    }
                ],
            },
            {
                "admission_no": "JSS/26/102",
                "name": "Mary Jacob",
                "class_name": "JSS 3B",
                "father_name": "Henry Jacob",
                "whatsapp": "08031234567",
                "average": 64.1,
                "position": 5,
                "subjects": [
                    {
                        "subject": "English Studies",
                        "scores": {"a1": 6, "a2": 6, "t1": 10, "t2": 12, "exam": 20},
                        "total": 54,
                        "grade": "C",
                        "remark": "Good",
                    }
                ],
            },
        ],
    }


def publish(client, token):
    response = client.post("/portal/publish", headers=bearer(token), json=publish_payload())
    assert response.status_code == 200, response.text
    return response.json()


def parent_login(client, credentials):
    response = client.post(
        "/portal/login",
        json={
            "school_code": "TAD-0001",
            "login_id": credentials["login_id"],
            "password": credentials["password"],
        },
    )
    assert response.status_code == 200, response.text
    return response.json()


def test_publishing_generates_one_parent_account_for_siblings(api):
    client, _ = api
    token = admin_token(client)

    result = publish(client, token)
    assert result["published"] == 2
    # Same father and phone (formatted differently) -> one account.
    assert result["parents_created"] == 1
    credential = result["credentials"][0]
    assert credential["login_id"].startswith("TAD-0001-P-")
    assert len(credential["password"]) >= 8

    session = parent_login(client, credential)
    assert session["parent_name"] == "Henry Jacob"
    assert session["must_change_password"] is True
    assert {c["admission_no"] for c in session["children"]} == {"JSS/26/101", "JSS/26/102"}


def test_a_parent_reads_only_their_own_children(api):
    client, _ = api
    token = admin_token(client)
    credential = publish(client, token)["credentials"][0]
    parent = parent_login(client, credential)

    results = client.get(
        "/portal/children/results?admission_no=JSS/26/101", headers=bearer(parent["token"])
    )
    assert results.status_code == 200
    body = results.json()
    assert len(body) == 1
    assert body[0]["average"] == 72.4
    assert body[0]["subjects"][0]["subject"] == "Mathematics"
    assert body[0]["remarks"]["form_master"].startswith("Good result")

    stranger = client.get(
        "/portal/children/results?admission_no=SS/99/999", headers=bearer(parent["token"])
    )
    assert stranger.status_code == 404


def test_republishing_creates_a_new_version_and_keeps_one_current(api):
    client, _ = api
    token = admin_token(client)
    credential = publish(client, token)["credentials"][0]
    parent = parent_login(client, credential)

    publish(client, token)  # same term again: a correction

    rows = client.get(
        "/portal/children/results?admission_no=JSS/26/101", headers=bearer(parent["token"])
    ).json()
    assert len(rows) == 1, "only the current version is visible to the parent"
    assert rows[0]["version"] == 2
    assert rows[0]["published_by"] == "School Administrator"


def test_announcements_respect_audience_and_class(api):
    client, _ = api
    token = admin_token(client)
    credential = publish(client, token)["credentials"][0]
    parent = parent_login(client, credential)

    for body in (
        {"title": "PTA meeting", "body": "Friday", "audience": "parents"},
        {"title": "Staff briefing", "body": "Monday", "audience": "teachers"},
        {"title": "Resumption", "body": "12th", "audience": "both"},
        {"title": "SSS 3 WAEC fees", "body": "Pay up", "audience": "parents", "class_name": "SS 3A"},
    ):
        created = client.post("/portal/announcements", headers=bearer(token), json=body)
        assert created.status_code == 200, created.text

    parent_view = client.get("/portal/announcements", headers=bearer(parent["token"])).json()
    titles = {a["title"] for a in parent_view}
    assert titles == {
        "PTA meeting",
        "PTA meeting this Friday",
        "Resumption",
    }, "teachers-only and other-class notices stay hidden"

    staff_view = client.get("/portal/announcements/all", headers=bearer(token)).json()
    assert len(staff_view) == 6


def test_timetable_is_invisible_until_published_and_filtered_by_class(api):
    client, _ = api
    token = admin_token(client)
    credential = publish(client, token)["credentials"][0]
    parent = parent_login(client, credential)

    draft = client.post(
        "/portal/timetables",
        headers=bearer(token),
        json={
            "title": "First Term Examination",
            "session": "2025/2026",
            "term": "First Term",
            "publish": False,
            "entries": [
                {
                    "subject": "Mathematics",
                    "classes": ["JSS 2A", "JSS 2B"],
                    "exam_date": "2026-03-02",
                    "start_time": "09:00",
                    "end_time": "11:00",
                    "venue": "Hall A",
                },
                {
                    "subject": "Biology",
                    "classes": ["SS 1A"],
                    "exam_date": "2026-03-03",
                    "start_time": "09:00",
                    "end_time": "11:00",
                },
            ],
        },
    )
    assert draft.status_code == 200, draft.text
    timetable_id = draft.json()["id"]
    assert draft.json()["status"] == "draft"

    # Draft: parents see nothing.
    assert client.get(
        "/portal/timetables?admission_no=JSS/26/101", headers=bearer(parent["token"])
    ).json() == []

    published = client.post(
        f"/portal/timetables/{timetable_id}/publish", headers=bearer(token)
    )
    assert published.status_code == 200
    assert published.json()["version"] == 1

    view = client.get(
        "/portal/timetables?admission_no=JSS/26/101", headers=bearer(parent["token"])
    ).json()
    assert len(view) == 1
    subjects = [e["subject"] for e in view[0]["entries"]]
    assert subjects == ["Mathematics"], "the SS 1A paper is not for a JSS 2A child"

    # A revision bumps the version so the parent can be told it changed.
    again = client.post(f"/portal/timetables/{timetable_id}/publish", headers=bearer(token))
    assert again.json()["version"] == 2


def test_a_parent_token_cannot_reach_staff_endpoints(api):
    client, _ = api
    token = admin_token(client)
    credential = publish(client, token)["credentials"][0]
    parent = parent_login(client, credential)

    assert client.get("/sync/pull", headers=bearer(parent["token"])).status_code == 403
    assert client.get("/auth/me", headers=bearer(parent["token"])).status_code == 403
    assert client.post(
        "/portal/publish", headers=bearer(parent["token"]), json=publish_payload()
    ).status_code == 403


def test_password_change(api):
    client, _ = api
    token = admin_token(client)
    credential = publish(client, token)["credentials"][0]
    parent = parent_login(client, credential)

    wrong = client.post(
        "/portal/password",
        headers=bearer(parent["token"]),
        json={"current_password": "not-it", "new_password": "brand-new-pass"},
    )
    assert wrong.status_code == 401

    changed = client.post(
        "/portal/password",
        headers=bearer(parent["token"]),
        json={"current_password": credential["password"], "new_password": "brand-new-pass"},
    )
    assert changed.status_code == 200

    relogin = client.post(
        "/portal/login",
        json={
            "school_code": "TAD-0001",
            "login_id": credential["login_id"],
            "password": "brand-new-pass",
        },
    )
    assert relogin.status_code == 200
    assert relogin.json()["must_change_password"] is False


def test_parents_never_see_another_school(api):
    client, _ = api
    token = admin_token(client)
    credential = publish(client, token)["credentials"][0]
    parent = parent_login(client, credential)

    # A second school, with its own admin and parent.
    other = client.post(
        "/vendor/schools",
        headers={"X-Vendor-Key": settings.vendor_key},
        json={
            "name": "Other College",
            "type": "secondary",
            "admin_username": "admin",
            "admin_pin": "otherpass",
            "license_days": 90,
        },
    ).json()[0]
    other_token = client.post(
        "/auth/login",
        json={"school_code": other["code"], "username": "admin", "pin": "otherpass", "role": "admin"},
    ).json()["token"]
    other_publish = client.post(
        "/portal/publish",
        headers=bearer(other_token),
        json={
            "session": "2025/2026",
            "term": "First Term",
            "students": [
                {
                    "admission_no": "OTH/1",
                    "name": "Other Child",
                    "class_name": "JSS 1A",
                    "father_name": "Someone Else",
                    "whatsapp": "08099999999",
                    "subjects": [],
                }
            ],
        },
    )
    assert other_publish.status_code == 200

    # The first school's parent cannot read the other school's child.
    response = client.get(
        "/portal/children/results?admission_no=OTH/1", headers=bearer(parent["token"])
    )
    assert response.status_code == 404


# --- demo parent and notifications ----------------------------------------


def demo_login(client):
    response = client.post(
        "/portal/login",
        json={"school_code": "TAD-0001", "login_id": "TAD-0001-P-001", "password": "demo1234"},
    )
    assert response.status_code == 200, response.text
    return response.json()


def test_the_demo_parent_has_two_children_and_published_results(api):
    client, _ = api
    session = demo_login(client)

    assert session["parent_name"] == "Chinedu Okafor"
    assert session["must_change_password"] is False
    assert {c["name"] for c in session["children"]} == {"John Jacob", "Mary Jacob"}

    token = session["token"]
    results = client.get(
        "/portal/children/results?admission_no=JSS/26/001", headers=bearer(token)
    ).json()
    assert len(results) == 1
    assert len(results[0]["subjects"]) == 3
    assert results[0]["average"] == 63.7


def test_the_demo_timetable_is_class_filtered(api):
    client, _ = api
    token = demo_login(client)["token"]

    john = client.get(
        "/portal/timetables?admission_no=JSS/26/001", headers=bearer(token)
    ).json()
    assert len(john) == 1
    assert {e["subject"] for e in john[0]["entries"]} == {"Mathematics", "English Studies"}
    assert john[0]["version"] == 2

    mary = client.get(
        "/portal/timetables?admission_no=JSS/26/002", headers=bearer(token)
    ).json()
    assert {e["subject"] for e in mary[0]["entries"]} == {"Biology"}


def test_demo_notifications_can_be_read(api):
    client, _ = api
    token = demo_login(client)["token"]

    notes = client.get("/portal/notifications", headers=bearer(token)).json()
    assert len(notes) == 2
    assert all(n["read"] is False for n in notes)

    first = notes[0]["id"]
    assert client.post(f"/portal/notifications/{first}/read", headers=bearer(token)).status_code == 200
    after = client.get("/portal/notifications", headers=bearer(token)).json()
    assert [n for n in after if n["id"] == first][0]["read"] is True

    assert client.post("/portal/notifications/read-all", headers=bearer(token)).status_code == 200
    assert all(n["read"] for n in client.get("/portal/notifications", headers=bearer(token)).json())


def test_publishing_results_notifies_that_parent(api):
    client, _ = api
    token = admin_token(client)
    result = publish(client, token)
    # The demo parent already exists; Henry's children are not the ones published
    # here, so a fresh parent account is created for this father.
    credential = result["credentials"][0]
    parent = parent_login(client, credential)

    notes = client.get("/portal/notifications", headers=bearer(parent["token"])).json()
    assert any(n["kind"] == "result" for n in notes)


def test_announcement_notifications_follow_the_audience(api):
    client, _ = api
    admin = admin_token(client)
    parent = demo_login(client, )

    # A class-targeted notice for SS 3A must not alert a JSS parent.
    client.post(
        "/portal/announcements",
        headers=bearer(admin),
        json={"title": "WAEC fees", "body": "For SS 3 only", "audience": "parents", "class_name": "SS 3A"},
    )
    notes = client.get("/portal/notifications", headers=bearer(parent["token"])).json()
    assert not any(n["title"] == "WAEC fees" for n in notes)

    # A whole-school notice does.
    client.post(
        "/portal/announcements",
        headers=bearer(admin),
        json={"title": "Resumption", "body": "Monday", "audience": "parents"},
    )
    notes = client.get("/portal/notifications", headers=bearer(parent["token"])).json()
    assert any(n["title"] == "Resumption" for n in notes)


def test_admin_can_list_parent_accounts_and_reset_password(api):
    client, _ = api
    admin = admin_token(client)
    publish(client, admin)

    listed = client.get("/portal/parents", headers=bearer(admin))
    assert listed.status_code == 200, listed.text
    accounts = listed.json()
    henry = [a for a in accounts if a["name"] == "Henry Jacob"][0]
    assert len(henry["children"]) == 2

    reset = client.post(f"/portal/parents/{henry['login_id']}/reset-password", headers=bearer(admin))
    assert reset.status_code == 200, reset.text
    payload = reset.json()
    assert payload["login_id"] == henry["login_id"]
    assert payload["must_change_password"] is True
    assert len(payload["temp_password"]) >= 8

    session = parent_login(client, {"login_id": henry["login_id"], "password": payload["temp_password"]})
    assert session["must_change_password"] is True

    # Non-admin (parent) cannot list or reset.
    assert client.get("/portal/parents", headers=bearer(session["token"])).status_code == 403
    assert client.post(
        f"/portal/parents/{henry['login_id']}/reset-password", headers=bearer(session["token"])
    ).status_code == 403
