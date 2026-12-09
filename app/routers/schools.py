"""School-admin endpoints used by the phone app.

The vendor creates the school; the school admin then manages staff. These routes
are guarded by the admin's own token, never the vendor key, and every query is
scoped to the caller's school.
"""

from __future__ import annotations

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session

from ..deps import Principal, get_db, get_principal
from ..models import Parent, Teacher
from ..schemas import AddTeacherRequest, ChildOut, ParentAccountOut, ParentPasswordResetResponse, SchoolConfig, SetAdminPinRequest, TeacherOut
from ..security import hash_secret

router = APIRouter(prefix="/schools", tags=["schools"])


def _require_admin(principal: Principal) -> None:
    if principal.role != "admin":
        raise HTTPException(status_code=403, detail="Only the school administrator can do this.")


def _teacher_out(teacher: Teacher) -> TeacherOut:
    return TeacherOut(
        username=teacher.username,
        name=teacher.name,
        trcn=teacher.trcn,
        seat=teacher.seat,
        active=teacher.active,
        trcn_status=teacher.trcn_status,
    )


@router.get("/config", response_model=SchoolConfig)
def config(principal: Principal = Depends(get_principal), db: Session = Depends(get_db)) -> SchoolConfig:
    """The school identity plus staff, for a phone that has just been activated."""
    _require_admin(principal)
    staff = (
        db.query(Teacher)
        .filter(Teacher.school_id == principal.school.id)
        .order_by(Teacher.name)
        .all()
    )
    return SchoolConfig(
        code=principal.school.code,
        name=principal.school.name,
        type=principal.school.type,
        license_expires_at=principal.school.license_expires_at.isoformat(),
        license_valid=principal.school.licence_valid(),
        staff=[_teacher_out(t) for t in staff],
    )


@router.post("/staff", response_model=TeacherOut)
def add_staff(
    body: AddTeacherRequest,
    principal: Principal = Depends(get_principal),
    db: Session = Depends(get_db),
) -> TeacherOut:
    _require_admin(principal)
    username = body.username.strip().lower()
    exists = (
        db.query(Teacher)
        .filter(Teacher.school_id == principal.school.id, Teacher.username == username)
        .first()
    )
    if exists is not None:
        raise HTTPException(status_code=409, detail=f"Username {username} is already taken.")

    teacher = Teacher(
        school_id=principal.school.id,
        username=username,
        name=body.name.strip(),
        pin_hash=hash_secret(body.pin),
        trcn=body.trcn.strip().upper(),
        seat=body.seat.strip(),
    )
    db.add(teacher)
    db.commit()
    return _teacher_out(teacher)


@router.post("/staff/{username}/pin", response_model=TeacherOut)
def reset_staff_pin(
    username: str,
    body: SetAdminPinRequest,
    principal: Principal = Depends(get_principal),
    db: Session = Depends(get_db),
) -> TeacherOut:
    _require_admin(principal)
    teacher = (
        db.query(Teacher)
        .filter(
            Teacher.school_id == principal.school.id,
            Teacher.username == username.strip().lower(),
        )
        .first()
    )
    if teacher is None:
        raise HTTPException(status_code=404, detail="Teacher not found.")
    teacher.pin_hash = hash_secret(body.pin)
    db.commit()
    return _teacher_out(teacher)


# --- parent portal admin ---------------------------------------------------


def _temp_password_str() -> str:
    import secrets
    import string
    alphabet = string.ascii_letters + string.digits
    return "".join(secrets.choice(alphabet) for _ in range(8))


def _parent_children(db: Session, parent: Parent) -> list[ChildOut]:
    from .portal import _children
    return _children(db, parent)


@router.get("/parents", response_model=list[ParentAccountOut])
def list_school_parents(
    q: str = "",
    principal: Principal = Depends(get_principal),
    db: Session = Depends(get_db),
) -> list[ParentAccountOut]:
    _require_admin(principal)
    parents = (
        db.query(Parent)
        .filter(Parent.school_id == principal.school.id)
        .order_by(Parent.login_id)
        .all()
    )
    term = q.strip().lower()
    out: list[ParentAccountOut] = []
    for parent in parents:
        children = _parent_children(db, parent)
        if term:
            haystack = " ".join(
                [
                    parent.login_id.lower(),
                    parent.name.lower(),
                    parent.whatsapp.lower(),
                    *(c.admission_no.lower() for c in children),
                    *(c.name.lower() for c in children),
                ]
            )
            if term not in haystack:
                continue
        out.append(
            ParentAccountOut(
                login_id=parent.login_id,
                name=parent.name,
                whatsapp=parent.whatsapp,
                active=parent.active,
                must_change_password=parent.must_change_password,
                children=children,
            )
        )
    return out


@router.post("/parents/{login_id}/reset-password", response_model=ParentPasswordResetResponse)
def reset_parent_password(
    login_id: str,
    principal: Principal = Depends(get_principal),
    db: Session = Depends(get_db),
) -> ParentPasswordResetResponse:
    _require_admin(principal)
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

    temp_password = _temp_password_str()
    parent.password_hash = hash_secret(temp_password)
    parent.must_change_password = True
    db.commit()

    return ParentPasswordResetResponse(
        login_id=parent.login_id,
        parent_name=parent.name,
        whatsapp=parent.whatsapp,
        temp_password=temp_password,
        must_change_password=True,
    )
