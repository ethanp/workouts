-- Today's workout: which existing template to do today. A single row with the
-- fixed id 'today', so choosing again replaces the choice and every device
-- syncs the same one. Deleting the template clears it.
-- The publication covers all tables, so the new table replicates on its own.

CREATE TABLE todays_workout (
    id TEXT PRIMARY KEY,
    template_id TEXT NOT NULL REFERENCES workout_templates(id) ON DELETE CASCADE,
    day TEXT NOT NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TRIGGER update_todays_workout_updated_at
    BEFORE UPDATE ON todays_workout
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();
