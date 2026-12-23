import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:unistream/Models/Ajout_Oeuvre.dart';
import 'package:unistream/Models/Recherche_Sites.dart';
import 'package:unistream/Services/Features/Recherche/Presentation_Recherche.dart';
import 'package:unistream/Views/Helpers/Theme.dart';
import 'package:unistream/Views/Templates/Image_Repli.dart';

/// Les blocs de la recherche sur les sites dans l'écran d'ajout (maquette « Chercher partout », écrans A à E).
/// Aucun état métier ici : tout vient de [EtatRecherche], les gestes remontent par les rappels.

/// « Trouvé » : menthe du logo en sombre, sa version foncée en clair.
({Color fond, Color texte}) couleursTrouve(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? (fond: const Color(0xFF16302A), texte: const Color(0xFF9FEBD3))
        : (fond: const Color(0xFFD5F3E9), texte: const Color(0xFF0F4D3B));

/// « Pas de réponse » : pêche du logo en sombre, sa version foncée en clair.
({Color fond, Color texte}) couleursMuet(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? (fond: const Color(0xFF35241F), texte: const Color(0xFFFFC2A6))
        : (fond: const Color(0xFFFFE4D8), texte: const Color(0xFF6B2E14));

/// Marque d'une version trouvée à l'instant : un point de l'accent, après le libellé de la puce
/// (canevas « Chercher partout », rangée F, variante A retenue le 20/12 ; un contour se confondait
/// avec le focus de la télécommande).
class PointNouveau extends StatelessWidget {
  const PointNouveau({super.key});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary, shape: BoxShape.circle),
        ),
      );
}

/// Écran B : la recherche en cours, un site par point, annulable.
class ProgressionSites extends StatelessWidget {
  final EtatRecherche etat;

  /// Le champ ne dit plus la même chose que la recherche affichée (écran E).
  final bool saisieModifiee;
  final VoidCallback onAnnuler;
  const ProgressionSites({super.key, required this.etat, required this.saisieModifiee, required this.onAnnuler});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 4, 6, 12),
      decoration: BoxDecoration(
        color: c.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.outlineVariant),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.language, size: 18, color: c.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(saisieModifiee ? 'La recherche continue…' : 'Recherche sur les sites…',
                style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
          ),
          TextButton(onPressed: onAnnuler, child: const Text('Annuler')),
        ]),
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              // aucun site annoncé encore : barre sans valeur, plutôt qu'un 0 % qui a l'air figé
              child: LinearProgressIndicator(minHeight: 3, value: etat.sites.isEmpty ? null : etat.avancement),
            ),
            const SizedBox(height: 10),
            Wrap(spacing: 16, runSpacing: 8, children: [for (final s in etat.sites) _site(context, s)]),
          ]),
        ),
      ]),
    );
  }

  Widget _site(BuildContext context, EtatSite s) {
    final c = Theme.of(context).colorScheme;
    final Widget marque = switch (s.statut) {
      StatutSite.enCours => const Padding(padding: EdgeInsets.all(2), child: CircularProgressIndicator(strokeWidth: 2)),
      StatutSite.trouve => _rond(couleursTrouve(context), Icons.check),
      StatutSite.rien => _rond((fond: c.surfaceContainerHighest, texte: c.onSurfaceVariant), Icons.remove),
      StatutSite.injoignable => _rond(couleursMuet(context), Icons.priority_high),
    };
    final n = PresentationRecherche.fichesDuSite(etat, s.idSite);
    final detail = switch (s.statut) {
      StatutSite.enCours => n == 0 ? '' : '$n',
      StatutSite.injoignable => 'pas de réponse',
      _ => '$n',
    };
    return Row(mainAxisSize: MainAxisSize.min, children: [
      SizedBox.square(dimension: 18, child: marque),
      const SizedBox(width: 6),
      Text(s.nom, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: c.onSurface)),
      if (detail.isNotEmpty) ...[
        const SizedBox(width: 6),
        Text(detail, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: c.onSurfaceVariant)),
      ],
    ]);
  }

  Widget _rond(({Color fond, Color texte}) couleurs, IconData icone) => DecoratedBox(
        decoration: BoxDecoration(color: couleurs.fond, shape: BoxShape.circle),
        child: Center(child: Icon(icone, size: 12, color: couleurs.texte)),
      );
}

