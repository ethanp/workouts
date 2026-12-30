-- How an exercise's two sides are worked (Sidedness in the app), replacing the
-- yes/no is_unilateral, which could not say "alternating" and so asked for each
-- side of a dead bug to be logged apart.
-- is_unilateral stays until every installed build has stopped writing it.
BEGIN;

ALTER TABLE exercises ADD COLUMN sidedness TEXT NOT NULL DEFAULT 'together'
    CHECK (sidedness IN ('together', 'alternating', 'oneSideAtATime'));

-- Every row is updated, not only the two-sided ones: a column default alone is
-- not replicated to the devices.
UPDATE exercises SET sidedness = CASE
    WHEN name IN ('Dead Bug', 'Bird Dog', 'Slow neck rotations', 'Gentle Cervical Rotations')
        THEN 'alternating'
    WHEN is_unilateral OR name IN ('Short Foot Drill', 'Ankle Circles')
        THEN 'oneSideAtATime'
    ELSE 'together'
END;

COMMIT;
