-- ===========================================================================
-- Migration 001 - create the profiles table
--
-- Stores what the user types into the mobile dashboard form
-- (full name, purok, barangay, city, province, organisation).
--
--   psql -U postgres -d cognitrix -f database/migrations/001_create_profiles.sql
-- ===========================================================================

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
