import os
import logging

from contextlib import asynccontextmanager

from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware

from app.database.connection import get_connection
from app.routes.auth import router as auth_router, ensure_default_admin
from app.routes.profile import router as profile_router


# ============================================================
# LOGGING
# ============================================================

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger("fresh-grade-ai")


# ============================================================
# STARTUP AND SHUTDOWN
# ============================================================

@asynccontextmanager
async def lifespan(app: FastAPI):

    logger.info("Starting Fresh Grade AI Cloud Backend")

    try:
        result = ensure_default_admin()

        if result is False:
            logger.warning("Default admin initialization failed.")
        else:
            logger.info("Default admin initialization completed.")

    except Exception as exc:
        logger.error(
            "Admin initialization error: %s",
            type(exc).__name__,
        )

    yield

    logger.info("Fresh Grade AI Cloud Backend stopped.")


# ============================================================
# CREATE FASTAPI APP
# ============================================================

app = FastAPI(
    title="Fresh Grade AI API",
    description="Authentication and User Management API",
    version="1.0.0",
    lifespan=lifespan,
)


# ============================================================
# CORS CONFIGURATION
# ============================================================

allowed_origins = [
    origin.strip()
    for origin in os.getenv("ALLOWED_ORIGINS", "").split(",")
    if origin.strip()
]

app.add_middleware(
    CORSMiddleware,
    allow_origins=allowed_origins,
    allow_credentials=False,
    allow_methods=[
        "GET",
        "POST",
        "PUT",
        "PATCH",
        "DELETE",
        "OPTIONS",
    ],
    allow_headers=[
        "Authorization",
        "Content-Type",
        "Accept",
    ],
)


# ============================================================
# REGISTER ROUTERS
# ============================================================

app.include_router(
    auth_router,
    prefix="/auth",
    tags=["Authentication"],
)

app.include_router(
    profile_router,
    prefix="/profile",
    tags=["Profile"],
)


# ============================================================
# HOME
# ============================================================

@app.get("/")
def home():
    return {
        "status": "success",
        "message": "Fresh Grade AI Cloud API is running",
        "version": "1.0.0",
        "ai_enabled": False,
    }


# ============================================================
# HEALTH CHECK
# ============================================================

@app.get("/health")
def health():
    return {
        "status": "success",
        "message": "ok",
    }


# ============================================================
# DATABASE TEST
# ============================================================

@app.get("/test-db")
def test_database():

    connection = None
    cursor = None

    try:
        connection = get_connection()
        cursor = connection.cursor()

        cursor.execute("SELECT 1;")
        cursor.fetchone()

        return {
            "status": "success",
            "message": "PostgreSQL connected successfully!",
        }

    except Exception as exc:

        logger.error(
            "Database connection error: %s",
            type(exc).__name__,
        )

        raise HTTPException(
            status_code=503,
            detail="Database unavailable.",
        )

    finally:
        if cursor is not None:
            cursor.close()

        if connection is not None:
            connection.close()


# ============================================================
# TEMPORARILY DISABLED AI FEATURES
# ============================================================

@app.post("/predict")
@app.post("/predict/detect")
def prediction_unavailable():
    raise HTTPException(
        status_code=503,
        detail="AI prediction is temporarily unavailable.",
    )