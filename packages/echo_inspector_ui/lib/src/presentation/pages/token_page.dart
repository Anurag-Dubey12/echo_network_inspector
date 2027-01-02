import 'dart:convert';

import 'package:flutter/material.dart';

import '../inspector_theme.dart';
import '../models/inspection_entry.dart';
import '../models/jwt_token.dart';
import '../widgets/entry_details/entry_details_fields.dart';
import '../widgets/entry_details/entry_details_heading.dart';

Future<void> openTokens(BuildContext context, List<JwtToken> tokens) =>
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => InspectorTheme(child: TokenPage(tokens: tokens)),
      ),
    );

/// Shows decoded tokens without storing or sharing them.
class TokenPage extends StatelessWidget {
  const TokenPage({super.key, required this.tokens});

  final List<JwtToken> tokens;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Tokens')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            children: [
              const Text(
                'Decoded on this device and never exported. The signature is not checked.',
              ),
              for (final token in tokens) ..._token(context, token),
            ],
          ),
        ),
      );

  List<Widget> _token(BuildContext context, JwtToken token) {
    const encoder = JsonEncoder.withIndent('  ');
    return [
      EntryDetailsHeading(token.source),
      EntryDetailsFields(
        values: {
          'Status': tokenStatus(token, DateTime.now()),
          if (token.expiresAt case final time?) 'Expires': '$time',
          if (token.issuedAt case final time?) 'Issued': '$time',
        },
      ),
      const SizedBox(height: 8),
      SelectableText(
        '${encoder.convert(token.header)}\n${encoder.convert(token.claims)}',
        style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
      ),
    ];
  }
}

String tokenStatus(JwtToken token, DateTime now) {
  final expires = token.expiresAt;
  if (expires == null) return 'Has no expiry time';
  final left = expires.difference(now);
  return left.isNegative
      ? 'Expired ${_span(-left)} ago'
      : 'Valid for ${_span(left)}';
}

String _span(Duration time) {
  if (time.inMinutes < 1) return durationLabel(time);
  if (time.inHours < 1) return '${time.inMinutes} min';
  if (time.inDays < 1) return '${time.inHours} h ${time.inMinutes % 60} min';
  return '${time.inDays} ${time.inDays == 1 ? 'day' : 'days'}';
}
