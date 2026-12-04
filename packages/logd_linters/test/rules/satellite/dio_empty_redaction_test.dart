// ignore_for_file: logd_linters/logd_dio_empty_redaction
// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

/// Tests for E1 — `logd_dio_empty_redaction`.
library;

import 'package:logd_dio/logd_dio.dart';

LogdDioOptions badUsage() => const LogdDioOptions(
  // expect_lint: logd_dio_empty_redaction
  sensitiveHeaders: {},
);

LogdDioOptions goodUsage() => const LogdDioOptions(
  sensitiveHeaders: LogdDioOptions.defaultSensitiveHeaders,
);

LogdDioOptions goodUsageHeadersDisabled() => const LogdDioOptions(
  logRequestHeaders: false,
  logResponseHeaders: false,
  sensitiveHeaders: {},
);

void main() {}
