from fastapi import APIRouter
from pydantic import BaseModel
from psycopg2 import errors

from app.database.connection import get_connection

router = APIRouter()


class UserRegister(BaseModel):
    username: str
    email: str
    password: str


class UserLogin(BaseModel):
    username: str
    password: str


def _error(message: str) -> dict:
    return {"status": "error", "message": message}


def _success(message: str, user: dict | None = None) -> dict:
    """One response shape shared by the mobile app and the web app.

    Both the flat keys (username/email/id) and the nested `user` object are
    returned so either client can read the same payload.
    """
    payload = {"status": "success", "message": message}

    if user is not None:
        payload["user"] = user
        payload["id"] = user["id"]
        payload["username"] = user["username"]
        payload["email"] = user["email"]

    return payload


def _to_user(row) -> dict:
    return {"id": row[0], "username": row[1], "email": row[2]}


@router.post("/register")
def register(user: UserRegister):
    connection = None
    try:
        connection = get_connection()
        cursor = connection.cursor()

        cursor.execute(
            """
            INSERT INTO users (username, email, password)
            VALUES (%s, %s, %s)
            RETURNING id, username, email;
            """,
            (user.username, user.email, user.password)
        )

        row = cursor.fetchone()
        connection.commit()
        cursor.close()

        return _success("Account registered successfully!", _to_user(row))

    except errors.UniqueViolation:
        if connection is not None:
            connection.rollback()
        return _error("Username or email already exists.")

    except Exception as e:
        if connection is not None:
            connection.rollback()
        return _error(str(e))

    finally:
        if connection is not None:
            connection.close()


@router.post("/login")
def login(user: UserLogin):
    connection = None
    try:
        connection = get_connection()
        cursor = connection.cursor()

        cursor.execute(
            """
            SELECT id, username, email
            FROM users
            WHERE username = %s AND password = %s;
            """,
            (user.username, user.password)
        )

        row = cursor.fetchone()
        cursor.close()

        if row is None:
            return _error("Invalid username or password.")

        return _success("Login successful!", _to_user(row))

    except Exception as e:
        return _error(str(e))

    finally:
        if connection is not None:
            connection.close()
