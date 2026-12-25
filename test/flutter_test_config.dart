import 'dart:async';

import 'package:crex/feedback/cues.dart';

import 'support/fake_cues.dart';

/// No test makes a sound or waits on a vibration.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  Cues.instance = FakeCues().cues;
  await testMain();
}
