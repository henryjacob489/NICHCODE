"""Parent portal API.

Only what staff have explicitly published reaches this module. A parent token can
read their own children's published results, the school's parent-facing
announcements and the exam timetable for a child's class — and nothing else.
"""

from __future__ import annotations

import json
import re
import secrets
import string

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy import func
from sqlalchemy.orm import Session

from ..deps import Principal, get_db, get_parent, get_staff
from ..models import (
    AttendanceRecord,
    Parent,
    ParentStudent,
    PortalAnnouncement,
    PortalNotification,
    PortalStudent,
    PublishedResult,
    School,
    Timetable,
    TimetableEntry,
)
from ..schemas import (
    AnnouncementIn,
    AnnouncementOut,
    AttendanceBulkCreate,
    AttendanceOut,
    AttendanceSummaryOut,
    ChangePasswordRequest,
    ChildOut,
    ParentAccountOut,
    ParentCredential,
    ParentPasswordResetResponse,
    PortalLoginRequest,
    PortalLoginResponse,
    PortalMeResponse,
    PortalNotificationOut,
    PublishRequest,
    PublishResponse,
    PublishedResultOut,
    TimetableIn,
    TimetableEntryOut,
    TimetableOut,
)
from ..security import create_token, hash_secret, verify_secret
from ..timeutil import utcnow

router = APIRouter(prefix="/portal", tags=["parent portal"])


# --- helpers ---------------------------------------------------------------


def _digits(value: str) -> str:
    return re.sub(r"\D", "", value or "")


def _norm(value: str) -> str:
    return " ".join((value or "").strip().lower().split())


def _temp_password() -> str:
    alphabet = string.ascii_letters + string.digits
    return "".join(secrets.choice(alphabet) for _ in range(8))


def _iso(value) -> str:
    return value.isoformat() if value else ""


def _next_login_id(db: Session, school: School) -> str:
    number = db.query(Parent).filter(Parent.school_id == school.id).count() + 1
    while True:
        candidate = f"{school.code}-P-{number:03d}"
        exists = (
            db.query(Parent)
            .filter(Parent.school_id == school.id, Parent.login_id == candidate)
            .first()
        )
        if exists is None:
            return candidate
        number += 1


def _children(db: Session, parent: Parent) -> list[ChildOut]:
    students = (
        db.query(PortalStudent)
        .join(ParentStudent, ParentStudent.student_id == PortalStudent.id)
        .filter(ParentStudent.parent_id == parent.id)
        .order_by(PortalStudent.name)
        .all()
    )
    out: list[ChildOut] = []
    for student in students:
        latest = (
            db.query(PublishedResult)
            .filter(PublishedResult.student_id == student.id, PublishedResult.is_current.is_(True))
            .order_by(PublishedResult.published_at.desc())
            .first()
        )
        out.append(
            ChildOut(
                admission_no=student.admission_no,
                name=student.name,
                class_name=student.class_name,
                latest_session=latest.session if latest else "",
                latest_term=latest.term if latest else "",
            )
        )
    return out


def _student_for_parent(db: Session, parent: Parent, admission_no: str) -> PortalStudent:
    student = (
        db.query(PortalStudent)
        .join(ParentStudent, ParentStudent.student_id == PortalStudent.id)
        .filter(
            ParentStudent.parent_id == parent.id,
            PortalStudent.admission_no == admission_no.strip(),
        )
        .first()
    )
    if student is None:
        raise HTTPException(status_code=404, detail="Child not found on this account.")
    return student


def _result_out(row: PublishedResult) -> PublishedResultOut:
    payload = json.loads(row.payload or "{}")
    return PublishedResultOut(
        session=row.session,
        term=row.term,
        class_name=row.class_name,
        average=row.average,
        position=row.position,
        version=row.version,
        published_by=row.published_by,
        published_at=_iso(row.published_at),
        subjects=payload.get("subjects", []),
        remarks=payload.get("remarks", {}),
    )


def _announcement_out(row: PortalAnnouncement) -> AnnouncementOut:
    return AnnouncementOut(
        id=row.id,
        title=row.title,
        body=row.body,
        audience=row.audience,
        class_name=row.class_name,
        created_by=row.created_by,
        created_at=_iso(row.created_at),
    )


def _entry_out(row: TimetableEntry) -> TimetableEntryOut:
    return TimetableEntryOut(
        subject=row.subject,
        classes=json.loads(row.classes_json or "[]"),
        exam_date=row.exam_date,
        start_time=row.start_time,
        end_time=row.end_time,
        venue=row.venue,
        notes=row.notes,
    )


