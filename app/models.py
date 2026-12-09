"""Database models.

The school is the tenant: every row that matters hangs off it, and the school
code is what scopes authentication. Students and scores stay on the phone in
this version; the server stores the school's working copy (v1 sync) and the
teacher register that the Ministry needs.
"""

from __future__ import annotations
from uuid import uuid4

import uuid
from datetime import datetime

from sqlalchemy import Boolean, DateTime, Float, ForeignKey, Integer, String, Text, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column, relationship

from .db import Base
from .timeutil import utcnow


def _uuid() -> str:
    return str(uuid.uuid4())


def _utcnow() -> datetime:
    return utcnow()


class School(Base):
    __tablename__ = "schools"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=_uuid)
    code: Mapped[str] = mapped_column(String(32), unique=True, index=True)
    name: Mapped[str] = mapped_column(String(200))
    # primary | secondary | both
    type: Mapped[str] = mapped_column(String(16), default="secondary")

    admin_username: Mapped[str] = mapped_column(String(64))
    admin_pin_hash: Mapped[str] = mapped_column(String(255))

    license_expires_at: Mapped[datetime] = mapped_column(DateTime)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=_utcnow)

    teachers: Mapped[list["Teacher"]] = relationship(back_populates="school", cascade="all, delete-orphan")
    state: Mapped["SchoolState | None"] = relationship(back_populates="school", uselist=False)
    teacher_states: Mapped[list["TeacherState"]] = relationship(back_populates="school", cascade="all, delete-orphan")

    def licence_valid(self, now: datetime | None = None) -> bool:
        return self.license_expires_at > (now or utcnow())


class Teacher(Base):
    __tablename__ = "teachers"
    __table_args__ = (UniqueConstraint("school_id", "username", name="uq_teacher_username"),)

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=_uuid)
    school_id: Mapped[str] = mapped_column(ForeignKey("schools.id"), index=True)
    username: Mapped[str] = mapped_column(String(64), index=True)
    name: Mapped[str] = mapped_column(String(200), default="")
    pin_hash: Mapped[str] = mapped_column(String(255))
    trcn: Mapped[str] = mapped_column(String(64), default="")
    seat: Mapped[str] = mapped_column(String(16), default="")
    active: Mapped[bool] = mapped_column(Boolean, default=True)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=_utcnow)

    school: Mapped[School] = relationship(back_populates="teachers")

    @property
    def trcn_status(self) -> str:
        return "provided" if self.trcn.strip() else "missing"


class SchoolState(Base):
    """The school's working copy, versioned.

    v1 keeps the whole app state as one document per school: the phone is the
    working copy and the server is the authority once a device pushes. The
    version is the sync cursor; a push that names a stale base version is
    refused so two devices cannot silently overwrite each other.
    """

    __tablename__ = "school_state"

    school_id: Mapped[str] = mapped_column(ForeignKey("schools.id"), primary_key=True)
    version: Mapped[int] = mapped_column(Integer, default=0)
    payload: Mapped[str] = mapped_column(Text, default="{}")
    device_id: Mapped[str] = mapped_column(String(64), default="")
    updated_at: Mapped[datetime] = mapped_column(DateTime, default=_utcnow, onupdate=_utcnow)

    school: Mapped[School] = relationship(back_populates="state")


class TeacherState(Base):
    """Per-teacher private data, versioned.

    Stores draft scores, personal remarks, ratings, assignments, etc.
    Each teacher has their own state row, scoped to their school.
    """

    __tablename__ = "teacher_state"
    __table_args__ = (UniqueConstraint("school_id", "username", name="uq_teacher_state"),)

    school_id: Mapped[str] = mapped_column(ForeignKey("schools.id"), primary_key=True)
    username: Mapped[str] = mapped_column(String(64), primary_key=True)
    version: Mapped[int] = mapped_column(Integer, default=0)
    payload: Mapped[str] = mapped_column(Text, default="{}")
    device_id: Mapped[str] = mapped_column(String(64), default="")
    updated_at: Mapped[datetime] = mapped_column(DateTime, default=_utcnow, onupdate=_utcnow)

    school: Mapped[School] = relationship()


