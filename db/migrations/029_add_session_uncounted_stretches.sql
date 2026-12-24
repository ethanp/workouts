-- JSON array of the finished pauses and cut time inside a session, written by the app.
ALTER TABLE sessions ADD COLUMN IF NOT EXISTS uncounted_stretches TEXT;
