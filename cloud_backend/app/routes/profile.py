 
from typing import Literal, Optional

from fastapi import APIRouter, HTTPException, status
from pydantic import BaseModel, Field

from app.database.connection import get_connection
from app.routes.auth import _hash_password, _verify_password

router = APIRouter(tags=["Profile"])


# ============================================================
# PYDANTIC SCHEMAS
# ============================================================

class ProfileIn(BaseModel):
    province: str = Field(min_length=1, max_length=100)
    municipality: str = Field(min_length=1, max_length=100)
    barangay: str = Field(min_length=1, max_length=100)
    purok: str = Field(min_length=1, max_length=100)
    role: Literal["Farmer", "Vendor", "Consumer"]


class ChangePasswordIn(BaseModel):
    username: str = Field(min_length=1, max_length=100)
    current_password: Optional[str] = None
    old_password: Optional[str] = None
    new_password: Optional[str] = Field(
        default=None, min_length=8, max_length=128
    )
    password: Optional[str] = None


# ============================================================
# PASSWORD HELPERS
# Use the SAME hashing functions as auth.py registration/login.
# ============================================================

def verify_user_password(plain_input: str, stored_hash: str) -> bool:
    if not plain_input or not stored_hash:
        return False

    return _verify_password(plain_input, stored_hash)


def hash_user_password(plain_password: str) -> str:
    return _hash_password(plain_password)


# ============================================================
# CHANGE PASSWORD
# ============================================================

@router.post("/change-password")
@router.post("/auth/change-password")
@router.post("/profile/change-password")
@router.put("/change-password")
@router.put("/auth/change-password")
def change_password(data: ChangePasswordIn):
    username = data.username.strip()

    # Do not strip passwords. Spaces can be part of a password.
    current_password = (
        data.current_password
        if data.current_password is not None
        else data.old_password
    )
    new_password = (
        data.new_password
        if data.new_password is not None
        else data.password
    )

    if not username:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Please provide your username.",
        )

    if not current_password:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Please enter your current password.",
        )

    if new_password is None or len(new_password) < 8:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="The new password must be at least 8 characters long.",
        )

    if len(new_password) > 128:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="The new password must not exceed 128 characters.",
        )

    if current_password == new_password:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="The new password must be different from your current password.",
        )

    connection = None
    cursor = None

    try:
        connection = get_connection()
        cursor = connection.cursor()

        cursor.execute(
            """
            SELECT id, password_hash, username
            FROM users
            WHERE LOWER(username) = LOWER(%s)
               OR LOWER(email) = LOWER(%s)
            LIMIT 1
            """,
            (username, username),
        )

        user = cursor.fetchone()

        if user is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="User account was not found.",
            )

        user_id, stored_hash, db_username = user

        if not stored_hash or not verify_user_password(
            current_password, str(stored_hash)
        ):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Incorrect current password.",
            )

        # Generate a password hash using the same method as auth.py.
        new_password_hash = hash_user_password(new_password)

        cursor.execute(
            """
            UPDATE users
            SET password_hash = %s,
                updated_at = NOW()
            WHERE id = %s
            """,
            (new_password_hash, user_id),
        )

        if cursor.rowcount != 1:
            connection.rollback()
            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail="Password could not be updated.",
            )

        connection.commit()

        return {
            "status": "success",
            "message": "Password changed successfully.",
            "username": db_username,
        }

    except HTTPException:
        if connection is not None:
            connection.rollback()
        raise

    except Exception:
        if connection is not None:
            connection.rollback()

        # Keep database details and password information out of the response.
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="A server error occurred while changing the password.",
        )

    finally:
        if cursor is not None:
            cursor.close()
        if connection is not None:
            connection.close()


# ============================================================
# GET USER PROFILE
# ============================================================

@router.get("/{username}")
def get_profile(username: str):
    connection = None
    cursor = None

    try:
        connection = get_connection()
        cursor = connection.cursor()

        cursor.execute(
            """
            SELECT province, municipality, barangay, purok, role
            FROM user_profiles
            WHERE LOWER(username) = LOWER(%s)
            """,
            (username.strip(),),
        )

        row = cursor.fetchone()

        profile = None
        if row is not None:
            profile = {
                "province": row[0],
                "municipality": row[1],
                "barangay": row[2],
                "purok": row[3],
                "role": row[4],
            }

        return {
            "status": "success",
            "profile": profile,
        }

    except Exception:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Unable to load the user profile.",
        )

    finally:
        if cursor is not None:
            cursor.close()
        if connection is not None:
            connection.close()


# ============================================================
# SAVE OR UPDATE USER PROFILE
# ============================================================

@router.post("/{username}")
def save_profile(username: str, data: ProfileIn):
    connection = None
    cursor = None

    try:
        connection = get_connection()
        cursor = connection.cursor()

        cursor.execute(
            """
            INSERT INTO user_profiles
                (username, province, municipality, barangay, purok, role)
            VALUES (%s, %s, %s, %s, %s, %s)
            ON CONFLICT (username) DO UPDATE SET
                province = EXCLUDED.province,
                municipality = EXCLUDED.municipality,
                barangay = EXCLUDED.barangay,
                purok = EXCLUDED.purok,
                role = EXCLUDED.role,
                updated_at = NOW()
            """,
            (
                username.strip(),
                data.province.strip(),
                data.municipality.strip(),
                data.barangay.strip(),
                data.purok.strip(),
                data.role,
            ),
        )

        connection.commit()

        return {
            "status": "success",
            "message": "Profile saved successfully.",
        }

    except Exception:
        if connection is not None:
            connection.rollback()

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Unable to save the user profile.",
        )

    finally:
        if cursor is not None:
            cursor.close()
        if connection is not None:
            connection.close()
 