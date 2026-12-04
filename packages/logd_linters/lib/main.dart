// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

/// Entry point loaded by the Dart Analysis Server plugin isolate.
library;

import 'src/logd_linters_plugin.dart';

/// Top-level plugin instance discovered by Dart's analyzer plugin runner.
final plugin = LogdLintersPlugin();
