// ignore_for_file: logd_linters/logd_toon_invalid_config, prefer_const_constructors, unnecessary_statements
// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

// ignore_for_file: logd_handler_missing_dispose

/// Tests for E2 — `logd_toon_invalid_config`.
library;

import 'package:logd_toon/logd_toon.dart';

void badUsage() {
  final f1 = ToonFormatter(
    // expect_lint: logd_toon_invalid_config
    delimiter: '',
  );
  final f2 = ToonFormatter(
    // expect_lint: logd_toon_invalid_config
    maxDepth: 0,
  );
  final h = ToonFileHandler.async(
    path: 'logs/app.toon',
    // expect_lint: logd_toon_invalid_config
    delimiter: '\n',
  );
  // Reference locals cleanly.
  f1.delimiter;
  f2.maxDepth;
  h.dispose();
}

void goodUsage() {
  const f = ToonFormatter(delimiter: '\t', maxDepth: 4);
  f.maxDepth;
}

void main() {}
