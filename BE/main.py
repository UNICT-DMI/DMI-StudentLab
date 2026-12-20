from datetime import (
    datetime,
    timezone,
)

from routes.developer_architecture import (
    router as developer_architecture_router,
)
from routes.dmi_external_notice import router as dmi_external_notice_router
from routes.contact import router as contact_router
from routes.institutional_tutors import router as institutional_tutors_router
from routes.student_verifications import router as student_verifications_router

from fastapi import (
    Depends,
    FastAPI,
    HTTPException,
    Request,
)

from fastapi.middleware.cors import (
    CORSMiddleware,
)

from sqlalchemy import func

from sqlalchemy.exc import (
    IntegrityError,
)

from sqlalchemy.orm import (
    Session,
)

from core.config import (
    settings,
)

from core.database import (
    get_db,
)

from core.security import (
    get_admin_user,
    get_current_user,
    get_creator_user,
    get_optional_current_user,
    get_verified_teacher,
    get_verified_teacher_user,
)

from models.user import (
    User,
    UserAcademicPath,
)

from models.user_policy_acceptance import (
    UserPolicyAcceptance,
)

from models.subject import (
    Subject,
    UserSubject,
)

from models.teacher_material import (
    TeacherMaterial,
)

from models.teacher_assignment import (
    TeacherAssignment,
)

from models.material import (
    GroupMaterial,
)

from models.account_deletion_request import (
    AccountDeletionRequest,
)

from models.group_content_report import (
    GroupContentReport,
)

from models.group_ownership_transfer import (
    GroupOwnershipTransfer,
)

from models.group_report import (
    GroupReport,
)

from models.notification import (
    Notification,
)

from models.personal_material import PersonalSyncedMaterial
from models.material_share import MaterialShare
from models.teacher_material_request import TeacherMaterialRequest

from models.profile_error_report import (
    ProfileErrorReport,
)

from models.user_report import (
    UserReport,
)

from models.material_publication_request import (
    MaterialPublicationRequest,
)

from models.public_material import (
    PublicMaterial,
)

from models.group_news import (
    GroupNews,
)

from models.group_news_report import (
    GroupNewsReport,
)

from models.user_block import (
    UserBlock,
)

from models.quiz_assignment import (
    QuizAssignment,
    QuizAssignmentRecipient,
)

from models.quiz_attempt import (
    QuizAttempt,
    QuizAttemptAnswer,
)

from models.device_session import (
    DeviceSession,
)

from models.study_plan import (
    StudyPlanContribution,
    StudyPlanItem,
    StudyPlanProgress,
)

from schemas.app_config import (
    AppConfigResponse,
)

from schemas.quiz import (
    AnswerRequest,
    ArgumentsRequest,
    QuizFilterRequest,
    QuestionCountRequest,
    SubjectRequest,
)

from schemas.user import (
    AcademicPathVerificationUpdate,
    PublicUserAcademicPathResponse,
    PublicUserResponse,
    TeacherVerificationUpdate,
    UserAcademicPathCreate,
    UserAcademicPathResponse,
    UserAcademicPathUpdate,
    UserAdminStatusUpdate,
    UserResponse,
    UserUpdate,
)

from schemas.auth import (
    EmailVerificationRequest,
    EmailVerificationResendRequest,
    EmailVerificationResendResponse,
    LoginRequest,
    LoginResponse,
    RegisterRequest,
    RegistrationResponse,
    TokenResponse,
)

from schemas.subject import (
    SubjectCreate,
    SubjectResponse,
    UserSubjectCreate,
)

from schemas.group import (
    AddGroupMemberRequest,
    ChangeGroupMemberRoleRequest,
    GroupCreate,
    GroupDetailResponse,
    GroupJoinRequestCreate,
    GroupJoinRequestResponse,
    GroupMemberResponse,
    GroupResponse,
    GroupUpdate,
    JoinGroupResponse,
    PublicGroupDetailResponse,
    PublicGroupMemberResponse,
    PublicGroupResponse,
)

from schemas.material import (
    GroupMaterialCompleteRequest,
    GroupMaterialResponse,
    GroupMaterialUploadRequest,
    GroupMaterialUploadResponse,
    GroupMaterialVerifyRequest,
    GroupMaterialVerifyResponse,
)

from schemas.review import (
    AdminReviewsResponse,
    ReviewCreate,
    ReviewModerationUpdate,
    ReviewResponse,
    ReviewUpdate,
    UserReviewsResponse,
)

from schemas.teacher_material import (
    TeacherMaterialCompleteRequest,
    TeacherMaterialResponse,
    TeacherMaterialUpdate,
    TeacherMaterialUploadRequest,
    TeacherMaterialUploadResponse,
    TeacherMaterialVerifyRequest,
    TeacherMaterialVerifyResponse,
)

from services.app_config import (
    get_app_config,
)

from services.private_blob import (
    private_blob_response,
    verify_private_blob,
)

from services.auth import (
    authenticate_user,
    begin_email_verification,
    create_access_token,
    get_email_verification_expires_in,
    hash_password,
    resend_email_verification,
    verify_password,
    verify_user_email,
)

from services.registration import (
    validate_policy_acceptance,
    validate_registration_age,
)

from services.quiz_service import (
    available_quiz_paths,
    arguments,
    question_count,
    quiz_availability,
    shuffle_filter,
    subjects,
    validate_answer,
)

from services.user import (
    add_subject_to_user,
    create_academic_path,
    get_academic_path_by_id,
    get_available_user_academic_paths,
    get_available_user_by_id,
    get_available_users,
    get_pending_academic_path_verifications,
    get_user_academic_paths,
    get_user_by_email,
    get_user_by_id,
    get_user_subject,
    get_users,
    reject_academic_path,
    reject_teacher,
    remove_academic_path,
    remove_subject_from_user,
    set_current_academic_path,
    set_primary_academic_path,
    set_user_active_status,
    update_academic_path,
    update_user,
    verify_academic_path,
    verify_teacher,
)

from services.subject import (
    create_subject,
    get_existing_subject,
    get_subject_by_id,
    get_subjects_by_course,
)

from services.group import (
    accept_group_join_request,
    add_group_member,
    create_group,
    create_group_join_request,
    delete_group,
    get_available_group_members,
    get_available_public_group_members,
    get_group_by_id,
    get_group_join_request,
    get_group_join_request_by_id,
    get_group_join_requests,
    get_group_member,
    get_group_members,
    get_groups,
    get_groups_by_user,
    get_public_group_by_id,
    get_public_groups,
    is_group_public,
    reject_group_join_request,
    remove_group_member,
    update_group,
    update_group_member_role,
)

from services.material import (
    create_group_material_record,
    delete_group_material,
    get_group_material_by_id,
    get_group_materials,
    get_public_group_material_by_id,
    get_public_group_materials,
    is_material_from_public_group,
    prepare_group_material_upload,
    validate_group_material_completion,
    verify_group_material_upload,
)

from services.review import (
    create_review,
    delete_review,
    get_review_between_users,
    moderate_review,
    restore_hidden_review,
    serialize_admin_reviews,
    serialize_public_user_reviews,
    serialize_review,
    update_review,
)

from services.teacher_material import (
    create_teacher_material,
    delete_teacher_material,
    get_student_teacher_materials,
    get_teacher_material_by_id,
    get_teacher_materials,
    prepare_teacher_material_upload,
    require_teacher_subject,
    update_teacher_material,
    validate_teacher_material_completion,
    verify_teacher_material_upload,
)

from services.teacher_material_assignment import (
    can_user_access_teacher_material,
    get_accessible_teacher_materials_for_user,
)

from routes.account_security import (
    router as account_security_router,
)

from routes.teacher_assignment import (
    router as teacher_assignment_router,
)

from routes.questions import (
    router as questions_router,
)

from routes.question_attachment import (
    router as question_attachment_router,
)

from routes.question_moderation import (
    router as question_moderation_router,
)

from routes.quiz_attempts import (
    router as quiz_attempts_router,
)

from routes.quiz_statistics import (
    router as quiz_statistics_router,
)

from routes.quiz_assignments import (
    router as quiz_assignments_router,
)

from routes.user_report import (
    router as user_report_router,
)

from routes.profile_error_report import (
    router as profile_error_report_router,
)

from routes.account_deletion_request import (
    router as account_deletion_request_router,
)

from routes.group_ownership_transfer import (
    router as group_ownership_transfer_router,
)

from routes.notification import (
    router as notification_router,
)

from routes.group_report import (
    router as group_report_router,
)

from routes.group_content_report import (
    router as group_content_report_router,
)

from routes.material_publication_request import (
    router as material_publication_request_router,
)

from routes.public_material import (
    router as public_material_router,
)

from routes.teacher_material_assignment import (
    router as teacher_material_assignment_router,
)

from routes.material_sync import (
    router as material_sync_router,
)

from routes.personal_material import router as personal_material_router
from routes.material_share import router as material_share_router
from routes.student_material_request import router as student_material_request_router
from routes.teacher_material_request import router as teacher_material_request_router
from routes.material_lifecycle import router as material_lifecycle_router

from routes.material_path_suggestions import router as material_path_suggestions_router
from routes.material_course_proposals import router as material_course_proposals_router
from routes.material_drive_retry import router as material_drive_retry_router

from routes.admin_material_storage import (
    router as admin_material_storage_router,
)

from routes.support_session import (
    router as support_session_router,
)

from routes.group_news import (
    router as group_news_router,
)

from routes.group_news_report import (
    router as group_news_report_router,
)

from routes.user_block import (
    router as user_block_router,
)

from routes.public_news import (
    router as public_news_router,
)

from routes.public_news_report import (
    router as public_news_report_router,
)

from routes.news import (
    router as news_router,
)

from routes.user_public_key import (
    router as user_public_key_router,
)

from routes.study_plan import (
    router as study_plan_router,
)

from routes.news_report import (
    router as news_report_router,
)


from routes.academic_catalog import router as academic_catalog_router
from services.academic_catalog import classify_path, course_options

app = FastAPI()
app.include_router(academic_catalog_router)


app.include_router(
    account_security_router,
)

app.include_router(
    teacher_assignment_router,
)

app.include_router(
    questions_router,
)

app.include_router(
    question_attachment_router,
)

app.include_router(
    question_moderation_router,
)

app.include_router(
    quiz_attempts_router,
)

app.include_router(
    quiz_statistics_router,
)

app.include_router(
    quiz_assignments_router,
)

app.include_router(
    user_report_router,
)

app.include_router(
    profile_error_report_router,
)

app.include_router(
    account_deletion_request_router,
)

app.include_router(
    group_ownership_transfer_router,
)

app.include_router(
    notification_router,
)

app.include_router(
    group_report_router,
)

app.include_router(
    group_content_report_router,
)

app.include_router(
    material_publication_request_router,
)

app.include_router(
    public_material_router,
)

app.include_router(
    teacher_material_assignment_router,
)

app.include_router(
    material_sync_router,
)

app.include_router(material_path_suggestions_router)
app.include_router(material_course_proposals_router)
app.include_router(material_drive_retry_router)
app.include_router(personal_material_router)
app.include_router(material_share_router)
app.include_router(student_material_request_router)
app.include_router(teacher_material_request_router)
app.include_router(material_lifecycle_router)

app.include_router(
    admin_material_storage_router,
)

app.include_router(
    support_session_router,
)

app.include_router(
    group_news_router,
)

app.include_router(
    group_news_report_router,
)

app.include_router(
    user_block_router,
)

