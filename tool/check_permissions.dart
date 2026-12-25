import 'dart:io';

/// Permissions the release app may ask for. Add one only with a reason here.
const allowed = {
  'android.permission.INTERNET', // accounts and live auctions
  'android.permission.POST_NOTIFICATIONS', // start reminders
  'android.permission.RECEIVE_BOOT_COMPLETED', // keeps them after a restart
  'android.permission.USE_BIOMETRIC', // app lock
  'android.permission.VIBRATE', // notifications and cues
};

/// Returns one message per problem found in an Android manifest.
List<String> checkManifest(String xml) {
  final declared = RegExp(r'<uses-permission[^>]*android:name="([^"]+)"')
      .allMatches(xml)
      .map((m) => m.group(1)!)
      .toSet();
  return [
    for (final p in declared.difference(allowed)) 'not allowed: $p',
    for (final p in allowed.difference(declared)) 'missing: $p',
    if (!xml.contains('android:allowBackup="false"'))
      'allowBackup must be false: a restored session cannot be decrypted',
  ];
}

void main() {
  final xml = File('android/app/src/main/AndroidManifest.xml')
      .readAsStringSync();
  final problems = checkManifest(xml);
  problems.forEach(stderr.writeln);
  if (problems.isNotEmpty) exit(1);
  stdout.writeln('permissions ok');
}
