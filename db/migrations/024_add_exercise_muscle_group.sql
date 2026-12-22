-- The main muscle group each exercise trains (MuscleGroup in the app). The
-- replace-exercise screen opens on the replaced exercise's group.
-- NULL means nobody has classified the exercise yet.
BEGIN;

ALTER TABLE exercises ADD COLUMN muscle_group TEXT;

UPDATE exercises AS exercise
SET muscle_group = classified.muscle_group
FROM (VALUES
    ('Elbow Flexion/Extension', 'arms'),
    ('Wrist Flexion/Extension', 'arms'),
    ('Cat-Camel', 'back'),
    ('Chest-supported Row Machine', 'back'),
    ('Kneeling bench lat stretch', 'back'),
    ('Lat Pulldown', 'back'),
    ('Open-Book Thoracic Rotations', 'back'),
    ('Pull-up Bar Hang', 'back'),
    ('Seated Cable Row (Neutral Grip)', 'back'),
    ('Side-lying open books', 'back'),
    ('Slow cat-cow', 'back'),
    ('Thread the needle', 'back'),
    ('Ankle Circles', 'calvesAndFeet'),
    ('Bent Leg Horizontal Calf Raise', 'calvesAndFeet'),
    ('Bent-knee calf stretch', 'calvesAndFeet'),
    ('Calf Rocks', 'calvesAndFeet'),
    ('Seated ankle circles', 'calvesAndFeet'),
    ('Seated ankle inversion and eversion', 'calvesAndFeet'),
    ('Seated ankle pumps', 'calvesAndFeet'),
    ('Seated calf raises', 'calvesAndFeet'),
    ('Seated tibialis raises', 'calvesAndFeet'),
    ('Short Foot Drill', 'calvesAndFeet'),
    ('Straight-knee calf stretch', 'calvesAndFeet'),
    ('Supported knee-to-wall rocks', 'calvesAndFeet'),
    ('Toe Flexion/Extension', 'calvesAndFeet'),
    ('Chest Press Machine', 'chest'),
    ('Doorway pec stretch at shoulder height', 'chest'),
    ('Doorway pec stretch below shoulder height', 'chest'),
    ('Bird Dog', 'core'),
    ('Dead Bug', 'core'),
    ('Supine pelvic tilts', 'core'),
    ('Barbell Back Squat', 'legs'),
    ('Barbell Romanian Deadlift', 'legs'),
    ('Bodyweight Split Squat Hold', 'legs'),
    ('Glute Bridge', 'legs'),
    ('Half-kneeling hip flexor stretch', 'legs'),
    ('Hip Flexor Stretch', 'legs'),
    ('Leg Curl Machine', 'legs'),
    ('Leg Extension Machine', 'legs'),
    ('Quadruped rock-backs', 'legs'),
    ('Slow glute bridges', 'legs'),
    ('Supine active hamstring extensions', 'legs'),
    ('Supine figure-four stretch', 'legs'),
    ('Supine hamstring stretch with strap', 'legs'),
    ('Chin Nods', 'neck'),
    ('Gentle Cervical Rotations', 'neck'),
    ('Gentle chin retractions', 'neck'),
    ('Levator scapulae stretch', 'neck'),
    ('Slow neck rotations', 'neck'),
    ('Upper trapezius stretch', 'neck'),
    ('90/90 breathing', 'other'),
    ('Brisk march in place', 'other'),
    ('Easy Walk', 'other'),
    ('Easy march in place', 'other'),
    ('Precor Elliptical / AMT', 'other'),
    ('Sauna', 'other'),
    ('Cable Lateral Raise', 'shoulders'),
    ('Cross-body posterior shoulder stretch', 'shoulders'),
    ('Forearm wall slides', 'shoulders'),
    ('Serratus Wall Slides', 'shoulders'),
    ('Slow shoulder circles', 'shoulders')
) AS classified (name, muscle_group)
WHERE exercise.name = classified.name;

-- Ids are WorkoutExercise.libraryIdFor(name), so the app lands on these rows
-- when it saves an exercise with the same name.
INSERT INTO exercises
    (id, name, modality, equipment, set_metrics_style, cues, muscle_group)
VALUES
    ('a4f72667-d422-5fcf-8539-05815908e920', 'Barbell Bench Press', 'reps', 'Barbell, bench, rack', 'repsAndWeight',
     '["Shoulder blades pulled back and down, feet planted.", "Lower to mid-chest with forearms vertical.", "Press up and slightly back over the shoulders."]', 'chest'),
    ('65dd3416-26f0-58c0-a121-3a69ddd339e4', 'Dumbbell Bench Press', 'reps', 'Dumbbells, bench', 'repsAndWeight',
     '["Shoulder blades pulled back and down, feet planted.", "Lower until the dumbbells are level with the chest.", "Keep wrists stacked over elbows."]', 'chest'),
    ('f5bffe9e-99bd-5a2f-83b9-0c7cf07e76c0', 'Incline Barbell Bench Press', 'reps', 'Barbell, incline bench, rack', 'repsAndWeight',
     '["Set the bench to about 30 degrees.", "Lower to the upper chest.", "Keep the shoulder blades pinned to the bench."]', 'chest'),
    ('a365b5c2-5b83-5a9b-ba68-7e455af8bf9d', 'Incline Dumbbell Bench Press', 'reps', 'Dumbbells, incline bench', 'repsAndWeight',
     '["Set the bench to about 30 degrees.", "Lower until the dumbbells are level with the upper chest.", "Keep wrists stacked over elbows."]', 'chest'),
    ('1492095a-2628-5fca-93dc-1c23e842e777', 'Chest Fly Machine', 'reps', 'Chest fly machine', 'repsAndWeight',
     '["Handles at chest height, slight bend in the elbows.", "Bring the hands together by squeezing the chest.", "Return slowly to a comfortable stretch."]', 'chest'),
    ('827b20db-ae8e-5e77-862a-0334c42c6a0e', 'Dumbbell Chest Fly', 'reps', 'Dumbbells, bench', 'repsAndWeight',
     '["Keep a slight, fixed bend in the elbows.", "Open the arms until the chest stretches, no lower than the bench.", "Close in a wide arc, as if hugging a barrel."]', 'chest'),
    ('d6e25d02-1e22-5746-b8e8-0045121cbd0e', 'Push-ups', 'reps', '', 'repsOnly',
     '["Straight line from head to heels, glutes and abs tight.", "Elbows about 45 degrees from the body.", "Lower the chest close to the floor, then press away."]', 'chest')
ON CONFLICT (name) DO UPDATE SET muscle_group = EXCLUDED.muscle_group;

COMMIT;
