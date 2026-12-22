import 'package:flutter/material.dart';
import 'package:unistream/Models/Ajout_Oeuvre.dart';
import 'package:unistream/Models/Assistant.dart';
import 'package:unistream/Services/Features/Assistant/Presentation_Assistant.dart';
import 'package:unistream/Services/Features/Assistant/Presentation_Tv.dart';
import 'package:unistream/ViewModels/ViewModel_Assistant.dart';
import 'package:unistream/Views/Templates/Image_Repli.dart';
import 'package:unistream/Views/Helpers/Theme.dart';
import 'package:unistream/Views/Templates/Carte_Focus.dart';
import 'package:unistream/Views/Templates/Icone_Assistant.dart';
import 'package:unistream/Views/Templates/Saisie_Tv.dart';

/// L'assistant sur TV (maquette « UniStream — Assistant IA », écrans 10 à 13).
///
/// Même ViewModel que sur téléphone ; seul l'affichage change :
/// - un seul échange à l'écran (le dernier, [PresentationTv.derniere]) ;
/// - premier contact en liste verticale : ↑ ↓ seulement ;
/// - réponse en deux colonnes : ce qu'on lit à gauche, ce qu'on choisit à droite ;
/// - en bas, toujours au même endroit : Écrire (ou Arrêter), les relances, l'aide OK / Retour.
///
/// Tout ce qui se choisit est une [CarteFocus] : un seul contour, le même partout.
class CorpsAssistantTv extends StatefulWidget {
  final ViewmodelAssistant vm;
  final TextEditingController saisie;

  /// Envoie une question toute prête ou une relance, sans clavier.
  final void Function(String question) poser;

  /// Envoie le texte de [saisie] (après le clavier).
  final VoidCallback envoyerSaisie;
  final VoidCallback arreter;
  final VoidCallback nouvelle;
  final VoidCallback reessayer;
  final Future<void> Function(VersionTrouvee? oeuvre, ActionProposee? action) ouvrir;

  const CorpsAssistantTv({
    super.key,
    required this.vm,
    required this.saisie,
    required this.poser,
    required this.envoyerSaisie,
    required this.arreter,
    required this.nouvelle,
    required this.reessayer,
    required this.ouvrir,
  });

  @override
  State<CorpsAssistantTv> createState() => _CorpsAssistantTvState();
}

class _CorpsAssistantTvState extends State<CorpsAssistantTv> {
  /// Bouton du bas (Écrire, ou Arrêter pendant la réponse) : le focus y va après chaque question,
  /// pour que l'on puisse arrêter tout de suite, puis remonter (↑) vers les cartes.
  final FocusNode _principal = FocusNode(debugLabel: 'assistant tv · bas');

  @override
  void dispose() {
    _principal.dispose();
    super.dispose();
  }