/// Écran C : la recherche finie, en une ligne.
class ResumeSites extends StatelessWidget {
  final EtatRecherche etat;
  final DateTime? reessaiPossibleA;
  final VoidCallback onReessayer;

  /// Recherche annulée par l'utilisateur : la reprendre.
  final VoidCallback onRelancer;

  /// « • = version trouvée à l'instant », quand le point marque une version d'une carte de l'index.
  final bool legendePoint;

  /// Groupes de l'index : le résumé ne compte que ce qu'ils ne montraient pas.
  final List<GroupeOeuvre> index;
  const ResumeSites({
    super.key,
    required this.etat,
    required this.reessaiPossibleA,
    required this.onReessayer,
    required this.onRelancer,
    this.legendePoint = false,
    this.index = const [],
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final (fort, detail) = PresentationRecherche.resume(etat, index: index);
    final trouve = etat.fiches.isNotEmpty;
    final couleurs = trouve ? couleursTrouve(context) : (fond: c.surfaceContainer, texte: c.onSurfaceVariant);
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(color: couleurs.texte);
    final annulee = etat.raisonFin == 'annulee';
    return Semantics(
      liveRegion: true, // annoncé par le lecteur d'écran à la fin de la recherche
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
        decoration: BoxDecoration(color: couleurs.fond, borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          Icon(trouve ? Icons.check : Icons.language, size: 16, color: couleurs.texte),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text.rich(TextSpan(style: style, children: [
                TextSpan(text: fort, style: const TextStyle(fontWeight: FontWeight.w700)),
                TextSpan(text: detail),
              ])),
              if (legendePoint)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const PointNouveau(),
                    const SizedBox(width: 6),
                    Text('= version trouvée à l\'instant',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: c.onSurfaceVariant)),
                  ]),
                ),
            ]),
          ),
          if (annulee)
            TextButton(onPressed: onRelancer, child: const Text('Reprendre'))
          else if (etat.injoignables > 0)
            BoutonReessayer(
                libelle: 'Réessayer', possibleA: reessaiPossibleA, onPressed: onReessayer, discret: true),
        ]),
      ),
    );
  }
}

/// « Réessayer », grisé jusqu'à [possibleA] (chaque essai compte dans la limite horaire). Le bouton se
/// réveille seul : rien d'autre n'a de raison de redessiner l'écran à cet instant.
class BoutonReessayer extends StatefulWidget {
  final String libelle;
  final DateTime? possibleA;
  final VoidCallback onPressed;
  final bool discret;

  /// Sur TV : le bouton garde le focus même grisé (l'écran « Introuvable » le lui donne d'office, alors
  /// que le bouton attend encore ses 30 s). OK ne fait rien tant que le décompte n'est pas fini.
  final FocusNode? focusNode;
  const BoutonReessayer({
    super.key,
    required this.libelle,
    required this.possibleA,
    required this.onPressed,
    this.discret = false,
    this.focusNode,
  });

  @override
  State<BoutonReessayer> createState() => _BoutonReessayerState();
}

class _BoutonReessayerState extends State<BoutonReessayer> {
  Timer? _reveil;

  @override
  void initState() {
    super.initState();
    _armer();
  }

  @override
  void didUpdateWidget(BoutonReessayer ancien) {
    super.didUpdateWidget(ancien);
    if (ancien.possibleA != widget.possibleA) _armer();
  }

  @override
  void dispose() {
    _reveil?.cancel();
    super.dispose();
  }

  Duration get _reste => widget.possibleA?.difference(DateTime.now()) ?? Duration.zero;

