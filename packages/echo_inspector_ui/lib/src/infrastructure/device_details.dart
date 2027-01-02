import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'operating_system_io.dart'
    if (dart.library.js_interop) 'operating_system_web.dart';

/// Device facts that help reproduce a bug. Nothing here identifies a person.
Map<String, String> deviceDetails(BuildContext context) {
  final media = MediaQuery.of(context);
  final size = media.size;
  return {
    ...operatingSystemDetails(),
    'Screen':
        '${size.width.round()} × ${size.height.round()} at ${media.devicePixelRatio}x',
    'Text scale': media.textScaler.scale(1).toStringAsFixed(2),
    'Appearance': media.platformBrightness.name,
    'Build mode': kReleaseMode
        ? 'release'
        : kProfileMode
            ? 'profile'
            : 'debug',
  };
}
