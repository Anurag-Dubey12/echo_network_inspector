import 'package:flutter/material.dart';

/// Shows when no payload preview was captured.
class NoBodyPreview extends StatelessWidget {
  const NoBodyPreview({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.only(top: 12),
    child: Text('No body preview'),
  );
}