def _timetable_out(row: Timetable, entries: list[TimetableEntry]) -> TimetableOut:
    return TimetableOut(
        id=row.id,
        title=row.title,
        session=row.session,
        term=row.term,
        instructions=row.instructions,
        status=row.status,
        version=row.version,
        created_by=row.created_by,
        created_at=_iso(row.created_at),
        published_at=_iso(row.published_at),
        entries=[_entry_out(e) for e in entries],
    )


def _notify(db: Session, school_id: str, parent_ids, title: str, body: str, kind: str) -> None:
    """Queue one alert per parent, without duplicating a parent in one event."""
    for parent_id in dict.fromkeys(parent_ids):
        db.add(
            PortalNotification(
                school_id=school_id,
                parent_id=parent_id,
                title=title,
                body=body,
                kind=kind,
            )
        )


def _parents_of_classes(db: Session, school_id: str, classes: set[str]) -> list[str]:
    """Parents of the students in [classes]; every parent when it is empty."""
    query = (
        db.query(ParentStudent.parent_id)
        .join(PortalStudent, ParentStudent.student_id == PortalStudent.id)
        .filter(PortalStudent.school_id == school_id)
    )
    if classes:
        query = query.filter(PortalStudent.class_name.in_(classes))
    return [row[0] for row in query.all()]


# --- staff: publish --------------------------------------------------------


def _upsert_student(db: Session, school: School, item) -> PortalStudent:
    student = (
        db.query(PortalStudent)
        .filter(
            PortalStudent.school_id == school.id,
            PortalStudent.admission_no == item.admission_no.strip(),
        )
        .first()
    )
    if student is None:
        student = PortalStudent(school_id=school.id, admission_no=item.admission_no.strip())
        db.add(student)
        db.flush()
    student.name = item.name or student.name
    student.class_name = item.class_name or student.class_name
    if item.father_name:
        student.father_name = item.father_name
    if item.whatsapp:
        student.whatsapp = _digits(item.whatsapp)
    if item.alt_phone:
        student.alt_phone = _digits(item.alt_phone)
    return student


def _ensure_parent(db: Session, school: School, name: str, whatsapp: str):
    """Find the father's account, or create one.

    Matching is name + phone. A matching name with a different phone is NOT
    merged: a separate account is created, which is the safe failure mode for
    two families that happen to share a name.
    """
    phone = _digits(whatsapp)
    candidates = (
        db.query(Parent)
        .filter(Parent.school_id == school.id, Parent.whatsapp == phone)
        .all()
    )
    for candidate in candidates:
        if _norm(candidate.name) == _norm(name):
            return candidate, None

    password = _temp_password()
    parent = Parent(
        school_id=school.id,
        name=(name or "").strip(),
        whatsapp=phone,
        login_id=_next_login_id(db, school),
        password_hash=hash_secret(password),
        must_change_password=True,
    )
    db.add(parent)
    db.flush()
    return parent, password


def _link(db: Session, parent: Parent, student: PortalStudent) -> None:
    exists = (
        db.query(ParentStudent)
        .filter(
            ParentStudent.parent_id == parent.id,
            ParentStudent.student_id == student.id,
        )
        .first()
    )
    if exists is None:
        db.add(ParentStudent(parent_id=parent.id, student_id=student.id))


def _store_result(db: Session, school: School, student: PortalStudent, item, session_name: str, term: str, author: str) -> None:
    previous = (
        db.query(PublishedResult)
        .filter(
            PublishedResult.student_id == student.id,
            PublishedResult.session == session_name,
            PublishedResult.term == term,
        )
        .all()
    )
    version = max([p.version for p in previous], default=0) + 1
    for row in previous:
        row.is_current = False

    payload = json.dumps(
        {
            "subjects": [s.model_dump() for s in item.subjects],
            "remarks": item.remarks,
        },
        separators=(",", ":"),
    )
    db.add(
        PublishedResult(
            school_id=school.id,
            student_id=student.id,
            session=session_name,
            term=term,
            class_name=item.class_name,
            payload=payload,
            average=item.average,
            position=item.position,
            version=version,
            is_current=True,
            published_by=author,
        )
    )


