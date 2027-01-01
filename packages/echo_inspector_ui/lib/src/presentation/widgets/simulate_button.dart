import 'package:echo_inspector_core/echo_inspector_core.dart';
import 'package:flutter/material.dart';

import '../pages/simulation_page.dart';

/// Opens the simulations and counts the ones that are switched on.
class SimulateButton extends StatelessWidget {
  const SimulateButton({super.key, required this.inspector});

  final EchoNetworkInspector inspector;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([inspector.mocks, inspector.breakpoints]),
        builder: (context, _) {
          final active = activeSimulations(inspector);
          return IconButton(
            tooltip: active == 0 ? 'Simulate' : 'Simulate ($active active)',
            onPressed: () => openSimulation(context, inspector),
            icon: Badge(
              isLabelVisible: active > 0,
              label: Text('$active'),
              child: const Icon(Icons.theater_comedy_outlined),
            ),
          );
        },
      );
}
