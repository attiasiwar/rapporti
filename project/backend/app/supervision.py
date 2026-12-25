import datetime as dt
from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import ForeignKey
from sqlalchemy.orm import Mapped, mapped_column, Session
from .core import Base, get_db, current_user
from .models import User, Project, Chapter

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

class MemberIn(BaseModel):
    student_id: int | None = Field(None, gt=0)
    email: str | None = Field(None, min_length=3, max_length=255)

class DeadlineIn(BaseModel):
    project_id: int
    title: str = Field(min_length=2, max_length=120)
    due: dt.date

def supervisor(user=Depends(current_user)):
    if user.role != "supervisor":
        raise HTTPException(403, "Réservé aux encadrants")
    return user

router = APIRouter(prefix="/supervisor")

def link_student_projects(db: Session, supervisor_id: int, student_id: int) -> int:
    """Attach a student's unassigned projects to this supervisor."""
    unassigned = (
        db.query(Project)
        .filter(Project.student_id == student_id, Project.supervisor_id.is_(None))
        .all()
    )
    for project in unassigned:
        project.supervisor_id = supervisor_id
    return len(unassigned)


@router.get("/students")
def students(me=Depends(supervisor), db: Session = Depends(get_db)):
    # Also surface projects of students already added to one of this supervisor's groups.
    group_student_ids = [
        student_id
        for (student_id,) in (
            db.query(Member.student_id)
            .join(Group, Group.id == Member.group_id)
            .filter(Group.supervisor_id == me.id)
            .distinct()
            .all()
        )
    ]
    changed = False
    for student_id in group_student_ids:
        if link_student_projects(db, me.id, student_id) > 0:
            changed = True
    if changed:
        db.commit()

    result = []
    for p in db.query(Project).filter_by(supervisor_id=me.id).order_by(Project.id.desc()):
        student = db.get(User, p.student_id)
        if not student:
            continue
        chapters = db.query(Chapter).filter_by(project_id=p.id).all()
        dates = db.query(Deadline).filter_by(project_id=p.id).order_by(Deadline.due).all()
        today = dt.date.today()
        nxt = next((d for d in dates if d.due >= today), None)
        result.append({
            "project_id": p.id, "project": p.title,
            "student_id": student.id,
            "student": student.name, "student_email": student.email,
            "validated": sum(c.status == "approved" for c in chapters),
            "total": len(chapters),
            "next": nxt and {"title": nxt.title, "due": nxt.due},
        })
    return result

@router.post("/students", status_code=201)
def add_student_by_email(data: MemberIn, me=Depends(supervisor), db: Session = Depends(get_db)):
    if data.student_id is not None:
        student = db.query(User).filter_by(id=data.student_id, role="student").first()
    elif data.email:
        student = db.query(User).filter_by(email=data.email.strip().lower(), role="student").first()
    else:
        raise HTTPException(422, "Saisis l'adresse e-mail de l'étudiant")
    if not student:
        raise HTTPException(404, "Aucun compte étudiant ne correspond à cette adresse")
    linked = link_student_projects(db, me.id, student.id)
    db.commit()
    total_owned = db.query(Project).filter_by(student_id=student.id, supervisor_id=me.id).count()
    other_owned = db.query(Project).filter(
        Project.student_id == student.id,
        Project.supervisor_id.is_not(None),
        Project.supervisor_id != me.id,
    ).count()
    return {
        "ok": True,
        "student": student.name,
        "student_email": student.email,
        "linked_projects": linked,
        "total_projects": total_owned,
        "other_supervisor_projects": other_owned,
    }

@router.get("/groups")
def groups(me=Depends(supervisor), db: Session = Depends(get_db)):
    out = []
    for g in db.query(Group).filter_by(supervisor_id=me.id):
        member_rows = db.query(Member).filter_by(group_id=g.id).all()
        member_names = []
        member_details = []
        for m in member_rows:
            student = db.get(User, m.student_id)
            if not student:
                continue
            member_names.append(student.name)
            projects = db.query(Project).filter_by(student_id=student.id).all()
            member_details.append({
                "student_id": student.id,
                "name": student.name,
                "email": student.email,
                "projects": [
                    {
                        "project_id": p.id,
                        "project": p.title,
                        "student_id": student.id,
                        "student": student.name,
                        "student_email": student.email,
                        "assigned_to_me": p.supervisor_id == me.id,
                    }
                    for p in projects
                    if p.supervisor_id in (None, me.id)
                ],
            })
        out.append({
            "id": g.id,
            "name": g.name,
            "year": g.year,
            "members": member_names,
            "member_details": member_details,
        })
    return out

@router.post("/groups", status_code=201)
def create_group(data: GroupIn, me=Depends(supervisor), db: Session = Depends(get_db)):
    group = Group(name=data.name.strip(), year=data.year, supervisor_id=me.id)
    db.add(group)
    db.commit()
    db.refresh(group)
    return {"id": group.id, "name": group.name, "year": group.year, "members": [], "member_details": []}

@router.post("/groups/{gid}/members", status_code=201)
def add_member(gid: int, data: MemberIn, me=Depends(supervisor), db: Session = Depends(get_db)):
    g = db.get(Group, gid)
    if data.student_id is not None:
        student = db.query(User).filter_by(id=data.student_id, role="student").first()
    elif data.email:
        student = db.query(User).filter_by(email=data.email.strip().lower(), role="student").first()
    else:
        raise HTTPException(422, "Choisis un étudiant")
    if not g or g.supervisor_id != me.id:
        raise HTTPException(404, "Groupe introuvable")
    if not student:
        raise HTTPException(404, "Aucun compte étudiant ne correspond à cette adresse")
    db.merge(Member(group_id=gid, student_id=student.id))
    linked = link_student_projects(db, me.id, student.id)
    db.commit()
    total_owned = db.query(Project).filter_by(student_id=student.id, supervisor_id=me.id).count()
    return {"ok": True, "linked_projects": linked, "total_projects": total_owned}

@router.post("/deadlines", status_code=201)
def add_deadline(data: DeadlineIn, me=Depends(supervisor), db: Session = Depends(get_db)):
    p = db.get(Project, data.project_id)
    if not p or p.supervisor_id != me.id:
        raise HTTPException(404, "Projet introuvable")
    db.add(Deadline(**data.model_dump()))
    db.commit()
    return {"ok": True}
