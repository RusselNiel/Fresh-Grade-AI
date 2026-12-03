-- ===========================================================================
-- COGNITRIX - database schema
--
-- Apply with:
--   psql -U postgres -d cognitrix -f database/chema.sql
--
-- Every statement is idempotent (IF NOT EXISTS) so re-running is safe.
-- ===========================================================================

-- ---------------------------------------------------------------------------
-- Users - registered accounts (mobile + web share this table)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS users (
    id                   BIGSERIAL PRIMARY KEY,
    username             VARCHAR(100) NOT NULL UNIQUE,
    email                VARCHAR(150) NOT NULL UNIQUE,
    password_hash        TEXT         NOT NULL,
    role                 VARCHAR(20)  NOT NULL DEFAULT 'user',
    first_name           VARCHAR(100) NOT NULL DEFAULT '',
    last_name            VARCHAR(100) NOT NULL DEFAULT '',
    is_active            BOOLEAN      NOT NULL DEFAULT TRUE,
    is_verified          BOOLEAN      NOT NULL DEFAULT FALSE,
    failed_login_attempts INTEGER     NOT NULL DEFAULT 0,
    locked_until         TIMESTAMPTZ,
    email_otp_hash       TEXT,
    email_otp_expires_at TIMESTAMPTZ,
    email_otp_attempts   INTEGER      NOT NULL DEFAULT 0,
    email_otp_sent_at    TIMESTAMPTZ,
    created_at           TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    updated_at           TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    last_login_at        TIMESTAMPTZ
);

-- Existing databases created from the old schema used "password" instead
-- of "password_hash" and had no verification columns. These statements keep
-- re-running this file safe and bring old installs up to date.
ALTER TABLE users ADD COLUMN IF NOT EXISTS password_hash TEXT;
ALTER TABLE users ADD COLUMN IF NOT EXISTS is_active BOOLEAN NOT NULL DEFAULT TRUE;
ALTER TABLE users ADD COLUMN IF NOT EXISTS is_verified BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE users ADD COLUMN IF NOT EXISTS failed_login_attempts INTEGER NOT NULL DEFAULT 0;
ALTER TABLE users ADD COLUMN IF NOT EXISTS locked_until TIMESTAMPTZ;
ALTER TABLE users ADD COLUMN IF NOT EXISTS email_otp_hash TEXT;
ALTER TABLE users ADD COLUMN IF NOT EXISTS email_otp_expires_at TIMESTAMPTZ;
ALTER TABLE users ADD COLUMN IF NOT EXISTS email_otp_attempts INTEGER NOT NULL DEFAULT 0;
ALTER TABLE users ADD COLUMN IF NOT EXISTS email_otp_sent_at TIMESTAMPTZ;
ALTER TABLE users ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE users ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE users ADD COLUMN IF NOT EXISTS last_login_at TIMESTAMPTZ;

CREATE INDEX IF NOT EXISTS idx_users_email ON users (LOWER(email));

-- ---------------------------------------------------------------------------
-- Profiles - the information the user fills in from the mobile dashboard:
-- where they live (purok / barangay / city / province) and their organisation.
--
-- One row per user. Saving again updates the same row (ON CONFLICT user_id).
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS profiles (
    id           SERIAL PRIMARY KEY,
    user_id      INTEGER      NOT NULL UNIQUE REFERENCES users (id) ON DELETE CASCADE,
    full_name    VARCHAR(150) NOT NULL DEFAULT '',
    purok        VARCHAR(100) NOT NULL DEFAULT '',
    barangay     VARCHAR(150) NOT NULL DEFAULT '',
    city         VARCHAR(150) NOT NULL DEFAULT '',
    province     VARCHAR(150) NOT NULL DEFAULT '',
    organization VARCHAR(150) NOT NULL DEFAULT '',
    created_at   TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    updated_at   TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_profiles_user_id ON profiles (user_id);
