import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

final _screenshots = Expando<Future<Uint8List?>>();

/// Keeps the app's current screen in memory for a later bug report.
///
/// Call this before ECHO covers the app. A newer screenshot replaces it.
void rememberAppScreen(EchoNetworkInspector inspector, BuildContext context) =>
    _screenshots[inspector] = _capture(context);

/// The PNG of the screen that was open before ECHO, when one was taken.
Future<Uint8List?> lastAppScreen(EchoNetworkInspector inspector) =>
    _screenshots[inspector] ?? Future.value();

void forgetAppScreen(EchoNetworkInspector inspector) =>
    _screenshots[inspector] = null;

Future<Uint8List?> _capture(BuildContext context) async {
  try {
    final view = View.of(context);
    RenderObject? root = context.findRenderObject();
    while (root?.parent != null) {
      root = root!.parent;
    }
    // The root layer holds everything on screen, including dialogs.
    // ignore: invalid_use_of_protected_member
    final layer = root?.layer;
    if (layer is! OffsetLayer) return null;
    final ratio = view.devicePixelRatio;
    final image = await layer.toImage(
      Offset.zero & view.physicalSize,
      pixelRatio: math.min(ratio, 1.5) / ratio,
    );
    try {
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      return png?.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  } on Object {
    // Some renderers cannot read the screen back. A report works without it.
    return null;
  }
}
