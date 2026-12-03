"""
Fresh Grade AI
Authenticated Apple Prediction and Live Camera Detection

LIVE CAMERA:
YOLO26n - Fast Apple Detection

FINAL PREDICTION:
YOLO26n + CLIP + MobileNetV2 CNN

Supports:
- Live camera detection
- Camera capture prediction
- Gallery prediction
- Authenticated prediction history
- Delete individual prediction
- Clear prediction history
- Non-blocking AI processing
"""

from io import BytesIO
from typing import Optional

from fastapi import (
    APIRouter,
    File,
    Form,
    Header,
    HTTPException,
    UploadFile,
)

from starlette.concurrency import run_in_threadpool
from PIL import Image, UnidentifiedImageError

from app.database.connection import get_connection
from app.routes.auth import _read_access_token

from app.services.predict_service import (
    NotFruitError,
    detect_apples,
    predict_image,
)


# ============================================================
# ROUTER CONFIGURATION
# ============================================================

router = APIRouter(tags=["Predict"])

MAX_IMAGE_BYTES = 12 * 1024 * 1024


# ============================================================
# IMAGE VALIDATION
# ============================================================

async def _read_valid_image(file: UploadFile) -> bytes:

    try:
        data = await file.read(MAX_IMAGE_BYTES + 1)

    finally:
        await file.close()

    if not data:
        raise HTTPException(
            400,
            "No image was uploaded."
        )

    if len(data) > MAX_IMAGE_BYTES:
        raise HTTPException(
            413,
            "Image must be 12 MB or smaller."
        )

    try:
        with Image.open(BytesIO(data)) as image:

            if image.format not in {"JPEG", "PNG", "WEBP"}:
                raise HTTPException(
                    400,
                    "Upload a JPG, PNG, or WEBP image."
                )

            image.verify()

    except HTTPException:
        raise

    except (
        UnidentifiedImageError,
        OSError,
        ValueError,
        Image.DecompressionBombError,
    ) as exc:

        raise HTTPException(
            400,
            "Invalid image. Upload a valid JPG, PNG, or WEBP file."
        ) from exc

    return data


# ============================================================
# AUTHENTICATED USER
# ============================================================

def _authenticated_user(
    authorization: Optional[str]
) -> dict:

    payload = _read_access_token(authorization)

    if payload is None:
        raise HTTPException(
            401,
            "Please log in to save or view predictions."
        )

    try:
        user_id = int(payload["sub"])

    except (ValueError, TypeError, KeyError) as exc:

        raise HTTPException(
            401,
            "Invalid login session."
        ) from exc

    connection = None
    cursor = None

    try:
        connection = get_connection()
        cursor = connection.cursor()

        cursor.execute(
            """
            SELECT
                id,
                username,
                role,
                is_active,
                is_verified
            FROM users
            WHERE id = %s
            """,
            (user_id,),
        )

        row = cursor.fetchone()

        if row is None or not row[3] or not row[4]:

            raise HTTPException(
                403,
                "Account is inactive, unverified, or unavailable."
            )

        if str(row[2] or "user") != str(payload.get("role")):

            raise HTTPException(
                401,
                "Session role changed. Please log in again."
            )

        return {
            "id": row[0],
            "username": row[1],
            "role": row[2],
        }

    except HTTPException:
        raise

    except Exception as exc:

        print(
            "PREDICTION AUTH ERROR:",
            type(exc).__name__,
            str(exc),
        )

        raise HTTPException(
            500,
            "Unable to validate login session."
        ) from exc

    finally:

        if cursor is not None:
            cursor.close()

        if connection is not None:
            connection.close()


# ============================================================
# LIVE CAMERA DETECTION
# YOLO ONLY
# NO CNN CLASSIFICATION
# NO DATABASE SAVE
# ============================================================

@router.post("/detect")
async def detect_apple_from_camera(
    file: UploadFile = File(...)
):

    image_bytes = await _read_valid_image(file)

    try:

        # Run YOLO outside the FastAPI event loop.
        result = await run_in_threadpool(
            detect_apples,
            image_bytes,
        )

        return result

    except ValueError as exc:

        raise HTTPException(
            400,
            str(exc)
        ) from exc

    except Exception as exc:

        print(
            "LIVE DETECTION ERROR:",
            type(exc).__name__,
            str(exc),
        )

        raise HTTPException(
            500,
            "Apple detection failed. Please try again."
        ) from exc


# ============================================================
# SAVE PREDICTION TO POSTGRESQL
# ============================================================

