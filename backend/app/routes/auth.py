
import base64
import hashlib
import hmac
import json
import os
import re
import secrets
import time

from datetime import datetime, timezone
from pathlib import Path

from dotenv import load_dotenv
import httpx
from fastapi import APIRouter, Header, HTTPException, Request
from pydantic import BaseModel, EmailStr, Field
from psycopg2 import errors

from app.database.connection import get_connection


# ============================================================
# CONFIGURATION
# ============================================================

ENV_FILE = Path(__file__).resolve().parents[2] / ".env"
load_dotenv(dotenv_path=ENV_FILE, override=False)

router = APIRouter()

DEFAULT_ADMIN_USERNAME = "admin"
DEFAULT_ADMIN_EMAIL = "admin@fruitscan.local"
DEFAULT_ADMIN_PASSWORD = os.getenv("DEFAULT_ADMIN_PASSWORD", "")

PASSWORD_ITERATIONS = 600_000

OTP_LIFETIME_MINUTES = 5
OTP_MAX_ATTEMPTS = 5
OTP_RESEND_SECONDS = 60

SECURITY_ANSWER_MAX_ATTEMPTS = 5
SECURITY_ANSWER_LOCK_MINUTES = 15

TOKEN_LIFETIME_SECONDS = 60 * 60 * 8

OTP_SECRET = os.getenv("OTP_SECRET", "").strip()
AUTH_TOKEN_SECRET = os.getenv("AUTH_TOKEN_SECRET", "").strip()
SECURITY_ANSWER_SECRET = os.getenv("SECURITY_ANSWER_SECRET", "").strip()

EMAIL_SERVICE_URL = os.getenv(
    "EMAIL_SERVICE_URL",
    "http://127.0.0.1:3001",
).strip().rstrip("/")

TURNSTILE_SECRET_KEY = os.getenv("TURNSTILE_SECRET_KEY", "").strip()

EMAIL_SERVICE_SECRET = os.getenv(
    "EMAIL_SERVICE_SECRET",
    "",
).strip()


# ============================================================
# SECURITY QUESTIONS
# ============================================================

SECURITY_QUESTIONS = {
    "Q1": "What was the name of your first pet?",
    "Q2": "Who was your best friend in elementary school?",
    "Q3": "What was the name of your favorite high school teacher?",
    "Q4": "What is your mother's maiden first name?",
    "Q5": "What street did you live on in Grade 1?",
    "Q6": "What was the first song you learned by heart?",
    "Q7": "What was the name of your elementary school?",
    "Q8": "What was the first dish you learned to cook?",
}


# ============================================================
# REQUEST MODELS
# ============================================================

class SecurityAnswerInput(BaseModel):
    question_id: str = Field(min_length=2, max_length=10)
    answer: str = Field(min_length=1, max_length=200)


class UserRegister(BaseModel):
    username: str = Field(min_length=3, max_length=50)
    email: EmailStr
    password: str = Field(min_length=8, max_length=128)
    first_name: str = Field(default="", max_length=100)
    last_name: str = Field(default="", max_length=100)
    security_questions: list[SecurityAnswerInput] = Field(
        min_length=3,
        max_length=3,
    )


class UserLogin(BaseModel):
    username: str = Field(min_length=1, max_length=255)
    password: str = Field(min_length=1, max_length=128)


class CompleteLogin(BaseModel):
    challenge: str = Field(min_length=1, max_length=128)
    captcha_token: str = Field(min_length=1, max_length=4096)


class VerifyEmailRequest(BaseModel):
    email: EmailStr
    code: str = Field(pattern=r"^[0-9]{6}$")


class ResendOTPRequest(BaseModel):
    email: EmailStr


class LoginOTPVerifyRequest(BaseModel):
    email: EmailStr
    code: str = Field(pattern=r"^[0-9]{6}$")


class ForgotPasswordEmailRequest(BaseModel):
    email: EmailStr


class VerifySecurityAnswersRequest(BaseModel):
    email: EmailStr
    answers: list[SecurityAnswerInput] = Field(
        min_length=3,
        max_length=3,
    )


class ResetPasswordRequest(BaseModel):
    email: EmailStr
    code: str = Field(pattern=r"^[0-9]{6}$")
    new_password: str = Field(min_length=8, max_length=128)


# ============================================================
# RESPONSE HELPERS
# ============================================================

def _error(message: str) -> dict:
    return {
        "status": "error",
        "message": message,
    }


def _to_user(row) -> dict:
    return {
        "id": row[0],
        "username": row[1],
        "email": row[2],
        "role": row[3] or "user",
        "first_name": row[4] or "",
        "last_name": row[5] or "",
        "is_active": bool(row[6]) if len(row) > 6 else True,
        "is_verified": bool(row[7]) if len(row) > 7 else False,
    }


def _success(message: str, user: dict, token: str) -> dict:
    return {
        "status": "success",
        "message": message,
        "user": user,
        **user,
        "access_token": token,
        "token_type": "bearer",
    }


# ============================================================
# PASSWORD VALIDATION AND HASHING
# ============================================================

def _valid_password(password: str) -> bool:
    if not 8 <= len(password) <= 128:
        return False

    if re.search(r"\s", password):
        return False

    if not re.search(r"[A-Z]", password):
        return False

    if not re.search(r"[a-z]", password):
        return False

    if not re.search(r"[0-9]", password):
        return False

    if not re.search(r"[!@#$%^&*]", password):
        return False

    return True


def _hash_password(password: str) -> str:
    salt = secrets.token_bytes(16)

    hashed = hashlib.pbkdf2_hmac(
        "sha256",
        password.encode("utf-8"),
        salt,
        PASSWORD_ITERATIONS,
    )

    return (
        f"pbkdf2_sha256${PASSWORD_ITERATIONS}$"
        f"{salt.hex()}${hashed.hex()}"
    )


def _verify_password(password: str, stored: str) -> bool:
    """
    Supports old password hashes, including 6,000 iterations,
    and current hashes using 600,000 iterations.
    """

    try:
        if not stored or not stored.startswith("pbkdf2_sha256$"):
            return False

        algorithm, iterations_text, salt_hex, hash_hex = stored.split("$")
        iterations = int(iterations_text)

        if algorithm != "pbkdf2_sha256":
            return False

        # Allow legacy hashes while maintaining a safe upper limit.
        if not 1_000 <= iterations <= 2_000_000:
            return False

        salt = bytes.fromhex(salt_hex)
        expected = bytes.fromhex(hash_hex)

        if len(salt) != 16 or len(expected) != 32:
            return False

        calculated = hashlib.pbkdf2_hmac(
            "sha256",
            password.encode("utf-8"),
            salt,
            iterations,
        )

        return hmac.compare_digest(calculated, expected)

    except (ValueError, TypeError, AttributeError):
        return False


