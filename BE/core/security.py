from fastapi import (
    Depends,
    HTTPException,
    Request,
    status,
)

from fastapi.security import (
    HTTPAuthorizationCredentials,
    HTTPBearer,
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

from models.user import (
    User,
)

from services.auth import (
    decode_access_token,
)

from services.user import (
    get_user_by_id,
)


security = HTTPBearer()

optional_security = HTTPBearer(
    auto_error=False,
)


ADMIN_ROLES = {
    "admin",
    "creator",
}


def require_active_user(
    user: User,
) -> User:
    if not user.is_active:
        raise HTTPException(
            status_code=(
                status.HTTP_403_FORBIDDEN
            ),
            detail=(
                "Account non attivo."
            ),
        )

    return user


def require_verified_email(
    user: User,
) -> User:
    if (
        user.email_verified_at
        is None
    ):
        raise HTTPException(
            status_code=(
                status.HTTP_403_FORBIDDEN
            ),
            detail=(
                "Verifica la tua email "
                "prima di continuare."
            ),
        )

    return user


def require_authenticated_user(
    user: User,
) -> User:
    require_active_user(
        user,
    )

    require_verified_email(
        user,
    )

    return user


def get_current_user(
    credentials: HTTPAuthorizationCredentials = Depends(
        security,
    ),
    db: Session = Depends(
        get_db,
    ),
) -> User:
    user_id = decode_access_token(
        token=(
            credentials.credentials
        ),
        secret_key=(
            settings.secret_key
        ),
    )

    if user_id is None:
        raise HTTPException(
            status_code=(
                status.HTTP_401_UNAUTHORIZED
            ),
            detail=(
                "Token non valido o scaduto."
            ),
        )

    user = get_user_by_id(
        db,
        user_id,
    )

    if user is None:
        raise HTTPException(
            status_code=(
                status.HTTP_401_UNAUTHORIZED
            ),
            detail=(
                "Utente non trovato."
            ),
        )

    require_authenticated_user(
        user,
    )

    # Continuità di accesso: al massimo una scrittura al giorno per utente.
    from services.user_engagement import record_daily_access
    record_daily_access(user.id)

    return user


def get_optional_current_user(
    credentials: HTTPAuthorizationCredentials | None = Depends(
        optional_security,
    ),
    db: Session = Depends(
        get_db,
    ),
) -> User | None:
    if credentials is None:
        return None

    user_id = decode_access_token(
        token=(
            credentials.credentials
        ),
        secret_key=(
            settings.secret_key
        ),
    )

    if user_id is None:
        raise HTTPException(
            status_code=(
                status.HTTP_401_UNAUTHORIZED
            ),
            detail=(
                "Token non valido o scaduto."
            ),
        )

    user = get_user_by_id(
        db,
        user_id,
    )

    if user is None:
        raise HTTPException(
            status_code=(
                status.HTTP_401_UNAUTHORIZED
            ),
            detail=(
                "Utente non trovato."
            ),
        )

    require_authenticated_user(
        user,
    )

    return user


def _admin_route_path(request: Request) -> str:
    """Indirizzo della rotta (es. /admin/users/{user_id}) per i permessi per area degli admin."""
    route = request.scope.get("route")
    return getattr(route, "path", None) or request.url.path


def get_admin_user(
    current_user: User = Depends(
        get_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
    route_path: str = Depends(
        _admin_route_path,
    ),
) -> User:
    user = get_user_by_id(
        db,
        current_user.id,
    )

    if user is None:
        raise HTTPException(
            status_code=(
                status.HTTP_401_UNAUTHORIZED
            ),
            detail=(
                "Utente non trovato."
            ),
        )

    require_authenticated_user(
        user,
    )

    role = (
        user.role
        or ""
    ).strip().lower()

    if role not in ADMIN_ROLES:
        raise HTTPException(
            status_code=(
                status.HTTP_403_FORBIDDEN
            ),
            detail=(
                "Accesso riservato "
                "agli amministratori."
            ),
        )

    # Creator: tutto. Admin: solo le aree concesse dal creator (services/admin_permissions.py).
    # (chiamata diretta da codice o test, senza richiesta: route_path non è un testo e il controllo si salta)
    if isinstance(route_path, str):
        from services.admin_permissions import check_request
        denied = check_request(user, route_path)
        if denied:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail=denied,
            )

    return user


def get_verified_teacher_user(
    current_user: User = Depends(
        get_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
) -> User:
    user = get_user_by_id(
        db,
        current_user.id,
    )

    if user is None:
        raise HTTPException(
            status_code=(
                status.HTTP_401_UNAUTHORIZED
            ),
            detail=(
                "Utente non trovato."
            ),
        )

    require_authenticated_user(
        user,
    )

    role = (
        user.role
        or ""
    ).strip().lower()

    if role != "teacher":
        raise HTTPException(
            status_code=(
                status.HTTP_403_FORBIDDEN
            ),
            detail=(
                "Accesso riservato "
                "ai docenti."
            ),
        )

    teacher_status = (
        user.teacher_verification_status
        or ""
    ).strip().lower()

    if (
        teacher_status !=
        "verified"
    ):
        raise HTTPException(
            status_code=(
                status.HTTP_403_FORBIDDEN
            ),
            detail=(
                "Docente non ancora "
                "verificato."
            ),
        )

    return user


def get_verified_teacher(
    current_user: User = Depends(
        get_verified_teacher_user,
    ),
) -> User:
    return current_user


def get_creator_user(
    current_user: User = Depends(
        get_current_user,
    ),
    db: Session = Depends(
        get_db,
    ),
) -> User:
    user = get_user_by_id(
        db,
        current_user.id,
    )

    if user is None:
        raise HTTPException(
            status_code=(
                status.HTTP_401_UNAUTHORIZED
            ),
            detail=(
                "Utente non trovato."
            ),
        )

    require_authenticated_user(
        user,
    )

    role = (
        user.role
        or ""
    ).strip().lower()

    if role != "creator":
        raise HTTPException(
            status_code=(
                status.HTTP_403_FORBIDDEN
            ),
            detail=(
                "Accesso riservato "
                "al creator."
            ),
        )

    return user