import os
import base64

from email.message import EmailMessage

import httpx
from dotenv import load_dotenv

load_dotenv()

GMAIL_TOKEN_URL = "https://oauth2.googleapis.com/token"

GMAIL_SEND_URL = (
    "https://gmail.googleapis.com/gmail/v1/users/me/messages/send"
)


def email_configured() -> bool:
    return all(
        os.getenv(key, "").strip()
        for key in (
            "GMAIL_CLIENT_ID",
            "GMAIL_CLIENT_SECRET",
            "GMAIL_REFRESH_TOKEN",
            "GMAIL_SENDER",
        )
    )


def _get_access_token() -> str:
    if not email_configured():
        raise RuntimeError("Gmail API credentials are missing.")

    try:
        response = httpx.post(
            GMAIL_TOKEN_URL,
            data={
                "client_id": os.environ["GMAIL_CLIENT_ID"],
                "client_secret": os.environ["GMAIL_CLIENT_SECRET"],
                "refresh_token": os.environ["GMAIL_REFRESH_TOKEN"],
                "grant_type": "refresh_token",
            },
            timeout=20.0,
        )

        response.raise_for_status()

        token = response.json().get("access_token")

        if not token:
            raise RuntimeError("Gmail access token is missing.")

        return token

    except (httpx.HTTPError, ValueError) as exc:
        raise RuntimeError(
            "Unable to refresh Gmail access token."
        ) from exc


def send_otp_email(email: str, code: str) -> None:
    access_token = _get_access_token()

    sender = os.environ["GMAIL_SENDER"]

    message = EmailMessage()

    message["From"] = f"Fresh Grade AI <{sender}>"
    message["To"] = email
    message["Subject"] = "Fresh Grade AI - Verification Code"

    message.set_content(
        f"Hello!\n\n"
        f"Your Fresh Grade AI verification code is: {code}\n\n"
        f"This code will expire in 5 minutes.\n\n"
        f"Do not share this code with anyone.\n\n"
        f"If you did not request this code, "
        f"please ignore this email.\n\n"
        f"Fresh Grade AI"
    )

    encoded_message = base64.urlsafe_b64encode(
        message.as_bytes()
    ).decode("utf-8")

    try:
        response = httpx.post(
            GMAIL_SEND_URL,
            headers={
                "Authorization": f"Bearer {access_token}",
                "Content-Type": "application/json",
            },
            json={
                "raw": encoded_message,
            },
            timeout=30.0,
        )

        response.raise_for_status()

        if not response.json().get("id"):
            raise RuntimeError(
                "Gmail API did not confirm email delivery."
            )

    except (httpx.HTTPError, ValueError) as exc:
        raise RuntimeError(
            "Unable to send verification email."
        ) from exc