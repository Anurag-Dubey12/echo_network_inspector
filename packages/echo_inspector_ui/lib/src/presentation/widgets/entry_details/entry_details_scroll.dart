import 'package:flutter/material.dart';

/// Provides a consistent scroll layout for the entry detail tabs.
class EntryDetailsScroll extends StatelessWidget {
  const EntryDetailsScroll({super.key, required this.children, this.payload});
  final List<Widget> children;
  final Widget? payload;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880),
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                sliver: SliverList(delegate: SliverChildListDelegate(children)),
              ),
              if (payload case final body?)
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: body,
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 64)),
            ],
          ),
        ),
      );
}
