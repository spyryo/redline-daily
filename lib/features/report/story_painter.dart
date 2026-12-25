import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../domain/report.dart';
import '../../l10n/strings.dart';
import '../../theme/typography.dart';

/// Instagram story size.
const kStorySize = Size(1080, 1920);

const _white = Color(0xFFFFFFFF);
const _soft = Color(0xFFCFE6FA);
const _green = Color(0xFFB4FF94);
const _sky = Color(0xFF8FDBFF);

/// Draws a report as a story. All text keeps clear of the top 220 px and
/// bottom 300 px, which Instagram covers with its own controls.
class StoryPainter extends CustomPainter {
  StoryPainter({
    required this.report,
    required this.photo,
    required this.level,
    required this.remark,
  });
  final PeriodReport report;
  final ui.Image? photo;
  final int level;
  final String remark;

  /// Draws [s] with its capitals centred on [at]; shrinks, then cuts with
  /// dots, to stay inside [maxWidth].
  void _text(
    Canvas canvas,
    String s,
    Offset at,
    double size, {
    Color color = _white,
    double maxWidth = 920,
    double spacing = 3,
    double minSize = 26,
  }) {
    var text = s.toUpperCase(), fs = size;
    TextPainter make() => TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: kFontFamily,
          fontSize: fs,
          height: 1,
          leadingDistribution: TextLeadingDistribution.even,
          letterSpacing: spacing,
          color: color,
          shadows: const [
            Shadow(
              color: Color(0x99031A33),
              blurRadius: 10,
              offset: Offset(0, 3),
            ),
          ],
        ),
      ),
    )..layout();
    var tp = make();
    while (tp.width > maxWidth && fs > minSize) {
      fs = math.max(minSize, fs * maxWidth / tp.width - 0.5);
      tp.dispose();
      tp = make();
    }
    while (tp.width > maxWidth && text.length > 3) {
      text = '${text.substring(0, text.length - 3).trimRight()}..';
      tp.dispose();
      tp = make();
    }
    tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
    tp.dispose();
  }

  void _pane(Canvas canvas, Rect r) {
    final rr = RRect.fromRectAndRadius(r, const Radius.circular(36));
    canvas.drawRRect(rr, Paint()..color = const Color(0xB80D3F75));
    canvas.drawRRect(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0x66E6F4FF),
    );
  }

  static String _change(int v, String unit) =>
      v == 0 ? '=' : '${v > 0 ? '+' : '-'}${v.abs()}$unit';

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / kStorySize.width);
    final all = Offset.zero & kStorySize;
    canvas.clipRect(all);
    canvas.drawRect(
      all,
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, const Offset(0, 1920), [
          const Color(0xFF0E4C91),
          const Color(0xFF2B86D9),
        ]),
    );
    final img = photo;
    if (img != null) {
      final src = applyBoxFit(
        BoxFit.cover,
        Size(img.width.toDouble(), img.height.toDouble()),
        kStorySize,
      ).source;
      canvas.drawImageRect(
        img,
        Alignment.bottomCenter.inscribe(
          src,
          Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        ),
        all,
        Paint()..filterQuality = FilterQuality.medium,
      );
      canvas.drawRect(all, Paint()..color = const Color(0x4D0B4E8F));
    }

    final r = report;
    final week = r.kind == PeriodKind.week;
    _text(
      canvas,
      S.appName,
      const Offset(540, 262),
      34,
      color: _soft,
      spacing: 8,
    );
    _text(
      canvas,
      week ? S.recapWeek : S.recapMonth,
      const Offset(540, 330),
      68,
    );
    _text(
      canvas,
      periodTitle(r.kind, r.from, r.to),
      const Offset(540, 402),
      40,
      color: _sky,
    );

    // Hero number.
    _pane(canvas, const Rect.fromLTWH(80, 460, 920, 400));
    _text(canvas, '${r.percent}%', const Offset(540, 612), 210, color: _green);
    _text(canvas, S.goalsHit, const Offset(540, 752), 40, color: _soft);
    _text(
      canvas,
      '${_change(r.percentChange, '%')} ${S.vsLast(week ? PeriodWord.week : PeriodWord.month)}',
      const Offset(540, 812),
      32,
      color: r.percentChange < 0 ? _soft : _green,
    );

    // Day by day.
    _pane(canvas, const Rect.fromLTWH(80, 890, 920, 270));
    final n = r.dayPercent.length;
    const left = 120.0, w = 840.0, base = 1096.0, top = 930.0;
    final slot = w / n, bar = math.min(slot * 0.68, 76.0);
    for (final (i, p) in r.dayPercent.indexed) {
      final x = left + slot * (i + 0.5);
      final h = math.max(6.0, (base - top) * p / 100);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(x - bar / 2, base - h, x + bar / 2, base),
          Radius.circular(math.min(12, bar / 2)),
        ),
        Paint()
          ..color = p == 0
              ? const Color(0x55CFE6FA)
              : p == 100
              ? _green
              : _sky,
      );
      final d = r.from.addDays(i);
      if (week) {
        _text(
          canvas,
          const ['M', 'T', 'W', 'T', 'F', 'S', 'S'][d.weekday - 1],
          Offset(x, 1128),
          30,
          color: _soft,
          spacing: 0,
        );
      } else if (i == 0 || (i + 1) % 5 == 0) {
        _text(
          canvas,
          '${d.day}',
          Offset(x, 1128),
          26,
          color: _soft,
          spacing: 0,
        );
      }
    }

    // Six numbers.
    final att = r.attendancePercent;
    final cells = [
      (S.focused, hoursText(r.focusMs)),
      (S.bestStreak, '${r.bestRun}D'),
      (S.attended, att == null ? '0%' : '$att%'),
      (S.topFocus, r.topLabel ?? '-'),
      (S.tasksDone, '${r.tasksDone}'),
      (S.rank, r.rank ?? '-'),
    ];
    for (final (i, (label, value)) in cells.indexed) {
      final box = Rect.fromLTWH(
        80 + (i % 3) * 313.0,
        1190 + (i ~/ 3) * 186.0,
        294,
        166,
      );
      _pane(canvas, box);
      _text(
        canvas,
        value,
        box.center - const Offset(0, 22),
        56,
        maxWidth: 262,
        spacing: 1,
      );
      _text(
        canvas,
        label,
        box.center + const Offset(0, 46),
        26,
        color: _soft,
        maxWidth: 270,
        spacing: 1,
        minSize: 20,
      );
    }
    _text(
      canvas,
      '${S.level(level)}  //  $remark',
      const Offset(540, 1590),
      32,
      color: _white,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(StoryPainter o) =>
      o.report != report || o.photo != photo || o.level != level;
}

/// The story as a 1080x1920 PNG.
Future<Uint8List> renderStoryPng(StoryPainter p) async {
  final rec = ui.PictureRecorder();
  p.paint(Canvas(rec), kStorySize);
  final pic = rec.endRecording();
  final img = await pic.toImage(1080, 1920);
  pic.dispose();
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  return data!.buffer.asUint8List();
}
