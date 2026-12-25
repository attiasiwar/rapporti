"""Base de connaissances : extraction, découpage, embeddings, recherche."""
import io, math, re
from functools import lru_cache
from docx import Document
from pypdf import PdfReader
from .models import Chunk

TEXT_TYPES = (".txt", ".md", ".py", ".dart", ".ts", ".tsx", ".js", ".java", ".sql")

def extract_text(name: str, data: bytes) -> str:
    low = name.lower()
    if low.endswith(".pdf"):
        return "\n".join(p.extract_text() or "" for p in PdfReader(io.BytesIO(data)).pages)
    if low.endswith(".docx"):
        return "\n".join(p.text for p in Document(io.BytesIO(data)).paragraphs)
    if low.endswith(TEXT_TYPES):
        return data.decode("utf-8", errors="ignore")
    raise ValueError("Format non pris en charge")

def split(text: str, size=500, overlap=100) -> list[str]:
    text = text.strip()
    return [text[i:i + size] for i in range(0, len(text), size - overlap)]

@lru_cache
def model():
    from fastembed import TextEmbedding
    return TextEmbedding("sentence-transformers/paraphrase-multilingual-MiniLM-L12-v2")

def embed(texts: list[str]) -> list[list[float]]:
    return [v.tolist() for v in model().embed(texts)]

def cosine(a, b):
    norm = math.sqrt(sum(x * x for x in a)) * math.sqrt(sum(x * x for x in b))
    return sum(x * y for x, y in zip(a, b)) / norm if norm else 0

def search(db, project_id: int, query: str, k=6) -> list[Chunk]:
    chunks = db.query(Chunk).filter_by(project_id=project_id).all()
    if not chunks:
        return []
    q = embed([query])[0]
    return sorted(chunks, key=lambda c: cosine(q, c.vector), reverse=True)[:k]

def cited_ids(text: str) -> set[int]:
    """Identifiants cités entre crochets : [S12] ou [S12, S13]."""
    blocks = " ".join(re.findall(r"\[([^\]]*)\]", text))
    return {int(n) for n in re.findall(r"\bS(\d+)", blocks)}