-- 021 first ran as the viant superuser (the migrate script picks viant when a
-- file mentions ALTER PUBLICATION, and 021's comment did), which left
-- todays_workout owned by viant so the workouts role could not write it.
-- This file mentions ALTER PUBLICATION on purpose: it must run as viant to
-- hand the table to its app role.

ALTER TABLE todays_workout OWNER TO workouts;
