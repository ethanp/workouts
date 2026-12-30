/// A one-minute move. The ones [inRotation] fill the day's three slots in
/// turn; the others only stand in when a check-in calls for relief.
enum QuickDo({
  required final String title,

  /// What the move is for, as shown under its name.
  required final String purpose,
  required final String how,
  final bool inRotation = true,
}) {
  // Upper and lower alternate, so moves in a row never work the same half.
  doorwayPecStretch(
    title: 'Doorway pec stretch',
    purpose: 'Upper posture',
    how: 'Forearms on the frame, step through, breathe for 60 s.',
  ),
  hipFlexorStretch(
    title: 'Half-kneeling hip flexor stretch',
    purpose: 'Lower posture',
    how: 'Tuck your pelvis under and ease forward, 30 s each side.',
  ),
  chinTucks(
    title: 'Chin tucks',
    purpose: 'Upper posture',
    how: 'Draw your chin straight back, hold, let go. Keep going for 60 s.',
  ),
  gluteBridge(
    title: 'Glute bridge',
    purpose: 'Lower posture',
    how: 'Ribs down, squeeze up, lower slowly. Keep going for 60 s.',
  ),
  wallSlides(
    title: 'Wall slides',
    purpose: 'Upper posture',
    how: 'Back and arms on the wall, slide up and down for 60 s.',
  ),
  deadBug(
    title: 'Dead bug',
    purpose: 'Lower posture',
    how: 'Low back pressed down, reach opposite arm and leg for 60 s.',
  ),
  neckSideStretch(
    title: 'Neck side stretch',
    purpose: 'Neck',
    how: 'Ear toward shoulder, the other shoulder down, 30 s each side.',
    inRotation: false,
  ),
  catCow(
    title: 'Cat-cow',
    purpose: 'Back',
    how: 'On hands and knees, round and arch slowly for 60 s.',
    inRotation: false,
  ),
  childsPose(
    title: "Child's pose",
    purpose: 'Back and shoulders',
    how: 'Sit back to your heels, arms long, breathe for 60 s.',
    inRotation: false,
  ),
  openBook(
    title: 'Open book',
    purpose: 'Upper back',
    how: 'On your side, open the top arm and follow it, 30 s each side.',
    inRotation: false,
  ),
  figureFourStretch(
    title: 'Figure-four stretch',
    purpose: 'Hips',
    how: 'On your back, ankle over knee, draw the leg in, 30 s each side.',
    inRotation: false,
  ),
  ankleCircles(
    title: 'Ankle circles',
    purpose: 'Ankles',
    how: 'Seated, draw slow circles with each foot, 30 s each.',
    inRotation: false,
  );

  static final List<QuickDo> rotation = values
      .where((move) => move.inRotation)
      .toList(growable: false);
}
