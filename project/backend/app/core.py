import os, datetime as dt
import bcrypt, jwt
from dotenv import load_dotenv
from fastapi import Depends, HTTPException
from fastapi.security import HTTPBearer
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker, DeclarativeBase, Session

load_dotenv()
# A local-only fallback lets the API boot before deployment secrets are configured.
SECRET = os.getenv("SECRET_KEY", "local-development-secret-change-before-deploy")
engine = create_engine(os.getenv("DATABASE_URL", "sqlite:///./rapporti.db"))
SessionLocal = sessionmaker(engine)

class Base(DeclarativeBase):
    pass

def get_db():
    with SessionLocal() as db:
        yield db

def hash_password(p: str) -> str:
    return bcrypt.hashpw(p.encode(), bcrypt.gensalt()).decode()

def check_password(p: str, h: str) -> bool:
    return bcrypt.checkpw(p.encode(), h.encode())

def create_token(user_id: int) -> str:
    exp = dt.datetime.now(dt.timezone.utc) + dt.timedelta(hours=12)
    return jwt.encode({"sub": str(user_id), "exp": exp}, SECRET, algorithm="HS256")

def current_user(cred=Depends(HTTPBearer()), db: Session = Depends(get_db)):
    from .models import User
    try:
        uid = int(jwt.decode(cred.credentials, SECRET, algorithms=["HS256"])["sub"])
    except (jwt.PyJWTError, KeyError, ValueError):
        raise HTTPException(401, "Session invalide")
    user = db.get(User, uid)
    if not user:
        raise HTTPException(401, "Session invalide")
    return user