def _needs_password_rehash(stored: str) -> bool:
    try:
        parts = stored.split("$")

        if len(parts) != 4:
            return True

        algorithm, iterations_text, salt_hex, hash_hex = parts

        if algorithm != "pbkdf2_sha256":
            return True

        iterations = int(iterations_text)

        return iterations < PASSWORD_ITERATIONS

    except (ValueError, TypeError, AttributeError):
        return True


# ============================================================
# SECURITY ANSWER HASHING
# ============================================================

def _normalize_answer(answer: str) -> str:
    return " ".join(answer.strip().lower().split())


def _hash_security_answer(
    user_id: int,
    question_id: str,
    answer: str,
) -> str:

    if not SECURITY_ANSWER_SECRET:
        raise RuntimeError("SECURITY_ANSWER_SECRET is missing.")

    normalized = _normalize_answer(answer)

    message = (
        f"{user_id}:{question_id}:{normalized}"
    ).encode("utf-8")

    return hmac.new(
        SECURITY_ANSWER_SECRET.encode("utf-8"),
        message,
        hashlib.sha256,
    ).hexdigest()


def _verify_security_answer(
    user_id: int,
    question_id: str,
    answer: str,
    stored_hash: str,
) -> bool:

    try:
        submitted_hash = _hash_security_answer(
            user_id,
            question_id,
            answer,
        )

        return hmac.compare_digest(
            submitted_hash,
            stored_hash,
        )

    except (ValueError, TypeError, RuntimeError):
        return False


# ============================================================
# SECURITY ANSWER ATTEMPT PROTECTION
# Requires security_answer_attempts table.
# ============================================================

def _get_security_attempts(cursor, user_id: int):
    cursor.execute(
        """
        SELECT attempts, locked_until
        FROM security_answer_attempts
        WHERE user_id = %s
        FOR UPDATE;
        """,
        (user_id,),
    )

    return cursor.fetchone()


def _record_security_failure(cursor, user_id: int, attempts: int):
    new_attempts = attempts + 1

    if new_attempts >= SECURITY_ANSWER_MAX_ATTEMPTS:
        cursor.execute(
            """
            INSERT INTO security_answer_attempts (
                user_id,
                attempts,
                locked_until,
                updated_at
            )
            VALUES (
                %s,
                %s,
                NOW() + INTERVAL '15 minutes',
                NOW()
            )
            ON CONFLICT (user_id)
            DO UPDATE SET
                attempts = EXCLUDED.attempts,
                locked_until = EXCLUDED.locked_until,
                updated_at = NOW();
            """,
            (user_id, new_attempts),
        )
    else:
        cursor.execute(
            """
            INSERT INTO security_answer_attempts (
                user_id,
                attempts,
                locked_until,
                updated_at
            )
            VALUES (%s, %s, NULL, NOW())
            ON CONFLICT (user_id)
            DO UPDATE SET
                attempts = EXCLUDED.attempts,
                locked_until = NULL,
                updated_at = NOW();
            """,
            (user_id, new_attempts),
        )


def _clear_security_attempts(cursor, user_id: int):
    cursor.execute(
        """
        DELETE FROM security_answer_attempts
        WHERE user_id = %s;
        """,
        (user_id,),
    )


# ============================================================
# EMAIL SERVICE AND OTP
# ============================================================

def _email_configured() -> bool:
    return bool(
        OTP_SECRET
        and EMAIL_SERVICE_URL
        and EMAIL_SERVICE_SECRET
    )


def _hash_otp(email: str, code: str) -> str:
    if not OTP_SECRET:
        raise RuntimeError("OTP_SECRET is missing.")

    message = f"{email.lower()}:{code}".encode("utf-8")

    return hmac.new(
        OTP_SECRET.encode("utf-8"),
        message,
        hashlib.sha256,
    ).hexdigest()


def _create_otp() -> str:
    return f"{secrets.randbelow(1_000_000):06d}"


def _send_otp_email(email: str, code: str) -> None:
    if not _email_configured():
        raise RuntimeError(
            "Email service is not configured. Check backend/.env."
        )

    try:
        response = httpx.post(
            f"{EMAIL_SERVICE_URL}/send-otp",
            json={
                "email": email,
                "code": code,
            },
            headers={
                "x-email-service-secret": EMAIL_SERVICE_SECRET,
            },
            timeout=25.0,
        )

        response.raise_for_status()

    except httpx.HTTPError as exc:
        raise RuntimeError(
            "Node.js email service request failed."
        ) from exc

    try:
        result = response.json()
    except ValueError as exc:
        raise RuntimeError(
            "Email service returned an invalid response."
        ) from exc

    if not isinstance(result, dict) or result.get("status") != "success":
        raise RuntimeError(
            "Email service did not confirm delivery."
        )


def _check_expiration(expires_at) -> bool:
    if expires_at is None:
        return False

    if expires_at.tzinfo is None:
        expires_at = expires_at.replace(tzinfo=timezone.utc)

    return expires_at > datetime.now(timezone.utc)


def _seconds_since(sent_at) -> float:
    if sent_at is None:
        return OTP_RESEND_SECONDS

    if sent_at.tzinfo is None:
        sent_at = sent_at.replace(tzinfo=timezone.utc)

    return (
        datetime.now(timezone.utc) - sent_at
    ).total_seconds()


# ============================================================
# SIGNED ACCESS TOKENS
# ============================================================

def _b64_encode(value: bytes) -> str:
    return (
        base64.urlsafe_b64encode(value)
        .rstrip(b"=")
        .decode("ascii")
    )


def _b64_decode(value: str) -> bytes:
    return base64.urlsafe_b64decode(
        value + "=" * (-len(value) % 4)
    )


def _create_access_token(user_id: int, role: str) -> str:
    if not AUTH_TOKEN_SECRET:
        raise RuntimeError("AUTH_TOKEN_SECRET is missing.")

    payload = {
        "sub": str(user_id),
        "role": role,
        "exp": int(time.time()) + TOKEN_LIFETIME_SECONDS,
    }

    body = _b64_encode(
        json.dumps(
            payload,
            separators=(",", ":"),
        ).encode("utf-8")
    )

    signature = hmac.new(
        AUTH_TOKEN_SECRET.encode("utf-8"),
        body.encode("ascii"),
        hashlib.sha256,
    ).digest()

    return f"{body}.{_b64_encode(signature)}"


