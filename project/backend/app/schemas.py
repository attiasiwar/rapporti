from typing import Literal
from pydantic import BaseModel, EmailStr, Field

class Register(BaseModel):
    name: str = Field(min_length=2)
    email: EmailStr
    password: str = Field(min_length=8, max_length=72)
    role: Literal["student", "supervisor"]

class Login(BaseModel):
    email: EmailStr
    password: str = Field(max_length=72)

class Title(BaseModel):
    title: str = Field(min_length=3, max_length=200)

class Supervisor(BaseModel):
    email: EmailStr

class Generate(BaseModel):
    title: str = Field(min_length=3, max_length=200)
    instructions: str = Field("", max_length=2000)

class Action(BaseModel):
    action: Literal["rewrite", "summarize", "expand", "correct"]

class CommentIn(BaseModel):
    text: str = Field(min_length=1, max_length=4000)
