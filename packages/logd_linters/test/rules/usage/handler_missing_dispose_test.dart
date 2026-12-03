// ignore_for_file: logd_linters/logd_handler_missing_dispose, prefer_const_constructors, unawaited_futures, unnecessary_statements
// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

// ignore_for_file: cascade_invocations

/// Tests for C6 — `logd_handler_missing_dispose`.
library;

import 'package:logd/logd.dart';
import 'package:logd_markdown/logd_markdown.dart';
import 'package:logd_network/logd_network.dart';
import 'package:logd_sqlite/logd_sqlite.dart';
import 'package:logd_toon/logd_toon.dart';

void badUsage() {
  // expect_lint: logd_handler_missing_dispose
  final handler = AsyncHandler(
    formatter: const PlainFormatter(),
    sink: ConsoleSink(),
  );
  Logger.configure('app', handlers: [handler]);
}

void badUsageTyped() {
  // expect_lint: logd_handler_missing_dispose
  final Handler handler = AsyncHandler(
    formatter: const PlainFormatter(),
    sink: ConsoleSink(),
  );
  Logger.configure('app', handlers: [handler]);
}

void badSatelliteUsage() {
  // expect_lint: logd_handler_missing_dispose
  final toon = ToonFileHandler(path: 'logs/app.toon');
  // expect_lint: logd_handler_missing_dispose
  final db = SqliteHandler(path: ':memory:');
  // expect_lint: logd_handler_missing_dispose
  final md = GitHubStepSummaryHandler(fallbackPath: 'logs/summary.md');
  // expect_lint: logd_handler_missing_dispose
  final net = HttpSink(url: 'https://example.com/logs');
  Logger.configure('sat', handlers: [toon, db, md]);
  net.enabled;
}

Future<void> goodUsage() async {
  final handler = AsyncHandler(
    formatter: const PlainFormatter(),
    sink: ConsoleSink(),
  );
  Logger.configure('app', handlers: [handler]);
  await handler.dispose();
}

Future<void> goodUsageCascade() async {
  final handler = AsyncHandler(
    formatter: const PlainFormatter(),
    sink: ConsoleSink(),
  )..dispose();
  Logger.configure('app', handlers: [handler]);
}

Handler goodFactoryReturn() {
  final handler = ToonFileHandler(path: 'logs/factory.toon');
  return handler;
}

class ClassFieldService {
  final AsyncHandler _handler = AsyncHandler(
    formatter: const PlainFormatter(),
    sink: ConsoleSink(),
  );

  Future<void> dispose() async {
    await _handler.dispose();
  }
}

void main() {
  // Verify leaks are also caught inside the final function in a file!
  // expect_lint: logd_handler_missing_dispose
  final leakedInMain = AsyncHandler(
    formatter: const PlainFormatter(),
    sink: ConsoleSink(),
  );
  leakedInMain.sink;
}
