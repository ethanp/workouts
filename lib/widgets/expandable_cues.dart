import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';

class const ExpandableCues({
  required final List<String> cues,
  final bool isInitiallyExpanded = true,
}) extends StatefulWidget {
  @override
  State<ExpandableCues> createState() => _ExpandableCuesState();
}

class _ExpandableCuesState() extends State<ExpandableCues> {
  late bool _isExpanded;

  @override
  void initState() {
    super.initState();
    _isExpanded = widget.isInitiallyExpanded;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.cues.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _toggleButton(),
        if (_isExpanded) ...[
          ELayout.vSpace.xs,
          Padding(
            padding: const EdgeInsets.only(left: ELayout.spaceMd),
            child: EBulletList(
              bullets: widget.cues,
              style: EText.body.medium.copyWith(color: EColors.textTertiary),
            ),
          ),
        ],
      ],
    );
  }

  Widget _toggleButton() => InkWell(
    onTap: () => setState(() => _isExpanded = !_isExpanded),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          _isExpanded ? Icons.expand_more : Icons.chevron_right,
          size: 16,
          color: EColors.textTertiary,
        ),
        ELayout.hSpace.xs,
        Text(
          _isExpanded ? 'Form Cues' : 'Form Cues (${widget.cues.length})',
          style: EText.caption.copyWith(
            color: EColors.textTertiary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}
