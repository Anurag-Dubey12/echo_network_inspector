import 'package:web/web.dart' as web;

Map<String, String> operatingSystemDetails() => {
      'Browser': web.window.navigator.userAgent,
      'Locale': web.window.navigator.language,
    };
