import os
from fastapi import FastAPI, Depends, HTTPException, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from sqlalchemy.orm import Session
from . import ai, rag
from .core import Base, engine, get_db, current_user, hash_password, check_password, create_token
from .models import *
from .schemas import *
from .formatting import chapter_title

Base.metadata.create_all(engine)
app = FastAPI(title="Rapporti API")
app.add_middleware(
    CORSMiddleware,
    allow_origins=[o.strip() for o in os.getenv(
        "CORS_ORIGINS",
        "http://localhost:3000,http://localhost:8080,http://127.0.0.1:8080,http://localhost:8081,http://127.0.0.1:8081,http://localhost:8082,http://127.0.0.1:8082,http://localhost:8083,http://127.0.0.1:8083,http://localhost:8084,http://127.0.0.1:8084",
    ).split(",") if o.strip()],
    allow_origin_regex=r"^https?://(localhost|127\.0\.0\.1|192\.168\.\d+\.\d+|10\.\d+\.\d+\.\d+|172\.(1[6-9]|2\d|3[01])\.\d+\.\d+)(:\d+)?$",
    allow_methods=["*"],
    allow_headers=["*"],
)

@app.get("/")
@app.get("/health")
def health():
    return {"status": "ok"}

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
    return {"token": create_token(u.id), "role": u.role, "name": u.name}

@app.post("/auth/login")
def login(data: Login, db: Session = Depends(get_db)):
    u = db.query(User).filter_by(email=data.email.lower()).first()
    if not u or not check_password(data.password, u.password):
        raise HTTPException(401, "Identifiants incorrects")
    return {"token": create_token(u.id), "role": u.role, "name": u.name}

@app.post("/projects", status_code=201)
def create_project(data: Title, user=Depends(current_user), db: Session = Depends(get_db)):
    if user.role != "student":
        raise HTTPException(403, "Réservé aux étudiants")
    from .supervision import Group, Member
    supervisor_ids = [
        sid
        for (sid,) in (
            db.query(Group.supervisor_id)
            .join(Member, Member.group_id == Group.id)
            .filter(Member.student_id == user.id)
            .distinct()
            .all()
        )
    ]
    sup_id = supervisor_ids[0] if len(supervisor_ids) == 1 else None
    return save(db, Project(title=data.title, student_id=user.id, supervisor_id=sup_id))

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
    vectors = rag.embed(parts)
    # un nouvel import du même fichier remplace l'ancien
    db.query(Chunk).filter_by(project_id=pid, filename=file.filename).delete()
    for text, vec in zip(parts, vectors):
        db.add(Chunk(project_id=pid, filename=file.filename, content=text, vector=vec))
    db.commit()
    return {"filename": file.filename, "chunks": len(parts)}

@app.post("/projects/{pid}/chapters/generate", status_code=201)
def generate(pid: int, data: Generate, user=Depends(current_user), db: Session = Depends(get_db)):
    p = project_of(db, pid, user, owner=True)
    chunks = rag.search(db, pid, f"{p.title} {data.title} {data.instructions}", k=15)
    if not chunks:
        raise HTTPException(400, "Importez d'abord des documents")
    text = ai.write_chapter(data.title, data.instructions, chunks)
    cited = rag.cited_ids(text)
    sources = [{"id": f"S{c.id}", "file": c.filename, "excerpt": c.content} for c in chunks if c.id in cited]
    ch = save(db, Chapter(project_id=pid, title=data.title))
    v = save(db, Version(chapter_id=ch.id, content=text, sources=sources))
    return {"chapter_id": ch.id, "proposal": v}

@app.get("/projects/{pid}/chapters")
def chapters(pid: int, user=Depends(current_user), db: Session = Depends(get_db)):
    project_of(db, pid, user)
    rows = db.query(Chapter).filter_by(project_id=pid).order_by(Chapter.id).all()
    return [{"id": c.id, "project_id": c.project_id, "title": chapter_title(c.title), "status": c.status}
            for c in rows]

@app.get("/chapters/{cid}/versions")
def versions(cid: int, user=Depends(current_user), db: Session = Depends(get_db)):
    chapter_of(db, cid, user)
    return db.query(Version).filter_by(chapter_id=cid).order_by(Version.id.desc()).all()

@app.post("/versions/{vid}/ai", status_code=201)
def ai_action(vid: int, data: Action, user=Depends(current_user), db: Session = Depends(get_db)):
    v = db.get(Version, vid)
    if not v:
        raise HTTPException(404, "Version introuvable")
    chapter = chapter_of(db, v.chapter_id, user, owner=True)
    chapter.status = "pending"
    return save(db, Version(chapter_id=v.chapter_id, content=ai.revise(data.action, v.content), sources=v.sources))

@app.post("/versions/{vid}/accept")
def accept(vid: int, user=Depends(current_user), db: Session = Depends(get_db)):
    v = db.get(Version, vid)
    if not v:
        raise HTTPException(404, "Version introuvable")
    ch = chapter_of(db, v.chapter_id, user, owner=True)
    db.query(Version).filter_by(chapter_id=ch.id).update({"accepted": False})
    v.accepted, ch.status = True, "approved"
    return save(db, v)

@app.post("/chapters/{cid}/comments", status_code=201)
def add_comment(cid: int, data: CommentIn, user=Depends(current_user), db: Session = Depends(get_db)):
    chapter_of(db, cid, user)
    return save(db, Comment(chapter_id=cid, author_id=user.id, text=data.text))

@app.get("/chapters/{cid}/comments")
def comments(cid: int, user=Depends(current_user), db: Session = Depends(get_db)):
    chapter_of(db, cid, user)
    rows = db.query(Comment).filter_by(chapter_id=cid).order_by(Comment.id).all()
    return [{"id": c.id, "chapter_id": c.chapter_id, "author_id": c.author_id,
             "author": db.get(User, c.author_id).name, "text": c.text,
             "created_at": c.created_at} for c in rows]

from .supervision import router as supervision_router
app.include_router(supervision_router)
Base.metadata.create_all(engine)  # tables de supervision

from .assistant import router as assistant_router
app.include_router(assistant_router)

from .features import router as features_router
app.include_router(features_router)

from .workflow import router as workflow_router
app.include_router(workflow_router)
