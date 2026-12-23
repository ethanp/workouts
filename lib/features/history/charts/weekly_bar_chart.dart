import 'dart:math' as math;

import 'package:ethan_utils/ethan_utils.dart';

import 'package:ethan_ui/ethan_ui.dart';

import 'package:material_ui/material_ui.dart';

class const WeeklyBarChart({
  required final String title,
  required final List<WeekData> weeks,
  final Color? barColor,
  final ChartGoalLine? goalLine,
  final String valueSuffix = '',
  final String Function(double value)? formatValue,
  final Widget? rangeScrubber,
}) extends StatefulWidget {
  @override
  State<WeeklyBarChart> createState() => _WeeklyBarChartState();
}

class _WeeklyBarChartState() extends State<WeeklyBarChart> {
  int? _activeIndex;

  String _formatValue(double value) => widget.formatValue != null
      ? widget.formatValue!(value)
      : '${value.toStringAsFixed(1)}${widget.valueSuffix}';

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => setState(() => _activeIndex = null),
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.all(ELayout.spaceMd),
        decoration: BoxDecoration(
          color: EColors.backgroundLift,
          borderRadius: BorderRadius.circular(ELayout.radiusMd),
          border: Border.all(color: EColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _header(),
            ELayout.vSpace.md,
            _barsWithYearBoundaries(),
            ..._rangeScrubber(),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    if (widget.weeks.isEmpty) {
      return Text(widget.title, style: EText.cardTitle);
    }

    final averageableWeeks = widget.weeks
        .where((weekData) => weekData.includeInAverage)
        .toList();
    final total = averageableWeeks.fold(
      0.0,
      (sum, weekData) => sum + weekData.value,
    );
    final avg = averageableWeeks.isEmpty
        ? 0.0
        : total / averageableWeeks.length;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(widget.title, style: EText.cardTitle),
        Text(
          'avg ${_formatValue(avg)}/wk',
          style: EText.caption.copyWith(color: EColors.textTertiary),
        ),
      ],
    );
  }

  List<Widget> _rangeScrubber() {
    if (widget.rangeScrubber == null) return const [];
    return [ELayout.vSpace.sm, widget.rangeScrubber!];
  }

  List<int> _yearBoundaryIndices() {
    final indices = <int>[];
    for (var weekIndex = 1; weekIndex < widget.weeks.length; weekIndex++) {
      if (widget.weeks[weekIndex].weekStart.year !=
          widget.weeks[weekIndex - 1].weekStart.year) {
        indices.add(weekIndex);
      }
    }
    return indices;
  }

  double _barSpacing() => switch (widget.weeks.length) {
    > 24 => 1.0,
    > 16 => 2.0,
    _ => 4.0,
  };

  Widget _barsWithYearBoundaries() {
    final boundaries = _yearBoundaryIndices();
    final barsAndLabels = Column(
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: EColors.textMuted.withValues(alpha: 0.5),
              ),
            ),
          ),
          child: SizedBox(height: 140, child: _bars()),
        ),
        ELayout.vSpace.xs,
        _labels(),
      ],
    );

    if (boundaries.isEmpty) return barsAndLabels;

    final count = widget.weeks.length;
    final barSpacing = _barSpacing();

    return LayoutBuilder(
      builder: (context, constraints) {
        final totalSpacing = barSpacing * (count - 1);
        final barWidth = (constraints.maxWidth - totalSpacing) / count;

        return Stack(
          children: [
            barsAndLabels,
            for (final boundaryIndex in boundaries)
              Positioned(
                left: boundaryIndex * (barWidth + barSpacing) - barSpacing / 2,
                top: 0,
                bottom: 0,
                child: Container(
                  width: 1,
                  color: EColors.textMuted.withValues(alpha: 0.3),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _bars() {
    if (widget.weeks.isEmpty) {
      return Center(child: Text('No data yet', style: EText.caption));
    }

    final highestWeekValue = widget.weeks.fold(
      0.0,
      (maxSoFar, weekData) => math.max(maxSoFar, weekData.value),
    );
    final chartMax = _maxIncludingGoalHeadroom(highestWeekValue);
    final color = widget.barColor ?? EColors.accent;
    final barSpacing = _barSpacing();

    return LayoutBuilder(
      builder: (context, constraints) {
        return Stack(
          children: [
            _barsRow(chartMax, color, barSpacing),
            if (widget.goalLine != null)
              _goalLine(widget.goalLine!, chartMax, constraints.maxHeight),
          ],
        );
      },
    );
  }

  double _maxIncludingGoalHeadroom(double highestWeekValue) {
    final goalLine = widget.goalLine;
    final baselineMax = highestWeekValue > 0 ? highestWeekValue : 1.0;
    if (goalLine == null) return baselineMax;
    return math.max(baselineMax, goalLine.target * 1.15);
  }

  Widget _barsRow(double maxValue, Color color, double barSpacing) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (
          var weekIndex = 0;
          weekIndex < widget.weeks.length;
          weekIndex++
        ) ...[
          if (weekIndex > 0) SizedBox(width: barSpacing),
          Expanded(child: _interactiveBar(weekIndex, maxValue, color)),
        ],
      ],
    );
  }

  Widget _goalLine(
    ChartGoalLine goalLine,
    double maxValue,
    double chartHeight,
  ) {
    final referenceFraction = (goalLine.target / maxValue).clamp(0.0, 1.0);
    return Positioned(
      left: 0,
      right: 0,
      bottom: referenceFraction * chartHeight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Backed, so it stays legible over a bar that passes the goal.
          ColoredBox(
            color: EColors.backgroundLift.withValues(alpha: 0.85),
            child: Text(
              goalLine.label,
              style: EText.body.tiny.inChartFont.copyWith(
                color: goalLine.color.withValues(alpha: 0.8),
              ),
            ),
          ),
          Container(height: 1, color: goalLine.color.withValues(alpha: 0.35)),
        ],
      ),
    );
  }

  Widget _interactiveBar(int index, double maxValue, Color color) {
    final WeekData week = widget.weeks[index];
    final double fraction = (week.value / maxValue).clamp(0.0, 1.0);
    final double barFraction = fraction == 0 ? 0.0 : math.max(fraction, 0.04);
    if (week.isMissing) return _missingWeek();
    final bool isActive = _activeIndex == index;

    return MouseRegion(
      onEnter: (_) => setState(() => _activeIndex = index),
      onExit: (_) => setState(() => _activeIndex = null),
      child: GestureDetector(
        onTapDown: (_) =>
            setState(() => _activeIndex = _activeIndex == index ? null : index),
        behavior: HitTestBehavior.opaque,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final double barHeight = barFraction * constraints.maxHeight;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Align(
                  alignment: Alignment.bottomCenter,
                  child: SizedBox(
                    height: barHeight,
                    width: double.infinity,
                    child: Stack(
                      alignment: Alignment.bottomCenter,
                      children: [
                        Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: isActive
                                  ? color
                                  : color.withValues(
                                      alpha: 0.3 + fraction * 0.6,
                                    ),
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(3),
                              ),
                            ),
                          ),
                        ),
                        if (week.accentColors.isNotEmpty)
                          _colorsAlongBarBase(week.accentColors, isActive),
                      ],
                    ),
                  ),
                ),
                if (isActive && week.value > 0)
                  Positioned(
                    bottom: barHeight + 2,
                    left: -12,
                    right: -12,
                    child: Text(
                      _formatValue(week.value),
                      style: EText.body.tiny.inChartFont.copyWith(
                        color: EColors.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.visible,
                      maxLines: 1,
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _missingWeek() {
    return Align(
      alignment: Alignment.bottomCenter,
      child: Container(
        height: 28,
        width: double.infinity,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: Border.all(color: EColors.textMuted),
          borderRadius: BorderRadius.circular(3),
        ),
        child: Text('?', style: EText.body.tiny.muted.inChartFont),
      ),
    );
  }

  Widget _colorsAlongBarBase(List<Color> accentColors, bool isActive) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: Row(
        children: accentColors.mapL(
          (accentColor) => Expanded(
            child: Container(
              height: 3,
              color: accentColor.withValues(alpha: isActive ? 1.0 : 0.75),
            ),
          ),
        ),
      ),
    );
  }

  Widget _labels() {
    final count = widget.weeks.length;
    final (labelStride, barSpacing) = switch (count) {
      > 40 => (8, 1.0),
      > 24 => (4, 1.0),
      > 16 => (2, 2.0),
      _ => (1, 4.0),
    };

    return SizedBox(
      height: 14,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final totalSpacing = barSpacing * (count - 1);
          final barWidth = (constraints.maxWidth - totalSpacing) / count;

          return Stack(
            clipBehavior: Clip.none,
            children: [
              for (var weekIndex = 0; weekIndex < count; weekIndex++)
                if (weekIndex % labelStride == 0 ||
                    widget.weeks[weekIndex].isCurrent)
                  Positioned(
                    left:
                        weekIndex * (barWidth + barSpacing) + barWidth / 2 - 20,
                    top: 0,
                    child: SizedBox(
                      width: 40,
                      child: Text(
                        widget.weeks[weekIndex].label,
                        textAlign: TextAlign.center,
                        style: EText.body.tiny.inChartFont.copyWith(
                          color: widget.weeks[weekIndex].isCurrent
                              ? EColors.accent
                              : EColors.textMuted,
                          fontWeight: widget.weeks[weekIndex].isCurrent
                              ? FontWeight.w600
                              : FontWeight.normal,
                        ),
                        maxLines: 1,
                      ),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}

class const ChartGoalLine({
  required final double target,
  required final String label,
  required final Color color,
});

class const WeekData({
  required final String label,
  required final double value,
  required final DateTime weekStart,
  final List<Color> accentColors = const [],
  final bool isCurrent = false,
  final bool includeInAverage = true,

  /// The week has no measure; its slot says so instead of standing empty like
  /// a zero week.
  final bool isMissing = false,
});