def _read_access_token(
    authorization: str | None,
) -> dict | None:

    if not authorization or not AUTH_TOKEN_SECRET:
        return None

    scheme, separator, token = authorization.partition(" ")

    if (
        not separator
        or scheme.lower() != "bearer"
        or not token.strip()
    ):
        return None

    try:
        body, signature_text = token.strip().split(".", 1)

        expected_signature = hmac.new(
            AUTH_TOKEN_SECRET.encode("utf-8"),
            body.encode("ascii"),
            hashlib.sha256,
        ).digest()

        supplied_signature = _b64_decode(signature_text)

        if not hmac.compare_digest(
            expected_signature,
            supplied_signature,
        ):
            return None

        payload = json.loads(_b64_decode(body))

        if not isinstance(payload, dict):
            return None

        user_id = payload.get("sub")
        role = payload.get("role")
        expires_at = payload.get("exp")

        if not user_id or not role or expires_at is None:
            return None

        int(user_id)

        if not isinstance(role, str):
            return None

        if int(expires_at) <= int(time.time()):
            return None

        return payload

    except (
        ValueError,
        TypeError,
        KeyError,
        AttributeError,
        UnicodeError,
        json.JSONDecodeError,
    ):
        return None


# ============================================================
# DEFAULT ADMIN
# ============================================================

def ensure_default_admin() -> bool:
    if not DEFAULT_ADMIN_PASSWORD:
        print(
            "DEFAULT ADMIN NOT CREATED: "
            "set DEFAULT_ADMIN_PASSWORD in .env"
        )
        return False

    connection = None
    cursor = None

    try:
        connection = get_connection()
        cursor = connection.cursor()

        cursor.execute(
            """
            SELECT id, username, email, role
            FROM users
            WHERE LOWER(username) = LOWER(%s)
               OR LOWER(email) = LOWER(%s)
            LIMIT 1;
            """,
            (
                DEFAULT_ADMIN_USERNAME,
                DEFAULT_ADMIN_EMAIL,
            ),
        )

        existing = cursor.fetchone()

        if existing:
            connection.rollback()

            is_default_admin = (
                str(existing[1]).lower() == DEFAULT_ADMIN_USERNAME.lower()
                and str(existing[2]).lower() == DEFAULT_ADMIN_EMAIL.lower()
                and existing[3] == "admin"
            )
            if not is_default_admin:
                print("DEFAULT ADMIN CONFLICT: username/email belongs to another account.")
            return is_default_admin

        cursor.execute(
            """
            INSERT INTO users (
                username,
                email,
                password_hash,
                role,
                first_name,
                last_name,
                is_verified,
                is_active
            )
            VALUES (
                %s, %s, %s, 'admin', %s, %s, TRUE, TRUE
            );
            """,
            (
                DEFAULT_ADMIN_USERNAME,
                DEFAULT_ADMIN_EMAIL,
                _hash_password(DEFAULT_ADMIN_PASSWORD),
                "System",
                "Administrator",
            ),
        )

        connection.commit()
        return True

    except errors.UniqueViolation:
        if connection is not None:
            connection.rollback()
        return False

    except Exception as exc:
        if connection is not None:
            connection.rollback()

        print(
            "DEFAULT ADMIN ERROR:",
            type(exc).__name__,
            str(exc),
        )
        return False

    finally:
        if cursor is not None:
            cursor.close()

        if connection is not None:
            connection.close()


# ============================================================
# REGISTER
# ============================================================

@router.post("/register")
def register(user: UserRegister):
    connection = None
    cursor = None

    if not _email_configured():
        return _error(
            "Email verification is not configured. "
            "Check EMAIL_SERVICE_URL, EMAIL_SERVICE_SECRET, and OTP_SECRET."
        )

    if not SECURITY_ANSWER_SECRET:
        return _error(
            "Security answer configuration is missing on the server."
        )

    username = user.username.strip()
    email = str(user.email).strip().lower()

    if not re.fullmatch(r"[A-Za-z0-9_.-]{3,50}", username):
        return _error(
            "Username must be 3-50 characters and contain only "
            "letters, numbers, dots, underscores, or hyphens."
        )

    if not _valid_password(user.password):
        return _error(
            "Password must contain uppercase and lowercase letters, "
            "a number, a special character (!@#$%^&*), and no spaces."
        )

    question_ids = [
        item.question_id.strip().upper()
        for item in user.security_questions
    ]

    if len(set(question_ids)) != 3:
        return _error(
            "Please select three different security questions."
        )

    if any(
        question_id not in SECURITY_QUESTIONS
        for question_id in question_ids
    ):
        return _error("Invalid security question selected.")

    if any(
        not _normalize_answer(item.answer)
        for item in user.security_questions
    ):
        return _error(
            "Please provide an answer for every security question."
        )

    code = _create_otp()
    otp_hash = _hash_otp(email, code)

    try:
        connection = get_connection()
        cursor = connection.cursor()

        cursor.execute(
            """
            INSERT INTO users (
                username,
                email,
                password_hash,
                role,
                first_name,
                last_name,
                is_verified,
                email_otp_hash,
                email_otp_expires_at,
                email_otp_attempts,
                email_otp_sent_at
            )
            VALUES (
                %s, %s, %s, 'user', %s, %s, FALSE,
                %s, NOW() + INTERVAL '5 minutes', 0, NOW()
            )
            RETURNING id;
            """,
            (
                username,
                email,
                _hash_password(user.password),
                user.first_name.strip(),
                user.last_name.strip(),
                otp_hash,
            ),
        )

        user_id = cursor.fetchone()[0]

        for item in user.security_questions:
            question_id = item.question_id.strip().upper()

            answer_hash = _hash_security_answer(
                user_id,
                question_id,
                item.answer,
            )

            cursor.execute(
                """
                INSERT INTO user_security_answers (
                    user_id,
                    question_id,
                    answer_hash
                )
                VALUES (%s, %s, %s);
                """,
                (
                    user_id,
                    question_id,
                    answer_hash,
                ),
            )

        _send_otp_email(email, code)
        connection.commit()

        return {
            "status": "success",
            "message": "Verification code sent. Check your email.",
            "email": email,
            "requires_verification": True,
        }

    except errors.UniqueViolation:
        if connection is not None:
            connection.rollback()
        return _error("Username or email already exists.")

    except Exception as exc:
        if connection is not None:
            connection.rollback()

        print(
            "REGISTER ERROR:",
            type(exc).__name__,
            str(exc),
        )

        return _error(
            "Registration could not be completed. "
            "Check the backend and email service."
        )

    finally:
        if cursor is not None:
            cursor.close()

        if connection is not None:
            connection.close()


# ============================================================
# VERIFY REGISTRATION EMAIL
# ============================================================

