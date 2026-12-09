"""The Ministry of Education's read-only console API.

Deliberately narrow: school, teacher name, TRCN number and whether it was
provided. No student data ever crosses this boundary, because students are
minors and the Nigeria Data Protection Act applies.
"""

from __future__ import annotations

from fastapi import APIRouter, Depends, Header, HTTPException, Query
from sqlalchemy import func, or_
from sqlalchemy.orm import Session

from ..config import settings
from ..deps import get_db
from ..models import School, Teacher
from ..schemas import MinistrySummary, TrcnRow

router = APIRouter(prefix="/ministry", tags=["ministry"])


def require_ministry_key(x_ministry_key: str | None = Header(default=None)) -> None:
    if not x_ministry_key or x_ministry_key != settings.ministry_key:
        raise HTTPException(status_code=401, detail="Invalid ministry key.")


@router.get("/summary", response_model=MinistrySummary, dependencies=[Depends(require_ministry_key)])
def summary(db: Session = Depends(get_db)) -> MinistrySummary:
    schools = db.query(func.count(School.id)).scalar() or 0
    teachers = db.query(func.count(Teacher.id)).scalar() or 0
    provided = (
        db.query(func.count(Teacher.id)).filter(Teacher.trcn != "").scalar() or 0
    )
    missing = teachers - provided
    rate = round(provided * 100 / teachers, 1) if teachers else 0.0
    return MinistrySummary(
        schools=schools,
        teachers=teachers,
        trcn_provided=provided,
        trcn_missing=missing,
        compliance_rate=rate,
    )


@router.get("/trcn", response_model=list[TrcnRow], dependencies=[Depends(require_ministry_key)])
def trcn_register(
    school_code: str | None = None,
    status: str | None = Query(default=None, pattern="^(provided|missing)$"),
    q: str | None = None,
    db: Session = Depends(get_db),
) -> list[TrcnRow]:
    query = db.query(Teacher).join(School, Teacher.school_id == School.id)

    if school_code:
        query = query.filter(School.code == school_code.strip().upper())
    if status == "provided":
        query = query.filter(Teacher.trcn != "")
    elif status == "missing":
        query = query.filter(Teacher.trcn == "")
    if q:
        needle = f"%{q.strip()}%"
        query = query.filter(
            or_(
                School.name.ilike(needle),
                School.code.ilike(needle),
                Teacher.name.ilike(needle),
                Teacher.trcn.ilike(needle),
            )
        )

    teachers = query.order_by(School.code, Teacher.name).all()
    return [
        TrcnRow(
            school_code=t.school.code,
            school_name=t.school.name,
            teacher_name=t.name or t.username,
            trcn=t.trcn,
            status=t.trcn_status,
        )
        for t in teachers
    ]
