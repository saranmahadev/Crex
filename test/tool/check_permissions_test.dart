import 'package:flutter_test/flutter_test.dart';

import '../../tool/check_permissions.dart';

void main() {
  const ok =
      '<uses-permission android:name="android.permission.INTERNET"/>'
      '<application android:allowBackup="false">';

  test('the expected manifest passes', () {
    expect(checkManifest(ok), isEmpty);
  });

  test('an extra permission is reported', () {
    const xml =
        '$ok<uses-permission android:name="android.permission.CAMERA"/>';
    expect(checkManifest(xml), ['not allowed: android.permission.CAMERA']);
  });

  test('a missing internet permission and backup flag are reported', () {
    expect(checkManifest('<application>'), hasLength(2));
  });
}