  /// Une fois par seconde tant que c'est grisé : le bouton dit combien de temps attendre.
  void _armer() {
    _reveil?.cancel();
    if (_reste <= Duration.zero) return;
    _reveil = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_reste <= Duration.zero) t.cancel();
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = (_reste.inMilliseconds / 1000).ceil();
    final pret = s <= 0;
    final texte = Text(pret ? widget.libelle : '${widget.libelle} ($s s)');
    final action = pret ? widget.onPressed : null;
    final Widget bouton = widget.discret
        ? TextButton(onPressed: action, child: texte)
        : FilledButton(onPressed: action, child: texte);
    final noeud = widget.focusNode;
    if (noeud == null) return bouton;
    // Un bouton désactivé ne peut pas avoir le focus : c'est ce Focus qui le porte, le bouton n'en prend plus.
    return Focus(
      focusNode: noeud,
      onKeyEvent: (_, e) {
        if (e is! KeyDownEvent || !_touchesValider.contains(e.logicalKey)) return KeyEventResult.ignored;
        if (pret) widget.onPressed();
        return KeyEventResult.handled;
      },
      child: Builder(builder: (context) {
        final bool focus = Focus.of(context).hasFocus;
        return Container(
          foregroundDecoration: focus
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: Theme.of(context).colorScheme.primary, width: 3))
              : null,
          child: ExcludeFocus(child: bouton),
        );
      }),
    );
  }

  // pas « const » : LogicalKeyboardKey redéfinit ==, un ensemble constant le refuse
  static final Set<LogicalKeyboardKey> _touchesValider = {
    LogicalKeyboardKey.select,
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.numpadEnter,
    LogicalKeyboardKey.gameButtonA,
    LogicalKeyboardKey.space,
  };
}

/// Écran D : rien trouvé. Dire ce qui a été cherché, distinguer « rien » de « pas de réponse », et proposer
/// l'action utile : réessayer le site muet, ou chercher l'autre titre de l'œuvre.
class IntrouvableSites extends StatelessWidget {
  final EtatRecherche etat;

  /// L'index a tout de même des suggestions, affichées dessous.
  final bool suggestions;
  final DateTime? reessaiPossibleA;
  final VoidCallback onReessayer;
  final ValueChanged<String> onChercher;

  /// Pour donner le focus d'office (TV) : à « Réessayer », sinon à « Chercher « autre titre » ».
  final FocusNode? focusReessai;
  final FocusNode? focusAutreTitre;
  const IntrouvableSites({
    super.key,
    required this.etat,
    required this.suggestions,
    required this.reessaiPossibleA,
    required this.onReessayer,
    required this.onChercher,
    this.focusReessai,
    this.focusAutreTitre,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final oeuvre = etat.sansFiche.firstOrNull;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 8),
      ExcludeSemantics(
        child: Text('(・_・;)',
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: policeTitres, fontWeight: FontWeight.w800, fontSize: 28, color: c.primary)),
      ),
      const SizedBox(height: 8),
      Text('Introuvable pour l\'instant', textAlign: TextAlign.center, style: t.titleMedium),
      const SizedBox(height: 4),
      Text(
          suggestions
              ? 'Pas sur les sites interrogés. L\'index propose des titres proches, plus bas.'
              : 'Ni dans l\'index, ni sur les sites interrogés.',
          textAlign: TextAlign.center,
          style: t.bodyMedium?.copyWith(color: c.onSurfaceVariant)),
      const SizedBox(height: 18),
      for (final s in etat.sites) ...[_ligneSite(context, s), const SizedBox(height: 6)],
      if (etat.injoignables > 0) ...[
        const SizedBox(height: 10),
        BoutonReessayer(
            libelle: PresentationRecherche.libelleReessai(etat),
            possibleA: reessaiPossibleA,
            onPressed: onReessayer,
            focusNode: focusReessai),
      ],
      if (oeuvre != null) ...[const SizedBox(height: 14), _oeuvreConnue(context, oeuvre)],
    ]);
  }

  Widget _ligneSite(BuildContext context, EtatSite s) {
    final c = Theme.of(context).colorScheme;
    final muet = s.statut == StatutSite.injoignable;
    final couleurs = muet ? couleursMuet(context) : (fond: c.surfaceContainerHighest, texte: c.onSurfaceVariant);
    return Container(
      constraints: const BoxConstraints(minHeight: 40),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(color: c.surfaceContainer, borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        Expanded(child: Text(s.nom)),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(color: couleurs.fond, borderRadius: BorderRadius.circular(10)),
          child: Text(muet ? 'pas de réponse' : 'rien',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(color: couleurs.texte)),
        ),
      ]),
    );
  }

  Widget _oeuvreConnue(BuildContext context, OeuvreCatalogue o) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final autre = PresentationRecherche.titreAEssayer(o, etat.saisie);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: c.surfaceContainer, borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          AfficheOeuvre(url: o.affiche, titre: o.titre, largeur: 48, hauteur: 68),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(o.titre, style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text([libelleFamille(o.famille, o.nature), if (o.annee != null) '${o.annee}', 'existe bien'].join(' · '),
                  style: t.bodySmall?.copyWith(color: c.onSurfaceVariant)),
            ]),
          ),
        ]),
        if (autre != null) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            focusNode: focusAutreTitre,
            onPressed: () => onChercher(autre),
            icon: const Icon(Icons.search, size: 18),
            label: Text('Chercher « $autre »', overflow: TextOverflow.ellipsis),
          ),
        ],
      ]),
    );
  }
}

