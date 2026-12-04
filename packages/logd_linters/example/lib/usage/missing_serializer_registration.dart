// ignore_for_file: prefer_const_constructors
// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

/// Interactive showcase for C8 — `logd_missing_serializer_registration`.
library;

import 'package:logd/logd.dart';
import 'package:logd_toon/logd_toon.dart';

Map<String, dynamic> badSerializerExport() {
  Logger.configure(
    'example.unregistered',
    handlers: [Handler(formatter: const ToonFormatter(), sink: ConsoleSink())],
  );
  // expect_lint: logd_missing_serializer_registration
  return Logger.exportConfig();
}

Map<String, dynamic> goodSerializerExport() {
  registerLogdToonSerializers();
  Logger.configure(
    'example.registered',
    handlers: [Handler(formatter: const ToonFormatter(), sink: ConsoleSink())],
  );
  return Logger.exportConfig();
}