@router.post("/publish", response_model=PublishResponse)
def publish_results(
    body: PublishRequest,
    principal: Principal = Depends(get_staff),
    db: Session = Depends(get_db),
) -> PublishResponse:
    if not principal.school.licence_valid():
        raise HTTPException(status_code=403, detail="Licence expired: publishing is disabled.")
    if not body.students:
        raise HTTPException(status_code=400, detail="There is nothing to publish.")

    created = 0
    credentials: list[ParentCredential] = []
    published = 0

    for item in body.students:
        student = _upsert_student(db, principal.school, item)
        if item.father_name.strip() and _digits(item.whatsapp):
            parent, password = _ensure_parent(db, principal.school, item.father_name, item.whatsapp)
            if password is not None:
                created += 1
                credentials.append(
                    ParentCredential(
                        student_admission=item.admission_no,
                        parent_name=parent.name,
                        login_id=parent.login_id,
                        password=password,
                    )
                )
            _link(db, parent, student)
            _notify(
                db,
                principal.school.id,
                [parent.id],
                'New result published',
                f"{body.term} {body.session} result for {item.name} is now available.",
                'result',
            )
        _store_result(db, principal.school, student, item, body.session, body.term, principal.display_name)
        published += 1

    db.commit()
    return PublishResponse(published=published, parents_created=created, credentials=credentials)


@router.get("/parents", response_model=list[ParentAccountOut])
def list_parent_accounts(
    principal: Principal = Depends(get_staff),
    db: Session = Depends(get_db),
) -> list[ParentAccountOut]:
    if principal.role != "admin":
        raise HTTPException(status_code=403, detail="Admin access required.")
    rows = (
        db.query(Parent)
        .filter(Parent.school_id == principal.school.id)
        .order_by(Parent.name, Parent.login_id)
        .all()
    )
    return [
        ParentAccountOut(
            login_id=row.login_id,
            name=row.name,
            whatsapp=row.whatsapp,
            active=row.active,
            must_change_password=row.must_change_password,
            children=_children(db, row),
        )
        for row in rows
    ]


@router.post("/parents/{login_id}/reset-password", response_model=ParentPasswordResetResponse)
def reset_parent_password(
    login_id: str,
    principal: Principal = Depends(get_staff),
    db: Session = Depends(get_db),
) -> ParentPasswordResetResponse:
    if principal.role != "admin":
        raise HTTPException(status_code=403, detail="Admin access required.")
    parent = (
        db.query(Parent)
        .filter(
            Parent.school_id == principal.school.id,
            Parent.login_id == login_id.strip().upper(),
        )
        .first()
    )
    if parent is None:
        raise HTTPException(status_code=404, detail="Parent account not found.")

    temp = _temp_password()
    parent.password_hash = hash_secret(temp)
    parent.must_change_password = True
    db.commit()

    return ParentPasswordResetResponse(
        login_id=parent.login_id,
        parent_name=parent.name,
        whatsapp=parent.whatsapp,
        temp_password=temp,
        must_change_password=parent.must_change_password,
    )


# --- parent: authentication and reading ------------------------------------


@router.post("/login", response_model=PortalLoginResponse)
def parent_login(body: PortalLoginRequest, db: Session = Depends(get_db)) -> PortalLoginResponse:
    school = db.query(School).filter(School.code == body.school_code.strip().upper()).first()
    if school is None:
        raise HTTPException(status_code=401, detail="Incorrect login details.")

    parent = (
        db.query(Parent)
        .filter(
            Parent.school_id == school.id,
            Parent.login_id == body.login_id.strip().upper(),
        )
        .first()
    )
    if parent is None or not parent.active or not verify_secret(body.password, parent.password_hash):
        raise HTTPException(status_code=401, detail="Incorrect login details.")
    if not school.licence_valid():
        raise HTTPException(
            status_code=403,
            detail="This school's licence has expired. Contact the school.",
        )

    token = create_token(username=parent.login_id, school_code=school.code, role="parent")
    return PortalLoginResponse(
        token=token,
        parent_name=parent.name,
        login_id=parent.login_id,
        must_change_password=parent.must_change_password,
        school_code=school.code,
        school_name=school.name,
        license_expires_at=school.license_expires_at.isoformat(),
        children=_children(db, parent),
    )


@router.get("/me", response_model=PortalMeResponse)
def parent_me(parent: Parent = Depends(get_parent), db: Session = Depends(get_db)) -> PortalMeResponse:
    school = db.query(School).filter(School.id == parent.school_id).first()
    return PortalMeResponse(
        parent_name=parent.name,
        login_id=parent.login_id,
        whatsapp=parent.whatsapp,
        school_code=school.code,
        school_name=school.name,
        must_change_password=parent.must_change_password,
        children=_children(db, parent),
    )


