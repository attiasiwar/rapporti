import datetime as dt
from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import ForeignKey
from sqlalchemy.orm import Mapped, mapped_column, Session
from .core import Base, get_db, current_user
from .models import User, Project, Chapter
from .schemas import Supervisor

class Group(Base):
    __tablename__ = "groups"
    id: Mapped[int] = mapped_column(primary_key=True)
    name: Mapped[str]
    year: Mapped[str]
    supervisor_id: Mapped[int] = mapped_column(ForeignKey("users.id"))

class Member(Base):
    __tablename__ = "members"
    group_id: Mapped[int] = mapped_column(ForeignKey("groups.id"), primary_key=True)
    student_id: Mapped[int] = mapped_column(ForeignKey("users.id"), primary_key=True)

class Deadline(Base):
    __tablename__ = "deadlines"
    id: Mapped[int] = mapped_column(primary_key=True)
    project_id: Mapped[int] = mapped_column(ForeignKey("projects.id"))
    title: Mapped[str]
    due: Mapped[dt.date]

class GroupIn(BaseModel):
    name: str = Field(min_length=2, max_length=80)
    year: str = "2026/2027"

class DeadlineIn(BaseModel):
    project_id: int
    title: str = Field(min_length=2, max_length=120)
    due: dt.date

def supervisor(user=Depends(current_user)):
    if user.role != "supervisor":
        raise HTTPException(403, "Réservé aux encadrants")
    return user

router = APIRouter(prefix="/supervisor")

@router.get("/students")
def students(me=Depends(supervisor), db: Session = Depends(get_db)):
    result = []
    for p in db.query(Project).filter_by(supervisor_id=me.id):
        chapters = db.query(Chapter).filter_by(project_id=p.id).all()
        dates = db.query(Deadline).filter_by(project_id=p.id).order_by(Deadline.due).all()
        today = dt.date.today()
        nxt = next((d for d in dates if d.due >= today), None)
        result.append({
            "project_id": p.id, "project": p.title,
            "student": db.get(User, p.student_id).name,
            "validated": sum(c.status == "validated" for c in chapters),
            "total": len(chapters),
            "next": nxt and {"title": nxt.title, "due": nxt.due},
        })
    return result

@router.get("/groups")
def groups(me=Depends(supervisor), db: Session = Depends(get_db)):
    return [{"id": g.id, "name": g.name, "year": g.year,
             "members": [db.get(User, m.student_id).name for m in db.query(Member).filter_by(group_id=g.id)]}
            for g in db.query(Group).filter_by(supervisor_id=me.id)]

@router.post("/groups", status_code=201)
def create_group(data: GroupIn, me=Depends(supervisor), db: Session = Depends(get_db)):
    db.add(Group(name=data.name, year=data.year, supervisor_id=me.id))
    db.commit()
    return {"ok": True}

@router.post("/groups/{gid}/members", status_code=201)
def add_member(gid: int, data: Supervisor, me=Depends(supervisor), db: Session = Depends(get_db)):
    g = db.get(Group, gid)
    student = db.query(User).filter_by(email=data.email.lower(), role="student").first()
    mine = student and db.query(Project).filter_by(student_id=student.id, supervisor_id=me.id).first()
    if not g or g.supervisor_id != me.id or not mine:
        raise HTTPException(404, "Groupe ou étudiant encadré introuvable")
    db.merge(Member(group_id=gid, student_id=student.id))
    db.commit()
    return {"ok": True}

@router.post("/deadlines", status_code=201)
def add_deadline(data: DeadlineIn, me=Depends(supervisor), db: Session = Depends(get_db)):
    p = db.get(Project, data.project_id)
    if not p or p.supervisor_id != me.id:
        raise HTTPException(404, "Projet introuvable")
    db.add(Deadline(**data.model_dump()))
    db.commit()
    return {"ok": True}
