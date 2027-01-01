import 'dart:io';

Map<String, String> operatingSystemDetails() => {
      'Operating system':
          '${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
      'Dart': Platform.version.split(' ').first,
      'Locale': Platform.localeName,
    };