/// Affiche arrondie ; sans image (absente, ou refusée par le site), les premières lettres du titre.
/// Sans image (absente, ou refusée par le site puis sans affiche de secours) : les premières lettres du titre.
class AfficheOeuvre extends StatelessWidget {
  final String? url;
  final String? referer; // la fiche de la version qui fournit `url` : envoyé à l'affiche du site seulement
  final String? secours; // `affiche_secours` (TMDB, AniList…), essayée si `url` manque ou est refusée
  final String titre;
  final double largeur, hauteur;
  const AfficheOeuvre(
      {super.key, required this.url, this.referer, this.secours, required this.titre, this.largeur = 64, this.hauteur = 92});

  static String initiales(String titre) {
    final mots = titre.split(RegExp(r'[^\p{L}\p{N}]+', unicode: true)).where((m) => m.isNotEmpty).toList();
    if (mots.isEmpty) return '?';
    final lettres = mots.length == 1 ? mots.single.characters.take(2) : mots.take(2).map((m) => m.characters.first);
    return lettres.join().toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final initialesSurFond = ColoredBox(
      color: c.secondaryContainer,
      child: Center(
        child: Text(initiales(titre),
            style: TextStyle(
                fontFamily: policeTitres, fontWeight: FontWeight.w800, fontSize: 18, color: c.onSecondaryContainer)),
      ),
    );
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: largeur,
          height: hauteur,
          // trace [Affiche] et repli : `ImageRepli` (une adresse refusée n'est plus réessayée de la session)
          child: ImageRepli(
              adresseSite: url,
              adresseSecours: secours,
              enTetesSite: referer == null ? null : {'Referer': referer!},
              cacheWidth: ImageRepli.largeurPour(context, hauteur),
              repli: initialesSurFond,
              titre: titre),
        ),
      ),
    );
  }
}

/// En-tête repliable des œuvres trouvées sur les sites (choix B du 21/12) : elles restent devant l'index, mais
/// en un seul bloc qu'on ouvre ou ferme ; focalisable à la télécommande.
class EnTeteTrouvees extends StatelessWidget {
  final int nombre;
  final bool ouverte;
  final VoidCallback onBascule;
  const EnTeteTrouvees({super.key, required this.nombre, required this.ouverte, required this.onBascule});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final pluriel = nombre > 1 ? 's' : '';
    return Material(
      color: c.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onBascule,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(children: [
            Icon(Icons.travel_explore, size: 20, color: c.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text('$nombre œuvre$pluriel trouvée$pluriel sur les sites',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
            ),
            Text(ouverte ? 'Masquer' : 'Afficher',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(color: c.primary)),
            Icon(ouverte ? Icons.expand_less : Icons.expand_more, color: c.primary),
          ]),
        ),
      ),
    );
  }
}

/// Écran B : place d'une carte à venir, tant qu'aucune œuvre n'est arrivée.
class CarteAttendue extends StatelessWidget {
  const CarteAttendue({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    Widget bloc(double l, double h, double r) => Container(
        width: l,
        height: h,
        decoration: BoxDecoration(color: c.surfaceContainerHighest, borderRadius: BorderRadius.circular(r)));
    return ExcludeSemantics(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: c.surfaceContainer, borderRadius: BorderRadius.circular(20)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          bloc(64, 92, 12),
          const SizedBox(width: 14),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SizedBox(height: 6),
            bloc(150, 14, 7),
            const SizedBox(height: 10),
            bloc(100, 11, 6),
            const SizedBox(height: 16),
            bloc(120, 32, 16),
          ]),
        ]),
      ),
    );
  }
}
