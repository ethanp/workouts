CREATE TABLE IF NOT EXISTS freedom_observations (
    id TEXT PRIMARY KEY,
    day TEXT NOT NULL,
    measure TEXT NOT NULL,
    phase TEXT NOT NULL,
    reading TEXT NOT NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
