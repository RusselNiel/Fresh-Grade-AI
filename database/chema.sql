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
    id       SERIAL PRIMARY KEY,
    username VARCHAR(100) NOT NULL UNIQUE,
    email    VARCHAR(150) NOT NULL UNIQUE,
    password VARCHAR(255) NOT NULL
);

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
