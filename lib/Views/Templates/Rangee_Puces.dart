import 'package:flutter/material.dart';

/// Rangée de puces qui défile horizontalement, bord à bord ([marge]
/// incluse). Bibliothèque et écran d'ajout.
class RangeePuces extends StatelessWidget {
  final List<Widget> children;
  final double marge;
  const RangeePuces({super.key, required this.children, this.marge = 16});

  @override
  Widget build(BuildContext context) => SizedBox(
        // 48 : la zone tactile minimale d'une puce Material.
        height: 48,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.symmetric(horizontal: marge),
          itemCount: children.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (_, i) => Center(child: children[i]),
        ),
      );
}

/// Trait vertical entre deux groupes de puces.
class SeparateurPuces extends StatelessWidget {
  const SeparateurPuces({super.key});

  @override
  Widget build(BuildContext context) => Container(
        width: 1,
        height: 24,
        color: Theme.of(context).colorScheme.outlineVariant,
      );
}