@router.post("/password")
def change_password(
    body: ChangePasswordRequest,
    parent: Parent = Depends(get_parent),
    db: Session = Depends(get_db),
) -> dict:
    if not verify_secret(body.current_password, parent.password_hash):
        raise HTTPException(status_code=401, detail="The current password is not correct.")
    parent.password_hash = hash_secret(body.new_password)
    parent.must_change_password = False
    db.commit()
    return {"ok": True}


@router.get("/children/results", response_model=list[PublishedResultOut])
def child_results(
    admission_no: str = Query(min_length=1),
    session: str | None = Query(default=None),
    term: str | None = Query(default=None),
    parent: Parent = Depends(get_parent),
    db: Session = Depends(get_db),
) -> list[PublishedResultOut]:
    student = _student_for_parent(db, parent, admission_no)
    query = db.query(PublishedResult).filter(
        PublishedResult.student_id == student.id,
        PublishedResult.is_current.is_(True),
    )
    if session:
        query = query.filter(PublishedResult.session == session)
    if term:
        query = query.filter(PublishedResult.term == term)
    rows = query.order_by(PublishedResult.published_at.desc()).all()
    return [_result_out(row) for row in rows]


@router.get("/announcements", response_model=list[AnnouncementOut])
def parent_announcements(
    parent: Parent = Depends(get_parent),
    db: Session = Depends(get_db),
) -> list[AnnouncementOut]:
    classes = {c.class_name for c in _children(db, parent)}
    rows = (
        db.query(PortalAnnouncement)
        .filter(
            PortalAnnouncement.school_id == parent.school_id,
            PortalAnnouncement.audience.in_(("parents", "both")),
        )
        .order_by(PortalAnnouncement.created_at.desc())
        .all()
    )
    return [
        _announcement_out(row)
        for row in rows
        if not row.class_name or row.class_name in classes
    ]


@router.get("/timetables", response_model=list[TimetableOut])
def parent_timetables(
    admission_no: str = Query(min_length=1),
    parent: Parent = Depends(get_parent),
    db: Session = Depends(get_db),
) -> list[TimetableOut]:
    student = _student_for_parent(db, parent, admission_no)
    timetables = (
        db.query(Timetable)
        .filter(
            Timetable.school_id == parent.school_id,
            Timetable.status == "published",
        )
        .order_by(Timetable.published_at.desc())
        .all()
    )
    out: list[TimetableOut] = []
    for timetable in timetables:
        entries = (
            db.query(TimetableEntry)
            .filter(TimetableEntry.timetable_id == timetable.id)
            .order_by(TimetableEntry.position)
            .all()
        )
        relevant = [
            e
            for e in entries
            if not json.loads(e.classes_json or "[]") or student.class_name in json.loads(e.classes_json or "[]")
        ]
        if relevant:
            out.append(_timetable_out(timetable, relevant))
    return out


# --- staff: announcements --------------------------------------------------


@router.post("/announcements", response_model=AnnouncementOut)
def create_announcement(
    body: AnnouncementIn,
    principal: Principal = Depends(get_staff),
    db: Session = Depends(get_db),
) -> AnnouncementOut:
    row = PortalAnnouncement(
        school_id=principal.school.id,
        title=body.title.strip(),
        body=body.body.strip(),
        audience=body.audience,
        class_name=body.class_name.strip(),
        created_by=principal.display_name,
    )
    db.add(row)
    if row.audience in ("parents", "both"):
        classes = {row.class_name} if row.class_name else set()
        _notify(
            db,
            principal.school.id,
            _parents_of_classes(db, principal.school.id, classes),
            row.title,
            row.body or 'A new school announcement has been published.',
            'announcement',
        )
    db.commit()
    return _announcement_out(row)


@router.get("/announcements/all", response_model=list[AnnouncementOut])
def staff_announcements(
    principal: Principal = Depends(get_staff),
    db: Session = Depends(get_db),
) -> list[AnnouncementOut]:
    rows = (
        db.query(PortalAnnouncement)
        .filter(PortalAnnouncement.school_id == principal.school.id)
        .order_by(PortalAnnouncement.created_at.desc())
        .all()
    )
    return [_announcement_out(row) for row in rows]


# --- staff: examination timetables ----------------------------------------


