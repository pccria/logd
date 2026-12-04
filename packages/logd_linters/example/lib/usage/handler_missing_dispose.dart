// ignore_for_file: prefer_const_constructors, unawaited_futures
// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

/// Interactive showcase for C6 — `logd_handler_missing_dispose`.
library;

import 'package:logd/logd.dart';

void badHandlerUsage() {
  // expect_lint: logd_handler_missing_dispose
  final handler = AsyncHandler(
    formatter: const PlainFormatter(),
    sink: ConsoleSink(),
  );
  Logger.configure('example.leaky', handlers: [handler]);
}

Future<void> goodHandlerUsage() async {
  final handler = AsyncHandler(
    formatter: const PlainFormatter(),
    sink: ConsoleSink(),
  );
  Logger.configure('example.clean', handlers: [handler]);
  await handler.dispose();
}