@router.post("/register/verify")
def verify_email(request: VerifyEmailRequest):
    connection = None
    cursor = None

    email = str(request.email).strip().lower()

    try:
        connection = get_connection()
        cursor = connection.cursor()

        cursor.execute(
            """
            SELECT id, is_verified, email_otp_hash,
                   email_otp_expires_at, email_otp_attempts
            FROM users
            WHERE LOWER(email) = LOWER(%s)
            FOR UPDATE;
            """,
            (email,),
        )

        row = cursor.fetchone()

        if row is None:
            connection.rollback()
            return _error("Invalid email or verification code.")

        user_id, verified, stored_hash, expires_at, attempts = row

        if verified:
            connection.rollback()
            return {
                "status": "success",
                "message": "Email is already verified.",
            }

        if not stored_hash or not expires_at:
            connection.rollback()
            return _error(
                "No active code. Request a new verification code."
            )

        if attempts >= OTP_MAX_ATTEMPTS:
            connection.rollback()
            return _error("Too many attempts. Request a new code.")

        if not _check_expiration(expires_at):
            connection.rollback()
            return _error(
                "Code expired. Request a new verification code."
            )

        submitted_hash = _hash_otp(email, request.code)

        if not hmac.compare_digest(submitted_hash, stored_hash):
            cursor.execute(
                """
                UPDATE users
                SET email_otp_attempts = email_otp_attempts + 1
                WHERE id = %s;
                """,
                (user_id,),
            )

            connection.commit()
            return _error("Invalid email or verification code.")

        cursor.execute(
            """
            UPDATE users
            SET is_verified = TRUE,
                email_otp_hash = NULL,
                email_otp_expires_at = NULL,
                email_otp_attempts = 0,
                email_otp_sent_at = NULL,
                updated_at = NOW()
            WHERE id = %s;
            """,
            (user_id,),
        )

        connection.commit()

        return {
            "status": "success",
            "message": "Email verified successfully. You can now log in.",
        }

    except Exception as exc:
        if connection is not None:
            connection.rollback()

        print(
            "OTP VERIFY ERROR:",
            type(exc).__name__,
            str(exc),
        )

        return _error("Verification failed. Please try again.")

    finally:
        if cursor is not None:
            cursor.close()

        if connection is not None:
            connection.close()


# ============================================================
# RESEND REGISTRATION OTP
# ============================================================

@router.post("/register/resend-otp")
def resend_otp(request: ResendOTPRequest):
    connection = None
    cursor = None

    email = str(request.email).strip().lower()

    if not _email_configured():
        return _error(
            "Email verification is not configured on the server."
        )

    try:
        connection = get_connection()
        cursor = connection.cursor()

        cursor.execute(
            """
            SELECT id, is_verified, email_otp_sent_at
            FROM users
            WHERE LOWER(email) = LOWER(%s)
            FOR UPDATE;
            """,
            (email,),
        )

        row = cursor.fetchone()

        if row is None:
            connection.rollback()
            return _error("Unable to resend code for this account.")

        user_id, verified, sent_at = row

        if verified:
            connection.rollback()
            return _error("This email is already verified.")

        if sent_at is not None:
            if _seconds_since(sent_at) < OTP_RESEND_SECONDS:
                connection.rollback()
                return _error(
                    "Please wait 60 seconds before requesting another code."
                )

        code = _create_otp()
        otp_hash = _hash_otp(email, code)

        cursor.execute(
            """
            UPDATE users
            SET email_otp_hash = %s,
                email_otp_expires_at = NOW() + INTERVAL '5 minutes',
                email_otp_attempts = 0,
                email_otp_sent_at = NOW()
            WHERE id = %s;
            """,
            (otp_hash, user_id),
        )

        _send_otp_email(email, code)
        connection.commit()

        return {
            "status": "success",
            "message": "A new verification code has been sent.",
        }

    except Exception as exc:
        if connection is not None:
            connection.rollback()

        print(
            "OTP RESEND ERROR:",
            type(exc).__name__,
            str(exc),
        )

        return _error(
            "Could not resend the code. Check the email service."
        )

    finally:
        if cursor is not None:
            cursor.close()

        if connection is not None:
            connection.close()


# ============================================================
# LOGIN - PASSWORD + CLOUDFLARE TURNSTILE CAPTCHA
# Registration OTP and password-reset OTP remain unchanged.
# ============================================================

def _verify_login_captcha(token: str, remote_ip: str | None = None) -> bool:
    # Fail closed if the CAPTCHA provider is not configured.
    if not TURNSTILE_SECRET_KEY or not token.strip():
        return False

    payload = {"secret": TURNSTILE_SECRET_KEY, "response": token.strip()}
    if remote_ip:
        payload["remoteip"] = remote_ip

    try:
        response = httpx.post(
            "https://challenges.cloudflare.com/turnstile/v0/siteverify",
            data=payload,
            timeout=10.0,
        )
        response.raise_for_status()
        result = response.json()
        return result.get("success") is True
    except (httpx.HTTPError, ValueError, AttributeError):
        return False


def _login_failure(attempts, seconds=0):
    return {"status": "error", "message": "Too many attempts. Please wait." if seconds else "Invalid username/email or password.", "failed_attempts": attempts, "retry_after": seconds}


@router.post("/login/check-credentials")
def check_credentials(user: UserLogin, request: Request):
    connection = get_connection()
    cursor = connection.cursor()
    try:
        ip = request.client.host if request.client else "unknown"
        identifier = user.username.strip().lower()
        # Serialize attempts from the same IP, including unknown accounts.
        cursor.execute("SELECT pg_advisory_xact_lock(hashtext(%s)::bigint)", ("login-ip:" + ip,))
        cursor.execute("DELETE FROM login_ip_failures WHERE occurred_at <= NOW() - INTERVAL '10 minutes'")
        cursor.execute("SELECT COUNT(*), COALESCE(CEIL(EXTRACT(EPOCH FROM MIN(occurred_at) + INTERVAL '10 minutes' - NOW())),0) FROM login_ip_failures WHERE ip = %s", (ip,))
        count, remaining = cursor.fetchone()
        if count >= 10:
            connection.commit()
            return _login_failure(5, max(1, int(remaining)))
        cursor.execute("""SELECT id, password_hash, is_active, is_verified, failed_login_attempts,
            COALESCE(CEIL(EXTRACT(EPOCH FROM login_locked_until - NOW())),0)
            FROM users WHERE LOWER(username) = %s OR LOWER(email) = %s LIMIT 1 FOR UPDATE""", (identifier, identifier))
        row = cursor.fetchone()
        if row and row[5] > 0:
            connection.commit()
            return _login_failure(row[4], int(row[5]))
        if not row or not _verify_password(user.password, row[1]):
            cursor.execute("INSERT INTO login_ip_failures(ip) VALUES (%s)", (ip,))
            if row:
                attempts = min(row[4] + 1, 1000000)
                seconds = 0 if attempts < 3 else 15 if attempts == 3 else 30 if attempts == 4 else 60
                cursor.execute("UPDATE users SET failed_login_attempts=%s, login_locked_until=NOW()+%s*INTERVAL '1 second' WHERE id=%s", (attempts, seconds, row[0]))
            else:
                attempts = count + 1
                seconds = 0
            connection.commit()
            return _login_failure(attempts, seconds)
        if not row[2] or not row[3]:
            connection.rollback()
            return _error("Account unavailable or email not verified.")
        challenge = secrets.token_urlsafe(32)
        cursor.execute("DELETE FROM login_challenges WHERE expires_at <= NOW() OR user_id=%s", (row[0],))
        cursor.execute("INSERT INTO login_challenges(token_hash,user_id,password_hash,expires_at) VALUES (%s,%s,%s,NOW()+INTERVAL '5 minutes')", (hashlib.sha256(challenge.encode()).hexdigest(),row[0],row[1]))
        connection.commit()
        return {"status":"success", "challenge":challenge, "requires_captcha":True}
    except Exception as exc:
        connection.rollback()
        print("LOGIN CHECK ERROR:", type(exc).__name__)
        return _error("Login failed. Please try again.")
    finally:
        cursor.close()
        connection.close()


