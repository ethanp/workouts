-- Check-ins become typed words read into graded symptoms, with the quick-do
-- swaps they call for, and done quick-dos sync.
BEGIN;

ALTER TABLE body_check_ins
  ADD COLUMN words TEXT NOT NULL DEFAULT '',
  ADD COLUMN quick_do_swaps TEXT NOT NULL DEFAULT '[]';

-- {area, severity, side, part} becomes the Health symptom shape.
UPDATE body_check_ins SET complaints = (
  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'major_component', initcap(complaint->>'area'),
    'minor_component',
      CASE WHEN complaint->>'area' = 'ankle'
        THEN initcap(complaint->>'side') || ' ' || (complaint->>'part')
        ELSE '' END,
    'severity_level',
      CASE complaint->>'severity' WHEN 'mild' THEN 3 WHEN 'moderate' THEN 5 ELSE 8 END,
    'additional_notes', ''
  ) ORDER BY position), '[]'::jsonb)::text
  FROM jsonb_array_elements(complaints::jsonb) WITH ORDINALITY AS listed(complaint, position)
)
WHERE complaints <> '[]';

CREATE TABLE quick_do_marks (
    id TEXT PRIMARY KEY,
    move TEXT NOT NULL,
    done_at TIMESTAMPTZ NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TRIGGER update_quick_do_marks_updated_at
    BEFORE UPDATE ON quick_do_marks
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

COMMIT;
