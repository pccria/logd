// ignore_for_file: logd_linters/logd_unawaited_log_context, unawaited_futures
// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

// ignore_for_file: cascade_invocations

/// Tests for C7 — `logd_unawaited_log_context`.
library;

import 'package:logd/logd.dart';

Future<void> badUsage() async {
  // expect_lint: logd_unawaited_log_context
  LogContext.run({'traceId': 't-1'}, () async {
    Logger.get('app').info('inside async zone');
  });
}

Future<void> goodUsageAwaited() async {
  await LogContext.run({'traceId': 't-1'}, () async {
    Logger.get('app').info('inside async zone');
  });
}

Future<void> goodUsageReturned() =>
    LogContext.run({'traceId': 't-1'}, () async {
      Logger.get('app').info('returned future');
    });

void goodUsageSync() {
  LogContext.run({'traceId': 't-1'}, () {
    Logger.get('app').info('sync closure');
  });
}

void main() {}
