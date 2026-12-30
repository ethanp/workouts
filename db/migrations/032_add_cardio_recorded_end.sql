-- What Apple Health says a workout lasted, kept once the app has looked for a
-- car ride in it. Later than ended_at when a ride was removed. NULL until the
-- phone has looked.
BEGIN;

ALTER TABLE cardio_workouts
  ADD COLUMN recorded_ended_at TIMESTAMPTZ,
  ADD COLUMN recorded_duration_seconds INTEGER;

COMMIT;
