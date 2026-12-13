"""Vendor console API.

The vendor is the only party that can create a school, issue its code and set
the licence. Everything here is guarded by the vendor key and is never reachable
from the teacher app.

"Both" schools are created as two schools (Primary and Secondary) with their own
codes, because a teacher enters one code and it has to resolve to exactly one
roster and one licence.
"""

from __future__ import annotations

from datetime import timedelta

from fastapi import APIRouter, Depends, Header, HTTPException
from sqlalchemy.orm import Session

from ..config import settings
from ..deps import get_db
from ..models import School, SchoolState, Teacher
from ..schemas import (
    AddTeacherRequest,
    CreateSchoolRequest,
    RenewLicenceRequest,
    SchoolOut,
    SetAdminPinRequest,
    TeacherOut,
    VendorSession,
)
from ..security import hash_secret
from ..timeutil import utcnow

router = APIRouter(prefix="/vendor", tags=["vendor"])

_TYPE_PREFIX = {"primary": "PRI", "secondary": "SEC", "both": "BTH"}


def require_vendor(x_vendor_key: str | None = Header(default=None)) -> None:
    if not x_vendor_key or x_vendor_key != settings.vendor_key:
        raise HTTPException(status_code=401, detail="Invalid vendor key.")


def _next_code(db: Session, prefix: str) -> str:
    """Sequential codes per type: PRI-0001, SEC-0001, BTH-0001..."""
    number = db.query(School).filter(School.code.like(f"{prefix}-%")).count() + 1
    while db.query(School).filter(School.code == f"{prefix}-{number:04d}").first() is not None:
        number += 1
    return f"{prefix}-{number:04d}"


def _school_out(school: School) -> SchoolOut:
    return SchoolOut(
        code=school.code,
        name=school.name,
        type=school.type,
        admin_username=school.admin_username,
        license_expires_at=school.license_expires_at.isoformat(),
        license_valid=school.licence_valid(),
        teacher_count=len([t for t in school.teachers if t.active]),
        created_at=school.created_at.isoformat(),
    )


def _create_one(
    db: Session,
    *,
    name: str,
    school_type: str,
    admin_username: str,
    admin_pin: str,
    license_days: int,
    code: str | None,
) -> School:
    if code:
        normalised = code.strip().upper()
        if db.query(School).filter(School.code == normalised).first() is not None:
            raise HTTPException(status_code=409, detail=f"School code {normalised} is already in use.")
    else:
        normalised = _next_code(db, _TYPE_PREFIX[school_type])

    school = School(
        code=normalised,
        name=name.strip(),
        type=school_type,
        admin_username=admin_username.strip().lower() or "admin",
        admin_pin_hash=hash_secret(admin_pin),
        license_expires_at=utcnow() + timedelta(days=license_days),
    )
    db.add(school)
    db.flush()
    db.add(SchoolState(school_id=school.id, version=0, payload="{}", device_id=""))
    return school


@router.get("/session", response_model=VendorSession, dependencies=[Depends(require_vendor)])
def session() -> VendorSession:
    return VendorSession(ok=True, vendor="Teacher's Aid")


@router.get("/schools", response_model=list[SchoolOut], dependencies=[Depends(require_vendor)])
def list_schools(db: Session = Depends(get_db)) -> list[SchoolOut]:
    schools = db.query(School).order_by(School.created_at.desc()).all()
    return [_school_out(s) for s in schools]


@router.post("/schools", response_model=list[SchoolOut], dependencies=[Depends(require_vendor)])
def create_school(body: CreateSchoolRequest, db: Session = Depends(get_db)) -> list[SchoolOut]:
    if body.type != "both":
        school = _create_one(
            db,
            name=body.name,
            school_type=body.type,
            admin_username=body.admin_username,
            admin_pin=body.admin_pin,
            license_days=body.license_days,
            code=body.code,
        )
        db.commit()
        return [_school_out(school)]

    # "Both": two schools, two codes, two licences.
    base = (body.code or _next_code(db, "BTH")).strip().upper()
    created = [
        _create_one(
            db,
            name=f"{body.name.strip()} (Primary)",
            school_type="primary",
            admin_username=body.admin_username,
            admin_pin=body.admin_pin,
            license_days=body.license_days,
            code=f"{base}-P",
        ),
        _create_one(
            db,
            name=f"{body.name.strip()} (Secondary)",
            school_type="secondary",
            admin_username=body.admin_username,
            admin_pin=body.admin_pin,
            license_days=body.license_days,
            code=f"{base}-S",
        ),
    ]
    db.commit()
    return [_school_out(s) for s in created]