@router.post("/timetables", response_model=TimetableOut)
def create_timetable(
    body: TimetableIn,
    principal: Principal = Depends(get_staff),
    db: Session = Depends(get_db),
) -> TimetableOut:
    if not body.entries:
        raise HTTPException(status_code=400, detail="Add at least one examination paper.")

    timetable = Timetable(
        school_id=principal.school.id,
        title=body.title.strip(),
        session=body.session,
        term=body.term,
        instructions=body.instructions,
        status="published" if body.publish else "draft",
        version=1,
        created_by=principal.display_name,
        published_at=utcnow() if body.publish else None,
    )
    db.add(timetable)
    db.flush()

    entries: list[TimetableEntry] = []
    for index, item in enumerate(body.entries):
        entry = TimetableEntry(
            timetable_id=timetable.id,
            subject=item.subject.strip(),
            classes_json=json.dumps([c.strip() for c in item.classes if c.strip()]),
            exam_date=item.exam_date,
            start_time=item.start_time,
            end_time=item.end_time,
            venue=item.venue.strip(),
            notes=item.notes.strip(),
            position=index,
        )
        db.add(entry)
        entries.append(entry)

    db.commit()
    return _timetable_out(timetable, entries)


@router.post("/timetables/{timetable_id}/publish", response_model=TimetableOut)
def publish_timetable(
    timetable_id: str,
    principal: Principal = Depends(get_staff),
    db: Session = Depends(get_db),
) -> TimetableOut:
    timetable = (
        db.query(Timetable)
        .filter(Timetable.id == timetable_id, Timetable.school_id == principal.school.id)
        .first()
    )
    if timetable is None:
        raise HTTPException(status_code=404, detail="Timetable not found.")

    # Publishing again is a revision: the version moves on and the parent view
    # can say "updated".
    if timetable.status == "published":
        timetable.version = (timetable.version or 1) + 1
    timetable.status = "published"
    timetable.published_at = utcnow()

    entries = (
        db.query(TimetableEntry)
        .filter(TimetableEntry.timetable_id == timetable.id)
        .order_by(TimetableEntry.position)
        .all()
    )

    classes: set[str] = set()
    for entry in entries:
        classes.update(json.loads(entry.classes_json or "[]"))
    _notify(
        db,
        principal.school.id,
        _parents_of_classes(db, principal.school.id, classes),
        timetable.title,
        'The examination timetable has been updated. Tap to view it.'
        if timetable.version > 1
        else 'A new examination timetable has been published.',
        'timetable',
    )
    db.commit()

    return _timetable_out(timetable, entries)


@router.get("/timetables/all", response_model=list[TimetableOut])
def staff_timetables(
    principal: Principal = Depends(get_staff),
    db: Session = Depends(get_db),
) -> list[TimetableOut]:
    rows = (
        db.query(Timetable)
        .filter(Timetable.school_id == principal.school.id)
        .order_by(Timetable.created_at.desc())
        .all()
    )
    out: list[TimetableOut] = []
    for row in rows:
        entries = (
            db.query(TimetableEntry)
            .filter(TimetableEntry.timetable_id == row.id)
            .order_by(TimetableEntry.position)
            .all()
        )
        out.append(_timetable_out(row, entries))
    return out

# --- parent: notifications -------------------------------------------------


def _notification_out(row: PortalNotification) -> PortalNotificationOut:
    return PortalNotificationOut(
        id=row.id,
        title=row.title,
        body=row.body,
        kind=row.kind,
        created_at=_iso(row.created_at),
        read=row.read_at is not None,
    )


@router.get("/notifications", response_model=list[PortalNotificationOut])
def parent_notifications(
    parent: Parent = Depends(get_parent),
    db: Session = Depends(get_db),
) -> list[PortalNotificationOut]:
    rows = (
        db.query(PortalNotification)
        .filter(PortalNotification.parent_id == parent.id)
        .order_by(PortalNotification.created_at.desc())
        .limit(100)
        .all()
    )
    return [_notification_out(row) for row in rows]


@router.post("/notifications/{notification_id}/read")
def read_notification(
    notification_id: str,
    parent: Parent = Depends(get_parent),
    db: Session = Depends(get_db),
) -> dict:
    row = (
        db.query(PortalNotification)
        .filter(
            PortalNotification.id == notification_id,
            PortalNotification.parent_id == parent.id,
        )
        .first()
    )
    if row is None:
        raise HTTPException(status_code=404, detail="Notification not found.")
    if row.read_at is None:
        row.read_at = utcnow()
        db.commit()
    return {"ok": True}