app.include_router(
    public_news_router,
)
app.include_router(dmi_external_notice_router)
app.include_router(contact_router)
app.include_router(institutional_tutors_router)
app.include_router(student_verifications_router)

app.include_router(
    public_news_report_router,
)

app.include_router(
    news_router,
)

app.include_router(
    user_public_key_router,
)

app.include_router(
    study_plan_router,
)

app.include_router(
    news_report_router,
)

app.include_router(
    developer_architecture_router,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=[
        "https://studentlab.net",
        "https://www.studentlab.net",
        "https://studentlab-487da.web.app",
        "https://studentlab-487da.firebaseapp.com",
        "https://dmi-student-lab.vercel.app",
    ],
    allow_origin_regex=(
        r"^https://dmi-student-lab(?:-[a-zA-Z0-9-]+)*\.vercel\.app$"
        r"|^http://localhost(?::\d+)?$"
        r"|^http://127\.0\.0\.1(?::\d+)?$"
    ),
    allow_credentials=True,
    allow_methods=[
        "*",
    ],
    allow_headers=[
        "*",
    ],
)

def require_group_member(
    db: Session,
    group_id: int,
    user_id: int,
):
    member = get_group_member(
        db,
        group_id,
        user_id,
    )

    if member is None:
        raise HTTPException(
            status_code=403,
            detail="L'utente non appartiene al gruppo.",
        )

    return member


def require_group_manager(
    db: Session,
    group_id: int,
    user_id: int,
):
    member = require_group_member(
        db,
        group_id,
        user_id,
    )

    if member.role not in [
        "owner",
        "admin",
    ]:
        raise HTTPException(
            status_code=403,
            detail="Permessi insufficienti.",
        )

    return member


def require_academic_path_owner(
    academic_path: UserAcademicPath,
    current_user: User,
):
    if (
        academic_path.user_id !=
        current_user.id
    ):
        raise HTTPException(
            status_code=403,
            detail="Non puoi modificare questo percorso accademico.",
        )



@app.get(
    "/",
)
async def root():
    return {
        "status":
            "Server attivo.",
    }


@app.post(
    "/shuffle_filter",
)
def api_shuffle_filter(
    request: QuizFilterRequest,
    current_user: User | None = Depends(get_optional_current_user),
):
    # Domande scelte una per una (Ripasso) solo per chi ha l'accesso: un ospite riceve domande a caso.
    question_ids = request.question_ids if current_user is not None else None
    selected_arguments = (
        []
        if request.all_arguments or question_ids
        else request.arguments
    )

    questions = shuffle_filter(
        department=request.department,
        course=request.course,
        subject=request.subject,
        selected_arguments=selected_arguments,
        number_of_questions=request.number_of_questions,
        question_ids=question_ids,
    )
    # Mai le soluzioni all'app prima di rispondere: arrivano da /validate_answer, una volta per domanda.
    from services.answer_guard import issue_session, public_question
    token = issue_session([str(q.get("id_question")) for q in questions if isinstance(q, dict)],
                          request.department, request.course, request.subject)
    return [{**public_question(q), "quiz_session": token} for q in questions if isinstance(q, dict)]


@app.post(
    "/validate_answer",
)
def api_validate_answer(
    request: AnswerRequest,
    http_request: Request,
    current_user: User | None = Depends(get_optional_current_user),
    db: Session = Depends(get_db),
):
    # Ogni domanda si verifica una volta sola: vale la prima risposta (services/answer_guard.py).
    from services import answer_guard as guard

    def check(choice: str):
        return validate_answer(
            id_question=request.id_question,
            id_choice=choice,
            department=request.department,
            course=request.course,
            subject=request.subject,
        )

    try:
        if current_user is not None:
            attempt = guard.find_practice_attempt(db, current_user, request.department, request.course,
                                                  request.subject, request.id_question)
            if attempt is None:
                raise PermissionError("Avvia il quiz dall'app per verificare le risposte.")
            scope = f"a:{attempt.id}"
        else:
            scope = guard.guest_scope(db, request.quiz_session, request.department, request.course,
                                      request.subject, request.id_question,
                                      http_request.client.host if http_request.client else "")
    except PermissionError as exc:
        raise HTTPException(status_code=403, detail=str(exc))

    result = check(request.id_choice)

    if result is None:
        raise HTTPException(
            status_code=404,
            detail="Domanda o risposta non valida.",
        )

    if scope is not None:
        locked = guard.lock_answer(db, scope, request.id_question, request.id_choice,
                                   request.response_time_seconds)
        if locked and locked != request.id_choice:
            result = check(locked) or result

    return result


from pydantic import BaseModel as _BookBase, Field as _BookField


class BookRequest(_BookBase):
    id_question: str = _BookField(min_length=1, max_length=100)
    department: str = _BookField(min_length=1, max_length=100)
    course: str = _BookField(min_length=1, max_length=100)
    subject: str = _BookField(min_length=1, max_length=255)
    quiz_session: str | None = _BookField(default=None, max_length=4000)


@app.post(
    "/question_explanation",
)
def api_question_explanation(
    request: BookRequest,
):
    """Il libro del quiz da ospite: spiegazioni di una domanda della sessione (gli ospiti non prendono punti)."""
    from services.answer_guard import read_session
    from services.quiz_service import find_question
    data = read_session(request.quiz_session)
    same = data is not None and (
        data.get("d") == request.department.strip().lower()
        and data.get("c") == request.course.strip().lower()
        and data.get("s") == request.subject.strip().lower()
        and str(request.id_question) in {str(q) for q in data.get("q", [])}
    )
    if not same:
        raise HTTPException(status_code=403, detail="Questa domanda non fa parte del quiz.")
    question = find_question(
        id_question=request.id_question,
        department=request.department,
        course=request.course,
        subject=request.subject,
    )
    if question is None:
        raise HTTPException(status_code=404, detail="Domanda non trovata.")
    return {
        "question_id": str(request.id_question),
        "formal_explanation": question.get("formal_explanation") or question.get("explanation") or "",
        "informal_explanation": question.get("informal_explanation") or "",
        "counts_for_points": False,
    }


@app.post(
    "/arguments",
)
def api_arguments(
    request: ArgumentsRequest,
):
    return arguments(
        department=request.department,
        course=request.course,
        subject=request.subject,
    )


@app.post(
    "/question_count",
)
def api_question_count(
    request: QuestionCountRequest,
):
    selected_arguments = (
        []
        if request.all_arguments
        else request.arguments
    )

    count = question_count(
        department=request.department,
        course=request.course,
        subject=request.subject,
        selected_arguments=selected_arguments,
    )

    return {
        "count": count,
    }


@app.post(
    "/subjects",
)
def api_subjects(
    request: SubjectRequest,
):
    return subjects(
        department=request.department,
        course=request.course,
    )


@app.get('/quiz/available-paths')
def api_quiz_available_paths():
    """Catalogo dei soli percorsi che hanno quiz in question/*.json."""
    return available_quiz_paths()



@app.get(
    "/universities",
)
def api_universities(
    db: Session = Depends(
        get_db,
    ),
):
    rows = (
        db.query(
            Subject.university_code,
            Subject.university,
        )
        .filter(
            Subject.is_active.is_(
                True,
            ),
        )
        .distinct()
        .order_by(
            Subject.university.asc(),
        )
        .all()
    )

    universities = [
        {
            "code":
                code,
            "name":
                name,
        }
        for code, name in rows
    ]
    for option in course_options(db):
        if not any(u['code'] == option['university_code'] for u in universities):
            universities.append({'code': option['university_code'], 'name': option['university']})
    return universities


@app.get(
    "/universities/{university_code}/departments",
)
def api_departments(
    university_code: str,
    db: Session = Depends(
        get_db,
    ),
):
    rows = (
        db.query(
            Subject.department_code,
            Subject.department,
        )
        .filter(
            Subject.university_code ==
            university_code,
            Subject.is_active.is_(
                True,
            ),
        )
        .distinct()
        .order_by(
            Subject.department.asc(),
        )
        .all()
    )

    departments = [
        {
            "code":
                code,
            "name":
                name,
        }
        for code, name in rows
    ]
    for option in course_options(db):
        if option['university_code'].casefold() == university_code.casefold() and not any(
                d['code'] == option['department_code'] for d in departments):
            departments.append({'code': option['department_code'], 'name': option['department']})
    return departments


@app.get(
    "/universities/{university_code}/departments/{department_code}/courses",
)
def api_courses(
    university_code: str,
    department_code: str,
    db: Session = Depends(
        get_db,
    ),
):
    rows = (
        db.query(
            Subject.course_code,
            Subject.course,
            Subject.degree_type,
        )
        .filter(
            Subject.university_code ==
            university_code,
            Subject.department_code ==
            department_code,
            Subject.is_active.is_(
                True,
            ),
        )
        .distinct()
        .order_by(
            Subject.course.asc(),
        )
        .all()
    )

    courses = [
        {
            "code":
                code,
            "name":
                name,
            "degree_type":
                degree_type,
        }
        for (
            code,
            name,
            degree_type,
        ) in rows
    ]

    # I corsi magistrali restano selezionabili prima dell'importazione delle materie.
    if university_code.strip().upper() == "UNICT" and department_code.strip().upper() == "DMI":
        for code, name in (("LM-40", "Matematica magistrale (LM-40)"),
                           ("LM-18", "Informatica magistrale (LM-18)")):
            magistrale = next((item for item in courses
                               if str(item["code"]).strip().upper() == code), None)
            if magistrale is None:
                courses.append({"code": code, "name": name, "degree_type": code})
            else:
                magistrale["name"] = name
                magistrale["degree_type"] = code
    for option in course_options(db):
        if (option['university_code'].casefold() == university_code.casefold() and
                option['department_code'].casefold() == department_code.casefold() and
                not any(c['code'] == option['course_code'] for c in courses)):
            courses.append({'code': option['course_code'], 'name': option['course'],
                            'degree_type': option['degree_type']})
    # Il catalogo conserva i nomi storici delle materie. Mostra una sola voce
    # quando due nomi indicano il medesimo corso, senza cambiare il codice usato
    # per caricare le materie dal database.
    if university_code.strip().upper() == 'UNICT' and department_code.strip().upper() == 'DMI':
        from services.news_filter_scope import code as known_academic_code

        unique_courses = {}
        for item in courses:
            academic_code = (known_academic_code(str(item['code']), 'course') or
                             known_academic_code(str(item['name']), 'course'))
            key = academic_code or str(item['code']).strip().casefold()
            existing = unique_courses.get(key)
            if existing is None or (academic_code and
                                    str(item['code']).strip().upper() == academic_code and
                                    str(existing['code']).strip().upper() != academic_code):
                unique_courses[key] = item
        if 'L-31' in unique_courses:
            unique_courses['L-31'] = {**unique_courses['L-31'], 'name': 'Informatica (L-31)'}
        courses = list(unique_courses.values())
    return courses


@app.get(
    "/universities/{university_code}/departments/{department_code}/courses/{course_code}/subjects",
    response_model=list[
        SubjectResponse
    ],
)
def api_catalog_subjects(
    university_code: str,
    department_code: str,
    course_code: str,
    study_year: int | None = None,
    db: Session = Depends(
        get_db,
    ),
):
    normalized_university_code = university_code.strip().lower()
    normalized_department_code = department_code.strip().lower()
    normalized_course_code = course_code.strip().lower()

    query = (
        db.query(
            Subject,
        )
        .filter(
            func.lower(Subject.university_code) ==
            normalized_university_code,
            func.lower(Subject.department_code) ==
            normalized_department_code,
            func.lower(Subject.course_code) ==
            normalized_course_code,
            Subject.is_active.is_(
                True,
            ),
        )
    )

    if study_year is not None:
        query = query.filter(
            Subject.study_year ==
            study_year,
        )

    return (
        query
        .order_by(
            Subject.study_year.asc(),
            Subject.name.asc(),
        )
        .all()
    )