# ---------------------------------------------------------------------------
# Parent portal
#
# The phone keeps the school's working copy; only what a staff member has
# explicitly published reaches these tables. A parent never reads the sync
# snapshot, because that holds drafts, internal notes and staff credentials.
# ---------------------------------------------------------------------------


class PortalStudent(Base):
    """A student as the parent portal knows them: name, class and parent contact."""

    __tablename__ = "portal_students"
    __table_args__ = (UniqueConstraint("school_id", "admission_no", name="uq_portal_student"),)

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=_uuid)
    school_id: Mapped[str] = mapped_column(ForeignKey("schools.id"), index=True)
    admission_no: Mapped[str] = mapped_column(String(64), index=True)
    name: Mapped[str] = mapped_column(String(200), default="")
    class_name: Mapped[str] = mapped_column(String(64), default="")
    father_name: Mapped[str] = mapped_column(String(200), default="")
    whatsapp: Mapped[str] = mapped_column(String(32), default="")
    alt_phone: Mapped[str] = mapped_column(String(32), default="")
    updated_at: Mapped[datetime] = mapped_column(DateTime, default=_utcnow, onupdate=_utcnow)


class Parent(Base):
    """One login per father, linked to every child registered under them."""

    __tablename__ = "parents"
    __table_args__ = (UniqueConstraint("school_id", "login_id", name="uq_parent_login"),)

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=_uuid)
    school_id: Mapped[str] = mapped_column(ForeignKey("schools.id"), index=True)
    name: Mapped[str] = mapped_column(String(200), default="")
    whatsapp: Mapped[str] = mapped_column(String(32), default="")
    login_id: Mapped[str] = mapped_column(String(64), index=True)
    password_hash: Mapped[str] = mapped_column(String(255))
    must_change_password: Mapped[bool] = mapped_column(Boolean, default=True)
    active: Mapped[bool] = mapped_column(Boolean, default=True)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=_utcnow)


class ParentStudent(Base):
    __tablename__ = "parent_students"

    parent_id: Mapped[str] = mapped_column(ForeignKey("parents.id"), primary_key=True)
    student_id: Mapped[str] = mapped_column(ForeignKey("portal_students.id"), primary_key=True)


class PublishedResult(Base):
    """An approved result, published deliberately and versioned.

    A correction creates a new version and marks the previous one not current,
    which is the audit trail the blueprint asks for.
    """

    __tablename__ = "published_results"
    __table_args__ = (
        UniqueConstraint("student_id", "session", "term", "version", name="uq_published_version"),
    )

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=_uuid)
    school_id: Mapped[str] = mapped_column(ForeignKey("schools.id"), index=True)
    student_id: Mapped[str] = mapped_column(ForeignKey("portal_students.id"), index=True)
    session: Mapped[str] = mapped_column(String(16), default="")
    term: Mapped[str] = mapped_column(String(16), default="")
    class_name: Mapped[str] = mapped_column(String(64), default="")
    payload: Mapped[str] = mapped_column(Text, default="{}")
    average: Mapped[float] = mapped_column(Float, default=0.0)
    position: Mapped[int] = mapped_column(Integer, default=0)
    version: Mapped[int] = mapped_column(Integer, default=1)
    is_current: Mapped[bool] = mapped_column(Boolean, default=True)
    published_by: Mapped[str] = mapped_column(String(200), default="")
    published_at: Mapped[datetime] = mapped_column(DateTime, default=_utcnow)


