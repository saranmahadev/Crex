/// Which kind of machine this is, for the few things that differ.
library;

import 'package:flutter/foundation.dart';

/// A computer with a keyboard, a wide window and no vibration.
bool get isDesktop => switch (defaultTargetPlatform) {
  TargetPlatform.windows ||
  TargetPlatform.linux ||
  TargetPlatform.macOS => !kIsWeb,
  _ => false,
};
