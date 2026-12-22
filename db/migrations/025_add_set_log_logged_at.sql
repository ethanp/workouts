-- When each set was logged, so a session left open is completed as of its last
-- set. sessions.updated_at cannot say: the server restamps it on upload.
-- NULL for sets logged before this column existed.
BEGIN;

ALTER TABLE session_set_logs ADD COLUMN logged_at TIMESTAMPTZ;

COMMIT;
