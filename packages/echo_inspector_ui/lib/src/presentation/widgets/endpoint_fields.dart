import 'package:flutter/material.dart';

/// URL and method inputs shared by the mock and breakpoint editors.
class EndpointFields extends StatelessWidget {
  const EndpointFields({
    super.key,
    required this.url,
    required this.method,
    required this.onMethodChanged,
  });

  static const _methods = [
    'GET',
    'POST',
    'PUT',
    'PATCH',
    'DELETE',
    'HEAD',
    'OPTIONS',
  ];

  final TextEditingController url;
  final String? method;
  final ValueChanged<String?> onMethodChanged;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: url,
            autocorrect: false,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'URL',
              hintText: '/orders/*',
              helperText:
                  'Use * as a wildcard. Start with / to match every host.',
              helperMaxLines: 2,
            ),
            validator: (value) {
              final target = (value ?? '')
                  .replaceFirst(RegExp('^[a-zA-Z][a-zA-Z0-9+.-]*://'), '')
                  .trim();
              return target.isEmpty || target.startsWith(RegExp('[?#]'))
                  ? 'Enter a path or URL'
                  : null;
            },
          ),
          const SizedBox(height: 16),
          DropdownButton<String?>(
            value: method,
            isExpanded: true,
            items: [
              const DropdownMenuItem(child: Text('Any method')),
              for (final value in {
                ..._methods,
                if (method case final custom?) custom,
              })
                DropdownMenuItem(value: value, child: Text(value)),
            ],
            onChanged: onMethodChanged,
          ),
        ],
      );
}
