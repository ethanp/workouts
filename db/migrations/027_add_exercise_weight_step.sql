-- How far apart the weights are on an exercise's equipment ("5 kg", "10 lb"),
-- and whether its weights are shown in "lb" or "kg".
-- NULL means the app goes by the kind of equipment.
BEGIN;

ALTER TABLE exercises ADD COLUMN weight_step TEXT;
ALTER TABLE exercises ADD COLUMN weight_unit TEXT;

-- Metric cable stacks, read in pounds.
UPDATE exercises
SET weight_step = '5 kg', weight_unit = 'lb'
WHERE name IN ('Lat Pulldown', 'Seated Cable Row (Neutral Grip)');

COMMIT;
