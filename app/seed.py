"""Creates the demo school, its staff and a ready-made parent login.

Same credentials as the app's demo login: school TAD-0001, admin / admin123,
teachers alex.morgan (1234), grace.okafor (5678), daniel.yusuf (9012).

The parent portal demo is seeded too, so the parent dashboard can be shown
without first publishing results from the phone:

    school code  TAD-0001
    parent login TAD-0001-P-001
    password     demo1234

Two children are linked (John Jacob, JSS 1A and Mary Jacob, JSS 3B), with
published results, two announcements (one school-wide, one for SS 3A only) and a
published examination timetable marked as revision 2.
"""

from __future__ import annotations

import json
from datetime import timedelta

from .models import (
    Parent,
    ParentStudent,
    PortalAnnouncement,
    PortalNotification,
    PortalStudent,
    PublishedResult,
    School,
    SchoolState,
    Teacher,
    Timetable,
    TimetableEntry,
)
from .security import hash_secret
from .timeutil import utcnow

DEMO_PARENT_LOGIN = "TAD-0001-P-001"
DEMO_PARENT_PASSWORD = "demo1234"


def _subject(subject: str, scores: dict[str, int], grade: str, remark: str) -> dict:
    return {
        'subject': subject,
        'scores': scores,
        'total': sum(scores.values()),
        'grade': grade,
        'remark': remark,
    }


def _result(db, school: School, student: PortalStudent, subjects: list[dict], average: float, position: int) -> None:
    db.add(
        PublishedResult(
            school_id=school.id,
            student_id=student.id,
            session="2025/2026",
            term="First Term",
            class_name=student.class_name,
            payload=json.dumps(
                {
                    'subjects': subjects,
                    'remarks': {'form_master': 'Good result, keep it up.'},
                },
                separators=(",", ":"),
            ),
            average=average,
            position=position,
            version=1,
            is_current=True,
            published_by="School Administrator",
        )
    )


def seed_demo(session_factory) -> None:
    db = session_factory()
    try:
        if db.query(School).first() is not None:
            return

        school = School(
            code="TAD-0001",
            name="Teacher's Aid Demo School",
            type="secondary",
            admin_username="admin",
            admin_pin_hash=hash_secret("admin123"),
            license_expires_at=utcnow() + timedelta(days=45),
        )
        db.add(school)
        db.flush()

        staff = [
            ("Alex Morgan", "alex.morgan", "1234", "TRCN/2019/00123", "001"),
            ("Grace Okafor", "grace.okafor", "5678", "", "002"),
            ("Daniel Yusuf", "daniel.yusuf", "9012", "TRCN/2021/00456", "003"),
        ]
        for name, username, pin, trcn, seat in staff:
            db.add(
                Teacher(
                    school_id=school.id,
                    username=username,
                    name=name,
                    pin_hash=hash_secret(pin),
                    trcn=trcn,
                    seat=seat,
                )
            )

        parent = Parent(
            school_id=school.id,
            name="Chinedu Okafor",
            whatsapp="08020000001",
            login_id=DEMO_PARENT_LOGIN,
            password_hash=hash_secret(DEMO_PARENT_PASSWORD),
            must_change_password=False,
        )
        db.add(parent)
        db.flush()

        john = PortalStudent(
            school_id=school.id,
            admission_no="JSS/26/001",
            name="John Jacob",
            class_name="JSS 1A",
            father_name="Chinedu Okafor",
            whatsapp="08020000001",
        )
        mary = PortalStudent(
            school_id=school.id,
            admission_no="JSS/26/002",
            name="Mary Jacob",
            class_name="JSS 3B",
            father_name="Chinedu Okafor",
            whatsapp="08020000001",
        )
        db.add(john)
        db.add(mary)
        db.flush()
        db.add(ParentStudent(parent_id=parent.id, student_id=john.id))
        db.add(ParentStudent(parent_id=parent.id, student_id=mary.id))

        _result(
            db,
            school,
            john,
            [
                _subject("Mathematics", {"a1": 8, "a2": 7, "t1": 13, "t2": 15, "exam": 23}, "B", "Very Good"),
                _subject("English Studies", {"a1": 6, "a2": 7, "t1": 10, "t2": 12, "exam": 20}, "C", "Good"),
                _subject("Basic Science", {"a1": 7, "a2": 8, "t1": 15, "t2": 14, "exam": 26}, "A", "Excellent"),
            ],
            average=63.7,
            position=2,
        )
        _result(
            db,
            school,
            mary,
            [
                _subject("English Studies", {"a1": 8, "a2": 9, "t1": 16, "t2": 17, "exam": 30}, "A", "Excellent"),
                _subject("Mathematics", {"a1": 5, "a2": 6, "t1": 10, "t2": 11, "exam": 18}, "C", "Good"),
            ],
            average=65.0,
            position=1,
        )

        db.add(
            PortalAnnouncement(
                school_id=school.id,
                title="PTA meeting this Friday",
                body="All parents are invited to the PTA meeting at 10:00 in the main hall.",
                audience="parents",
                created_by="School Administrator",
            )
        )
        db.add(
            PortalAnnouncement(
                school_id=school.id,
                title="SS 3 WAEC registration",
                body="SS 3 parents should complete the WAEC registration before the end of the month.",
                audience="parents",
                class_name="SS 3A",
                created_by="School Administrator",
            )
        )

        timetable = Timetable(
            school_id=school.id,
            title="First Term Examination",
            session="2025/2026",
            term="First Term",
            instructions="Arrive thirty minutes before each paper with your writing materials.",
            status="published",
            version=2,
            created_by="School Administrator",
            published_at=utcnow(),
        )
        db.add(timetable)
        db.flush()
        papers = [
            ("Mathematics", ["JSS 1A", "JSS 1B"], "2026-03-02", "09:00", "11:00", "Hall A"),
            ("English Studies", ["JSS 1A"], "2026-03-03", "09:00", "11:00", "Hall A"),
            ("Biology", ["JSS 3B"], "2026-03-04", "09:00", "10:30", "Lab 2"),
        ]
        for index, (subject, classes, date, start, end, venue) in enumerate(papers):
            db.add(
                TimetableEntry(
                    timetable_id=timetable.id,
                    subject=subject,
                    classes_json=json.dumps(classes),
                    exam_date=date,
                    start_time=start,
                    end_time=end,
                    venue=venue,
                    position=index,
                )
            )

        db.add(
            PortalNotification(
                school_id=school.id,
                parent_id=parent.id,
                title="New result published",
                body="John Jacob's First Term result is now available.",
                kind="result",
            )
        )
        db.add(
            PortalNotification(
                school_id=school.id,
                parent_id=parent.id,
                title="Examination timetable updated",
                body="The First Term examination timetable has been revised.",
                kind="timetable",
            )
        )

        db.add(SchoolState(school_id=school.id, version=0, payload="{}", device_id=""))
        db.commit()
    finally:
        db.close()
