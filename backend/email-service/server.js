
require("dotenv").config({
  path: require("node:path").join(__dirname, ".env"),
});

const express = require("express");
const nodemailer = require("nodemailer");
const crypto = require("node:crypto");

const app = express();

app.disable("x-powered-by");
app.use(express.json({ limit: "10kb" }));

// ==========================================
// ENVIRONMENT CONFIGURATION
// ==========================================

const PORT = Number(process.env.EMAIL_SERVICE_PORT || 3001);

const GMAIL_USER = (process.env.GMAIL_USER || "").trim();

const GMAIL_APP_PASSWORD = (process.env.GMAIL_APP_PASSWORD || "")
  .replace(/\s+/g, "");

const EMAIL_SERVICE_SECRET = (
  process.env.EMAIL_SERVICE_SECRET || ""
).trim();

if (!GMAIL_USER || !GMAIL_APP_PASSWORD || !EMAIL_SERVICE_SECRET) {
  throw new Error(
    "Missing GMAIL_USER, GMAIL_APP_PASSWORD, or EMAIL_SERVICE_SECRET in .env"
  );
}

if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(GMAIL_USER)) {
  throw new Error("Invalid GMAIL_USER email address.");
}

if (GMAIL_APP_PASSWORD.length !== 16) {
  throw new Error(
    "GMAIL_APP_PASSWORD must contain a valid 16-character Google App Password."
  );
}

// ==========================================
// GMAIL SMTP CONFIGURATION
// ==========================================

const transporter = nodemailer.createTransport({
  host: "smtp.gmail.com",
  port: 465,
  secure: true,

  auth: {
    user: GMAIL_USER,
    pass: GMAIL_APP_PASSWORD,
  },

  connectionTimeout: 15000,
  greetingTimeout: 15000,
  socketTimeout: 20000,

  tls: {
    minVersion: "TLSv1.2",
  },
});

// ==========================================
// EMAIL SERVICE AUTHENTICATION
// ==========================================

app.use((req, res, next) => {
  if (req.path === "/health") {
    return next();
  }

  const supplied = req.get("x-email-service-secret") || "";

  const expectedBuffer = Buffer.from(EMAIL_SERVICE_SECRET);
  const suppliedBuffer = Buffer.from(supplied);

  const valid =
    expectedBuffer.length === suppliedBuffer.length &&
    crypto.timingSafeEqual(expectedBuffer, suppliedBuffer);

  if (!valid) {
    return res.status(401).json({
      status: "error",
      message: "Unauthorized",
    });
  }

  next();
});

// ==========================================
// HEALTH CHECK
// ==========================================

let smtpConnected = false;

app.get("/health", (req, res) => {
  res.status(smtpConnected ? 200 : 503).json({
    status: smtpConnected ? "success" : "degraded",
    service: "fresh-grade-ai-email-service",
    smtp: smtpConnected ? "connected" : "not connected",
  });
});

// ==========================================
// SEND OTP EMAIL
// ==========================================

app.post("/send-otp", async (req, res) => {
  const { email, code } = req.body || {};

  const validEmail =
    typeof email === "string" &&
    email.length <= 254 &&
    /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email);

  const validCode =
    typeof code === "string" &&
    /^\d{6}$/.test(code);

  if (!validEmail || !validCode) {
    return res.status(400).json({
      status: "error",
      message: "Invalid email or verification code",
    });
  }

  if (!smtpConnected) {
    return res.status(503).json({
      status: "error",
      message: "Gmail SMTP is currently unavailable.",
    });
  }

  try {
    await transporter.sendMail({
      from: {
        name: "Fresh Grade AI",
        address: GMAIL_USER,
      },

      to: email,

      subject: "Your Fresh Grade AI verification code",

      text: [
        "Welcome to Fresh Grade AI!",
        "",
        `Your email verification code is: ${code}`,
        "",
        "This code expires in 5 minutes.",
        "Do not share this code with anyone.",
        "",
        "If you did not request this code, you can ignore this email.",
      ].join("\n"),

      html: `
        <div style="
          font-family: Arial, sans-serif;
          max-width: 520px;
          margin: auto;
          padding: 24px;
          color: #222;
        ">
          <h2 style="color: #238636;">Fresh Grade AI</h2>

          <p>
            Use the verification code below to verify your email address.
          </p>

          <div style="
            font-size: 32px;
            font-weight: bold;
            letter-spacing: 8px;
            padding: 16px 0;
          ">
            ${code}
          </div>

          <p>
            This code expires in <strong>5 minutes</strong>.
          </p>

          <p style="font-size: 13px; color: #666;">
            Do not share this code with anyone.
            If you did not request it, you can ignore this email.
          </p>
        </div>
      `,
    });

    return res.json({
      status: "success",
      message: "Verification email sent",
    });

  } catch (error) {
    console.error("SMTP send failed:", {
      code: error.code,
      responseCode: error.responseCode,
      message: error.message,
    });

    return res.status(502).json({
      status: "error",
      message: "Unable to send verification email",
    });
  }
});

// ==========================================
// SMTP CONNECTION CHECK
// ==========================================

async function verifySMTP() {
  try {
    await transporter.verify();

    smtpConnected = true;

    console.log("Gmail SMTP connection verified.");

  } catch (error) {
    smtpConnected = false;

    console.error("Gmail SMTP verification failed:", {
      code: error.code,
      responseCode: error.responseCode,
      message: error.message,
    });

    if (error.responseCode === 534 || error.responseCode === 535) {
      console.error(
        "ACTION REQUIRED: Check Google account security and Gmail App Password."
      );
    }
  }
}

// ==========================================
// START EMAIL SERVICE
// ==========================================

async function start() {
  app.listen(PORT, "127.0.0.1", () => {
    console.log(
      `Fresh Grade AI email service listening on 127.0.0.1:${PORT}`
    );

    console.log("Gmail account loaded:", GMAIL_USER);
    console.log(
      "App Password length:",
      GMAIL_APP_PASSWORD.length
    );

    verifySMTP();
  });
}

start().catch((error) => {
  console.error("Email service startup failed:", error.message);
  process.exit(1);
});
