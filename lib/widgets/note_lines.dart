import 'package:flutter/widgets.dart';

import '../domain/workout.dart' show noteLines;
import '../theme/glow.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';

/// A note to read: every part on its own line, wrapped, never cut off.
class NoteLines extends StatelessWidget {
  const NoteLines(this.note, {super.key});
  final String? note;

  @override
  Widget build(BuildContext context) {
    final c = HudColors.of(context);
    final t = HudType.of(context);
    final lines = noteLines(note);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, l) in lines.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : Sp.s2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (lines.length > 1)
                  Container(
                    width: 6,
                    height: 6,
                    margin: const EdgeInsets.only(top: 7, right: Sp.s3),
                    color: c.primary,
                  ),
                Expanded(child: HudText(l, style: t.body, upper: false)),
              ],
            ),
          ),
      ],
    );
  }
}