@router.post("/login")
def login(user: CompleteLogin):
    if not TURNSTILE_SECRET_KEY or not _verify_login_captcha(user.captcha_token):
        return _error("CAPTCHA verification failed or expired. Please try again.")
    connection = get_connection()
    cursor = connection.cursor()
    try:
        digest = hashlib.sha256(user.challenge.encode()).hexdigest()
        cursor.execute("SELECT user_id FROM login_challenges WHERE token_hash=%s AND expires_at>NOW()", (digest,))
        pending = cursor.fetchone()
        if not pending:
            return _error("Login challenge expired. Please log in again.")
        cursor.execute("""SELECT id, username, email, password_hash, role, first_name, last_name, is_active, is_verified,
            failed_login_attempts, COALESCE(CEIL(EXTRACT(EPOCH FROM login_locked_until-NOW())),0)
            FROM users WHERE id=%s FOR UPDATE""", (pending[0],))
        row = cursor.fetchone()
        cursor.execute("DELETE FROM login_challenges WHERE token_hash=%s AND expires_at>NOW() RETURNING password_hash", (digest,))
        consumed = cursor.fetchone()
        if not row or not consumed or consumed[0] != row[3] or not row[7] or not row[8]:
            connection.commit()
            return _error("Login challenge invalid. Please log in again.")
        if row[10]>0:
            connection.commit()
            return _login_failure(row[9], int(row[10]))
        account = {"id":row[0],"username":row[1],"email":row[2],"role":row[4] or "user","first_name":row[5] or "","last_name":row[6] or "","is_active":True,"is_verified":True}
        token = _create_access_token(row[0], account["role"])
        cursor.execute("UPDATE users SET last_login_at=NOW(), failed_login_attempts=0, login_locked_until=NULL WHERE id=%s", (row[0],))
        cursor.execute("DELETE FROM login_otps WHERE user_id=%s", (row[0],))
        connection.commit()
        return _success("Login successful!", account, token)
    except Exception as exc:
        connection.rollback()
        print("LOGIN ERROR:", type(exc).__name__)
        return _error("Login failed. Please try again.")
    finally:
        cursor.close()
        connection.close()


# Retired routes are deliberately disabled: an old OTP must not
# provide an alternative path that bypasses the new CAPTCHA policy.
@router.post("/login/verify-otp")
def verify_login_otp(request: LoginOTPVerifyRequest):
    raise HTTPException(status_code=410, detail="Login OTP is no longer used. Log in with CAPTCHA.")


@router.post("/login/resend-otp")
def resend_login_otp(request: ForgotPasswordEmailRequest):
    raise HTTPException(status_code=410, detail="Login OTP is no longer used. Log in with CAPTCHA.")


# ============================================================
# FORGOT PASSWORD - GET SECURITY QUESTIONS
# ============================================================

@router.post("/forgot-password/questions")
def get_forgot_password_questions(
    request: ForgotPasswordEmailRequest,
):
    connection = None
    cursor = None

    email = str(request.email).strip().lower()

    try:
        connection = get_connection()
        cursor = connection.cursor()

        cursor.execute(
            """
            SELECT id
            FROM users
            WHERE LOWER(email) = LOWER(%s)
              AND is_verified = TRUE
              AND is_active = TRUE;
            """,
            (email,),
        )

        user_row = cursor.fetchone()

        if user_row is None:
            connection.rollback()
            return _error("Account not found or not available.")

        user_id = user_row[0]

        cursor.execute(
            """
            SELECT question_id
            FROM user_security_answers
            WHERE user_id = %s
            ORDER BY question_id;
            """,
            (user_id,),
        )

        saved_questions = cursor.fetchall()

        if len(saved_questions) != 3:
            connection.rollback()
            return _error(
                "Security questions are not properly configured."
            )

        questions = []

        for row in saved_questions:
            question_id = row[0]

            if question_id in SECURITY_QUESTIONS:
                questions.append({
                    "question_id": question_id,
                    "question": SECURITY_QUESTIONS[question_id],
                })

        connection.commit()

        if len(questions) != 3:
            return _error("Invalid security-question configuration.")

        return {
            "status": "success",
            "message": "Security questions loaded.",
            "questions": questions,
        }

    except Exception as exc:
        if connection is not None:
            connection.rollback()

        print(
            "FORGOT PASSWORD QUESTIONS ERROR:",
            type(exc).__name__,
            str(exc),
        )

        return _error("Could not load security questions.")

    finally:
        if cursor is not None:
            cursor.close()

        if connection is not None:
            connection.close()


# ============================================================
# FORGOT PASSWORD - VERIFY ANSWERS AND SEND OTP
# ============================================================