  void _poser(String question) {
    widget.poser(question);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _principal.context != null) _principal.requestFocus();
    });
  }

  Future<void> _ecrire() async {
    final bool valide = await ouvrirClavierTv(context,
        controleur: widget.saisie, titre: 'Ta demande', libelleValider: 'Envoyer');
    if (!valide || !mounted || widget.saisie.text.trim().isEmpty) return;
    widget.envoyerSaisie();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _principal.context != null) _principal.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.vm;
    final vue = PresentationTv.derniere(vm.echanges.value);
    return Column(children: [
      _entete(context, avecNouvelle: vue != null),
      Expanded(child: vue == null ? _premierContact(context) : _reponse(context, vue)),
      if (vue != null) _barreBas(context, vue) else _aide(context, const [('OK', 'Choisir'), ('Retour', 'Fermer')]),
    ]);
  }

  // ─── En-tête ───────────────────────────────────────────────────────────
  Widget _entete(BuildContext context, {required bool avecNouvelle}) {
    final c = Theme.of(context).colorScheme;
    return SizedBox(
      height: 64,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Row(children: [
          const IconeAssistant(taille: 28),
          const SizedBox(width: 10),
          Text('Assistant', style: TextStyle(fontFamily: policeTitres, fontWeight: FontWeight.w800, fontSize: 20, color: c.onSurface)),
          const SizedBox(width: 10),
          Semantics(
            label: 'Serveur prêt',
            child: Container(width: 8, height: 8, decoration: const BoxDecoration(color: perleMenthe, shape: BoxShape.circle)),
          ),
          const Spacer(),
          if (avecNouvelle)
            _Bouton(
              icone: Icons.add,
              libelle: 'Nouvelle question',
              compact: true,
              onTap: widget.nouvelle,
            ),
        ]),
      ),
    );
  }

  // ─── Premier contact (écran 10) ────────────────────────────────────────
  Widget _premierContact(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final preparee = widget.saisie.text.trim();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 56),
      child: Row(children: [
        SizedBox(
          width: 280,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const _Surtitre('BONSOIR (^_^)'),
            const SizedBox(height: 10),
            Text('On regarde quoi\u00A0?',
                style: TextStyle(fontFamily: policeTitres, fontWeight: FontWeight.w800, fontSize: 34, height: 1.2, color: c.onSurface)),
            const SizedBox(height: 10),
            Text('Choisis une question. Je propose, tu décides.',
                style: TextStyle(fontSize: 17, height: 1.5, color: c.onSurfaceVariant)),
          ]),
        ),
        const SizedBox(width: 56),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            clipBehavior: Clip.none,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
            // question préparée par l'écran d'où l'on vient (Détail…) : à compléter au clavier
            if (preparee.isNotEmpty)
              _LigneQuestion(rang: '', texte: preparee, autofocus: true, onTap: _ecrire, icone: Icons.edit_outlined),
            for (final (i, q) in PresentationTv.questions.indexed)
              _LigneQuestion(
                rang: PresentationTv.rang(i),
                texte: q,
                autofocus: preparee.isEmpty && i == 0,
                actif: widget.vm.peutEnvoyer,
                onTap: () => _poser(q),
              ),
            _LigneQuestion(rang: '', texte: 'Écrire ma question', icone: Icons.keyboard_outlined, pointilles: true, onTap: _ecrire),
          ]),
          ),
        ),
      ]),
    );
  }

  // ─── Réponse (écrans 11 et 13) ─────────────────────────────────────────
  Widget _reponse(BuildContext context, VueTv vue) {
    final c = Theme.of(context).colorScheme;
    final vm = widget.vm;
    final indispo = vm.indisponible.value;
    final segments = vm.echanges.value.last.reponse.segments;
    return Padding(
      padding: const EdgeInsets.fromLTRB(40, 8, 40, 0),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 320,
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Align(alignment: Alignment.centerRight, child: _Bulle(texte: vue.question, deMoi: true)),
              const SizedBox(height: 12),
              if (indispo != null)
                _Bulle(texte: '(>_<)  ${indispo.message}')
              else if (vue.texte.isNotEmpty || vue.enCours)
                _Bulle(texte: vue.texte, curseur: vue.enCours),
              if (vue.etatFin != null) ...[
                const SizedBox(height: 10),
                Text(vue.etatFin!, style: TextStyle(fontSize: 14, color: c.error)),
                if (!vue.enCours && vm.peutEnvoyer) ...[
                  const SizedBox(height: 8),
                  _Bouton(icone: Icons.refresh, libelle: 'Réessayer', onTap: widget.reessayer),
                ],
              ],
              if (!vue.enCours)
                for (final a in vue.actions) ...[
                  const SizedBox(height: 10),
                  _boutonAction(a, segments),
                ],
            ]),
          ),
        ),
        const SizedBox(width: 48),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // rien à proposer (réponse terminée sans carte) : pas de titre au-dessus du vide
            if (vue.oeuvres.isNotEmpty || vue.enCours) ...[
              const _Surtitre('PROPOSÉS'),
              const SizedBox(height: 16),
            ],
            if (vue.attente != null) ...[
              _LigneAttente(vue.attente!),
              const SizedBox(height: 16),
            ],
            SizedBox(
              height: 250,
              child: vue.oeuvres.isEmpty
                  ? (vue.enCours ? const _AffichesVides() : const SizedBox.shrink())
                  : ListView.separated(
                      scrollDirection: Axis.horizontal,
                      // de la place pour le contour et le grossissement de la carte au focus
                      padding: const EdgeInsets.all(8),
                      clipBehavior: Clip.none,
                      itemCount: vue.oeuvres.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 16),
                      itemBuilder: (context, i) => _AfficheTv(
                        oeuvre: vue.oeuvres[i],
                        possedee: vm.possedee(vue.oeuvres[i]),
                        onTap: () => widget.ouvrir(vue.oeuvres[i], null),
                      ),
                    ),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _boutonAction(ActionProposee a, List<Segment> segments) {
    final vm = widget.vm;
    final oeuvre = PresentationAssistant.oeuvreDe(a, segments);
    final possedee = oeuvre != null && vm.possedee(oeuvre);
    final libelle = PresentationAssistant.libelle(a, oeuvre, possedee: possedee);
    final regarder = a.type == TypeAction.regarder;
    return _Bouton(
      icone: regarder ? Icons.play_arrow_rounded : (a.type == TypeAction.ajouter && !possedee ? Icons.add : null),
      libelle: libelle,
      plein: regarder,
      onTap: () => widget.ouvrir(oeuvre, a),
    );
  }

  // ─── Barre du bas ──────────────────────────────────────────────────────
  Widget _barreBas(BuildContext context, VueTv vue) {
    final c = Theme.of(context).colorScheme;
    final vm = widget.vm;
    final pause = vm.enPauseJusqua.value;
    final libre = vm.peutEnvoyer;
    return SizedBox(
      height: 76,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Row(children: [
          if (vue.enCours)
            _Bouton(focusNode: _principal, icone: Icons.stop_rounded, libelle: 'Arrêter', onTap: widget.arreter)
          else ...[
            _Bouton(
                focusNode: _principal,
                icone: Icons.keyboard_outlined,
                libelle: 'Écrire',
                pointilles: true,
                actif: libre,
                onTap: _ecrire),
            for (final (libelle, question) in PresentationTv.relances) ...[
              const SizedBox(width: 10),
              _Bouton(diese: true, libelle: libelle, actif: libre, onTap: () => _poser(question)),
            ],
            if (pause != null && !libre) ...[
              const SizedBox(width: 16),
              Flexible(
                child: Text('Limite atteinte · réessaie à ${PresentationAssistant.heure(pause)}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: c.error)),
              ),
            ],
          ],
          const Spacer(),
          _touches(context, vue.enCours ? const [('OK', 'Arrêter'), ('Retour', 'Fermer')] : const [('OK', 'Choisir'), ('Retour', 'Fermer')]),
        ]),
      ),
    );
  }

  Widget _aide(BuildContext context, List<(String, String)> items) => SizedBox(
        height: 56,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 56),
          child: Align(alignment: Alignment.centerLeft, child: _touches(context, items)),
        ),
      );

  Widget _touches(BuildContext context, List<(String, String)> items) {
    final c = Theme.of(context).colorScheme;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (final (i, (touche, action)) in items.indexed) ...[
        if (i > 0) const SizedBox(width: 20),
        Container(
          height: 24,
          padding: const EdgeInsets.symmetric(horizontal: 9),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: c.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)),
          child: Text(touche, style: TextStyle(fontFamily: policeTitres, fontWeight: FontWeight.w800, fontSize: 12, color: c.onSurface)),
        ),
        const SizedBox(width: 8),
        Text(action, style: TextStyle(fontSize: 14, color: c.onSurfaceVariant)),
      ],
    ]);
  }
}

