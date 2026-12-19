import 'package:flutter/material.dart';

/// Rangée de puces qui défile horizontalement, bord à bord (marges de 16
/// incluses). Bibliothèque et écran d'ajout.
class RangeePuces extends StatelessWidget {
  final List<Widget> children;
  const RangeePuces({super.key, required this.children});

  @override
  Widget build(BuildContext context) => SizedBox(
        // 48 : la zone tactile minimale d'une puce Material.
        height: 48,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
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
