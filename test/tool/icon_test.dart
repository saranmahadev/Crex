import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Width, height and PNG colour type (2 is opaque RGB).
(int, int, int) header(String path) {
  final b = File(path).readAsBytesSync();
  int at(int i) => b[i] << 24 | b[i + 1] << 16 | b[i + 2] << 8 | b[i + 3];
  return (at(16), at(20), b[25]);
}

void main() {
  const res = 'android/app/src/main/res';

  test('ICON-1 Android adaptive and older icons', () {
    final xml = File('$res/mipmap-anydpi-v26/ic_launcher.xml')
        .readAsStringSync();
    for (final layer in ['background', 'foreground', 'monochrome']) {
      expect(xml, contains('<$layer '));
    }
    for (final name in ['foreground', 'monochrome']) {
      final (w, h, _) = header('$res/drawable-xxxhdpi/ic_launcher_$name.png');
      expect((w, h), (432, 432));
    }
    const sizes = {
      'mdpi': 48,
      'hdpi': 72,
      'xhdpi': 96,
      'xxhdpi': 144,
      'xxxhdpi': 192,
    };
    for (final MapEntry(:key, :value) in sizes.entries) {
      final (w, h, _) = header('$res/mipmap-$key/ic_launcher.png');
      expect((w, h), (value, value), reason: key);
    }
  });

  test('ICON-2 iOS icon sizes, opaque', () {
    const dir = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
    final json =
        jsonDecode(File('$dir/Contents.json').readAsStringSync()) as Map;
    for (final image in (json['images'] as List).cast<Map>()) {
      final points = double.parse((image['size'] as String).split('x').first);
      final scale = int.parse((image['scale'] as String).replaceAll('x', ''));
      final side = (points * scale).round();
      expect(header('$dir/${image['filename']}'), (
        side,
        side,
        2,
      ), reason: image['filename'] as String);
    }
  });
}