// ─── Petits éléments ─────────────────────────────────────────────────────

/// Surtitre en capitales espacées, comme « REPRENDRE » sur l'Accueil.
class _Surtitre extends StatelessWidget {
  final String texte;
  const _Surtitre(this.texte);

  @override
  Widget build(BuildContext context) => Text(texte,
      style: TextStyle(
          fontFamily: policeTitres,
          fontWeight: FontWeight.w800,
          fontSize: 13,
          letterSpacing: 1.5,
          color: Theme.of(context).colorScheme.primary));
}

/// Une ligne de la liste du premier contact : numéro « 01 » puis la question.
class _LigneQuestion extends StatelessWidget {
  final String rang;
  final String texte;
  final IconData? icone;
  final bool autofocus;
  final bool actif;
  final bool pointilles;
  final VoidCallback onTap;

  const _LigneQuestion({
    required this.rang,
    required this.texte,
    required this.onTap,
    this.icone,
    this.autofocus = false,
    this.actif = true,
    this.pointilles = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    const rayon = BorderRadius.all(Radius.circular(30));
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: CarteFocus(
        rayon: rayon,
        grossissement: 1.02,
        autofocus: autofocus,
        onTap: actif ? onTap : () {},
        child: Container(
          height: 60,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            color: pointilles ? null : c.surfaceContainerHigh,
            borderRadius: rayon,
            border: pointilles ? Border.all(color: c.outlineVariant, width: 1.5) : null,
          ),
          child: Row(children: [
            if (icone != null)
              Icon(icone, size: 22, color: c.primary)
            else
              Text(rang, style: TextStyle(fontFamily: policeTitres, fontWeight: FontWeight.w800, fontSize: 20, color: c.primary)),
            const SizedBox(width: 16),
            Expanded(
              child: Text(texte,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 18, color: actif ? c.onSurface : c.onSurface.withValues(alpha: 0.4))),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Bouton en capsule, au focus par [CarteFocus] comme tout le reste sur TV.
class _Bouton extends StatelessWidget {
  final String libelle;
  final IconData? icone;
  final bool plein;
  final bool pointilles;
  final bool diese;
  final bool compact;
  final bool actif;
  final FocusNode? focusNode;
  final VoidCallback onTap;

  const _Bouton({
    required this.libelle,
    required this.onTap,
    this.icone,
    this.plein = false,
    this.pointilles = false,
    this.diese = false,
    this.compact = false,
    this.actif = true,
    this.focusNode,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final double h = compact ? 44 : 52;
    final rayon = BorderRadius.all(Radius.circular(h / 2));
    final Color texte = !actif
        ? c.onSurface.withValues(alpha: 0.4)
        : plein
            ? c.onPrimary
            : c.onSurface;
    final contenu = Container(
      height: h,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: plein ? c.primary : (pointilles ? null : c.surfaceContainerHigh),
        borderRadius: rayon,
        border: pointilles ? Border.all(color: c.outlineVariant, width: 1.5) : null,
      ),
      // Dans une colonne étroite (actions, 280 de large), un libellé long se
      // coupe avec « … » ; dans une Row (barre du bas, en-tête), la largeur
      // reçue est infinie et un Flexible y serait une erreur : le texte garde
      // alors sa taille naturelle.
      child: LayoutBuilder(builder: (context, contraintes) {
        final etiquette = Text(libelle,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: compact ? 15 : 16, fontWeight: plein ? FontWeight.w700 : FontWeight.w500, color: texte));
        return Row(mainAxisSize: MainAxisSize.min, children: [
          if (icone != null) ...[
            Icon(icone, size: 20, color: plein ? c.onPrimary : c.primary),
            const SizedBox(width: 10),
          ],
          if (diese)
            Text('#', style: TextStyle(fontFamily: policeTitres, fontWeight: FontWeight.w800, fontSize: 16, color: c.primary)),
          if (contraintes.hasBoundedWidth) Flexible(child: etiquette) else etiquette,
        ]);
      }),
    );
    return CarteFocus(
        rayon: rayon, grossissement: 1.04, focusNode: focusNode, onTap: actif ? onTap : () {}, child: contenu);
  }
}

/// Une bulle de discussion avec sa pointe : la question à droite (indigo), la réponse à gauche.
class _Bulle extends StatelessWidget {
  final String texte;
  final bool deMoi;
  final bool curseur;
  const _Bulle({required this.texte, this.deMoi = false, this.curseur = false});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    const r = Radius.circular(20);
    const pointe = Radius.circular(4);
    final Color fond = deMoi ? c.primaryContainer : c.surfaceContainerHigh;
    final Color ecrit = deMoi ? c.onPrimaryContainer : c.onSurface;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: deMoi ? 280 : 320),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        decoration: BoxDecoration(
          color: fond,
          borderRadius: BorderRadius.only(
              topLeft: r, topRight: r, bottomLeft: deMoi ? r : pointe, bottomRight: deMoi ? pointe : r),
        ),
        child: Text.rich(
          TextSpan(text: texte, children: [
            if (curseur) TextSpan(text: '▏', style: TextStyle(color: c.primary)),
          ]),
          style: TextStyle(fontSize: 17, height: 1.5, color: ecrit),
        ),
      ),
    );
  }
}

class _LigneAttente extends StatelessWidget {
  final String texte;
  const _LigneAttente(this.texte);

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(color: c.surfaceContainerHigh, borderRadius: BorderRadius.circular(16)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2, color: c.primary)),
        const SizedBox(width: 10),
        Text(texte, style: TextStyle(fontSize: 15, color: c.onSurfaceVariant)),
      ]),
    );
  }
}

