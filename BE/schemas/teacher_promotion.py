from datetime import datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field, field_validator


class TeacherPromotionSubjectIn(BaseModel):
    subject_id: int
    offering_id: int | None = None


class TeacherPromotionCreate(BaseModel):
    subjects: list[TeacherPromotionSubjectIn] = Field(min_length=1, max_length=20)
    institutional_email: str | None = Field(default=None, max_length=255)
    note: str | None = Field(default=None, max_length=2000)

    @field_validator("institutional_email")
    @classmethod
    def _clean_email(cls, value: str | None) -> str | None:
        if value is None:
            return None
        value = value.strip().lower()
        if not value:
            return None
        if "@" not in value or " " in value or value.startswith("@") or value.endswith("@"):
            raise ValueError("Email istituzionale non valida.")
        return value

    @field_validator("note")
    @classmethod
    def _clean_note(cls, value: str | None) -> str | None:
        if value is None:
            return None
        value = value.strip()
        return value or None


class TeacherPromotionDecision(BaseModel):
    status: Literal["approved", "rejected"]
    note: str | None = Field(default=None, max_length=2000)


class TeacherPromotionSubjectOut(BaseModel):
    subject_id: int
    offering_id: int | None = None
    subject_name: str
    course: str | None = None
    department: str | None = None
    university: str | None = None
    study_year: int | None = None


class TeacherPromotionResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    user_id: int
    status: str
    institutional_email: str | None = None
    note: str | None = None
    subjects: list[TeacherPromotionSubjectOut] = []
    decision_note: str | None = None
    decided_at: datetime | None = None
    created_at: datetime | None = None
    # Solo nelle risposte admin.
    user_name: str | None = None
    user_email: str | None = None
