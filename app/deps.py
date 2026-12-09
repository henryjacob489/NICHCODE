"""Shared request dependencies: the database session and the authenticated
caller."""

from __future__ import annotations

from dataclasses import dataclass

import jwt
from fastapi import Depends, Header, HTTPException, Request
from sqlalchemy.orm import Session

from .models import Parent, School, Teacher
from .security import decode_token


def get_db(request: Request):
    factory = request.app.state.session_factory
    db = factory()
    try:
        yield db
    finally:
        db.close()


@dataclass
class Principal:
    username: str
    role: str
    school: School
    teacher: Teacher | None

    @property
    def display_name(self) -> str:
        if self.teacher is not None:
            return self.teacher.name or self.teacher.username
        return "School Administrator"


def get_principal(
    authorization: str | None = Header(default=None),
    db: Session = Depends(get_db),
) -> Principal:
    if not authorization or not authorization.lower().startswith("bearer "):
        raise HTTPException(status_code=401, detail="Missing bearer token.")
    try:
        claims = decode_token(authorization.split(" ", 1)[1])
    except jwt.PyJWTError:
        raise HTTPException(status_code=401, detail="Invalid or expired token.")

    school = db.query(School).filter(School.code == claims.get("school", "")).first()
    if school is None:
        raise HTTPException(status_code=401, detail="Unknown school.")

    role = claims.get("role", "")
    teacher = None
    if role == "teacher":
        teacher = (
            db.query(Teacher)
            .filter(Teacher.school_id == school.id, Teacher.username == claims.get("sub", ""))
            .first()
        )
        if teacher is None or not teacher.active:
            raise HTTPException(status_code=401, detail="Account is no longer active.")

    return Principal(username=claims.get("sub", ""), role=role, school=school, teacher=teacher)


def get_staff(principal: Principal = Depends(get_principal)) -> Principal:
    """Staff-only guard: a parent token must never reach staff endpoints."""
    if principal.role == "parent":
        raise HTTPException(status_code=403, detail="Staff access required.")
    return principal


def get_parent(
    authorization: str | None = Header(default=None),
    db: Session = Depends(get_db),
) -> Parent:
    if not authorization or not authorization.lower().startswith("bearer "):
        raise HTTPException(status_code=401, detail="Missing bearer token.")
    try:
        claims = decode_token(authorization.split(" ", 1)[1])
    except jwt.PyJWTError:
        raise HTTPException(status_code=401, detail="Invalid or expired token.")
    if claims.get("role") != "parent":
        raise HTTPException(status_code=403, detail="Parent access required.")

    school = db.query(School).filter(School.code == claims.get("school", "")).first()
    if school is None:
        raise HTTPException(status_code=401, detail="Unknown school.")
    parent = (
        db.query(Parent)
        .filter(Parent.school_id == school.id, Parent.login_id == claims.get("sub", ""))
        .first()
    )
    if parent is None or not parent.active:
        raise HTTPException(status_code=401, detail="Account is no longer active.")
    return parent
