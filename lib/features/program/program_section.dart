import 'package:ethan_utils/ethan_utils.dart';
import 'package:material_ui/material_ui.dart';

/// The parts of the program that have a screen of their own.
enum ProgramSection({
  required final IconData icon,
  required final String subtitle,
  final bool canAdd = true,
}) {
  goals(icon: Icons.flag_outlined, subtitle: 'Training priorities and targets'),
  templates(icon: Icons.view_list_outlined, subtitle: 'Saved workouts'),
  exercises(
    icon: Icons.grid_view,
    subtitle: 'Movements, and why you do them',
    canAdd: false,
  ),
  background(
    icon: Icons.description_outlined,
    subtitle: 'What the coach should know',
  ),
  influences(
    icon: Icons.lightbulb_outline,
    subtitle: 'Coaches and training philosophies',
  ),
  locations(
    icon: Icons.location_on_outlined,
    subtitle: 'Where you train and what is there',
  );

  String get label => name.capitalize;
}