@app.get(
    "/users",
    response_model=list[
        PublicUserResponse
    ],
)
def api_users(
    db: Session = Depends(
        get_db,
    ),
    current_user: User | None = Depends(get_optional_current_user),
):
    # Chi ha fatto l'accesso vede tutti gli studenti e docenti attivi; i visitatori solo i «Disponibili».
    users = get_available_users(db, include_unavailable=current_user is not None)
    from services.community_visibility import add_labels
    add_labels(db, users)
    if current_user is None:
        return users
    from services.user_block import get_mutually_restricted_user_ids
    excluded = get_mutually_restricted_user_ids(db, current_user.id)
    return [user for user in users if user.id not in excluded]


@app.get(
    "/user/{user_id}",
    response_model=PublicUserResponse,
)
def api_user(
    user_id: int,
    db: Session = Depends(
        get_db,
    ),
    current_user: User | None = Depends(get_optional_current_user),
):
    if current_user is not None:
        from services.user_block import is_block_relationship_present
        if is_block_relationship_present(db, current_user.id, user_id):
            raise HTTPException(status_code=404, detail="Utente non trovato.")
    user = get_available_user_by_id(
        db,
        user_id,
        include_unavailable=current_user is not None,
    )

    if user is None:
        raise HTTPException(
            status_code=404,
            detail="Utente non trovato.",
        )

    from services.community_visibility import add_labels
    add_labels(db, [user])
    return user


