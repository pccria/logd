// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

/// Interactive showcase for E1 — `logd_dio_empty_redaction`.
library;

import 'package:logd_dio/logd_dio.dart';

LogdDioOptions badDioOptions() => const LogdDioOptions(
  // expect_lint: logd_dio_empty_redaction
  sensitiveHeaders: {},
);

LogdDioOptions goodDioOptions() => const LogdDioOptions(
  sensitiveHeaders: LogdDioOptions.defaultSensitiveHeaders,
);
