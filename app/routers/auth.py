"""Login and "who am I".

Auth is the school code plus the username and the short PIN the school issues.
A PIN is weak, so the endpoint is deliberately boring: one generic failure
message, no hint about which part was wrong, and the licence is checked here so
an expired school cannot start a session.
"""

from __future__ import annotations

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session

from ..deps import Principal, get_db, get_staff
from ..models import School, SchoolState, Teacher
from ..schemas import LoginRequest, LoginResponse, MeResponse
from ..security import create_token, verify_secret
from ..timeutil import utcnow

router = APIRouter(prefix="/auth", tags=["auth"])


@router.post("/login", response_model=LoginResponse)
def login(body: LoginRequest, db: Session = Depends(get_db)) -> LoginResponse:
    code = body.school_code.strip().upper()
    school = db.query(School).filter(School.code == code).first()
    if school is None:
        raise HTTPException(status_code=401, detail="Incorrect school code, username or PIN.")

    display_name = ""
    if body.role == "admin":
        if body.username.strip().lower() != school.admin_username.lower() or not verify_secret(
            body.pin, school.admin_pin_hash
        ):
            raise HTTPException(status_code=401, detail="Incorrect school code, username or PIN.")
        display_name = "School Administrator"
    else:
        teacher = (
            db.query(Teacher)
            .filter(Teacher.school_id == school.id, Teacher.username == body.username.strip().lower())
            .first()
        )
        if teacher is None or not teacher.active or not verify_secret(body.pin, teacher.pin_hash):
            raise HTTPException(status_code=401, detail="Incorrect school code, username or PIN.")
        display_name = teacher.name or teacher.username

    if not school.licence_valid():
        raise HTTPException(
            status_code=403,
            detail="This school's licence has expired. Contact your vendor.",
        )

    token = create_token(
        username=body.username.strip().lower(), school_code=school.code, role=body.role
    )
    return LoginResponse(
        token=token,
        role=body.role,
        username=body.username.strip().lower(),
        display_name=display_name,
        school_code=school.code,
        school_name=school.name,
        school_type=school.type,
        license_expires_at=school.license_expires_at.isoformat(),
        license_valid=school.licence_valid(),
    )


@router.get("/me", response_model=MeResponse)
def me(principal: Principal = Depends(get_staff), db: Session = Depends(get_db)) -> MeResponse:
    state = db.query(SchoolState).filter(SchoolState.school_id == principal.school.id).first()
    teacher = principal.teacher
    return MeResponse(
        username=principal.username,
        role=principal.role,
        display_name=principal.display_name,
        school_code=principal.school.code,
        school_name=principal.school.name,
        school_type=principal.school.type,
        license_expires_at=principal.school.license_expires_at.isoformat(),
        license_valid=principal.school.licence_valid(utcnow()),
        trcn=teacher.trcn if teacher else "",
        trcn_status=teacher.trcn_status if teacher else "",
        sync_version=state.version if state else 0,
    )
