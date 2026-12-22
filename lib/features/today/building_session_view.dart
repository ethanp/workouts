import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';

class const BuildingSessionView({
  required final String words,
  required final VoidCallback onCancelled,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return ECard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
              ELayout.hSpace.md,
              Expanded(
                child: Text('Building your session', style: EText.sectionTitle),
              ),
            ],
          ),
          ELayout.vSpace.md,
          Text(words, style: EText.body.small),
          ELayout.vSpace.lg,
          OutlinedButton(onPressed: onCancelled, child: const Text('Cancel')),
        ],
      ),
    );
  }
}
