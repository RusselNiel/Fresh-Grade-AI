from datetime import datetime

from fastapi import APIRouter
from pydantic import BaseModel

from app.database.connection import get_connection

router = APIRouter()


class ProfileIn(BaseModel):
    user_id: int
    full_name: str = ""
    purok: str = ""
    barangay: str = ""
    city: str = ""
    province: str = ""
    organization: str = ""


def _error(message: str) -> dict:
    return {"status": "error", "message": message}


def _success(message: str, profile: dict | None = None) -> dict:
    return {"status": "success", "message": message, "profile": profile}


def _to_profile(row) -> dict:
    updated = row[8]
    return {
        "id": row[0],
        "user_id": row[1],
        "full_name": row[2],
        "purok": row[3],
        "barangay": row[4],
        "city": row[5],
        "province": row[6],
        "organization": row[7],
        "updated_at": updated.isoformat(sep=" ", timespec="seconds")
        if isinstance(updated, datetime)
        else updated,
    }


_SELECT = """
    SELECT id, user_id, full_name, purok, barangay, city, province,
           organization, updated_at
    FROM profiles
"""


@router.post("/profile")
def save_profile(payload: ProfileIn):
    """Create or update the signed-in user's profile (one row per user)."""
    full_name = payload.full_name.strip()
    purok = payload.purok.strip()
    barangay = payload.barangay.strip()
    city = payload.city.strip()
    province = payload.province.strip()
    organization = payload.organization.strip()

    if not all([full_name, purok, barangay, city, province]):
        return _error("Please fill in all required fields.")

    connection = None
    try:
        connection = get_connection()
        cursor = connection.cursor()

        cursor.execute("SELECT 1 FROM users WHERE id = %s;", (payload.user_id,))
        if cursor.fetchone() is None:
            cursor.close()
            return _error("User not found. Please log in again.")

        cursor.execute(
            """
            INSERT INTO profiles
                (user_id, full_name, purok, barangay, city, province, organization)
            VALUES (%s, %s, %s, %s, %s, %s, %s)
            ON CONFLICT (user_id) DO UPDATE SET
                full_name    = EXCLUDED.full_name,
                purok        = EXCLUDED.purok,
                barangay     = EXCLUDED.barangay,
                city         = EXCLUDED.city,
                province     = EXCLUDED.province,
                organization = EXCLUDED.organization,
                updated_at   = NOW()
            RETURNING id, user_id, full_name, purok, barangay, city,
                      province, organization, updated_at;
            """,
            (
                payload.user_id,
                full_name,
                purok,
                barangay,
                city,
                province,
                organization,
            ),
        )

        row = cursor.fetchone()
        connection.commit()
        cursor.close()

        return _success("Profile saved successfully!", _to_profile(row))

    except Exception as e:
        if connection is not None:
            connection.rollback()
        return _error(str(e))

    finally:
        if connection is not None:
            connection.close()


@router.get("/profile/{user_id}")
def get_profile(user_id: int):
    connection = None
    try:
        connection = get_connection()
        cursor = connection.cursor()

        cursor.execute(_SELECT + " WHERE user_id = %s;", (user_id,))
        row = cursor.fetchone()
        cursor.close()

        if row is None:
            return {
                "status": "success",
                "message": "No profile saved yet.",
                "profile": None,
            }

        return _success("ok", _to_profile(row))

    except Exception as e:
        return _error(str(e))

    finally:
        if connection is not None:
            connection.close()


@router.get("/profiles")
def list_profiles():
    """Every saved profile - handy for checking the table from a browser."""
    connection = None
    try:
        connection = get_connection()
        cursor = connection.cursor()

        cursor.execute(_SELECT + " ORDER BY updated_at DESC;")
        rows = cursor.fetchall()
        cursor.close()

        return {
            "status": "success",
            "message": "ok",
            "count": len(rows),
            "profiles": [_to_profile(row) for row in rows],
        }

    except Exception as e:
        return _error(str(e))

    finally:
        if connection is not None:
            connection.close()
