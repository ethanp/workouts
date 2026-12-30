CREATE TABLE IF NOT EXISTS deep_squat_holds (
    id TEXT PRIMARY KEY,
    step TEXT NOT NULL,
    held_at TIMESTAMPTZ NOT NULL,
    seconds INTEGER NOT NULL CHECK (seconds > 0)
);

CREATE TABLE IF NOT EXISTS deep_squat_easy_steps (
    id TEXT PRIMARY KEY,
    easy_since TIMESTAMPTZ NOT NULL
);
