// ignore_for_file: deprecated_member_use
// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

/// Interactive showcase for E3 — `logd_avoid_deprecated_satellite_api`.
library;

import 'dart:typed_data';

import 'package:logd_sqlite/logd_sqlite.dart';
import 'package:logd_toon/logd_toon.dart';

String? badToonExtract(final Uint8List bytes) =>
    // expect_lint: logd_avoid_deprecated_satellite_api
    ToonEncoder.extractPreamble(bytes);

String? goodToonParse(final Uint8List bytes) =>
    ToonSchema.parseBytes(bytes)?.toPreamble();

List<SqliteLogRecord> badSqliteQuery(final SqliteHandler handler) =>
    // expect_lint: logd_avoid_deprecated_satellite_api
    handler.queryLogs(limit: 10);

List<SqliteLogRecord> goodSqliteQuery(final SqliteHandler handler) =>
    handler.query().limit(10).execute();
