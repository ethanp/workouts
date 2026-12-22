import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/settings/settings_screen.dart';

/// The header action that opens Settings, shared by the three destinations.
class const SettingsGear() extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Settings',
      onPressed: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
      ),
      icon: const Icon(Icons.settings_outlined),
    );
  }
}
