// ignore_for_file: logd_linters/logd_avoid_deprecated_satellite_api
// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

// ignore_for_file: deprecated_member_use, logd_handler_missing_dispose

/// Tests for E3 — `logd_avoid_deprecated_satellite_api`.
library;

import 'dart:typed_data';

import 'package:logd_sqlite/logd_sqlite.dart';
import 'package:logd_toon/logd_toon.dart';

String? badToonUsage(final Uint8List bytes) =>
    // expect_lint: logd_avoid_deprecated_satellite_api
    ToonEncoder.extractPreamble(bytes);

String? goodToonUsage(final Uint8List bytes) =>
    ToonSchema.parseBytes(bytes)?.toPreamble();

List<SqliteLogRecord> badSqliteUsage(final SqliteHandler handler) =>
    // expect_lint: logd_avoid_deprecated_satellite_api
    handler.queryLogs(limit: 10);

List<SqliteLogRecord> goodSqliteUsage(final SqliteHandler handler) =>
    handler.query().limit(10).execute();

void main() {}
