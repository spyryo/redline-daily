// Opens the real app, turns it into the desktop widget for a few seconds,
// then back. For checking the native window by eye.
//   flutter build windows --profile -t tool/widget_main.dart
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:redline_daily/effects/rank_slam.dart';
import 'package:redline_daily/features/desktop_widget/desktop_widget.dart';
import 'package:redline_daily/main.dart' as app;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await app.main();
  Element? find(bool Function(Widget) test) {
    Element? hit;
    void visit(Element e) {
      if (test(e.widget)) hit = e;
      if (hit == null) e.visitChildren(visit);
    }

    WidgetsBinding.instance.rootElement!.visitChildren(visit);
    return hit;
  }

  Future<void> wait(int s) => Future.delayed(Duration(seconds: s));
  await wait(9);
  for (var i = 0; i < 2; i++) {
    final shell = find((w) => w is RankWatcher)!;
    openDesktopWidget(shell, shell as WidgetRef).ignore();
    await wait(6);
    Navigator.of(find((w) => w is DesktopWidgetView)!).pop();
    await wait(5);
  }
  exit(0);
}
