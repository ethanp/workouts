-- Storage for the balanced plan: what each exercise counts toward, the request
-- a session was built for, and the body check-ins and movement self-checks.
-- Safe to rerun.

ALTER TABLE exercises ADD COLUMN IF NOT EXISTS training_kind TEXT;
ALTER TABLE exercises ADD COLUMN IF NOT EXISTS looks_after TEXT;

ALTER TABLE workout_templates ADD COLUMN IF NOT EXISTS request TEXT;

ALTER TABLE todays_workout ADD COLUMN IF NOT EXISTS request TEXT NOT NULL DEFAULT '';
ALTER TABLE todays_workout ADD COLUMN IF NOT EXISTS reason TEXT NOT NULL DEFAULT '';

-- session_id has no foreign key, so a discarded session never blocks an upload.
CREATE TABLE IF NOT EXISTS body_check_ins (
    id TEXT PRIMARY KEY,
    recorded_at TIMESTAMPTZ NOT NULL,
    session_id TEXT,
    complaints TEXT NOT NULL DEFAULT '[]',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS movement_self_checks (
    id TEXT PRIMARY KEY,
    recorded_at TIMESTAMPTZ NOT NULL,
    left_leg_balance_seconds INTEGER NOT NULL,
    right_leg_balance_seconds INTEGER NOT NULL,
    deep_squat TEXT NOT NULL,
    left_shoulder_rotation TEXT NOT NULL,
    right_shoulder_rotation TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

DROP TRIGGER IF EXISTS update_body_check_ins_updated_at ON body_check_ins;
CREATE TRIGGER update_body_check_ins_updated_at
    BEFORE UPDATE ON body_check_ins
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

DROP TRIGGER IF EXISTS update_movement_self_checks_updated_at ON movement_self_checks;
CREATE TRIGGER update_movement_self_checks_updated_at
    BEFORE UPDATE ON movement_self_checks
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();
