from datetime import datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field


class NoticeSourceIn(BaseModel):
    kind: Literal["ateneo", "corso", "docente"]
    university: str = Field(default="Università di Catania", min_length=2, max_length=255)
    department: str | None = Field(default=None, max_length=64)
    department_name: str | None = Field(default=None, max_length=255)
    course: str | None = Field(default=None, max_length=32)
    course_name: str | None = Field(default=None, max_length=255)
    listing_url: str = Field(min_length=10, max_length=2048)
    is_active: bool = True


class NoticeSourceUpdate(BaseModel):
    department_name: str | None = Field(default=None, max_length=255)
    course_name: str | None = Field(default=None, max_length=255)
    is_active: bool | None = None


class NoticeSourceResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    kind: str
    university: str
    department: str | None = None
    department_name: str | None = None
    course: str | None = None
    course_name: str | None = None
    listing_url: str
    is_active: bool
    created_at: datetime | None = None
    updated_at: datetime | None = None
