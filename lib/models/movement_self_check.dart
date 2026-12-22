/// How far a movement goes. Ordered worst to best.
enum MovementQuality({required final String label}) {
  limited(label: 'Limited'),
  almost(label: 'Almost there'),
  easy(label: 'Easy');

  static MovementQuality fromName(String name) => values.byName(name);
}

/// The occasional short self-check behind the Movement answer.
class const MovementSelfCheck({
  required final String id,
  required final DateTime recordedAt,
  required final int leftLegBalanceSeconds,
  required final int rightLegBalanceSeconds,
  required final MovementQuality deepSquat,
  required final MovementQuality leftShoulderRotation,
  required final MovementQuality rightShoulderRotation,
}) {
  factory fromRow(Map<String, Object?> row) => MovementSelfCheck(
    id: row['id']! as String,
    recordedAt: DateTime.parse(row['recorded_at']! as String),
    leftLegBalanceSeconds: row['left_leg_balance_seconds']! as int,
    rightLegBalanceSeconds: row['right_leg_balance_seconds']! as int,
    deepSquat: MovementQuality.fromName(row['deep_squat']! as String),
    leftShoulderRotation: MovementQuality.fromName(
      row['left_shoulder_rotation']! as String,
    ),
    rightShoulderRotation: MovementQuality.fromName(
      row['right_shoulder_rotation']! as String,
    ),
  );

  Map<String, Object?> toRow() => {
    'id': id,
    'recorded_at': recordedAt.toUtc().toIso8601String(),
    'left_leg_balance_seconds': leftLegBalanceSeconds,
    'right_leg_balance_seconds': rightLegBalanceSeconds,
    'deep_squat': deepSquat.name,
    'left_shoulder_rotation': leftShoulderRotation.name,
    'right_shoulder_rotation': rightShoulderRotation.name,
  };
}
