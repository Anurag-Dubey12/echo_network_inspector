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
  return formatEchoCaptureReport(
    events,
    appName: app?.appName,
    packageName: app?.packageName,
    version: app?.version,
    buildNumber: app?.buildNumber,
  );
}
