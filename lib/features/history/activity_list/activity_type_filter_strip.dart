import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/models/cardio_type.dart';
import 'package:workouts/theme/cardio_type_palette.dart';
import 'package:workouts/widgets/scope_chip.dart';

class const ActivityTypeFilterStrip({
  required final List<CardioType> activityTypes,
  required final CardioType? selectedActivityType,
  required final ValueChanged<CardioType?> onActivityTypeSelected,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.only(bottom: ELayout.spaceSm),
      child: Row(
        children: [
          ScopeChip(
            label: 'All',
            isSelected: selectedActivityType == null,
            color: EColors.accent,
            onActivated: () => onActivityTypeSelected(null),
          ),
          for (final activityType in activityTypes)
            ScopeChip(
              label: activityType.displayName,
              isSelected: selectedActivityType == activityType,
              color: activityType.color,
              onActivated: () => onActivityTypeSelected(activityType),
            ),
        ],
      ),
    );
  }
}
