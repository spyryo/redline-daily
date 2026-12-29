import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/dates.dart';
import '../../domain/metrics.dart';
import '../../l10n/strings.dart';
import '../../theme/glow.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/hud_button.dart';
import '../../widgets/hud_panel.dart';
import '../../widgets/smooth_charts.dart';
import 'body_providers.dart';
import 'check_in.dart';

/// Charts of the logged numbers over the last 90 days. Only metrics that
/// have something to show get one.
List<Widget> bodyPanels(BuildContext context, WidgetRef ref, LocalDate today) {
  final c = HudColors.of(context);
  final t = HudType.of(context);
  final from = today.addDays(-89);
  final data = {
    for (final m in Metric.values)
      m: ref
          .watch(metricProvider(m))
          .entries
          .where((e) => !e.key.isBefore(from))
          .toList(),
  };
  final log = Center(
    child: HudButton(
      label: S.logNumbers,
      onPressed: () => openCheckIn(context),
    ),
  );
  if (data.values.every((d) => d.isEmpty)) {
    return [
      HudPanel(
        title: S.noNumbers,
        child: Column(
          children: [
            HudText(
              S.noNumbersHint,
              style: t.caption,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: Sp.s4),
            log,
          ],
        ),
      ),
    ];
  }
  return [
    for (final m in Metric.values)
      if (data[m]!.isNotEmpty)
        HudPanel(
          title: m.label,
          child: _chart(m, data[m]!, m.main ? c.live : c.info, t),
        ),
    HudPanel(title: S.checkIn, child: log),
  ];
}

Widget _chart(
  Metric m,
  List<MapEntry<LocalDate, double>> data,
  Color color,
  HudType t,
) {
  final v = [for (final e in data) e.value];
  var lo = v.reduce((a, b) => a < b ? a : b);
  var hi = v.reduce((a, b) => a > b ? a : b);
  // Weight moves a little around a big number: zoom in on it, but never so
  // far that a normal wobble looks like a cliff.
  final room = m.step * 5;
  lo = (lo - room).clamp(m.min, m.max);
  hi = (hi + room).clamp(m.min, m.max);
  final d = data.last.value - data.first.value;
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SmoothCurve(
        values: v,
        labels: [for (final e in data) e.key.key.substring(5)],
        format: m.withUnit,
        color: color,
        height: 120,
        min: lo,
        max: hi,
      ),
      if (data.length > 1) ...[
        const SizedBox(height: Sp.s1),
        HudText(
          S.since(
            '${d > 0 ? '+' : ''}${m.format(d)}',
            data.first.key.key.substring(5),
          ),
          style: t.caption,
          textAlign: TextAlign.center,
        ),
      ],
    ],
  );
}
