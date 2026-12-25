import os, re
from fastapi import FastAPI, Depends, HTTPException, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from sqlalchemy.orm import Session
from . import ai, rag
from .core import Base, engine, get_db, current_user, hash_password, check_password, create_token
from .models import *
from .schemas import *

Base.metadata.create_all(engine)
app = FastAPI(title="Rapporti API")
app.add_middleware(CORSMiddleware, allow_origins=os.getenv("CORS_ORIGINS", "http://localhost:3000").split(","),
                   allow_methods=["*"], allow_headers=["*"])

def project_of(db, pid, user, owner=False) -> Project:
    p = db.get(Project, pid)
    allowed = [p.student_id] if p and owner else [p.student_id, p.supervisor_id] if p else []
    if user.id not in allowed:
        raise HTTPException(404, "Projet introuvable")
    return p

def chapter_of(db, cid, user, owner=False) -> Chapter:
    ch = db.get(Chapter, cid)
    if not ch:
        raise HTTPException(404, "Chapitre introuvable")
    project_of(db, ch.project_id, user, owner)
    return ch

def save(db, obj):
    db.add(obj); db.commit(); db.refresh(obj)
    return obj

@app.post("/auth/register", status_code=201)
def register(data: Register, db: Session = Depends(get_db)):
    if db.query(User).filter_by(email=data.email.lower()).first():
        raise HTTPException(409, "E-mail déjà utilisé")
    u = save(db, User(name=data.name, email=data.email.lower(), role=data.role,
                      password=hash_password(data.password)))
    return {"token": create_token(u.id), "role": u.role}

@app.post("/auth/login")
def login(data: Login, db: Session = Depends(get_db)):
    u = db.query(User).filter_by(email=data.email.lower()).first()
    if not u or not check_password(data.password, u.password):
        raise HTTPException(401, "Identifiants incorrects")
    return {"token": create_token(u.id), "role": u.role}

@app.post("/projects", status_code=201)
def create_project(data: Title, user=Depends(current_user), db: Session = Depends(get_db)):
    if user.role != "student":
        raise HTTPException(403, "Réservé aux étudiants")
    return save(db, Project(title=data.title, student_id=user.id))

@app.get("/projects")
def projects(user=Depends(current_user), db: Session = Depends(get_db)):
    return db.query(Project).filter((Project.student_id == user.id) | (Project.supervisor_id == user.id)).all()

@app.put("/projects/{pid}/supervisor")
def set_supervisor(pid: int, data: Supervisor, user=Depends(current_user), db: Session = Depends(get_db)):
    p = project_of(db, pid, user, owner=True)
    s = db.query(User).filter_by(email=data.email.lower(), role="supervisor").first()
    if not s:
        raise HTTPException(404, "Encadrant introuvable")
    p.supervisor_id = s.id
    return save(db, p)

@app.post("/projects/{pid}/documents", status_code=201)
def upload(pid: int, file: UploadFile, user=Depends(current_user), db: Session = Depends(get_db)):
    project_of(db, pid, user, owner=True)
    data = file.file.read(10_000_001)
    if len(data) > 10_000_000:
        raise HTTPException(413, "Fichier supérieur à 10 Mo")
    try:
        parts = rag.split(rag.extract_text(file.filename, data))
    except Exception:
        raise HTTPException(400, "Fichier illisible ou format non pris en charge")
    if not parts:
        raise HTTPException(400, "Aucun texte trouvé")
    for text, vec in zip(parts, rag.embed(parts)):
        db.add(Chunk(project_id=pid, filename=file.filename, content=text, vector=vec))
    db.commit()
    return {"filename": file.filename, "chunks": len(parts)}

@app.post("/projects/{pid}/chapters/generate", status_code=201)
def generate(pid: int, data: Generate, user=Depends(current_user), db: Session = Depends(get_db)):
    p = project_of(db, pid, user, owner=True)
    chunks = rag.search(db, pid, f"{p.title} {data.title} {data.instructions}")
    if not chunks:
        raise HTTPException(400, "Importez d'abord des documents")
    text = ai.write_chapter(data.title, data.instructions, chunks)
    cited = {int(n) for n in re.findall(r"S(\d+)", text)}
    sources = [{"id": f"S{c.id}", "file": c.filename, "excerpt": c.content} for c in chunks if c.id in cited]
    ch = save(db, Chapter(project_id=pid, title=data.title))
    v = save(db, Version(chapter_id=ch.id, content=text, sources=sources))
    return {"chapter_id": ch.id, "proposal": v}

@app.get("/projects/{pid}/chapters")
def chapters(pid: int, user=Depends(current_user), db: Session = Depends(get_db)):
    project_of(db, pid, user)
    return db.query(Chapter).filter_by(project_id=pid).all()

@app.get("/chapters/{cid}/versions")
def versions(cid: int, user=Depends(current_user), db: Session = Depends(get_db)):
    chapter_of(db, cid, user)
    return db.query(Version).filter_by(chapter_id=cid).order_by(Version.id.desc()).all()

@app.post("/versions/{vid}/ai", status_code=201)
def ai_action(vid: int, data: Action, user=Depends(current_user), db: Session = Depends(get_db)):
    v = db.get(Version, vid)
    if not v:
        raise HTTPException(404, "Version introuvable")
    chapter_of(db, v.chapter_id, user, owner=True)
    return save(db, Version(chapter_id=v.chapter_id, content=ai.revise(data.action, v.content), sources=v.sources))

@app.post("/versions/{vid}/accept")
def accept(vid: int, user=Depends(current_user), db: Session = Depends(get_db)):
    v = db.get(Version, vid)
    if not v:
        raise HTTPException(404, "Version introuvable")
    ch = chapter_of(db, v.chapter_id, user, owner=True)
    v.accepted, ch.status = True, "validated"
    return save(db, v)

@app.post("/chapters/{cid}/comments", status_code=201)
def add_comment(cid: int, data: CommentIn, user=Depends(current_user), db: Session = Depends(get_db)):
    chapter_of(db, cid, user)
    return save(db, Comment(chapter_id=cid, author_id=user.id, text=data.text))

@app.get("/chapters/{cid}/comments")
def comments(cid: int, user=Depends(current_user), db: Session = Depends(get_db)):
    chapter_of(db, cid, user)
    return db.query(Comment).filter_by(chapter_id=cid).all()

from .supervision import router as supervision_router
app.include_router(supervision_router)
Base.metadata.create_all(engine)  # tables de supervision

from .assistant import router as assistant_router
app.include_router(assistant_router)
