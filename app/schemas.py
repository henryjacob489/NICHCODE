"""Request and response bodies."""

from __future__ import annotations

from pydantic import BaseModel, Field


class LoginRequest(BaseModel):
    school_code: str = Field(min_length=1, max_length=32)
    username: str = Field(min_length=1, max_length=64)
    pin: str = Field(min_length=1, max_length=64)
    role: str = Field(default="teacher", pattern="^(teacher|admin)$")


class LoginResponse(BaseModel):
    token: str
    role: str
    username: str
    display_name: str
    school_code: str
    school_name: str
    school_type: str
    license_expires_at: str
    license_valid: bool


class MeResponse(BaseModel):
    username: str
    role: str
    display_name: str
    school_code: str
    school_name: str
    school_type: str
    license_expires_at: str
    license_valid: bool
    trcn: str
    trcn_status: str
    sync_version: int


class PushRequest(BaseModel):
    device_id: str = Field(min_length=1, max_length=64)
    base_version: int = Field(ge=0)
    payload: dict


class PushResponse(BaseModel):
    version: int
    updated_at: str


class PullResponse(BaseModel):
    version: int
    payload: dict | None = None
    updated_at: str | None = None


class TeacherPushRequest(BaseModel):
    username: str = Field(min_length=1, max_length=64)
    device_id: str = Field(min_length=1, max_length=64)
    base_version: int = Field(ge=0)
    payload: dict


class TeacherPushResponse(BaseModel):
    version: int
    updated_at: str


class TeacherPullResponse(BaseModel):
    version: int
    payload: dict | None = None
    updated_at: str | None = None


class TrcnRow(BaseModel):
    school_code: str
    school_name: str
    teacher_name: str
    trcn: str
    status: str


class MinistrySummary(BaseModel):
    schools: int
    teachers: int
    trcn_provided: int
    trcn_missing: int
    compliance_rate: float


# --- vendor console --------------------------------------------------------


class VendorSession(BaseModel):
    ok: bool
    vendor: str


class CreateSchoolRequest(BaseModel):
    name: str = Field(min_length=2, max_length=200)
    type: str = Field(default="secondary", pattern="^(primary|secondary|both)$")
    admin_username: str = Field(default="admin", min_length=2, max_length=64)
    admin_pin: str = Field(min_length=4, max_length=64)
    license_days: int = Field(default=365, ge=1, le=3650)
    code: str | None = Field(default=None, max_length=32)


class SchoolOut(BaseModel):
    code: str
    name: str
    type: str
    admin_username: str
    license_expires_at: str
    license_valid: bool
    teacher_count: int
    created_at: str


class RenewLicenceRequest(BaseModel):
    days: int = Field(default=365, ge=1, le=3650)


class SetAdminPinRequest(BaseModel):
    pin: str = Field(min_length=4, max_length=64)


class AddTeacherRequest(BaseModel):
    name: str = Field(min_length=2, max_length=200)
    username: str = Field(min_length=2, max_length=64)
    pin: str = Field(min_length=4, max_length=64)
    trcn: str = Field(default="", max_length=64)
    seat: str = Field(default="", max_length=16)


class TeacherOut(BaseModel):
    username: str
    name: str
    trcn: str
    seat: str
    active: bool
    trcn_status: str


class SchoolConfig(BaseModel):
    code: str
    name: str
    type: str
    license_expires_at: str
    license_valid: bool
    staff: list[TeacherOut]


# --- parent portal ----------------------------------------------------------


class PublishSubject(BaseModel):
    subject: str
    scores: dict[str, int] = Field(default_factory=dict)
    total: int = 0
    grade: str = ""
    remark: str = ""


class PublishStudent(BaseModel):
    admission_no: str
    name: str = ""
    class_name: str = ""
    father_name: str = ""
    whatsapp: str = ""
    alt_phone: str = ""
    average: float = 0
    position: int = 0
    remarks: dict[str, str] = Field(default_factory=dict)
    subjects: list[PublishSubject] = Field(default_factory=list)


class PublishRequest(BaseModel):
    session: str = Field(min_length=1)
    term: str = Field(min_length=1)
    students: list[PublishStudent]


class ParentCredential(BaseModel):
    student_admission: str
    parent_name: str
    login_id: str
    password: str