@router.post("/forgot-password/verify-answers")
def verify_forgot_password_answers(
    request: VerifySecurityAnswersRequest,
):
    connection = None
    cursor = None

    email = str(request.email).strip().lower()

    if not _email_configured():
        return _error("Email service is not configured.")

    if not SECURITY_ANSWER_SECRET:
        return _error("Security answer configuration is missing.")

    question_ids = [
        item.question_id.strip().upper()
        for item in request.answers
    ]

    if len(set(question_ids)) != 3:
        return _error("Invalid security-question submission.")

    if any(
        question_id not in SECURITY_QUESTIONS
        for question_id in question_ids
    ):
        return _error("Invalid security-question submission.")

    try:
        connection = get_connection()
        cursor = connection.cursor()

        cursor.execute(
            """
            SELECT id
            FROM users
            WHERE LOWER(email) = LOWER(%s)
              AND is_verified = TRUE
              AND is_active = TRUE
            FOR UPDATE;
            """,
            (email,),
        )

        user_row = cursor.fetchone()

        if user_row is None:
            connection.rollback()
            return _error("Account not found or not available.")

        user_id = user_row[0]

        attempt_row = _get_security_attempts(cursor, user_id)

        attempts = attempt_row[0] if attempt_row else 0
        locked_until = attempt_row[1] if attempt_row else None

        if locked_until is not None:
            if locked_until.tzinfo is None:
                locked_until = locked_until.replace(
                    tzinfo=timezone.utc
                )

            if locked_until > datetime.now(timezone.utc):
                connection.rollback()
                return _error(
                    "Too many incorrect answers. Please try again later."
                )

            _clear_security_attempts(cursor, user_id)
            attempts = 0

        cursor.execute(
            """
            SELECT question_id, answer_hash
            FROM user_security_answers
            WHERE user_id = %s;
            """,
            (user_id,),
        )

        saved_answers = {
            row[0]: row[1]
            for row in cursor.fetchall()
        }

        if len(saved_answers) != 3:
            connection.rollback()
            return _error(
                "Security questions are not properly configured."
            )

        answers_valid = True

        for item in request.answers:
            question_id = item.question_id.strip().upper()
            stored_hash = saved_answers.get(question_id)

            if not stored_hash or not _verify_security_answer(
                user_id,
                question_id,
                item.answer,
                stored_hash,
            ):
                answers_valid = False
                break

        if not answers_valid:
            _record_security_failure(
                cursor,
                user_id,
                attempts,
            )

            connection.commit()

            if attempts + 1 >= SECURITY_ANSWER_MAX_ATTEMPTS:
                return _error(
                    "Too many incorrect answers. Your account is temporarily locked for 15 minutes."
                )

            return _error("Security answers do not match.")

        _clear_security_attempts(cursor, user_id)

        cursor.execute(
            """
            SELECT sent_at
            FROM password_reset_otps
            WHERE user_id = %s
            FOR UPDATE;
            """,
            (user_id,),
        )

        existing_reset = cursor.fetchone()

        if existing_reset is not None:
            sent_at = existing_reset[0]

            if _seconds_since(sent_at) < OTP_RESEND_SECONDS:
                connection.rollback()
                return _error(
                    "Please wait 60 seconds before requesting another password-reset code."
                )

        code = _create_otp()
        otp_hash = _hash_otp(email, code)

        cursor.execute(
            """
            INSERT INTO password_reset_otps (
                user_id,
                otp_hash,
                expires_at,
                attempts,
                sent_at
            )
            VALUES (
                %s,
                %s,
                NOW() + INTERVAL '5 minutes',
                0,
                NOW()
            )
            ON CONFLICT (user_id)
            DO UPDATE SET
                otp_hash = EXCLUDED.otp_hash,
                expires_at = EXCLUDED.expires_at,
                attempts = 0,
                sent_at = NOW();
            """,
            (user_id, otp_hash),
        )

        _send_otp_email(email, code)
        connection.commit()

        return {
            "status": "success",
            "message": "Security answers verified. OTP sent to your email.",
            "email": email,
            "requires_otp": True,
        }

    except Exception as exc:
        if connection is not None:
            connection.rollback()

        print(
            "SECURITY ANSWER VERIFY ERROR:",
            type(exc).__name__,
            str(exc),
        )

        return _error(
            "Could not verify security answers. Please try again."
        )

    finally:
        if cursor is not None:
            cursor.close()

        if connection is not None:
            connection.close()


# ============================================================
# FORGOT PASSWORD - RESEND RESET OTP
# ============================================================

@router.post("/forgot-password/resend-otp")
def resend_password_reset_otp(
    request: ForgotPasswordEmailRequest,
):
    connection = None
    cursor = None

    email = str(request.email).strip().lower()

    if not _email_configured():
        return _error("Email service is not configured.")

    try:
        connection = get_connection()
        cursor = connection.cursor()

        cursor.execute(
            """
            SELECT u.id, r.sent_at
            FROM users u
            JOIN password_reset_otps r ON r.user_id = u.id
            WHERE LOWER(u.email) = LOWER(%s)
              AND u.is_verified = TRUE
              AND u.is_active = TRUE
            FOR UPDATE OF u, r;
            """,
            (email,),
        )

        row = cursor.fetchone()

        if row is None:
            connection.rollback()
            return _error("No active password-reset request.")

        user_id, sent_at = row

        if _seconds_since(sent_at) < OTP_RESEND_SECONDS:
            connection.rollback()
            return _error(
                "Please wait 60 seconds before requesting another code."
            )

        code = _create_otp()
        otp_hash = _hash_otp(email, code)

        cursor.execute(
            """
            UPDATE password_reset_otps
            SET otp_hash = %s,
                expires_at = NOW() + INTERVAL '5 minutes',
                attempts = 0,
                sent_at = NOW()
            WHERE user_id = %s;
            """,
            (otp_hash, user_id),
        )

        _send_otp_email(email, code)
        connection.commit()

        return {
            "status": "success",
            "message": "A new password-reset code has been sent.",
        }

    except Exception as exc:
        if connection is not None:
            connection.rollback()

        print(
            "RESET OTP RESEND ERROR:",
            type(exc).__name__,
            str(exc),
        )

        return _error("Could not resend the password-reset code.")

    finally:
        if cursor is not None:
            cursor.close()

        if connection is not None:
            connection.close()


# ============================================================
# FORGOT PASSWORD - RESET PASSWORD USING OTP
# ============================================================

@router.post("/forgot-password/reset")
def reset_forgotten_password(
    request: ResetPasswordRequest,
):
    connection = None
    cursor = None

    email = str(request.email).strip().lower()

    if not _valid_password(request.new_password):
        return _error(
            "Password must contain uppercase and lowercase letters, "
            "a number, a special character (!@#$%^&*), and no spaces."
        )

    try:
        connection = get_connection()
        cursor = connection.cursor()

        cursor.execute(
            """
            SELECT u.id, r.otp_hash, r.expires_at, r.attempts
            FROM users u
            JOIN password_reset_otps r ON r.user_id = u.id
            WHERE LOWER(u.email) = LOWER(%s)
              AND u.is_verified = TRUE
              AND u.is_active = TRUE
            FOR UPDATE OF u, r;
            """,
            (email,),
        )

        row = cursor.fetchone()

        if row is None:
            connection.rollback()
            return _error("Invalid or expired password-reset code.")

        user_id, stored_hash, expires_at, attempts = row

        if attempts >= OTP_MAX_ATTEMPTS:
            connection.rollback()
            return _error(
                "Too many attempts. Request a new password-reset code."
            )

        if not stored_hash or not _check_expiration(expires_at):
            connection.rollback()
            return _error(
                "Password-reset code expired. Request a new code."
            )

        submitted_hash = _hash_otp(email, request.code)

        if not hmac.compare_digest(submitted_hash, stored_hash):
            cursor.execute(
                """
                UPDATE password_reset_otps
                SET attempts = attempts + 1
                WHERE user_id = %s;
                """,
                (user_id,),
            )

            connection.commit()
            return _error("Invalid or expired password-reset code.")

        new_hash = _hash_password(request.new_password)

        cursor.execute(
            """
            UPDATE users
            SET password_hash = %s,
                updated_at = NOW()
            WHERE id = %s;
            """,
            (new_hash, user_id),
        )

        cursor.execute(
            """
            DELETE FROM password_reset_otps
            WHERE user_id = %s;
            """,
            (user_id,),
        )

        cursor.execute(
            """
            DELETE FROM login_otps
            WHERE user_id = %s;
            """,
            (user_id,),
        )

        _clear_security_attempts(cursor, user_id)

        connection.commit()

        return {
            "status": "success",
            "message": "Password reset successfully. You can now log in.",
        }

    except Exception as exc:
        if connection is not None:
            connection.rollback()

        print(
            "PASSWORD RESET ERROR:",
            type(exc).__name__,
            str(exc),
        )

        return _error("Password reset failed. Please try again.")

    finally:
        if cursor is not None:
            cursor.close()

        if connection is not None:
            connection.close()