@router.get(
    "/schools/{code}", response_model=SchoolOut, dependencies=[Depends(require_vendor)]
)
def get_school(code: str, db: Session = Depends(get_db)) -> SchoolOut:
    school = db.query(School).filter(School.code == code.strip().upper()).first()
    if school is None:
        raise HTTPException(status_code=404, detail="School not found.")
    return _school_out(school)


@router.post(
    "/schools/{code}/renew",
    response_model=SchoolOut,
    dependencies=[Depends(require_vendor)],
)
def renew_licence(code: str, body: RenewLicenceRequest, db: Session = Depends(get_db)) -> SchoolOut:
    school = db.query(School).filter(School.code == code.strip().upper()).first()
    if school is None:
        raise HTTPException(status_code=404, detail="School not found.")

    # Renew from whichever is later, so renewing early never loses paid days.
    start = max(school.license_expires_at, utcnow())
    school.license_expires_at = start + timedelta(days=body.days)
    db.commit()
    return _school_out(school)


@router.post(
    "/schools/{code}/admin-pin",
    response_model=SchoolOut,
    dependencies=[Depends(require_vendor)],
)
def set_admin_pin(code: str, body: SetAdminPinRequest, db: Session = Depends(get_db)) -> SchoolOut:
    school = db.query(School).filter(School.code == code.strip().upper()).first()
    if school is None:
        raise HTTPException(status_code=404, detail="School not found.")
    school.admin_pin_hash = hash_secret(body.pin)
    db.commit()
    return _school_out(school)


@router.get(
    "/schools/{code}/teachers",
    response_model=list[TeacherOut],
    dependencies=[Depends(require_vendor)],
)
def list_teachers(code: str, db: Session = Depends(get_db)) -> list[TeacherOut]:
    school = db.query(School).filter(School.code == code.strip().upper()).first()
    if school is None:
        raise HTTPException(status_code=404, detail="School not found.")
    return [
        TeacherOut(
            username=t.username,
            name=t.name,
            trcn=t.trcn,
            seat=t.seat,
            active=t.active,
            trcn_status=t.trcn_status,
        )
        for t in school.teachers
    ]


@router.delete(
    "/schools/{code}",
    dependencies=[Depends(require_vendor)],
)
def delete_school(code: str, db: Session = Depends(get_db)) -> dict:
    school = db.query(School).filter(School.code == code.strip().upper()).first()
    if school is None:
        raise HTTPException(status_code=404, detail="School not found.")
    db.delete(school)
    db.commit()
    return {"ok": True, "deleted": code.strip().upper()}


@router.post(
    "/schools/{code}/teachers",
    response_model=TeacherOut,
    dependencies=[Depends(require_vendor)],
)
def add_teacher(code: str, body: AddTeacherRequest, db: Session = Depends(get_db)) -> TeacherOut:
    school = db.query(School).filter(School.code == code.strip().upper()).first()
    if school is None:
        raise HTTPException(status_code=404, detail="School not found.")

    username = body.username.strip().lower()
    existing = (
        db.query(Teacher)
        .filter(Teacher.school_id == school.id, Teacher.username == username)
        .first()
    )
    if existing is not None:
        raise HTTPException(status_code=409, detail=f"Username {username} is already taken.")

    teacher = Teacher(
        school_id=school.id,
        username=username,
        name=body.name.strip(),
        pin_hash=hash_secret(body.pin),
        trcn=body.trcn.strip().upper(),
        seat=body.seat.strip(),
    )
    db.add(teacher)
    db.commit()
    return TeacherOut(
        username=teacher.username,
        name=teacher.name,
        trcn=teacher.trcn,
        seat=teacher.seat,
        active=teacher.active,
        trcn_status=teacher.trcn_status,
    )
