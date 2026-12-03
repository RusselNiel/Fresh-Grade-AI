
import os

import httpx
from dotenv import load_dotenv

load_dotenv()

EMAIL_SERVICE_URL = os.getenv(
    "EMAIL_SERVICE_URL",
    "http://127.0.0.1:3001",
).rstrip("/")

EMAIL_SERVICE_SECRET = os.getenv("EMAIL_SERVICE_SECRET", "")


def send_otp_email(email: str, code: str) -> None:
    if not EMAIL_SERVICE_SECRET:
        raise RuntimeError("EMAIL_SERVICE_SECRET is not configured")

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
            timeout=20.0,
        )
        response.raise_for_status()

        result = response.json()
        if result.get("status") != "success":
            raise RuntimeError("Email service did not confirm success")

    except httpx.HTTPError as exc:
        raise RuntimeError(
            "Unable to send verification email"
        ) from exc