class PublishResponse(BaseModel):
    published: int
    parents_created: int
    credentials: list[ParentCredential]


class PortalLoginRequest(BaseModel):
    school_code: str
    login_id: str
    password: str


class ChildOut(BaseModel):
    admission_no: str
    name: str
    class_name: str
    latest_session: str = ""
    latest_term: str = ""


class PortalLoginResponse(BaseModel):
    token: str
    parent_name: str
    login_id: str
    must_change_password: bool
    school_code: str
    school_name: str
    license_expires_at: str
    children: list[ChildOut]


class PortalMeResponse(BaseModel):
    parent_name: str
    login_id: str
    whatsapp: str
    school_code: str
    school_name: str
    must_change_password: bool
    children: list[ChildOut]


class PublishedResultOut(BaseModel):
    session: str
    term: str
    class_name: str
    average: float
    position: int
    version: int
    published_by: str
    published_at: str
    subjects: list[dict] = Field(default_factory=list)
    remarks: dict[str, str] = Field(default_factory=dict)


class ChangePasswordRequest(BaseModel):
    current_password: str
    new_password: str = Field(min_length=6, max_length=64)


class AnnouncementIn(BaseModel):
    title: str = Field(min_length=1, max_length=200)
    body: str = ""
    audience: str = Field(default="both", pattern="^(parents|teachers|both)$")
    class_name: str = ""


class AnnouncementOut(BaseModel):
    id: str
    title: str
    body: str
    audience: str
    class_name: str
    created_by: str
    created_at: str


class TimetableEntryIn(BaseModel):
    subject: str = Field(min_length=1, max_length=120)
    classes: list[str] = Field(default_factory=list)
    exam_date: str = Field(pattern=r"^\d{4}-\d{2}-\d{2}$")
    start_time: str = Field(pattern=r"^\d{2}:\d{2}$")
    end_time: str = Field(pattern=r"^\d{2}:\d{2}$")
    venue: str = ""
    notes: str = ""


class TimetableIn(BaseModel):
    title: str = Field(min_length=1, max_length=200)
    session: str = ""
    term: str = ""
    instructions: str = ""
    entries: list[TimetableEntryIn] = Field(default_factory=list)
    publish: bool = False


class TimetableEntryOut(BaseModel):
    subject: str
    classes: list[str]
    exam_date: str
    start_time: str
    end_time: str
    venue: str
    notes: str


class TimetableOut(BaseModel):
    id: str
    title: str
    session: str
    term: str
    instructions: str
    status: str
    version: int
    created_by: str
    created_at: str
    published_at: str | None = None
    entries: list[TimetableEntryOut] = Field(default_factory=list)


class PortalNotificationOut(BaseModel):
    id: str
    title: str
    body: str
    kind: str
    created_at: str
    read: bool
from typing import Literal

AttendanceStatus = Literal["present", "absent", "late", "excused"]


class AttendanceCreate(BaseModel):
    admission_no: str = Field(min_length=1, max_length=64)
    session: str = Field(default="", max_length=32)
    term: str = Field(default="", max_length=32)
    class_name: str = Field(default="", max_length=64)
    date: str = Field(min_length=8, max_length=16, description="ISO date string (YYYY-MM-DD)")
    status: AttendanceStatus = "present"
    remark: str = Field(default="", max_length=255)


class AttendanceBulkCreate(BaseModel):
    session: str = Field(default="", max_length=32)
    term: str = Field(default="", max_length=32)
    records: list[AttendanceCreate] = Field(min_length=1)


class AttendanceOut(BaseModel):
    id: str
    admission_no: str
    student_name: str
    class_name: str
    session: str
    term: str
    date: str
    status: AttendanceStatus
    remark: str
    recorded_by: str
    created_at: str


class AttendanceSummaryOut(BaseModel):
    admission_no: str
    student_name: str
    class_name: str
    total_days: int
    present_days: int
    absent_days: int
    late_days: int
    excused_days: int
    attendance_rate: float
    records: list[AttendanceOut]


class ParentAccountOut(BaseModel):
    login_id: str
    name: str
    whatsapp: str
    active: bool
    must_change_password: bool
    children: list[ChildOut] = Field(default_factory=list)


class ParentPasswordResetResponse(BaseModel):
    login_id: str
    parent_name: str
    whatsapp: str
    temp_password: str
    must_change_password: bool
