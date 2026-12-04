// ignore_for_file: prefer_const_constructors, unnecessary_statements
// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

/// Interactive showcase for E2 — `logd_toon_invalid_config`.
library;

import 'package:logd_toon/logd_toon.dart';

void badToonConfig() {
  final badFormatter = ToonFormatter(
    // expect_lint: logd_toon_invalid_config
    delimiter: '',
  );
  badFormatter.delimiter;
}

void goodToonConfig() {
  const formatter = ToonFormatter(delimiter: '\t', maxDepth: 4);
  formatter.maxDepth;
}
