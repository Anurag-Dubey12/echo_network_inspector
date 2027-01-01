import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../inspector_theme.dart';

/// Shows a captured image body without enlarging small images.
class ImagePreview extends StatelessWidget {
  const ImagePreview({super.key, required this.bytes});

  final Uint8List bytes;

  @override
  Widget build(BuildContext context) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: Container(
          constraints: const BoxConstraints(maxHeight: 360),
          // A tinted surface keeps transparent artwork visible.
          color: inspectorSurfaceHigh(context),
          child: Image.memory(
            bytes,
            fit: BoxFit.scaleDown,
            semanticLabel: 'Captured image',
            errorBuilder: (context, _, __) => const Padding(
              padding: EdgeInsets.all(12),
              child: Text('This image format cannot be shown'),
            ),
          ),
        ),
      );
}
