import 'package:echo_inspector_core/adapter_support.dart' show runOnEvents;
import 'package:echo_inspector_core/diagnostics.dart';
import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:package_info_plus_platform_interface/package_info_data.dart';
import 'package:package_info_plus_platform_interface/package_info_platform_interface.dart';

/// Adds host app metadata to the branded report from captured events.
Future<String> buildCaptureReport(List<NetworkEvent> events) async {
  PackageInfoData? app;
  try {
    // Use the registered plugin without importing its native exports.
    app = await PackageInfoPlatform.instance.getAll();
  } on Exception {
    // Metadata can be unavailable in a host without the plugin.
  }
  return runOnEvents(_formatter(app), events);
}

/// Binds plain values only, so the work can move to another isolate.
String Function(List<NetworkEvent>) _formatter(PackageInfoData? app) {
  final appName = app?.appName;
  final packageName = app?.packageName;
  final version = app?.version;
  final buildNumber = app?.buildNumber;
  return (events) => formatEchoCaptureReport(
        events,
        appName: appName,
        packageName: packageName,
        version: version,
        buildNumber: buildNumber,
      );
}