@app.patch(
    "/update_user/{user_id}",
    response_model=UserResponse,
)
def api_update_user(
    user_id: int,
    request: UserUpdate,
    current_user: User = Depends(
        get_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    if (
        current_user.id !=
        user_id
    ):
        raise HTTPException(
            status_code=403,
            detail="Non puoi modificare questo utente.",
        )

    user = get_user_by_id(
        db,
        user_id,
    )

    if user is None:
        raise HTTPException(
            status_code=404,
            detail="Utente non trovato.",
        )

    if ((request.first_name is not None and request.first_name.strip() != user.first_name)
            or (request.last_name is not None and request.last_name.strip() != user.last_name)):
        from services.verification_lock import require_identifiers_editable, PENDING_MESSAGE
        try:
            require_identifiers_editable(db, user)
        except ValueError:
            raise HTTPException(status_code=409, detail=PENDING_MESSAGE)

    return update_user(
        db,
        user,
        request,
    )


@app.get(
    "/user/{user_id}/academic_paths",
    response_model=list[
        PublicUserAcademicPathResponse
    ],
)
def api_user_academic_paths(
    user_id: int,
    db: Session = Depends(
        get_db,
    ),
):
    academic_paths = (
        get_available_user_academic_paths(
            db,
            user_id,
        )
    )

    if academic_paths is None:
        raise HTTPException(
            status_code=404,
            detail="Utente non trovato.",
        )

    return academic_paths


@app.post(
    "/me/academic_paths",
    response_model=UserAcademicPathResponse,
)
def api_create_academic_path(
    request: UserAcademicPathCreate,
    current_user: User = Depends(
        get_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    existing_query = db.query(UserAcademicPath).filter(UserAcademicPath.user_id == current_user.id)
    if request.university_code and request.department_code and request.course_code:
        existing_query = existing_query.filter(
            UserAcademicPath.university_code == request.university_code,
            UserAcademicPath.department_code == request.department_code,
            UserAcademicPath.course_code == request.course_code)
    else:
        existing_query = existing_query.filter(
            func.lower(UserAcademicPath.university) == request.university.strip().lower(),
            func.lower(UserAcademicPath.department) == request.department.strip().lower(),
            func.lower(UserAcademicPath.course) == request.course.strip().lower())
    existing = existing_query.first()

    if existing is not None:
        raise HTTPException(
            status_code=409,
            detail="Percorso accademico già presente.",
        )

    try:
        created_path = create_academic_path(
            db,
            current_user,
            request,
        )
        classify_path(db, current_user, created_path)
        db.commit()
        return created_path

    except ValueError as exception:
        db.rollback()

        raise HTTPException(
            status_code=400,
            detail=str(
                exception,
            ),
        )

    except IntegrityError:
        db.rollback()

        raise HTTPException(
            status_code=409,
            detail="Impossibile aggiungere il percorso accademico.",
        )


@app.patch(
    "/me/academic_paths/{academic_path_id}",
    response_model=UserAcademicPathResponse,
)
def api_update_academic_path(
    academic_path_id: int,
    request: UserAcademicPathUpdate,
    current_user: User = Depends(
        get_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    academic_path = (
        get_academic_path_by_id(
            db,
            academic_path_id,
        )
    )

    if academic_path is None:
        raise HTTPException(
            status_code=404,
            detail="Percorso accademico non trovato.",
        )

    require_academic_path_owner(
        academic_path,
        current_user,
    )

    try:
        updated_path = update_academic_path(
            db,
            current_user,
            academic_path,
            request,
        )
        classify_path(db, current_user, updated_path)
        db.commit()
        return updated_path

    except ValueError as exception:
        db.rollback()

        raise HTTPException(
            status_code=400,
            detail=str(
                exception,
            ),
        )

    except IntegrityError:
        db.rollback()

        raise HTTPException(
            status_code=409,
            detail="Impossibile modificare il percorso accademico.",
        )


@app.post(
    "/me/academic_paths/{academic_path_id}/set_current",
    response_model=UserAcademicPathResponse,
)
def api_set_current_academic_path(
    academic_path_id: int,
    current_user: User = Depends(
        get_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    academic_path = (
        get_academic_path_by_id(
            db,
            academic_path_id,
        )
    )

    if academic_path is None:
        raise HTTPException(
            status_code=404,
            detail="Percorso accademico non trovato.",
        )

    require_academic_path_owner(
        academic_path,
        current_user,
    )

    try:
        return set_current_academic_path(
            db,
            current_user,
            academic_path,
        )

    except ValueError as exception:
        db.rollback()

        raise HTTPException(
            status_code=400,
            detail=str(
                exception,
            ),
        )

    except IntegrityError:
        db.rollback()

        raise HTTPException(
            status_code=409,
            detail="Impossibile impostare il percorso corrente.",
        )


@app.post(
    "/me/academic_paths/{academic_path_id}/set_primary",
    response_model=UserAcademicPathResponse,
)
def api_set_primary_academic_path(
    academic_path_id: int,
    current_user: User = Depends(
        get_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    academic_path = (
        get_academic_path_by_id(
            db,
            academic_path_id,
        )
    )

    if academic_path is None:
        raise HTTPException(
            status_code=404,
            detail="Percorso accademico non trovato.",
        )

    require_academic_path_owner(
        academic_path,
        current_user,
    )

    try:
        return set_primary_academic_path(
            db,
            current_user,
            academic_path,
        )

    except IntegrityError:
        db.rollback()

        raise HTTPException(
            status_code=409,
            detail="Impossibile impostare il percorso principale.",
        )


@app.delete(
    "/me/academic_paths/{academic_path_id}",
)
def api_remove_academic_path(
    academic_path_id: int,
    current_user: User = Depends(
        get_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    academic_path = (
        get_academic_path_by_id(
            db,
            academic_path_id,
        )
    )

    if academic_path is None:
        raise HTTPException(
            status_code=404,
            detail="Percorso accademico non trovato.",
        )

    require_academic_path_owner(
        academic_path,
        current_user,
    )

    try:
        remove_academic_path(
            db,
            current_user,
            academic_path,
        )

    except IntegrityError:
        db.rollback()

        raise HTTPException(
            status_code=409,
            detail="Impossibile rimuovere il percorso accademico.",
        )

    return {
        "success":
            True,
        "message":
            "Percorso accademico rimosso.",
    }


@app.get(
    "/admin/academic_paths/pending",
    response_model=list[
        UserAcademicPathResponse
    ],
)
def api_admin_pending_academic_paths(
    current_user: User = Depends(
        get_admin_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    return (
        get_pending_academic_path_verifications(
            db,
        )
    )


@app.patch(
    "/admin/academic_paths/{academic_path_id}/verification",
    response_model=UserAcademicPathResponse,
)
def api_admin_academic_path_verification(
    academic_path_id: int,
    request: AcademicPathVerificationUpdate,
    current_user: User = Depends(
        get_admin_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    academic_path = (
        get_academic_path_by_id(
            db,
            academic_path_id,
        )
    )

    if academic_path is None:
        raise HTTPException(
            status_code=404,
            detail="Percorso accademico non trovato.",
        )

    if (
        academic_path.status !=
        "graduated"
    ):
        raise HTTPException(
            status_code=400,
            detail="Il percorso non risulta completato con titolo conseguito.",
        )

    try:
        if (
            request.status ==
            "verified"
        ):
            return verify_academic_path(
                db,
                academic_path,
                current_user.id,
            )

        return reject_academic_path(
            db,
            academic_path,
            current_user.id,
        )

    except ValueError as exception:
        db.rollback()

        raise HTTPException(
            status_code=400,
            detail=str(
                exception,
            ),
        )


@app.post(
    "/create_subject",
    response_model=SubjectResponse,
)
def api_create_subject(
    request: SubjectCreate,
    current_user: User = Depends(
        get_admin_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    existing_subject = (
        get_existing_subject(
            db,
            name=request.name,
            department=request.department,
            course=request.course,
            code=request.code,
            university_code=(
                request.university_code
            ),
        )
    )

    if existing_subject is not None:
        raise HTTPException(
            status_code=409,
            detail="Materia già esistente.",
        )

    try:
        return create_subject(
            db,
            request,
        )

    except IntegrityError:
        db.rollback()

        raise HTTPException(
            status_code=409,
            detail="Materia già esistente.",
        )


@app.get(
    "/social_subjects/{department}/{course}",
    response_model=list[
        SubjectResponse
    ],
)
def api_social_subjects(
    department: str,
    course: str,
    db: Session = Depends(
        get_db,
    ),
):
    return get_subjects_by_course(
        db,
        department,
        course,
    )


@app.post(
    "/add_user_subject/{user_id}",
    response_model=UserResponse,
)
def api_add_user_subject(
    user_id: int,
    request: UserSubjectCreate,
    current_user: User = Depends(
        get_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    if (
        current_user.id !=
        user_id
    ):
        raise HTTPException(
            status_code=403,
            detail="Non puoi modificare le materie di questo utente.",
        )

    user = get_user_by_id(
        db,
        user_id,
    )

    if user is None:
        raise HTTPException(
            status_code=404,
            detail="Utente non trovato.",
        )

    subject = get_subject_by_id(
        db,
        request.subject_id,
    )

    if subject is None:
        raise HTTPException(
            status_code=404,
            detail="Materia non trovata.",
        )

    existing_subject = get_user_subject(
        db,
        user_id,
        request.subject_id,
    )

    if existing_subject is not None:
        raise HTTPException(
            status_code=409,
            detail="Materia già associata all'utente.",
        )

    try:
        add_subject_to_user(
            db,
            user_id,
            request,
        )

    except ValueError as exception:
        db.rollback()

        raise HTTPException(
            status_code=409,
            detail=str(
                exception,
            ),
        )

    except IntegrityError:
        db.rollback()

        raise HTTPException(
            status_code=409,
            detail="Impossibile aggiungere la materia.",
        )

    return get_user_by_id(
        db,
        user_id,
    )


@app.delete(
    "/remove_user_subject/{user_id}/{subject_id}",
)
def api_remove_user_subject(
    user_id: int,
    subject_id: int,
    current_user: User = Depends(
        get_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    if (
        current_user.id !=
        user_id
    ):
        raise HTTPException(
            status_code=403,
            detail="Non puoi modificare le materie di questo utente.",
        )

    user_subject = get_user_subject(
        db,
        user_id,
        subject_id,
    )

    if user_subject is None:
        raise HTTPException(
            status_code=404,
            detail="Materia non associata all'utente.",
        )

    remove_subject_from_user(
        db,
        user_subject,
    )

    return {
        "success":
            True,
        "message":
            "Materia rimossa.",
    }


@app.get(
    "/admin/teachers/pending",
    response_model=list[
        UserResponse
    ],
)
def api_admin_pending_teachers(
    current_user: User = Depends(
        get_admin_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    return (
        db.query(
            User,
        )
        .filter(
            User.role ==
            "teacher",
            User.teacher_verification_status ==
            "pending",
            User.is_active.is_(
                True,
            ),
        )
        .order_by(
            User.last_name.asc(),
            User.first_name.asc(),
        )
        .all()
    )


@app.patch(
    "/admin/teachers/{user_id}/verification",
    response_model=UserResponse,
)
def api_admin_teacher_verification(
    user_id: int,
    request: TeacherVerificationUpdate,
    current_user: User = Depends(
        get_admin_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    user = get_user_by_id(
        db,
        user_id,
    )

    if user is None:
        raise HTTPException(
            status_code=404,
            detail="Utente non trovato.",
        )

    if user.role != "teacher":
        raise HTTPException(
            status_code=400,
            detail="L'utente non è registrato come docente.",
        )

    try:
        if (
            request.status ==
            "verified"
        ):
            return verify_teacher(
                db,
                user,
                current_user.id,
            )

        return reject_teacher(
            db,
            user,
            current_user.id,
        )

    except ValueError as exception:
        raise HTTPException(
            status_code=400,
            detail=str(
                exception,
            ),
        )


@app.get(
    "/admin/grades/pending",
)
def api_admin_pending_grades(
    current_user: User = Depends(
        get_admin_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    rows = (
        db.query(
            UserSubject,
        )
        .filter(
            UserSubject.grade_status ==
            "pending",
            UserSubject.grade.is_not(
                None,
            ),
        )
        .order_by(
            UserSubject.id.asc(),
        )
        .all()
    )

    result = []

    for user_subject in rows:
        result.append(
            {
                "id":
                    user_subject.id,
                "user_id":
                    user_subject.user_id,
                "subject_id":
                    user_subject.subject_id,
                "grade":
                    user_subject.grade,
                "grade_status":
                    user_subject.grade_status,
                "note":
                    user_subject.note,
                "can_help":
                    user_subject.can_help,
                "user": {
                    "id":
                        user_subject.user.id,
                    "first_name":
                        user_subject.user.first_name,
                    "last_name":
                        user_subject.user.last_name,
                    "email":
                        user_subject.user.email,
                },
                "subject": {
                    "id":
                        user_subject.subject.id,
                    "code":
                        user_subject.subject.code,
                    "name":
                        user_subject.subject.name,
                },
            }
        )

    return result


@app.post(
    "/admin/users/{user_id}/subjects/{subject_id}/verify_grade",
)
def api_admin_verify_grade(
    user_id: int,
    subject_id: int,
    current_user: User = Depends(
        get_admin_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    user_subject = get_user_subject(
        db,
        user_id,
        subject_id,
    )

    if user_subject is None:
        raise HTTPException(
            status_code=404,
            detail="Materia non associata all'utente.",
        )

    if user_subject.grade is None:
        raise HTTPException(
            status_code=400,
            detail="Nessun voto da verificare.",
        )

    user_subject.grade_status = (
        "verified"
    )

    user_subject.grade_verified_by = (
        current_user.id
    )

    user_subject.grade_verified_at = (
        datetime.now(
            timezone.utc,
        )
    )

    db.commit()

    db.refresh(
        user_subject,
    )

    return {
        "success":
            True,
        "grade":
            user_subject.grade,
        "grade_status":
            user_subject.grade_status,
        "grade_verified_by":
            user_subject.grade_verified_by,
        "grade_verified_at":
            user_subject.grade_verified_at,
    }


@app.post(
    "/admin/users/{user_id}/subjects/{subject_id}/reject_grade",
)
def api_admin_reject_grade(
    user_id: int,
    subject_id: int,
    current_user: User = Depends(
        get_admin_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    user_subject = get_user_subject(
        db,
        user_id,
        subject_id,
    )

    if user_subject is None:
        raise HTTPException(
            status_code=404,
            detail="Materia non associata all'utente.",
        )

    if user_subject.grade is None:
        raise HTTPException(
            status_code=400,
            detail="Nessun voto da verificare.",
        )

    user_subject.grade_status = (
        "rejected"
    )

    user_subject.grade_verified_by = (
        current_user.id
    )

    user_subject.grade_verified_at = (
        datetime.now(
            timezone.utc,
        )
    )

    db.commit()

    db.refresh(
        user_subject,
    )

    return {
        "success":
            True,
        "grade":
            user_subject.grade,
        "grade_status":
            user_subject.grade_status,
        "grade_verified_by":
            user_subject.grade_verified_by,
        "grade_verified_at":
            user_subject.grade_verified_at,
    }


@app.patch(
    "/admin/users/{user_id}/active_status",
    response_model=UserResponse,
)
def api_admin_user_active_status(
    user_id: int,
    request: UserAdminStatusUpdate,
    current_user: User = Depends(
        get_admin_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    user = get_user_by_id(
        db,
        user_id,
    )

    if user is None:
        raise HTTPException(
            status_code=404,
            detail="Utente non trovato.",
        )

    if (
        user.id ==
        current_user.id
        and not request.is_active
    ):
        raise HTTPException(
            status_code=400,
            detail="Non puoi disattivare il tuo stesso account.",
        )

    if (
        user.role in [
            "admin",
            "creator",
        ]
        and current_user.role !=
        "creator"
    ):
        raise HTTPException(
            status_code=403,
            detail="Solo il creator può modificare lo stato di un amministratore.",
        )

    return set_user_active_status(
        db,
        user,
        request.is_active,
    )


@app.post(
    "/create_group",
    response_model=GroupResponse,
)
def api_create_group(
    request: GroupCreate,
    current_user: User = Depends(
        get_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    if request.subject_id is not None:
        subject = get_subject_by_id(
            db,
            request.subject_id,
        )

        if subject is None:
            raise HTTPException(
                status_code=404,
                detail="Materia non trovata.",
            )

    try:
        return create_group(
            db,
            request,
            current_user.id,
        )

    except ValueError as exception:
        db.rollback()

        raise HTTPException(
            status_code=400,
            detail=str(
                exception,
            ),
        )

    except IntegrityError:
        db.rollback()

        raise HTTPException(
            status_code=409,
            detail="Impossibile creare il gruppo.",
        )


@app.get(
    "/groups",
    response_model=list[
        PublicGroupResponse
    ],
)
def api_groups(
    db: Session = Depends(
        get_db,
    ),
):
    return get_public_groups(
        db,
    )


@app.get(
    "/group/{group_id}",
    response_model=(
        PublicGroupDetailResponse
        | GroupDetailResponse
    ),
)
def api_group(
    group_id: int,
    current_user: User | None = Depends(
        get_optional_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    group = get_group_by_id(
        db,
        group_id,
    )

    if group is None:
        raise HTTPException(
            status_code=404,
            detail="Gruppo non trovato.",
        )

    if (
        not group.is_private
        and group.status ==
        "active"
    ):
        members = (
            get_available_public_group_members(
                db,
                group_id,
            )
        )

        return PublicGroupDetailResponse(
            id=group.id,
            name=group.name,
            description=group.description,
            subject_id=group.subject_id,
            university=group.university,
            department=group.department,
            course=group.course,
            created_by=group.created_by,
            created_at=group.created_at,
            members=members or [],
        )

    if current_user is None:
        raise HTTPException(
            status_code=404,
            detail="Gruppo non trovato.",
        )

    require_group_member(
        db,
        group_id,
        current_user.id,
    )

    return group


@app.get(
    "/user_groups/{user_id}",
    response_model=list[
        GroupResponse
    ],
)
def api_user_groups(
    user_id: int,
    current_user: User = Depends(
        get_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    if (
        current_user.id !=
        user_id
    ):
        raise HTTPException(
            status_code=403,
            detail="Non puoi visualizzare i gruppi privati di questo utente.",
        )

    return get_groups_by_user(
        db,
        current_user.id,
    )


@app.post(
    "/add_group_member/{group_id}",
    response_model=GroupMemberResponse,
)
def api_add_group_member(
    group_id: int,
    request: AddGroupMemberRequest,
    current_user: User = Depends(
        get_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    group = get_group_by_id(
        db,
        group_id,
    )

    if group is None:
        raise HTTPException(
            status_code=404,
            detail="Gruppo non trovato.",
        )

    require_group_manager(
        db,
        group_id,
        current_user.id,
    )

    user = get_user_by_id(
        db,
        request.user_id,
    )

    if user is None:
        raise HTTPException(
            status_code=404,
            detail="Utente non trovato.",
        )

    existing_member = get_group_member(
        db,
        group_id,
        request.user_id,
    )

    if existing_member is not None:
        raise HTTPException(
            status_code=409,
            detail="L'utente appartiene già al gruppo.",
        )

    if request.role not in [
        "admin",
        "member",
    ]:
        raise HTTPException(
            status_code=400,
            detail="Ruolo del gruppo non valido.",
        )

    try:
        return add_group_member(
            db,
            group_id,
            request.user_id,
            request.role,
        )

    except IntegrityError:
        db.rollback()

        raise HTTPException(
            status_code=409,
            detail="Impossibile aggiungere il partecipante.",
        )


@app.delete(
    "/remove_group_member/{group_id}/{user_id}",
)
def api_remove_group_member(
    group_id: int,
    user_id: int,
    current_user: User = Depends(
        get_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    group = get_group_by_id(
        db,
        group_id,
    )

    if group is None:
        raise HTTPException(
            status_code=404,
            detail="Gruppo non trovato.",
        )

    require_group_manager(
        db,
        group_id,
        current_user.id,
    )

    member = get_group_member(
        db,
        group_id,
        user_id,
    )

    if member is None:
        raise HTTPException(
            status_code=404,
            detail="Partecipante non trovato.",
        )

    if member.role == "owner":
        raise HTTPException(
            status_code=400,
            detail="Il proprietario non può essere rimosso dal gruppo.",
        )

    remove_group_member(
        db,
        member,
    )

    return {
        "success":
            True,
        "message":
            "Partecipante rimosso.",
    }


@app.patch(
    "/update_group/{group_id}",
    response_model=GroupResponse,
)
def api_update_group(
    group_id: int,
    request: GroupUpdate,
    current_user: User = Depends(
        get_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    group = get_group_by_id(
        db,
        group_id,
    )

    if group is None:
        raise HTTPException(
            status_code=404,
            detail="Gruppo non trovato.",
        )

    require_group_manager(
        db,
        group_id,
        current_user.id,
    )

    if request.subject_id is not None:
        subject = get_subject_by_id(
            db,
            request.subject_id,
        )

        if subject is None:
            raise HTTPException(
                status_code=404,
                detail="Materia non trovata.",
            )

    return update_group(
        db,
        group,
        request,
    )


@app.patch(
    "/update_group_member_role/{group_id}/{user_id}",
    response_model=GroupMemberResponse,
)
def api_update_group_member_role(
    group_id: int,
    user_id: int,
    request: ChangeGroupMemberRoleRequest,
    current_user: User = Depends(
        get_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    require_group_manager(
        db,
        group_id,
        current_user.id,
    )

    member = get_group_member(
        db,
        group_id,
        user_id,
    )

    if member is None:
        raise HTTPException(
            status_code=404,
            detail="Partecipante non trovato.",
        )

    if member.role == "owner":
        raise HTTPException(
            status_code=400,
            detail="Il ruolo del proprietario non può essere modificato.",
        )

    if request.role not in [
        "admin",
        "member",
    ]:
        raise HTTPException(
            status_code=400,
            detail="Ruolo non valido.",
        )

    return update_group_member_role(
        db,
        member,
        request.role,
    )


@app.delete(
    "/delete_group/{group_id}",
)
def api_delete_group(
    group_id: int,
    current_user: User = Depends(
        get_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    group = get_group_by_id(
        db,
        group_id,
    )

    if group is None:
        raise HTTPException(
            status_code=404,
            detail="Gruppo non trovato.",
        )

    member = require_group_member(
        db,
        group_id,
        current_user.id,
    )

    if member.role != "owner":
        raise HTTPException(
            status_code=403,
            detail="Solo il proprietario può eliminare il gruppo.",
        )

    delete_group(
        db,
        group,
    )

    return {
        "success":
            True,
        "message":
            "Gruppo eliminato.",
    }


@app.post(
    "/request_join_group/{group_id}",
    response_model=JoinGroupResponse,
)
def api_request_join_group(
    group_id: int,
    request: GroupJoinRequestCreate,
    current_user: User = Depends(
        get_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    group = get_group_by_id(
        db,
        group_id,
    )

    if group is None:
        raise HTTPException(
            status_code=404,
            detail="Gruppo non trovato.",
        )

    member = get_group_member(
        db,
        group_id,
        current_user.id,
    )

    if member is not None:
        raise HTTPException(
            status_code=409,
            detail="L'utente appartiene già al gruppo.",
        )

    existing_request = (
        get_group_join_request(
            db,
            group_id,
            current_user.id,
        )
    )

    if (
        existing_request is not None
        and existing_request.status ==
        "pending"
    ):
        raise HTTPException(
            status_code=409,
            detail="Richiesta già inviata.",
        )

    if not group.is_private:
        try:
            add_group_member(
                db,
                group_id,
                current_user.id,
                "member",
            )

            return JoinGroupResponse(
                joined=True,
                pending=False,
                message="Ingresso nel gruppo completato.",
            )

        except IntegrityError:
            db.rollback()

            raise HTTPException(
                status_code=409,
                detail="Impossibile entrare nel gruppo.",
            )

    try:
        create_group_join_request(
            db,
            group_id,
            current_user.id,
        )

        return JoinGroupResponse(
            joined=False,
            pending=True,
            message="Richiesta di partecipazione inviata.",
        )

    except IntegrityError:
        db.rollback()

        raise HTTPException(
            status_code=409,
            detail="Impossibile inviare la richiesta.",
        )


@app.get(
    "/group_requests/{group_id}",
    response_model=list[
        GroupJoinRequestResponse
    ],
)
def api_group_requests(
    group_id: int,
    current_user: User = Depends(
        get_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    group = get_group_by_id(
        db,
        group_id,
    )

    if group is None:
        raise HTTPException(
            status_code=404,
            detail="Gruppo non trovato.",
        )

    require_group_manager(
        db,
        group_id,
        current_user.id,
    )

    return get_group_join_requests(
        db,
        group_id,
    )


@app.post(
    "/accept_group_request/{request_id}",
    response_model=GroupMemberResponse,
)
def api_accept_group_request(
    request_id: int,
    current_user: User = Depends(
        get_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    join_request = (
        get_group_join_request_by_id(
            db,
            request_id,
        )
    )

    if join_request is None:
        raise HTTPException(
            status_code=404,
            detail="Richiesta non trovata.",
        )

    require_group_manager(
        db,
        join_request.group_id,
        current_user.id,
    )

    if (
        join_request.status !=
        "pending"
    ):
        raise HTTPException(
            status_code=400,
            detail="La richiesta è già stata elaborata.",
        )

    member = get_group_member(
        db,
        join_request.group_id,
        join_request.user_id,
    )

    if member is not None:
        raise HTTPException(
            status_code=409,
            detail="L'utente appartiene già al gruppo.",
        )

    try:
        return accept_group_join_request(
            db,
            join_request,
            current_user.id,
        )

    except IntegrityError:
        db.rollback()

        raise HTTPException(
            status_code=409,
            detail="Impossibile accettare la richiesta.",
        )


@app.post(
    "/reject_group_request/{request_id}",
    response_model=GroupJoinRequestResponse,
)
def api_reject_group_request(
    request_id: int,
    current_user: User = Depends(
        get_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    join_request = (
        get_group_join_request_by_id(
            db,
            request_id,
        )
    )

    if join_request is None:
        raise HTTPException(
            status_code=404,
            detail="Richiesta non trovata.",
        )

    require_group_manager(
        db,
        join_request.group_id,
        current_user.id,
    )

    if (
        join_request.status !=
        "pending"
    ):
        raise HTTPException(
            status_code=400,
            detail="La richiesta è già stata elaborata.",
        )

    return reject_group_join_request(
        db,
        join_request,
        current_user.id,
    )


@app.post(
    "/group_material_upload_request/{group_id}",
    response_model=GroupMaterialUploadResponse,
)
def api_group_material_upload_request(
    group_id: int,
    request: GroupMaterialUploadRequest,
    current_user: User = Depends(
        get_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    group = get_group_by_id(
        db,
        group_id,
    )

    if group is None:
        raise HTTPException(
            status_code=404,
            detail="Gruppo non trovato.",
        )

    require_group_member(
        db,
        group_id,
        current_user.id,
    )

    try:
        return prepare_group_material_upload(
            db,
            group_id=group_id,
            uploaded_by=current_user.id,
            data=request,
        )

    except RuntimeError as exception:
        raise HTTPException(
            status_code=503,
            detail=(
                "Il servizio di caricamento "
                "non è disponibile."
            ),
        ) from exception

    except ValueError as exception:
        message = str(
            exception,
        )

        status_code = (
            409
            if "già presente" in message
            else 413
            if "dimensione massima" in message.lower()
            else 400
        )

        raise HTTPException(
            status_code=status_code,
            detail=message,
        ) from exception


@app.post(
    "/group_material_verify_upload/{group_id}",
    response_model=GroupMaterialVerifyResponse,
)
def api_group_material_verify_upload(
    group_id: int,
    request: GroupMaterialVerifyRequest,
    current_user: User = Depends(
        get_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    group = get_group_by_id(
        db,
        group_id,
    )

    if group is None:
        raise HTTPException(
            status_code=404,
            detail="Gruppo non trovato.",
        )

    require_group_member(
        db,
        group_id,
        current_user.id,
    )

    if request.group_id != group_id:
        raise HTTPException(
            status_code=400,
            detail=(
                "I dati del gruppo non "
                "corrispondono alla richiesta."
            ),
        )

    try:
        return verify_group_material_upload(
            user_id=current_user.id,
            data=request,
        )

    except RuntimeError as exception:
        raise HTTPException(
            status_code=503,
            detail=(
                "Il servizio di caricamento "
                "non è disponibile."
            ),
        ) from exception

    except ValueError as exception:
        message = str(
            exception,
        )

        status_code = (
            401
            if "scaduta" in message.lower()
            else 413
            if "dimensione massima" in message.lower()
            else 400
        )

        raise HTTPException(
            status_code=status_code,
            detail=message,
        ) from exception


@app.post(
    "/group_material_complete/{group_id}",
    response_model=GroupMaterialResponse,
)
async def api_group_material_complete(
    group_id: int,
    request: GroupMaterialCompleteRequest,
    current_user: User = Depends(
        get_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    group = get_group_by_id(
        db,
        group_id,
    )

    if group is None:
        raise HTTPException(
            status_code=404,
            detail="Gruppo non trovato.",
        )

    require_group_member(
        db,
        group_id,
        current_user.id,
    )

    try:
        completion = (
            validate_group_material_completion(
                user_id=current_user.id,
                group_id=group_id,
                data=request,
            )
        )

        await verify_private_blob(
            stored_name=(
                completion[
                    "stored_name"
                ]
            ),
            expected_size=(
                completion[
                    "size"
                ]
            ),
            expected_mime_type=(
                completion[
                    "mime_type"
                ]
            ),
            expected_sha256=(
                completion[
                    "file_hash"
                ]
            ),
        )

        return create_group_material_record(
            db=db,
            group_id=group_id,
            uploaded_by=current_user.id,
            original_name=(
                completion[
                    "original_name"
                ]
            ),
            stored_name=(
                completion[
                    "stored_name"
                ]
            ),
            file_path=(
                completion[
                    "file_path"
                ]
            ),
            mime_type=(
                completion[
                    "mime_type"
                ]
            ),
            size=(
                completion[
                    "size"
                ]
            ),
            file_hash=(
                completion[
                    "file_hash"
                ]
            ),
        )

    except RuntimeError as exception:
        raise HTTPException(
            status_code=503,
            detail=(
                "Il servizio file non è "
                "disponibile."
            ),
        ) from exception

    except ValueError as exception:
        message = str(
            exception,
        )

        status_code = (
            409
            if "già presente" in message
            else 401
            if "scaduta" in message.lower()
            else 413
            if "dimensione massima" in message.lower()
            else 400
        )

        raise HTTPException(
            status_code=status_code,
            detail=message,
        ) from exception


@app.get(
    "/group_materials/{group_id}",
    response_model=list[
        GroupMaterialResponse
    ],
)
def api_group_materials(
    group_id: int,
    current_user: User | None = Depends(
        get_optional_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    group = get_group_by_id(
        db,
        group_id,
    )

    if group is None:
        raise HTTPException(
            status_code=404,
            detail="Gruppo non trovato.",
        )

    if (
        not group.is_private
        and group.status ==
        "active"
    ):
        return get_group_materials(
            db,
            group_id,
        )

    if current_user is None:
        raise HTTPException(
            status_code=404,
            detail="Gruppo non trovato.",
        )

    require_group_member(
        db,
        group_id,
        current_user.id,
    )

    return get_group_materials(
        db,
        group_id,
    )


@app.get(
    "/group_material/{material_id}",
)
async def api_group_material(
    material_id: int,
    current_user: User | None = Depends(
        get_optional_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    material = get_group_material_by_id(
        db,
        material_id,
    )

    if material is None:
        raise HTTPException(
            status_code=404,
            detail="Materiale non trovato.",
        )

    if (
        getattr(
            material,
            "status",
            "active",
        ) != "active"
        or not getattr(
            material,
            "is_active",
            True,
        )
    ):
        raise HTTPException(
            status_code=404,
            detail="Materiale non trovato.",
        )

    group = get_group_by_id(
        db,
        material.group_id,
    )

    if group is None:
        raise HTTPException(
            status_code=404,
            detail="Gruppo non trovato.",
        )

    if not (
        not group.is_private
        and group.status ==
        "active"
    ):
        if current_user is None:
            raise HTTPException(
                status_code=404,
                detail="Materiale non trovato.",
            )

        require_group_member(
            db,
            material.group_id,
            current_user.id,
        )

    return await private_blob_response(
        stored_name=(
            material.stored_name
        ),
        original_name=(
            material.original_name
        ),
        mime_type=(
            material.mime_type
        ),
        inline=False,
    )


@app.delete(
    "/remove_group_material/{material_id}",
)
async def api_remove_group_material(
    material_id: int,
    current_user: User = Depends(
        get_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    material = get_group_material_by_id(
        db,
        material_id,
    )

    if material is None:
        raise HTTPException(
            status_code=404,
            detail="Materiale non trovato.",
        )

    member = require_group_member(
        db,
        material.group_id,
        current_user.id,
    )

    can_delete = (
        material.uploaded_by ==
        current_user.id
        or member.role in [
            "owner",
            "admin",
        ]
    )

    if not can_delete:
        raise HTTPException(
            status_code=403,
            detail="Non puoi eliminare questo materiale.",
        )

    try:
        await delete_group_material(
            db,
            material,
        )

    except RuntimeError as exception:
        raise HTTPException(
            status_code=500,
            detail=str(
                exception,
            ),
        )

    return {
        "success":
            True,
        "message":
            "Materiale eliminato.",
    }


def _registration_code_response(db: Session, user) -> RegistrationResponse:
    """Manda il codice di verifica dell'email e risponde con l'id della registrazione."""
    try:
        expires_in = (
            begin_email_verification(
                db,
                user=user,
                secret_key=(
                    settings.secret_key
                ),
            )
        )

    except ValueError as exception:
        raise HTTPException(
            status_code=400,
            detail=str(
                exception,
            ),
        )

    except RuntimeError:
        raise HTTPException(
            status_code=503,
            detail="Non è stato possibile inviare il codice di verifica. Riprova.",
        )

    if not user.email_verification_id:
        raise HTTPException(
            status_code=500,
            detail="Impossibile completare la verifica dell'email.",
        )

    return RegistrationResponse(
        registration_id=(
            user.email_verification_id
        ),
        email=user.email,
        email_verification_required=True,
        expires_in=expires_in,
    )


@app.post(
    "/register",
    response_model=RegistrationResponse,
)
def api_register(
    request: RegisterRequest,
    db: Session = Depends(
        get_db,
    ),
):
    try:
        validate_registration_age(
            request.date_of_birth,
            settings.minimum_registration_age,
        )

        validate_policy_acceptance(
            policy_version=(
                request.policy_version
            ),
            current_policy_version=(
                settings.current_policy_version
            ),
            privacy_acknowledged=(
                request.privacy_acknowledged
            ),
            terms_accepted=(
                request.terms_accepted
            ),
        )

    except ValueError as exception:
        raise HTTPException(
            status_code=400,
            detail=str(
                exception,
            ),
        )

    normalized_email = (
        request.email
        .strip()
        .lower()
    )

    existing_user = get_user_by_email(
        db,
        normalized_email,
    )

    if existing_user is not None:
        if (
            existing_user.email_verified_at is None
            and existing_user.is_active
            and verify_password(request.password, existing_user.password_hash)
        ):
            # Registrazione rimasta a metà: il primo invio è arrivato al server ma la risposta no (server lento o
            # appena acceso, connessione caduta). Stessa email e stessa password: si riprende con un codice nuovo.
            # Con una password diversa non si tocca niente, così nessuno può cambiare la password di un account
            # in attesa di verifica che non è suo.
            return _registration_code_response(db, existing_user)
        if existing_user.email_verified_at is None:
            raise HTTPException(
                status_code=409,
                detail=(
                    "Hai già iniziato la registrazione con questa email: accedi con la password che avevi scelto "
                    "per completare la verifica, oppure usa «Password dimenticata?»."
                ),
            )
        raise HTTPException(
            status_code=409,
            detail="Email già registrata.",
        )

    academic_values = [
        request.university,
        request.university_code,
        request.department,
        request.department_code,
        request.course,
        request.course_code,
    ]

    has_academic_data = any(
        value is not None
        and str(
            value,
        ).strip()
        for value in academic_values
    )

    # Con l'inserimento manuale i tre nomi servono, i codici di catalogo no.
    has_complete_academic_data = all(
        value is not None and str(value).strip()
        for value in (request.university, request.department, request.course)
    )

    if (
        has_academic_data
        and not
        has_complete_academic_data
    ):
        raise HTTPException(
            status_code=400,
            detail="I dati del percorso accademico sono incompleti.",
        )

    if (
        request.academic_status !=
        "graduated"
        and request.graduation_year
        is not None
    ):
        raise HTTPException(
            status_code=400,
            detail="L'anno di conseguimento può essere indicato solo per un percorso completato.",
        )

    if (
        request.academic_status ==
        "graduated"
        and request.graduation_year
        is None
        and has_complete_academic_data
    ):
        raise HTTPException(
            status_code=400,
            detail="Inserisci l'anno di conseguimento del percorso completato.",
        )

    if (
        request.start_year is not None
        and request.graduation_year
        is not None
        and request.graduation_year <
        request.start_year
    ):
        raise HTTPException(
            status_code=400,
            detail="L'anno di conseguimento non può precedere l'anno di inizio.",
        )

    role = (
        request.role
        .strip()
        .lower()
    )

    available_for_help = (
        request.available_for_help
    )

    if (
        "available_for_help"
        not in
        request.model_fields_set
    ):
        available_for_help = (
            request.available
        )

    if available_for_help is None:
        available_for_help = False

    available_for_private_lessons = (
        request.available_for_private_lessons
    )

    if (
        "available_for_private_lessons"
        not in
        request.model_fields_set
        and request.willing_to_teach
        is not None
    ):
        available_for_private_lessons = (
            request.willing_to_teach
        )

    if (
        available_for_private_lessons
        is None
    ):
        available_for_private_lessons = False

    teacher_verification_status = (
        "pending"
        if role == "teacher"
        else "not_required"
    )

    user = User(
        first_name=(
            request.first_name
            .strip()
        ),
        last_name=(
            request.last_name
            .strip()
        ),
        date_of_birth=(
            request.date_of_birth
        ),
        email=normalized_email,
        password_hash=(
            hash_password(
                request.password,
            )
        ),
        university=(
            request.university
        ),
        department=(
            request.department
        ),
        course=(
            request.course
        ),
        description=(
            request.description
        ),
        role=role,
        teacher_verification_status=(
            teacher_verification_status
        ),
        available=(
            request.available
        ),
        available_for_help=(
            available_for_help
        ),
        available_for_private_lessons=(
            available_for_private_lessons
        ),
        willing_to_teach=(
            available_for_private_lessons
        ),
        is_active=True,
    )

    db.add(
        user,
    )

    try:
        db.flush()

        policy_acceptance = (
            UserPolicyAcceptance(
                user_id=user.id,
                policy_version=(
                    settings.current_policy_version
                ),
                privacy_acknowledged=True,
                terms_accepted=True,
                accepted_at=(
                    datetime.now(
                        timezone.utc,
                    )
                ),
            )
        )

        db.add(
            policy_acceptance,
        )

        if has_complete_academic_data:
            academic_status = (
                request.academic_status
            )

            academic_path = UserAcademicPath(
                user_id=user.id,
                university=(
                    request.university
                ),
                university_code=(request.university_code or ""),
                department=(
                    request.department
                ),
                department_code=(request.department_code or ""),
                course=(
                    request.course
                ),
                course_code=(request.course_code or ""),
                degree_type=(
                    request.degree_type
                ),
                status=(
                    academic_status
                ),
                verification_status=(
                    "pending"
                    if academic_status ==
                    "graduated"
                    else "not_required"
                ),
                verified_by=None,
                verified_at=None,
                start_year=(
                    request.start_year
                ),
                graduation_year=(
                    request.graduation_year
                ),
                is_current=(
                    academic_status ==
                    "enrolled"
                ),
                is_primary=True,
            )

            db.add(
                academic_path,
            )
            db.flush()
            classify_path(db, user, academic_path)

        db.commit()

        db.refresh(
            user,
        )

    except IntegrityError:
        db.rollback()

        raise HTTPException(
            status_code=409,
            detail="Impossibile registrare l'utente.",
        )

    except Exception:
        db.rollback()
        raise

    return _registration_code_response(db, user)


@app.post(
    "/auth/email/verify",
    response_model=TokenResponse,
)
def api_verify_email(
    request: EmailVerificationRequest,
    db: Session = Depends(
        get_db,
    ),
):
    try:
        user = verify_user_email(
            db,
            registration_id=(
                request.registration_id
            ),
            code=request.code,
            secret_key=(
                settings.secret_key
            ),
        )

    except ValueError as exception:
        raise HTTPException(
            status_code=400,
            detail=str(
                exception,
            ),
        )

    token = create_access_token(
        user_id=user.id,
        secret_key=(
            settings.secret_key
        ),
    )

    return TokenResponse(
        access_token=token,
    )


@app.post(
    "/auth/email/resend",
    response_model=EmailVerificationResendResponse,
)
def api_resend_email_verification(
    request: EmailVerificationResendRequest,
    db: Session = Depends(
        get_db,
    ),
):
    try:
        user, expires_in = (
            resend_email_verification(
                db,
                registration_id=(
                    request.registration_id
                ),
                secret_key=(
                    settings.secret_key
                ),
            )
        )

    except ValueError as exception:
        raise HTTPException(
            status_code=400,
            detail=str(
                exception,
            ),
        )

    except RuntimeError:
        raise HTTPException(
            status_code=503,
            detail="Non è stato possibile inviare il nuovo codice. Riprova.",
        )

    if not user.email_verification_id:
        raise HTTPException(
            status_code=500,
            detail="Impossibile completare il reinvio del codice.",
        )

    return EmailVerificationResendResponse(
        registration_id=(
            user.email_verification_id
        ),
        email=user.email,
        expires_in=expires_in,
        message="Un nuovo codice di verifica è stato inviato.",
    )


@app.post(
    "/login",
    response_model=LoginResponse,
)
def api_login(
    request: LoginRequest,
    db: Session = Depends(
        get_db,
    ),
):
    user = authenticate_user(
        db,
        request.email,
        request.password,
    )

    if user is None:
        raise HTTPException(
            status_code=401,
            detail="Email o password non corrette.",
        )

    if (
        user.email_verified_at
        is None
    ):
        return LoginResponse(
            authenticated=False,
            email_verification_required=True,
            registration_id=(
                user.email_verification_id
            ),
            email=user.email,
            expires_in=(
                get_email_verification_expires_in(
                    user,
                )
            ),
        )

    token = create_access_token(
        user_id=user.id,
        secret_key=(
            settings.secret_key
        ),
    )

    return LoginResponse(
        authenticated=True,
        email_verification_required=False,
        access_token=token,
    )

@app.get(
    "/me",
    response_model=UserResponse,
)
def api_me(
    current_user: User = Depends(
        get_current_user,
    ),
):
    return current_user


@app.get(
    "/app_version",
    response_model=AppConfigResponse,
)
def api_app_version(
    db: Session = Depends(
        get_db,
    ),
):
    return get_app_config(
        db,
    )


@app.get(
    "/users/{user_id}/reviews",
    response_model=UserReviewsResponse,
)
def api_user_reviews(
    user_id: int,
    db: Session = Depends(
        get_db,
    ),
):
    try:
        return serialize_public_user_reviews(
            db,
            reviewed_user_id=user_id,
            current_user=None,
        )

    except ValueError as exception:
        raise HTTPException(
            status_code=404,
            detail=str(
                exception,
            ),
        )


@app.get(
    "/users/{user_id}/reviews/me",
    response_model=ReviewResponse | None,
)
def api_my_review_for_user(
    user_id: int,
    current_user: User = Depends(
        get_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    if current_user.id == user_id:
        return None

    review = get_review_between_users(
        db,
        reviewer_id=current_user.id,
        reviewed_user_id=user_id,
    )

    if review is None:
        return None

    return serialize_review(
        db,
        review,
    )


@app.post(
    "/users/{user_id}/reviews",
    response_model=ReviewResponse,
)
def api_create_review(
    user_id: int,
    request: ReviewCreate,
    current_user: User = Depends(
        get_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    try:
        review = create_review(
            db,
            reviewer=current_user,
            reviewed_user_id=user_id,
            data=request,
        )

        return serialize_review(
            db,
            review,
        )

    except ValueError as exception:
        message = str(
            exception,
        )

        if message in [
            "Utente non trovato.",
            "Materia non trovata.",
        ]:
            status_code = 404

        elif message == "Hai già recensito questo utente.":
            status_code = 409

        else:
            status_code = 400

        raise HTTPException(
            status_code=status_code,
            detail=message,
        )


@app.put(
    "/users/{user_id}/reviews/me",
    response_model=ReviewResponse,
)
def api_update_my_review(
    user_id: int,
    request: ReviewUpdate,
    current_user: User = Depends(
        get_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    try:
        review = update_review(
            db,
            reviewer=current_user,
            reviewed_user_id=user_id,
            data=request,
        )

        return serialize_review(
            db,
            review,
        )

    except ValueError as exception:
        message = str(
            exception,
        )

        if message in [
            "Recensione non trovata.",
            "Materia non trovata.",
        ]:
            status_code = 404
        else:
            status_code = 400

        raise HTTPException(
            status_code=status_code,
            detail=message,
        )


@app.delete(
    "/users/{user_id}/reviews/me",
)
def api_delete_my_review(
    user_id: int,
    current_user: User = Depends(
        get_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    try:
        delete_review(
            db,
            reviewer=current_user,
            reviewed_user_id=user_id,
        )

    except ValueError as exception:
        raise HTTPException(
            status_code=404,
            detail=str(
                exception,
            ),
        )

    return {
        "success":
            True,
        "message":
            "Recensione eliminata.",
    }


@app.get(
    "/admin/reviews",
    response_model=AdminReviewsResponse,
)
def api_admin_reviews(
    moderation_status: str | None = None,
    current_user: User = Depends(
        get_admin_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    if (
        moderation_status is not None
        and moderation_status not in [
            "pending",
            "approved",
            "rejected",
            "hidden",
        ]
    ):
        raise HTTPException(
            status_code=400,
            detail="Stato di moderazione non valido.",
        )

    return serialize_admin_reviews(
        db,
        moderation_status=moderation_status,
    )


@app.get(
    "/admin/reviews/pending",
    response_model=AdminReviewsResponse,
)
def api_admin_pending_reviews(
    current_user: User = Depends(
        get_admin_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    return serialize_admin_reviews(
        db,
        moderation_status="pending",
    )


@app.patch(
    "/admin/reviews/{review_id}/moderation",
    response_model=ReviewResponse,
)
def api_moderate_review(
    review_id: int,
    request: ReviewModerationUpdate,
    current_user: User = Depends(
        get_admin_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    try:
        review = moderate_review(
            db,
            review_id=review_id,
            moderator=current_user,
            status=request.status,
        )

        return serialize_review(
            db,
            review,
        )

    except ValueError as exception:
        message = str(
            exception,
        )

        if message == "Recensione non trovata.":
            status_code = 404
        else:
            status_code = 400

        raise HTTPException(
            status_code=status_code,
            detail=message,
        )


@app.post(
    "/admin/reviews/{review_id}/restore",
    response_model=ReviewResponse,
)
def api_restore_review(
    review_id: int,
    current_user: User = Depends(
        get_admin_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    try:
        review = restore_hidden_review(
            db,
            review_id=review_id,
            moderator=current_user,
        )

        return serialize_review(
            db,
            review,
        )

    except ValueError as exception:
        message = str(
            exception,
        )

        if message == "Recensione non trovata.":
            status_code = 404
        else:
            status_code = 400

        raise HTTPException(
            status_code=status_code,
            detail=message,
        )
    
@app.get(
    "/admin/access",
)
def api_admin_access(
    current_user: User = Depends(
        get_admin_user,
    ),
):
    return {
        "authorized":
            True,
    }


@app.get(
    "/teacher/access",
)
def api_teacher_access(
    current_user: User = Depends(
        get_verified_teacher_user,
    ),
):
    return {
        "authorized":
            True,
    }

@app.get(
    "/admin/users",
    response_model=list[
        UserResponse
    ],
)
def api_admin_users(
    current_user: User = Depends(
        get_admin_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    return (
        db.query(
            User,
        )
        .order_by(
            User.last_name.asc(),
            User.first_name.asc(),
        )
        .all()
    )


@app.get(
    "/teacher/subjects",
)
def api_teacher_subjects(
    current_user: User = Depends(
        get_verified_teacher_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    teacher_subjects = (
        db.query(
            Subject,
        )
        .join(
            TeacherAssignment,
            TeacherAssignment.subject_id ==
            Subject.id,
        )
        .filter(
            TeacherAssignment.user_id ==
            current_user.id,
            TeacherAssignment.verification_status ==
            "verified",
            TeacherAssignment.is_current.is_(
                True,
            ),
            Subject.is_active.is_(
                True,
            ),
        )
        .distinct()
        .order_by(
            Subject.name.asc(),
            Subject.id.asc(),
        )
        .all()
    )

    return [
        {
            "id":
                subject.id,
            "code":
                subject.code,
            "name":
                subject.name,
            "department":
                subject.department,
            "department_code":
                subject.department_code,
            "course":
                subject.course,
            "course_code":
                subject.course_code,
        }
        for subject in teacher_subjects
    ]


@app.post(
    "/teacher/materials/upload-request",
    response_model=TeacherMaterialUploadResponse,
)
def api_teacher_material_upload_request(
    request: TeacherMaterialUploadRequest,
    current_user: User = Depends(
        get_verified_teacher_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    try:
        return prepare_teacher_material_upload(
            db,
            teacher_id=current_user.id,
            data=request,
        )

    except PermissionError as exception:
        raise HTTPException(
            status_code=403,
            detail=str(
                exception,
            ),
        ) from exception

    except RuntimeError as exception:
        raise HTTPException(
            status_code=503,
            detail=(
                "Il servizio di caricamento "
                "non è disponibile."
            ),
        ) from exception

    except ValueError as exception:
        message = str(
            exception,
        )

        status_code = (
            409
            if "già presente" in message
            else 413
            if "dimensione massima" in message.lower()
            else 404
            if "Materia non trovata" in message
            else 400
        )

        raise HTTPException(
            status_code=status_code,
            detail=message,
        ) from exception


@app.post(
    "/teacher/materials/verify-upload",
    response_model=TeacherMaterialVerifyResponse,
)
def api_teacher_material_verify_upload(
    request: TeacherMaterialVerifyRequest,
    current_user: User = Depends(
        get_verified_teacher_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    try:
        require_teacher_subject(
            db,
            current_user.id,
            request.subject_id,
        )

        return verify_teacher_material_upload(
            teacher_id=current_user.id,
            data=request,
        )

    except PermissionError as exception:
        raise HTTPException(
            status_code=403,
            detail=str(
                exception,
            ),
        ) from exception

    except RuntimeError as exception:
        raise HTTPException(
            status_code=503,
            detail=(
                "Il servizio di caricamento "
                "non è disponibile."
            ),
        ) from exception

    except ValueError as exception:
        message = str(
            exception,
        )

        status_code = (
            401
            if "scaduta" in message.lower()
            else 413
            if "dimensione massima" in message.lower()
            else 404
            if "Materia non trovata" in message
            else 400
        )

        raise HTTPException(
            status_code=status_code,
            detail=message,
        ) from exception


@app.post(
    "/teacher/materials/complete",
    response_model=TeacherMaterialResponse,
)
async def api_teacher_material_complete(
    request: TeacherMaterialCompleteRequest,
    current_user: User = Depends(
        get_verified_teacher_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    try:
        require_teacher_subject(
            db,
            current_user.id,
            request.subject_id,
        )

        completion = (
            validate_teacher_material_completion(
                teacher_id=current_user.id,
                data=request,
            )
        )

        await verify_private_blob(
            stored_name=(
                completion[
                    "stored_name"
                ]
            ),
            expected_size=(
                completion[
                    "size"
                ]
            ),
            expected_mime_type=(
                completion[
                    "mime_type"
                ]
            ),
            expected_sha256=(
                completion[
                    "file_hash"
                ]
            ),
        )

        return create_teacher_material(
            db,
            current_user,
            request,
        )

    except PermissionError as exception:
        raise HTTPException(
            status_code=403,
            detail=str(
                exception,
            ),
        ) from exception

    except RuntimeError as exception:
        raise HTTPException(
            status_code=503,
            detail=(
                "Il servizio file non è "
                "disponibile."
            ),
        ) from exception

    except ValueError as exception:
        message = str(
            exception,
        )

        status_code = (
            409
            if "già presente" in message
            else 401
            if "scaduta" in message.lower()
            else 413
            if "dimensione massima" in message.lower()
            else 404
            if "Materia non trovata" in message
            else 400
        )

        raise HTTPException(
            status_code=status_code,
            detail=message,
        ) from exception


@app.get(
    "/teacher/materials",
    response_model=list[
        TeacherMaterialResponse
    ],
)
def api_teacher_materials(
    current_user: User = Depends(
        get_verified_teacher_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    return get_teacher_materials(
        db,
        current_user.id,
    )


@app.get(
    "/teacher/materials/{material_id}",
    response_model=
        TeacherMaterialResponse,
)
def api_teacher_material(
    material_id: int,
    current_user: User = Depends(
        get_verified_teacher_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    material = (
        get_teacher_material_by_id(
            db,
            material_id,
        )
    )

    if material is None:
        raise HTTPException(
            status_code=404,
            detail="Materiale non trovato.",
        )

    if (
        material.uploaded_by !=
        current_user.id
    ):
        raise HTTPException(
            status_code=403,
            detail="Non puoi accedere a questo materiale.",
        )

    return material


@app.patch(
    "/teacher/materials/{material_id}",
    response_model=
        TeacherMaterialResponse,
)
def api_teacher_material_update(
    material_id: int,
    request:
        TeacherMaterialUpdate,
    current_user: User = Depends(
        get_verified_teacher_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    material = (
        get_teacher_material_by_id(
            db,
            material_id,
        )
    )

    if material is None:
        raise HTTPException(
            status_code=404,
            detail="Materiale non trovato.",
        )

    try:
        return update_teacher_material(
            db,
            material,
            current_user,
            request,
        )

    except PermissionError as exc:
        raise HTTPException(
            status_code=403,
            detail=str(exc),
        )

    except ValueError as exc:
        raise HTTPException(
            status_code=400,
            detail=str(exc),
        )


@app.delete(
    "/teacher/materials/{material_id}",
)
def api_teacher_material_delete(
    material_id: int,
    current_user: User = Depends(
        get_verified_teacher_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    material = (
        get_teacher_material_by_id(
            db,
            material_id,
        )
    )

    if material is None:
        raise HTTPException(
            status_code=404,
            detail="Materiale non trovato.",
        )

    try:
        delete_teacher_material(
            db,
            material,
            current_user,
        )

    except PermissionError as exc:
        raise HTTPException(
            status_code=403,
            detail=str(exc),
        )

    return {
        "success":
            True,
    }


@app.get(
    "/subjects/{subject_id}/teacher-materials",
    response_model=list[
        TeacherMaterialResponse
    ],
)
def api_subject_teacher_materials(
    subject_id: int,
    current_user: User = Depends(
        get_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    return get_accessible_teacher_materials_for_user(
        db,
        user_id=current_user.id,
        subject_id=subject_id,
    )

@app.get(
    "/teacher-materials/{material_id}/download",
)
async def api_student_teacher_material_download(
    material_id: int,
    current_user: User = Depends(
        get_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    material = (
        get_teacher_material_by_id(
            db,
            material_id,
        )
    )

    if material is None:
        raise HTTPException(
            status_code=404,
            detail="Materiale non trovato.",
        )

    if (
        getattr(
            material,
            "status",
            "active",
        ) != "active"
        or not getattr(
            material,
            "is_active",
            True,
        )
    ):
        raise HTTPException(
            status_code=404,
            detail="Materiale non trovato.",
        )

    can_access = (
        can_user_access_teacher_material(
            db,
            user_id=current_user.id,
            material_id=material.id,
        )
    )

    if not can_access:
        raise HTTPException(
            status_code=404,
            detail="Materiale non trovato.",
        )

    return await private_blob_response(
        stored_name=(
            material.stored_name
        ),
        original_name=(
            material.original_name
        ),
        mime_type=(
            material.mime_type
        ),
        inline=False,
    )

@app.get(
    "/admin/teacher-materials/{material_id}/file",
)
async def api_admin_teacher_material_file(
    material_id: int,
    current_user: User = Depends(
        get_admin_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    material = (
        db.query(
            TeacherMaterial,
        )
        .filter(
            TeacherMaterial.id ==
            material_id,
        )
        .first()
    )

    if material is None:
        raise HTTPException(
            status_code=404,
            detail="Materiale non trovato.",
        )

    return await private_blob_response(
        stored_name=(
            material.stored_name
        ),
        original_name=(
            material.original_name
        ),
        mime_type=(
            material.mime_type
        ),
        inline=True,
    )


@app.get(
    "/admin/teacher-materials/{material_id}/download",
)
async def api_admin_teacher_material_download(
    material_id: int,
    current_user: User = Depends(
        get_admin_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    material = (
        db.query(
            TeacherMaterial,
        )
        .filter(
            TeacherMaterial.id ==
            material_id,
        )
        .first()
    )

    if material is None:
        raise HTTPException(
            status_code=404,
            detail="Materiale non trovato.",
        )

    return await private_blob_response(
        stored_name=(
            material.stored_name
        ),
        original_name=(
            material.original_name
        ),
        mime_type=(
            material.mime_type
        ),
        inline=False,
    )


@app.get(
    "/admin/group-materials/{material_id}/file",
)
async def api_admin_group_material_file(
    material_id: int,
    current_user: User = Depends(
        get_admin_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    material = (
        db.query(
            GroupMaterial,
        )
        .filter(
            GroupMaterial.id ==
            material_id,
        )
        .first()
    )

    if material is None:
        raise HTTPException(
            status_code=404,
            detail="Materiale non trovato.",
        )

    return await private_blob_response(
        stored_name=(
            material.stored_name
        ),
        original_name=(
            material.original_name
        ),
        mime_type=(
            material.mime_type
        ),
        inline=True,
    )


@app.get(
    "/admin/group-materials/{material_id}/download",
)
async def api_admin_group_material_download(
    material_id: int,
    current_user: User = Depends(
        get_admin_user,
    ),
    db: Session = Depends(
        get_db,
    ),
):
    material = (
        db.query(
            GroupMaterial,
        )
        .filter(
            GroupMaterial.id ==
            material_id,
        )
        .first()
    )

    if material is None:
        raise HTTPException(
            status_code=404,
            detail="Materiale non trovato.",
        )

    return await private_blob_response(
        stored_name=(
            material.stored_name
        ),
        original_name=(
            material.original_name
        ),
        mime_type=(
            material.mime_type
        ),
        inline=False,
    )

# ============================================================================
# ROUTER MATERIALI - VERIFICA FINALE DI REGISTRAZIONE
# ============================================================================
#
# Mantiene idempotente la registrazione dei router materiali anche in caso di
# refactoring dell'ordine di inizializzazione di main.py.
#
def _ensure_router_registered(router, expected_prefix: str) -> None:
    existing_paths = {
        getattr(route, "path", "")
        for route in app.routes
    }

    if not any(
        path == expected_prefix or path.startswith(f"{expected_prefix}/")
        for path in existing_paths
    ):
        app.include_router(router)


_ensure_router_registered(
    personal_material_router,
    "/personal-materials",
)
_ensure_router_registered(
    material_share_router,
    "/material-shares",
)
_ensure_router_registered(
    student_material_request_router,
    "/student-material-requests",
)
_ensure_router_registered(
    teacher_material_request_router,
    "/teacher-material-requests",
)

# Domande degli studenti e racconti d'esame.
from routes.faq import router as faq_router  # noqa: E402
_ensure_router_registered(faq_router, "/faq")


from routes.dictionary import router as dictionary_router  # noqa: E402
_ensure_router_registered(dictionary_router, '/dictionary')


# Calendario accademico (lezioni, sessioni, appelli, promemoria).
from routes.academic_calendar import router as academic_calendar_router  # noqa: E402

_ensure_router_registered(
    academic_calendar_router,
    "/calendar",
)


# Dizionario: registro delle fonti e moderazione delle bozze (v17).
from routes.dictionary_moderation import router as dictionary_moderation_router  # noqa: E402

_ensure_router_registered(
    dictionary_moderation_router,
    "/dictionary/drafts",
)


# Esercizi dei nuovi tipi, flashcard, banca esercizi (v18).
from routes.exercises import router as exercises_router  # noqa: E402

_ensure_router_registered(
    exercises_router,
    "/exercises/catalog",
)

# Allegati delle domande (immagini e documenti): l'app li chiedeva ma la route mancava (v18).
from routes.exercises import question_content_router  # noqa: E402

_ensure_router_registered(
    question_content_router,
    "/question-attachments/content",
)

# MEGA: sorgenti e copie persistenti verso Drive.
from routes.mega_storage import router as mega_storage_router
app.include_router(mega_storage_router)

from routes.temporary_transfers import router as temporary_transfers_router
app.include_router(temporary_transfers_router)

# v26: struttura del catalogo (togli/ripristina/elimina da Drive), verifica Drive,
# registro diagnostico e caricamenti degli studenti verso MEGA.
from routes.admin_catalog_structure import router as admin_catalog_structure_router  # noqa: E402
from routes.admin_catalog_structure import diagnostics_router as admin_diagnostics_router  # noqa: E402
from routes.student_temporary_transfers import router as student_temporary_transfers_router  # noqa: E402
app.include_router(admin_catalog_structure_router)
app.include_router(admin_diagnostics_router)
app.include_router(student_temporary_transfers_router)

# v30: impostazioni pubbliche del catalogo (partenza delle Dispense per gli ospiti).
from routes.admin_catalog_structure import public_catalog_router  # noqa: E402
app.include_router(public_catalog_router)

# Struttura del catalogo ad albero (pulsante «Struttura Drive»).
from routes.admin_catalog_tree import router as admin_catalog_tree_router  # noqa: E402
app.include_router(admin_catalog_tree_router)

# File degli utenti su Google Drive al posto di Blob (api/blob-upload.ts inoltra qui).
from routes.drive_uploads import router as drive_uploads_router  # noqa: E402
app.include_router(drive_uploads_router)

# Promozione a docente: richiesta dello studente dal profilo, decisione dell'admin.
from routes.teacher_promotion import router as teacher_promotion_router  # noqa: E402
app.include_router(teacher_promotion_router)

# Fonti degli avvisi gestite dall'admin (Admin Panel → Istituzione).
from routes.notice_sources import router as notice_sources_router  # noqa: E402
app.include_router(notice_sources_router)

# Continuità di accesso e punti (Admin Panel → Account).
from routes.user_engagement import router as user_engagement_router  # noqa: E402
app.include_router(user_engagement_router)

# Aggiornamenti dell'app (Admin Panel → Aggiornamenti dell'app).
from routes.admin_app_config import router as admin_app_config_router  # noqa: E402
app.include_router(admin_app_config_router)
from routes.admin_permissions import router as admin_permissions_router  # noqa: E402
app.include_router(admin_permissions_router)
from routes.app_scene import router as app_scene_router  # noqa: E402
app.include_router(app_scene_router)

# Moduli «Contattaci» e «Segnala un contenuto» del sito: arrivano per email a StudentLab.
from routes.site_contact import router as site_contact_router  # noqa: E402
app.include_router(site_contact_router)

# Verifica percorsi e corsi aggiunti al catalogo: strumenti dell'admin (associa, correggi, passi facoltativi).
from routes.academic_catalog_setup import router as academic_catalog_setup_router  # noqa: E402
app.include_router(academic_catalog_setup_router)

# Blocchi tra utenti visti dagli admin (chi, quando, perché) e sblocco per conto dell'utente.
from routes.admin_user_blocks import router as admin_user_blocks_router  # noqa: E402
app.include_router(admin_user_blocks_router)

# Avvisi «In evidenza»: un amministratore fissa in alto un avviso.
from routes.news_pins import router as news_pins_router  # noqa: E402
app.include_router(news_pins_router)

# Admin → Sicurezza → Visibilità nella community.
from routes.admin_community_visibility import router as admin_community_visibility_router  # noqa: E402
app.include_router(admin_community_visibility_router)

# Admin → Catalogo → Domini email degli atenei.
from routes.admin_email_domains import router as admin_email_domains_router  # noqa: E402
app.include_router(admin_email_domains_router)

# Admin → Utenti → Modifica account (motivo obbligatorio e registro delle modifiche).
from routes.admin_account_edit import router as admin_account_edit_router  # noqa: E402
app.include_router(admin_account_edit_router)

# Esercitazioni: punteggio, classifica e peso delle materie (CFU).
from routes.game import router as game_router  # noqa: E402
app.include_router(game_router)

# Sfide con avversario offline, badge e Richieste (le conversazioni nate da «Contatta»).
from routes.game_challenges import router as game_challenges_router  # noqa: E402
from routes.game_challenge_modes import router as game_challenge_modes_router  # noqa: E402
from routes.contact_threads import router as contact_threads_router  # noqa: E402
app.include_router(game_challenges_router)
app.include_router(game_challenge_modes_router)
from routes.game_guest_challenges import router as game_guest_challenges_router  # noqa: E402
app.include_router(game_guest_challenges_router)
app.include_router(contact_threads_router)

# Medaglie per argomento (profilo e Catalogo → Medaglie).
from routes.game_medals import router as game_medals_router  # noqa: E402
app.include_router(game_medals_router)
