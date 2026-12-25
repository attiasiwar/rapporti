"""Documents, échéances et circuit de relecture."""
from typing import Literal
from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session
from .core import get_db, current_user
from .main import project_of, chapter_of
from .models import Chunk, Version
from .supervision import Deadline, supervisor

router = APIRouter()

class Review(BaseModel):
    status: Literal["approved", "changes"]

@router.get("/projects/{pid}/documents")
def documents(pid: int, user=Depends(current_user), db: Session = Depends(get_db)):
    project_of(db, pid, user)
    count = {}
    for (name,) in db.query(Chunk.filename).filter_by(project_id=pid):
        count[name] = count.get(name, 0) + 1
    return [{"filename": n, "chunks": c} for n, c in sorted(count.items())]

@router.get("/projects/{pid}/deadlines")
def deadlines(pid: int, user=Depends(current_user), db: Session = Depends(get_db)):
    project_of(db, pid, user)
    return db.query(Deadline).filter_by(project_id=pid).order_by(Deadline.due).all()

@router.post("/chapters/{cid}/submit")
def submit(cid: int, user=Depends(current_user), db: Session = Depends(get_db)):
    ch = chapter_of(db, cid, user, owner=True)
    if not db.query(Version).filter_by(chapter_id=cid, accepted=True).first():
        raise HTTPException(400, "Acceptez d'abord une version")
    ch.status = "review"
    db.commit()
    return {"status": ch.status}

@router.post("/versions/{vid}/reject")
def reject_version(vid: int, user=Depends(current_user), db: Session = Depends(get_db)):
    version = db.get(Version, vid)
    if not version:
        raise HTTPException(404, "Version introuvable")
    chapter = chapter_of(db, version.chapter_id, user, owner=True)
    if version.accepted:
        raise HTTPException(409, "Cette version est déjà acceptée")
    latest = (db.query(Version).filter_by(chapter_id=chapter.id)
              .order_by(Version.id.desc()).first())
    if not latest or latest.id != version.id:
        raise HTTPException(409, "Seul le dernier résultat peut être refusé")
    chapter.status = "rejected"
    db.commit()
    return {"accepted": False, "status": chapter.status}

@router.post("/chapters/{cid}/review")
def review(cid: int, data: Review, me=Depends(supervisor), db: Session = Depends(get_db)):
    ch = chapter_of(db, cid, me)
    if ch.status != "review":
        raise HTTPException(409, "Ce chapitre n'est pas en révision")
    ch.status = data.status
    db.commit()
    return {"status": ch.status}

class Edit(BaseModel):
    content: str = Field(min_length=1, max_length=60000)

@router.post("/chapters/{cid}/versions", status_code=201)
def edit(cid: int, data: Edit, user=Depends(current_user), db: Session = Depends(get_db)):
    chapter = chapter_of(db, cid, user, owner=True)
    last = db.query(Version).filter_by(chapter_id=cid).order_by(Version.id.desc()).first()
    v = Version(chapter_id=cid, content=data.content, sources=last.sources if last else [])
    db.add(v)
    chapter.status = "pending"
    db.commit()
    db.refresh(v)
    return v