def _save_prediction(
    username: str,
    result: dict
) -> bool:

    connection = None
    cursor = None

    try:

        connection = get_connection()
        cursor = connection.cursor()

        for apple in result.get("apples", []):

            cursor.execute(
                """
                INSERT INTO predictions
                (
                    username,
                    predicted_class,
                    confidence,
                    grade,
                    quality_status,
                    quality_explanation
                )
                VALUES (%s, %s, %s, %s, %s, %s)
                """,
                (
                    username,
                    "apple",
                    float(apple["confidence"]),
                    apple["grade"],
                    apple["quality_status"],
                    apple["quality_explanation"],
                ),
            )

        connection.commit()

        return True

    except Exception as exc:

        if connection is not None:
            connection.rollback()

        print(
            "SAVE PREDICTION ERROR:",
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
# FINAL APPLE PREDICTION
# YOLO + CLIP + MOBILENETV2 CNN
# CAMERA CAPTURE AND GALLERY UPLOAD
# ============================================================

@router.post("")
async def predict(
    file: UploadFile = File(...),
    username: Optional[str] = Form(None),
    authorization: Optional[str] = Header(default=None),
):

    # Never trust the username submitted by Flutter.
    # Resolve the account from the authenticated token.

    account = await run_in_threadpool(
        _authenticated_user,
        authorization,
    )

    image_bytes = await _read_valid_image(file)

    try:

        # Run the complete AI pipeline outside
        # the FastAPI event loop.

        result = await run_in_threadpool(
            predict_image,
            image_bytes,
        )

    except NotFruitError as exc:

        raise HTTPException(
            422,
            str(exc)
        ) from exc

    except ValueError as exc:

        raise HTTPException(
            400,
            str(exc)
        ) from exc

    except Exception as exc:

        print(
            "PREDICTION ERROR:",
            type(exc).__name__,
            str(exc),
        )

        raise HTTPException(
            500,
            "Prediction failed. Please try again."
        ) from exc

    # Save the prediction without blocking the event loop.

    result["history_saved"] = await run_in_threadpool(
        _save_prediction,
        account["username"],
        result,
    )

    return result


# ============================================================
# GET AUTHENTICATED USER PREDICTION HISTORY
# ============================================================

@router.get("/history")
def prediction_history(
    username: Optional[str] = None,
    authorization: Optional[str] = Header(default=None),
):

    account = _authenticated_user(authorization)

    connection = None
    cursor = None

    try:

        connection = get_connection()
        cursor = connection.cursor()

        cursor.execute(
            """
            SELECT
                id,
                predicted_class,
                confidence,
                grade,
                quality_status,
                quality_explanation,
                created_at
            FROM predictions
            WHERE username = %s
            ORDER BY created_at DESC, id DESC
            LIMIT 200
            """,
            (account["username"],),
        )

        history = [
            {
                "id": row[0],

                "predicted_class": row[1],

                "confidence": (
                    float(row[2])
                    if row[2] is not None
                    else None
                ),

                "grade": row[3],

                "quality_status": row[4],

                "quality_explanation": row[5],

                "created_at": (
                    row[6].isoformat()
                    if row[6]
                    else None
                ),
            }

            for row in cursor.fetchall()
        ]

        return {
            "status": "success",
            "history": history,
        }

    except Exception as exc:

        print(
            "HISTORY ERROR:",
            type(exc).__name__,
            str(exc),
        )

        raise HTTPException(
            500,
            "Unable to load prediction history."
        ) from exc

    finally:

        if cursor is not None:
            cursor.close()

        if connection is not None:
            connection.close()


# ============================================================
# CLEAR AUTHENTICATED USER PREDICTION HISTORY
# ============================================================

@router.delete("/history/clear")
def clear_prediction_history(
    username: Optional[str] = None,
    authorization: Optional[str] = Header(default=None),
):

    account = _authenticated_user(authorization)

    connection = None
    cursor = None

    try:

        connection = get_connection()
        cursor = connection.cursor()

        cursor.execute(
            """
            DELETE FROM predictions
            WHERE username = %s
            """,
            (account["username"],),
        )

        count = cursor.rowcount

        connection.commit()

        return {
            "status": "success",
            "deleted_count": count,
            "message": "History cleared.",
        }

    except Exception as exc:

        if connection is not None:
            connection.rollback()

        print(
            "CLEAR HISTORY ERROR:",
            type(exc).__name__,
            str(exc),
        )

        raise HTTPException(
            500,
            "Unable to clear history."
        ) from exc

    finally:

        if cursor is not None:
            cursor.close()

        if connection is not None:
            connection.close()


# ============================================================
# DELETE INDIVIDUAL PREDICTION
# ============================================================

@router.delete("/history/{record_id}")
def delete_prediction(
    record_id: int,
    username: Optional[str] = None,
    authorization: Optional[str] = Header(default=None),
):

    account = _authenticated_user(authorization)

    connection = None
    cursor = None

    try:

        connection = get_connection()
        cursor = connection.cursor()

        cursor.execute(
            """
            DELETE FROM predictions
            WHERE id = %s
            AND username = %s
            RETURNING id
            """,
            (
                record_id,
                account["username"],
            ),
        )

        deleted = cursor.fetchone()

        connection.commit()

        if deleted is None:

            raise HTTPException(
                404,
                "Prediction not found in your history."
            )

        return {
            "status": "success",
            "message": "Prediction deleted.",
        }

    except HTTPException:
        raise

    except Exception as exc:

        if connection is not None:
            connection.rollback()

        print(
            "DELETE PREDICTION ERROR:",
            type(exc).__name__,
            str(exc),
        )

        raise HTTPException(
            500,
            "Unable to delete prediction."
        ) from exc

    finally:

        if cursor is not None:
            cursor.close()

        if connection is not None:
            connection.close()