class PortalAnnouncement(Base):
    """A school notice, with an audience and an optional class target."""

    __tablename__ = "portal_announcements"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=_uuid)
    school_id: Mapped[str] = mapped_column(ForeignKey("schools.id"), index=True)
    title: Mapped[str] = mapped_column(String(200), default="")
    body: Mapped[str] = mapped_column(Text, default="")
    # parents | teachers | both
    audience: Mapped[str] = mapped_column(String(16), default="both")
    class_name: Mapped[str] = mapped_column(String(64), default="")
    created_by: Mapped[str] = mapped_column(String(200), default="")
    created_at: Mapped[datetime] = mapped_column(DateTime, default=_utcnow)


class Timetable(Base):
    __tablename__ = "timetables"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=_uuid)
    school_id: Mapped[str] = mapped_column(ForeignKey("schools.id"), index=True)
    title: Mapped[str] = mapped_column(String(200), default="")
    session: Mapped[str] = mapped_column(String(16), default="")
    term: Mapped[str] = mapped_column(String(16), default="")
    instructions: Mapped[str] = mapped_column(Text, default="")
    # draft | published
    status: Mapped[str] = mapped_column(String(16), default="draft")
    version: Mapped[int] = mapped_column(Integer, default=1)
    created_by: Mapped[str] = mapped_column(String(200), default="")
    created_at: Mapped[datetime] = mapped_column(DateTime, default=_utcnow)
    published_at: Mapped[datetime | None] = mapped_column(DateTime, nullable=True)


class TimetableEntry(Base):
    """One subject paper, sitting on one date, for one or more classes."""

    __tablename__ = "timetable_entries"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=_uuid)
    timetable_id: Mapped[str] = mapped_column(ForeignKey("timetables.id"), index=True)
    subject: Mapped[str] = mapped_column(String(120), default="")
    classes_json: Mapped[str] = mapped_column(Text, default="[]")
    exam_date: Mapped[str] = mapped_column(String(10), default="")  # YYYY-MM-DD
    start_time: Mapped[str] = mapped_column(String(5), default="")
    end_time: Mapped[str] = mapped_column(String(5), default="")
    venue: Mapped[str] = mapped_column(String(120), default="")
    notes: Mapped[str] = mapped_column(Text, default="")
    position: Mapped[int] = mapped_column(Integer, default=0)

class PortalNotification(Base):
    """One parent's alert: a result, a notice or a timetable they can open."""

    __tablename__ = "portal_notifications"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=_uuid)
    school_id: Mapped[str] = mapped_column(ForeignKey("schools.id"), index=True)
    parent_id: Mapped[str] = mapped_column(ForeignKey("parents.id"), index=True)
    title: Mapped[str] = mapped_column(String(200), default="")
    body: Mapped[str] = mapped_column(Text, default="")
    # result | announcement | timetable
    kind: Mapped[str] = mapped_column(String(16), default="announcement")
    created_at: Mapped[datetime] = mapped_column(DateTime, default=_utcnow)
    read_at: Mapped[datetime | None] = mapped_column(DateTime, nullable=True)

class AttendanceRecord(Base):
    """Daily or termly attendance entry published for a student on the parent portal."""

    __tablename__ = "attendance_records"
    __table_args__ = (
        UniqueConstraint("student_id", "date", name="uq_attendance_student_date"),
    )

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=lambda: str(uuid4()))
    school_id: Mapped[str] = mapped_column(ForeignKey("schools.id", ondelete="CASCADE"), index=True)
    student_id: Mapped[str] = mapped_column(ForeignKey("portal_students.id", ondelete="CASCADE"), index=True)
    session: Mapped[str] = mapped_column(String(32), default="")
    term: Mapped[str] = mapped_column(String(32), default="")
    class_name: Mapped[str] = mapped_column(String(64), default="")
    date: Mapped[str] = mapped_column(String(16), index=True)  # ISO date e.g. "2026-03-02"
    status: Mapped[str] = mapped_column(String(16), default="present")  # present | absent | late | excused
    remark: Mapped[str] = mapped_column(String(255), default="")
    recorded_by: Mapped[str] = mapped_column(String(120), default="")
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, onupdate=utcnow)