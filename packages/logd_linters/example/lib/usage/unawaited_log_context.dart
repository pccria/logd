// ignore_for_file: unawaited_futures
// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

/// Interactive showcase for C7 — `logd_unawaited_log_context`.
library;

import 'package:logd/logd.dart';

Future<void> badLogContext() async {
  // expect_lint: logd_unawaited_log_context
  LogContext.run({'traceId': 't-1'}, () async {
    Logger.get('example').info('missing await drops ambient context');
  });
}

Future<void> goodLogContext() async {
  await LogContext.run({'traceId': 't-1'}, () async {
    Logger.get('example').info('properly awaited async zone');
  });
}