# ============================================================
# ADMIN-ONLY USER LIST
# ============================================================

@router.get("/users")
def list_users(
    authorization: str | None = Header(default=None),
):
    token_data = _read_access_token(authorization)

    if token_data is None:
        return _error(
            "Authentication required. Please log in again."
        )

    if token_data.get("role") != "admin":
        return _error("Admin access required.")

    connection = None
    cursor = None

    try:
        connection = get_connection()
        cursor = connection.cursor()

        cursor.execute(
            """
            SELECT role, is_active
            FROM users
            WHERE id = %s;
            """,
            (int(token_data["sub"]),),
        )

        current = cursor.fetchone()

        if (
            current is None
            or current[0] != "admin"
            or not current[1]
        ):
            connection.rollback()
            return _error(
                "Admin account is invalid or inactive."
            )

        cursor.execute(
            """
            SELECT id, username, email, role, first_name, last_name,
                   is_active, is_verified
            FROM users
            ORDER BY id;
            """
        )

        users = [
            _to_user(row)
            for row in cursor.fetchall()
        ]

        connection.commit()

        return {
            "status": "success",
            "message": "ok",
            "count": len(users),
            "users": users,
        }

    except Exception as exc:
        if connection is not None:
            connection.rollback()

        print(
            "LIST USERS ERROR:",
            type(exc).__name__,
            str(exc),
        )

        return _error(
            "Could not load users. Please try again."
        )

    finally:
        if cursor is not None:
            cursor.close()

        if connection is not None:
            connection.close()


# ============================================================
# ADMIN - ACTIVATE / DEACTIVATE USER
# Requires admin_user_audit_logs migration (provided separately).
# ============================================================

class AdminUserStatusRequest(BaseModel):
    is_active: bool


def _require_active_admin(cursor, authorization: str | None) -> int:
    token_data = _read_access_token(authorization)
    if token_data is None:
        raise HTTPException(status_code=401, detail="Please log in again.")
    if token_data.get("role") != "admin":
        raise HTTPException(status_code=403, detail="Admin access required.")
    admin_id = int(token_data["sub"])
    cursor.execute(
        "SELECT role, is_active FROM users WHERE id = %s;", (admin_id,)
    )
    admin = cursor.fetchone()
    if not admin or admin[0] != "admin" or not admin[1]:
        raise HTTPException(status_code=403, detail="Admin account inactive or invalid.")
    return admin_id


@router.patch("/users/{user_id}/status")
def change_user_status(
    user_id: int,
    request: AdminUserStatusRequest,
    authorization: str | None = Header(default=None),
):
    connection = None
    cursor = None
    try:
        connection = get_connection()
        cursor = connection.cursor()
        admin_id = _require_active_admin(cursor, authorization)
        if admin_id == user_id:
            raise HTTPException(status_code=403, detail="You cannot change your own account status.")

        cursor.execute(
            "SELECT username, role, is_active FROM users WHERE id = %s FOR UPDATE;",
            (user_id,),
        )
        target = cursor.fetchone()
        if target is None:
            raise HTTPException(status_code=404, detail="User not found.")
        username, role, old_status = target
        if role == "admin":
            raise HTTPException(status_code=403, detail="Admin accounts cannot be changed here.")

        if bool(old_status) != request.is_active:
            cursor.execute(
                "UPDATE users SET is_active = %s, updated_at = NOW() WHERE id = %s;",
                (request.is_active, user_id),
            )
            cursor.execute(
                """INSERT INTO admin_user_audit_logs
                   (admin_id, target_user_id, action, created_at)
                   VALUES (%s, %s, %s, NOW());""",
                (admin_id, user_id, "activate" if request.is_active else "deactivate"),
            )
        connection.commit()
        return {
            "status": "success",
            "message": f"Account {username} is now {'active' if request.is_active else 'inactive'}.",
            "user_id": user_id,
            "is_active": request.is_active,
        }
    except HTTPException:
        if connection is not None:
            connection.rollback()
        raise
    except Exception as exc:
        if connection is not None:
            connection.rollback()
        print("ADMIN USER STATUS ERROR:", type(exc).__name__, str(exc))
        raise HTTPException(status_code=500, detail="Unable to update user status.") from exc
    finally:
        if cursor is not None:
            cursor.close()
        if connection is not None:
            connection.close()


