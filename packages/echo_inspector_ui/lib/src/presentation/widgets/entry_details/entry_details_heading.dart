import 'package:flutter/material.dart';

/// Labels a group of fields or a payload in an entry detail tab.
class EntryDetailsHeading extends StatelessWidget {
  const EntryDetailsHeading(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 13, bottom: 8),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );
}
