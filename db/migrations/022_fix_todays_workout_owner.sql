-- 021 first ran as the superuser (the migrate script picks it when a file
-- mentions ALTER PUBLICATION, and 021's comment did), which left
-- todays_workout owned by the superuser so the workouts role could not write
-- it. This file mentions ALTER PUBLICATION on purpose: it must run as the
-- superuser to hand the table to its app role.

ALTER TABLE todays_workout OWNER TO workouts;
