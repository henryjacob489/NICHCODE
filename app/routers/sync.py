"""v1 sync: the school's working copy as one versioned document.

The phone stays usable offline. When it comes back online it pushes with the
version it last saw; the server only accepts the push if nobody else moved the
state on, so two devices can never silently overwrite each other. Pull is
always allowed (read-only after the licence expires); push is not.
"""

from __future__ import annotations

import json

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session

from ..deps import Principal, get_db, get_staff
from ..models import SchoolState, TeacherState
from ..schemas import PullResponse, PushRequest, PushResponse, TeacherPushRequest, TeacherPushResponse, TeacherPullResponse
from ..timeutil import utcnow

router = APIRouter(prefix="/sync", tags=["sync"])


def _state_for(db: Session, school_id: str) -> SchoolState:
    state = db.query(SchoolState).filter(SchoolState.school_id == school_id).first()
    if state is None:
        state = SchoolState(school_id=school_id, version=0, payload="{}", device_id="")
        db.add(state)
        db.commit()
    return state


def _teacher_state_for(db: Session, school_id: str, username: str) -> TeacherState:
    state = db.query(TeacherState).filter(TeacherState.school_id == school_id, TeacherState.username == username).first()
    if state is None:
        state = TeacherState(school_id=school_id, username=username, version=0, payload="{}", device_id="")
        db.add(state)
        db.commit()
    return state


@router.post("/push", response_model=PushResponse)
def push(
    body: PushRequest,
    principal: Principal = Depends(get_staff),
    db: Session = Depends(get_db),
) -> PushResponse:
    if not principal.school.licence_valid():
        raise HTTPException(
            status_code=403,
            detail="Licence expired: the app is read-only until the school renews.",
        )

    state = _state_for(db, principal.school.id)
    if body.base_version != state.version:
        raise HTTPException(
            status_code=409,
            detail={
                "message": "Another device has newer data. Pull before pushing.",
                "current_version": state.version,
            },
        )

    state.payload = json.dumps(body.payload, separators=(",", ":"))
    state.version = state.version + 1
    state.device_id = body.device_id
    state.updated_at = utcnow()
    db.commit()

    return PushResponse(version=state.version, updated_at=state.updated_at.isoformat())


@router.get("/pull", response_model=PullResponse)
def pull(
    since: int = Query(default=0, ge=0),
    principal: Principal = Depends(get_staff),
    db: Session = Depends(get_db),
) -> PullResponse:
    state = _state_for(db, principal.school.id)
    if state.version <= since:
        return PullResponse(version=state.version)
    return PullResponse(
        version=state.version,
        payload=json.loads(state.payload),
        updated_at=state.updated_at.isoformat(),
    )


@router.post("/teacher/push", response_model=TeacherPushResponse)
def teacher_push(
    body: TeacherPushRequest,
    principal: Principal = Depends(get_staff),
    db: Session = Depends(get_db),
) -> TeacherPushResponse:
    if not principal.school.licence_valid():
        raise HTTPException(
            status_code=403,
            detail="Licence expired: the app is read-only until the school renews.",
        )
    # Only teachers can push their own state; admins can push any
    if principal.role == "teacher" and principal.username != body.username:
        raise HTTPException(status_code=403, detail="Teachers can only push their own state.")

    state = _teacher_state_for(db, principal.school.id, body.username)
    if body.base_version != state.version:
        raise HTTPException(
            status_code=409,
            detail={
                "message": "Another device has newer teacher data. Pull before pushing.",
                "current_version": state.version,
            },
        )

    state.payload = json.dumps(body.payload, separators=(",", ":"))
    state.version = state.version + 1
    state.device_id = body.device_id
    state.updated_at = utcnow()
    db.commit()

    return TeacherPushResponse(version=state.version, updated_at=state.updated_at.isoformat())


@router.get("/teacher/pull", response_model=TeacherPullResponse)
def teacher_pull(
    username: str = Query(..., min_length=1, max_length=64),
    since: int = Query(default=0, ge=0),
    principal: Principal = Depends(get_staff),
    db: Session = Depends(get_db),
) -> TeacherPullResponse:
    if principal.role == "teacher" and principal.username != username:
        raise HTTPException(status_code=403, detail="Teachers can only pull their own state.")

    state = _teacher_state_for(db, principal.school.id, username)
    if state.version <= since:
        return TeacherPullResponse(version=state.version)
    return TeacherPullResponse(
        version=state.version,
        payload=json.loads(state.payload),
        updated_at=state.updated_at.isoformat(),
    )
