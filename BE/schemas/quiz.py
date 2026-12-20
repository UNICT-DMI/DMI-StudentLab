from pydantic import BaseModel, Field


class QuizFilterRequest(BaseModel):
    department: str
    course: str
    subject: str

    arguments: list[str] = Field(default_factory=list)
    question_ids: list[str] = Field(default_factory=list, max_length=30)

    all_arguments: bool = False

    number_of_questions: int | None = None

    time_limit_seconds: int | None = None


class AnswerRequest(BaseModel):
    id_question: str
    id_choice: str

    department: str
    course: str
    subject: str

    # sessione firmata data da /shuffle_filter (ospiti) e tempo di risposta
    quiz_session: str | None = None
    response_time_seconds: int | None = None


class QuestionCountRequest(BaseModel):
    department: str
    course: str
    subject: str

    arguments: list[str] = Field(default_factory=list)

    all_arguments: bool = False


class SubjectRequest(BaseModel):
    department: str
    course: str


class ArgumentsRequest(BaseModel):
    department: str
    course: str
    subject: str
