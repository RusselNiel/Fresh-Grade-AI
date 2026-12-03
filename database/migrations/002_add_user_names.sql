-- ===========================================================================
-- Migration 002 - register form: first name / last name
--
-- Apply with:
--   psql -U postgres -d cognitrix -f database/migrations/002_add_user_names.sql
--
-- Every statement is idempotent (IF NOT EXISTS) so re-running is safe.
-- ===========================================================================

ALTER TABLE users ADD COLUMN IF NOT EXISTS first_name VARCHAR(100) NOT NULL DEFAULT '';
ALTER TABLE users ADD COLUMN IF NOT EXISTS last_name  VARCHAR(100) NOT NULL DEFAULT '';

-- Gipakita na sa code (auth.py) ang `role` pero wala sa original schema.sql.
-- Dugangi aron mu-match ang fresh schema sa nagamit nga database.
ALTER TABLE users ADD COLUMN IF NOT EXISTS role VARCHAR(20) NOT NULL DEFAULT 'user';
