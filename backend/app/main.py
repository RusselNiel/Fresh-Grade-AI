from fastapi import FastAPI
from app.database.connection import get_connection
from app.routes.auth import router as auth_router
from app.routes.profile import router as profile_router
from fastapi.middleware.cors import CORSMiddleware
app = FastAPI()

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(auth_router)
app.include_router(profile_router)


@app.get("/")
def home():
    return {
        "message": "Cognitrix API is running"
    }


@app.get("/health")
def health():
    return {"status": "success", "message": "ok"}


@app.get("/test-db")
def test_database():
    try:
        connection = get_connection()

        cursor = connection.cursor()
        cursor.execute("SELECT version();")

        result = cursor.fetchone()

        cursor.close()
        connection.close()

        return {
            "status": "success",
            "message": "PostgreSQL connected successfully!",
            "database": result[0]
        }

    except Exception as e:
        return {
            "status": "error",
            "message": str(e)
        }