/// Emplacements des affiches pendant que la réponse s'écrit.
class _AffichesVides extends StatelessWidget {
  const _AffichesVides();

  @override
  Widget build(BuildContext context) {
    final fond = Theme.of(context).colorScheme.surfaceContainerHigh;
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(children: [
          for (int i = 0; i < 4; i++) ...[
            if (i > 0) const SizedBox(width: 16),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(width: 116, height: 174, decoration: BoxDecoration(color: fond, borderRadius: BorderRadius.circular(14))),
              const SizedBox(height: 10),
              Container(width: 80, height: 14, decoration: BoxDecoration(color: fond, borderRadius: BorderRadius.circular(7))),
            ]),
          ],
        ]),
      ),
    );
  }
}

/// Une affiche proposée : titre et une ligne d'infos ; « Chez toi » si elle est dans la bibliothèque.
class _AfficheTv extends StatelessWidget {
  final VersionTrouvee oeuvre;
  final bool possedee;
  final VoidCallback onTap;
  const _AfficheTv({required this.oeuvre, required this.possedee, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final o = oeuvre;
    final repli = Container(
      color: c.surfaceContainerHighest,
      alignment: Alignment.bottomCenter,
      padding: const EdgeInsets.all(10),
      child: Text(o.titreOeuvre,
          textAlign: TextAlign.center,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontFamily: policeTitres, fontWeight: FontWeight.w800, color: c.onSurfaceVariant)),
    );
    final infos = [libelleFamille(o.famille, o.nature), ...o.langues.map((l) => l.toUpperCase())].join(' · ');
    return SizedBox(
      width: 116,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CarteFocus(
          rayon: const BorderRadius.all(Radius.circular(14)),
          onTap: onTap,
          child: SizedBox(
            width: 116,
            height: 174,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Stack(fit: StackFit.expand, children: [
                // même Referer que le téléchargement des affiches pour celle du site ; puis l'affiche TMDB de secours
                ImageRepli(
                    adresseSite: o.urlPoster,
                    adresseSecours: o.afficheSecours,
                    enTetesSite: {'Referer': o.urlFiche},
                    cacheWidth: 232,
                    titre: o.titreOeuvre,
                    repli: repli),
                if (possedee)
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(10)),
                      child: const Text('Chez toi',
                          style: TextStyle(fontFamily: policeTitres, fontWeight: FontWeight.w800, fontSize: 11, color: perleMenthe)),
                    ),
                  ),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(o.titreOeuvre, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
        const SizedBox(height: 2),
        Text(infos, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: c.onSurfaceVariant)),
      ]),
    );
  }
}
