import 'package:flutter/material.dart';
import 'package:unistream/Services/Features/Lecture/Navigation_Lecture.dart';
import 'package:unistream/Views/Helpers/Theme.dart';

/// Tuile d'une source de lecture : numéro, site, pastille de langue,
/// domaine. Partagée par la feuille de lecture et l'écran de lecture
/// (« Autre source »).
class TuileSource extends StatelessWidget {
  final SourceLecture source;
  final String rang;
  final Color accent;
  final bool choisie;
  final bool derniere;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onCopier;
  final VoidCallback onNavigateur;

  const TuileSource({
    required this.source,
    required this.rang,
    required this.accent,
    required this.choisie,
    required this.derniere,
    required this.onTap,
    required this.onLongPress,
    required this.onCopier,
    required this.onNavigateur,
  });

  /// Couleur du numéro « 01 / 02 / 03 » : une teinte par rang.
  static Color couleurRang(BuildContext context, int i) {
    final cs = Theme.of(context).colorScheme;
    final sombre = Theme.of(context).brightness == Brightness.dark;
    final teintes = [
      cs.primary,
      cs.tertiary,
      sombre ? const Color(0xFF9ED5B5) : const Color(0xFF1F6B47),
    ];
    return teintes[i % teintes.length];
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      selected: choisie,
      label: '${source.site}, ${source.domaine}'
          '${source.secours.isEmpty ? '' : ', et ${source.secours.length} autre domaine'}',
      child: Material(
        color: choisie
            ? cs.primaryContainer.withValues(alpha: 0.45)
            : cs.surfaceContainerHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: choisie ? BorderSide(color: cs.primary, width: 2) : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 0, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(rang,
                        style: TextStyle(
                            fontFamily: policeTitres,
                            fontSize: 22,
                            height: 1.1,
                            fontWeight: FontWeight.w800,
                            color: accent)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(source.nomSite,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 15, fontWeight: FontWeight.w500)),
                          if (derniere) ...[
                            const SizedBox(height: 3),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 1),
                              decoration: BoxDecoration(
                                  color: cs.tertiaryContainer,
                                  borderRadius: BorderRadius.circular(8)),
                              child: Text('Dernière utilisée',
                                  style: TextStyle(
                                      fontFamily: policeTitres,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: cs.onTertiaryContainer)),
                            ),
                          ],
                        ],
                      ),
                    ),
                    SizedBox(
                      width: 36,
                      height: 36,
                      child: PopupMenuButton<String>(
                        tooltip: 'Autres actions pour ${source.site}',
                        padding: EdgeInsets.zero,
                        iconSize: 18,
                        icon: Icon(Icons.more_vert, color: cs.onSurfaceVariant),
                        onSelected: (choix) =>
                            choix == 'copier' ? onCopier() : onNavigateur(),
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'copier',
                            child: ListTile(
                                leading: Icon(Icons.copy_outlined),
                                title: Text('Copier le lien'),
                                contentPadding: EdgeInsets.zero),
                          ),
                          PopupMenuItem(
                            value: 'navigateur',
                            child: ListTile(
                                leading: Icon(Icons.open_in_new),
                                title: Text('Ouvrir dans le navigateur'),
                                contentPadding: EdgeInsets.zero),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Row(
                    children: [
                      // la langue a sa place : le nom tronqué ne la cache plus
                      if (source.langues.isNotEmpty) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                              border: Border.all(color: cs.outline),
                              borderRadius: BorderRadius.circular(6)),
                          child: Text(source.langues.join('/'),
                              style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: cs.onSurface)),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Expanded(
                        child: Text(
                            source.secours.isEmpty
                                ? source.domaine
                                : '${source.domaine} +${source.secours.length}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 11, color: cs.onSurfaceVariant)),
                      ),
                      if (choisie)
                        CircleAvatar(
                          radius: 11,
                          backgroundColor: cs.primary,
                          child: Icon(Icons.check, size: 14, color: cs.onPrimary),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
