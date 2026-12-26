import 'package:flutter_test/flutter_test.dart';

import '../../tool/check_permissions.dart';

void main() {
  final ok = [
    for (final p in allowed) '<uses-permission android:name="$p"/>',
    '<application android:allowBackup="false">',
  ].join();

  test('the expected manifest passes', () {
    expect(checkManifest(ok), isEmpty);
  });

  test('an extra permission is reported', () {
    final xml =
        '$ok<uses-permission android:name="android.permission.READ_CONTACTS"/>';
    expect(checkManifest(xml), [
      'not allowed: android.permission.READ_CONTACTS',
    ]);
  });

  test('a missing permission and backup flag are reported', () {
    expect(checkManifest('<application>'), hasLength(allowed.length + 1));
  });
}
