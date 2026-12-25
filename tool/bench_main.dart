// Frame-time benchmark: the real app, driven through every tab.
//   flutter build windows --profile -t tool/bench_main.dart
// Set REDLINE_DATA_DIR to a throwaway folder and REDLINE_BENCH_OUT to a file.
import 'dart:io';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:redline_daily/app/app_shell.dart';
import 'package:redline_daily/main.dart' as app;

final _frames = <FrameTiming>[];
String _tab = '';
final _slow = <String, List<double>>{};

String _report(String name, int seconds) {
  double ms(Duration d) => d.inMicroseconds / 1000;
  String line(String what, List<double> v) {
    v.sort();
    if (v.isEmpty) return '$what none';
    double at(double p) => v[((v.length - 1) * p).round()];
    final avg = v.reduce((a, b) => a + b) / v.length;
    final slow = v.where((x) => x > 16.7).length;
    return '$what avg ${avg.toStringAsFixed(1)} p90 ${at(.9).toStringAsFixed(1)} '
        'p99 ${at(.99).toStringAsFixed(1)} max ${v.last.toStringAsFixed(1)} over16.7ms $slow';
  }

  final out =
      '$name: ${_frames.length} frames in ${seconds}s\n'
      '  ${line('build ', [for (final f in _frames) ms(f.buildDuration)])}\n'
      '  ${line('raster', [for (final f in _frames) ms(f.rasterDuration)])}\n';
  _frames.clear();
  return out;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await app.main();
  SchedulerBinding.instance.addTimingsCallback((list) {
    _frames.addAll(list);
    for (final f in list) {
      final r = f.rasterDuration.inMicroseconds / 1000;
      if (r > 12) (_slow[_tab] ??= []).add(r);
    }
  });
  Future<void> wait(int ms) => Future.delayed(Duration(milliseconds: ms));
  Element? shell;
  void find(Element e) {
    if (e.widget is AppShell) shell = e;
    if (shell == null) e.visitChildren(find);
  }

  await wait(6000);
  WidgetsBinding.instance.rootElement!.visitChildren(find);
  final router = GoRouter.of(shell!);
  final out = StringBuffer();
  const tabs = [
    '/habits',
    '/plan',
    '/attendance',
    '/timer',
    '/stats',
    '/settings',
    '/',
  ];
  for (final t in tabs) {
    router.go(t);
    await wait(700);
  }
  await wait(1500);
  _frames.clear();
  await wait(6000);
  await wait(1100);
  out.write(_report('idle dashboard', 7));
  _slow.clear();
  for (var i = 0; i < 2; i++) {
    for (final t in tabs) {
      _tab = t;
      router.go(t);
      await wait(700);
    }
  }
  await wait(1100);
  out.write(_report('tab switching', 11));
  out.writeln('raster over 12 ms: $_slow');
  File(Platform.environment['REDLINE_BENCH_OUT']!).writeAsStringSync('$out');
  exit(0);
}