@router.post("/notifications/read-all")
def read_all_notifications(
    parent: Parent = Depends(get_parent),
    db: Session = Depends(get_db),
) -> dict:
    rows = (
        db.query(PortalNotification)
        .filter(
            PortalNotification.parent_id == parent.id,
            PortalNotification.read_at.is_(None),
        )
        .all()
    )
    for row in rows:
        row.read_at = utcnow()
    db.commit()
    return {"ok": True, "updated": len(rows)}


# --- attendance ------------------------------------------------------------


def _attendance_out(row: AttendanceRecord, student: PortalStudent) -> AttendanceOut:
    return AttendanceOut(
        id=row.id,
        admission_no=student.admission_no,
        student_name=student.name,
        class_name=row.class_name or student.class_name,
        session=row.session,
        term=row.term,
        date=row.date,
        status=row.status,
        remark=row.remark,
        recorded_by=row.recorded_by,
        created_at=_iso(row.created_at),
    )


@router.post("/attendance")
def sync_attendance(
    body: AttendanceBulkCreate,
    principal: Principal = Depends(get_staff),
    db: Session = Depends(get_db),
) -> dict:
    if not principal.school.licence_valid():
        raise HTTPException(status_code=403, detail="Licence expired: attendance sync is disabled.")

    synced = 0
    for item in body.records:
        admission_no = item.admission_no.strip()
        student = (
            db.query(PortalStudent)
            .filter(
                PortalStudent.school_id == principal.school.id,
                PortalStudent.admission_no == admission_no,
            )
            .first()
        )
        if student is None:
            student = PortalStudent(
                school_id=principal.school.id,
                admission_no=admission_no,
                class_name=item.class_name.strip(),
            )
            db.add(student)
            db.flush()
        elif item.class_name.strip() and not student.class_name:
            student.class_name = item.class_name.strip()

        session_name = (item.session or body.session).strip()
        term_name = (item.term or body.term).strip()
        class_name = item.class_name.strip() or student.class_name
        record_date = item.date.strip()

        existing = (
            db.query(AttendanceRecord)
            .filter(
                AttendanceRecord.student_id == student.id,
                AttendanceRecord.date == record_date,
            )
            .first()
        )
        if existing is None:
            db.add(
                AttendanceRecord(
                    school_id=principal.school.id,
                    student_id=student.id,
                    session=session_name,
                    term=term_name,
                    class_name=class_name,
                    date=record_date,
                    status=item.status,
                    remark=item.remark.strip(),
                    recorded_by=principal.display_name,
                )
            )
        else:
            existing.session = session_name or existing.session
            existing.term = term_name or existing.term
            existing.class_name = class_name or existing.class_name
            existing.status = item.status
            existing.remark = item.remark.strip()
            existing.recorded_by = principal.display_name
        synced += 1

    db.commit()
    return {"ok": True, "synced": synced}


@router.get("/children/attendance", response_model=AttendanceSummaryOut)
def child_attendance(
    admission_no: str = Query(min_length=1),
    session: str | None = Query(default=None),
    term: str | None = Query(default=None),
    parent: Parent = Depends(get_parent),
    db: Session = Depends(get_db),
) -> AttendanceSummaryOut:
    student = _student_for_parent(db, parent, admission_no)
    query = db.query(AttendanceRecord).filter(
        AttendanceRecord.student_id == student.id,
    )
    if session:
        query = query.filter(AttendanceRecord.session == session.strip())
    if term:
        query = query.filter(AttendanceRecord.term == term.strip())

    rows = query.order_by(AttendanceRecord.date.desc()).all()
    total_days = len(rows)
    present_days = sum(1 for r in rows if r.status == "present")
    absent_days = sum(1 for r in rows if r.status == "absent")
    late_days = sum(1 for r in rows if r.status == "late")
    excused_days = sum(1 for r in rows if r.status == "excused")
    attendance_rate = (
        round(((present_days + late_days) / total_days) * 100, 1)
        if total_days > 0
        else 0.0
    )

    return AttendanceSummaryOut(
        admission_no=student.admission_no,
        student_name=student.name,
        class_name=student.class_name,
        total_days=total_days,
        present_days=present_days,
        absent_days=absent_days,
        late_days=late_days,
        excused_days=excused_days,
        attendance_rate=attendance_rate,
        records=[_attendance_out(row, student) for row in rows],
    )
