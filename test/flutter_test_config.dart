import 'dart:async';

import 'package:crex/feedback/cues.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_cues.dart';
import 'support/fake_phone.dart';

/// No test makes a sound or waits on a vibration.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  setUp(() {
    Cues.instance = FakeCues().cues;
    FakePhone().install();
  });
  await testMain();
}