# ============================================================
# ADMIN ANALYTICS - REAL POSTGRESQL PREDICTIONS ONLY
# GET /auth/admin/analytics
# ============================================================
@router.get("/admin/analytics")
def admin_prediction_analytics(
    authorization: str | None = Header(default=None),
):
    connection = None
    cursor = None
    try:
        connection = get_connection()
        cursor = connection.cursor()
        _require_active_admin(cursor, authorization)

        # A prediction row represents ONE apple, not necessarily one upload.
        cursor.execute("""
            SELECT COUNT(*)::int,
                   COUNT(DISTINCT username)::int
            FROM predictions
            WHERE LOWER(COALESCE(predicted_class, 'apple')) = 'apple';
        """)
        total, unique_scanners = cursor.fetchone()

        cursor.execute("""
            SELECT grade, COUNT(*)::int
            FROM predictions
            WHERE LOWER(COALESCE(predicted_class, 'apple')) = 'apple'
              AND grade IN ('A+', 'B+', 'C+')
            GROUP BY grade;
        """)
        grades = {'A+': 0, 'B+': 0, 'C+': 0}
        for grade, count in cursor.fetchall():
            grades[grade] = count

        cursor.execute("""
            WITH days AS (
                SELECT generate_series(
                    CURRENT_DATE - INTERVAL '6 days',
                    CURRENT_DATE, INTERVAL '1 day'
                )::date AS day
            )
            SELECT TO_CHAR(days.day, 'YYYY-MM-DD'),
                   COUNT(p.*) FILTER (WHERE p.grade = 'A+')::int,
                   COUNT(p.*) FILTER (WHERE p.grade = 'B+')::int,
                   COUNT(p.*) FILTER (WHERE p.grade = 'C+')::int
            FROM days
            LEFT JOIN predictions p
              ON p.created_at >= days.day
             AND p.created_at < days.day + INTERVAL '1 day'
             AND LOWER(COALESCE(p.predicted_class, 'apple')) = 'apple'
            GROUP BY days.day ORDER BY days.day;
        """)
        daily = [
            {'date': day, 'A+': fresh, 'B+': neutral, 'C+': rotten}
            for day, fresh, neutral, rotten in cursor.fetchall()
        ]

        cursor.execute("""
            SELECT username, COUNT(*)::int AS detections
            FROM predictions
            WHERE LOWER(COALESCE(predicted_class, 'apple')) = 'apple'
            GROUP BY username
            ORDER BY detections DESC, username ASC
            LIMIT 10;
        """)
        top_users = [
            {'username': username, 'detections': count}
            for username, count in cursor.fetchall()
        ]

        cursor.execute("""
            SELECT id, username, grade, confidence, created_at
            FROM predictions
            WHERE LOWER(COALESCE(predicted_class, 'apple')) = 'apple'
            ORDER BY created_at DESC, id DESC
            LIMIT 200;
        """)
        recent = [
            {
                'id': row[0],
                'username': row[1],
                'grade': row[2],
                'confidence': float(row[3]) if row[3] is not None else None,
                'created_at': row[4].isoformat() if row[4] else None,
            }
            for row in cursor.fetchall()
        ]
        cursor.execute("""
            SELECT username, COUNT(*)::int,
                   COUNT(*) FILTER (WHERE grade = 'A+')::int,
                   COUNT(*) FILTER (WHERE grade = 'B+')::int,
                   COUNT(*) FILTER (WHERE grade = 'C+')::int
            FROM predictions
            WHERE LOWER(COALESCE(predicted_class, 'apple')) = 'apple'
            GROUP BY username ORDER BY username;
        """)
        user_summaries = [
            {'username': u, 'total': n, 'A+': a, 'B+': b, 'C+': c}
            for u, n, a, b, c in cursor.fetchall()
        ]
        connection.commit()
        return {
            'status': 'success',
            'user_summaries': user_summaries,
            'total_detections': total,
            'unique_scanners': unique_scanners,
            'grades': grades,
            'daily': daily,
            'top_users': top_users,
            'recent': recent,
        }
    except HTTPException:
        if connection is not None:
            connection.rollback()
        raise
    except Exception as exc:
        if connection is not None:
            connection.rollback()
        print('ADMIN ANALYTICS ERROR:', type(exc).__name__, str(exc))
        raise HTTPException(status_code=500, detail='Unable to load analytics.') from exc
    finally:
        if cursor is not None:
            cursor.close()
        if connection is not None:
            connection.close()


# Append this block to the existing auth.py (local or cloud).
from datetime import date, timedelta
from typing import Literal

class AdminExportRequest(BaseModel):
    usernames: list[str] | None = None
    day: date | None = None
    grade: Literal['A+', 'B+', 'C+'] | None = None

@router.post('/admin/export-predictions')
def admin_export_predictions(request: AdminExportRequest,
                             authorization: str | None = Header(default=None)):
    connection = get_connection()
    try:
        with connection.cursor() as cursor:
            _require_active_admin(cursor, authorization)
            cursor.execute("SET LOCAL TIME ZONE 'UTC'")
            filters = ["LOWER(COALESCE(p.predicted_class, 'apple')) = 'apple'"]
            params = []
            if request.usernames is not None:
                filters.append('p.username = ANY(%s)')
                params.append(request.usernames)
            if request.day is not None:
                start = datetime.combine(request.day, datetime.min.time(), timezone(timedelta(hours=8)))
                filters.append('p.created_at >= %s AND p.created_at < %s')
                params.extend([start, start + timedelta(days=1)])
            if request.grade is not None:
                filters.append('p.grade = %s')
                params.append(request.grade)
            cursor.execute('''SELECT DISTINCT p.username FROM predictions p
                WHERE LOWER(COALESCE(p.predicted_class, 'apple')) = 'apple'
                ORDER BY p.username''')
            users = [r[0] for r in cursor.fetchall()]
            cursor.execute('''SELECT p.id, p.username, p.grade, p.confidence, p.created_at,
                TRIM(CONCAT_WS(' ', u.first_name, u.last_name))
                FROM predictions p LEFT JOIN users u ON u.username = p.username
                WHERE ''' + ' AND '.join(filters) + ' ORDER BY p.username, p.created_at, p.id', params)
            records = []
            for id_, username, grade, confidence, stamp, name in cursor:
                if stamp is not None:
                    if stamp.tzinfo is None:
                        stamp = stamp.replace(tzinfo=timezone.utc)
                    stamp = stamp.astimezone(timezone(timedelta(hours=8)))
                records.append(dict(id=id_, username=username, grade=grade,
                    confidence=float(confidence) if confidence is not None else None,
                    created_at=stamp.isoformat() if stamp else '', full_name=name))
            return dict(status='success', users=users, records=records)
    except HTTPException:
        raise
    except Exception as exc:
        print('ADMIN EXPORT ERROR:', type(exc).__name__)
        raise HTTPException(status_code=500, detail='Unable to load export records.') from exc
    finally:
        connection.close()


@router.get('/admin/users/{user_id}/details')
def admin_user_details(user_id: int, page: int = 1,
                       authorization: str | None = Header(default=None)):
    if not 1 <= page <= 1000000:
        raise HTTPException(400, 'Invalid page.')
    connection = get_connection()
    try:
        with connection.cursor() as cursor:
            _require_active_admin(cursor, authorization)
            cursor.execute("""SELECT u.username, u.first_name, u.last_name, u.email,
                u.role, u.is_active, u.is_verified, u.last_login_at,
                p.province, p.municipality, p.barangay, p.purok, p.role
                FROM users u LEFT JOIN user_profiles p ON p.username = u.username
                WHERE u.id = %s""", (user_id,))
            row = cursor.fetchone()
            if row is None:
                raise HTTPException(404, 'User not found.')
            keys = ('username','first_name','last_name','email','role','is_active',
                    'is_verified','last_login_at','province','municipality','barangay','purok','profile_role')
            user = dict(zip(keys, row))
            cursor.execute("SELECT grade, COUNT(*) FROM predictions WHERE username = %s GROUP BY grade", (row[0],))
            counts = {str(g): n for g, n in cursor.fetchall()}
            cursor.execute("""SELECT id, grade, confidence, quality_status, created_at
                FROM predictions WHERE username = %s
                ORDER BY created_at DESC NULLS LAST, id DESC LIMIT 50 OFFSET %s""", (row[0], (page-1)*50))
            history = [dict(id=r[0], grade=r[1], confidence=float(r[2]) if r[2] is not None else None,
                            quality_status=r[3], created_at=r[4]) for r in cursor.fetchall()]
            return dict(status='success', user=user, counts=counts, total=sum(counts.values()), history=history)
    except HTTPException:
        raise
    except Exception as exc:
        print('ADMIN DETAILS ERROR:', type(exc).__name__)
        raise HTTPException(500, 'Unable to load user details.') from exc
    finally:
        connection.close()
