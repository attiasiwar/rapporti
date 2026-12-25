"""Teste la connexion et crée les tables : python check_db.py"""
from sqlalchemy import inspect
from app.core import engine
import app.main  # noqa: F401 (crée toutes les tables)

print("Connexion OK :", engine.dialect.name)
print("Tables :", ", ".join(inspect(engine).get_table_names()))
