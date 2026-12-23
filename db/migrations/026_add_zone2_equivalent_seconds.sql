-- Zone 2 minutes weighed reading by reading, by exact heart rate. Only the
-- phone can compute it, from Apple Health. NULL until it has: the app then
-- weighs the zone totals instead.
BEGIN;

ALTER TABLE cardio_computed_metrics ADD COLUMN zone2_equivalent_seconds INTEGER;

COMMIT;
