import 'dart:async';

import 'package:flutter/material.dart';
import 'package:unistream/Models/Ajout_Oeuvre.dart';
import 'package:unistream/Models/Assistant.dart';
import 'package:unistream/Services/Features/Assistant/Lecteur_Vocal.dart';
import 'package:unistream/Services/Features/Assistant/Narration.dart';
import 'package:unistream/Services/Features/Assistant/Presentation_Assistant.dart';
import 'package:unistream/Services/Features/Assistant/Source_Assistant.dart';
import 'package:unistream/Services/Features/Plateforme/Capacites_Plateforme.dart';
import 'package:unistream/ViewModels/ViewModel_Assistant.dart';
import 'package:unistream/Views/Templates/Image_Repli.dart';
import 'package:unistream/Views/Helpers/Mise_En_Page.dart';
import 'package:unistream/Views/Helpers/Theme.dart';
import 'package:unistream/Views/Templates/Icone_Assistant.dart';
import 'package:unistream/Views/Templates/Saisie_Tv.dart';
import 'package:unistream/Views/View_Ajout_Oeuvre.dart';
import 'package:unistream/Views/View_Assistant_Tv.dart';
import 'package:unistream/Views/View_Detail.dart';
import 'package:unistream/Views/View_Ecoute.dart';

/// Écran de l'assistant (maquette « UniStream — Assistant IA », écrans 1, 2 et 4).
/// Toute la logique est dans ViewmodelAssistant ; ici, l'affichage et le lien entre les boutons
/// proposés et les écrans existants (Détail, ajout).
class ViewAssistant extends StatefulWidget {
  /// Question préparée par l'écran d'où l'on vient (Détail, recherche) : écrite dans le champ, PAS
  /// envoyée. L'utilisateur garde la main, et une erreur de toucher ne coûte pas une question.
  final String? questionPreparee;
  /// Ouvre l'écoute dès l'arrivée (« Parler » de la tuile, raccourci de l'icône de l'appli).
  final bool ecouter;
  const ViewAssistant({super.key, this.questionPreparee, this.ecouter = false});

  @override
  State<ViewAssistant> createState() => ViewAssistantState();
}

class ViewAssistantState extends State<ViewAssistant> {
  Future<ViewmodelAssistant>? _viewmodel;
  ViewmodelAssistant? _vm;
  // curseur en fin de question préparée : on la complète sans avoir à toucher le champ
  late final TextEditingController _saisie = TextEditingController.fromValue(TextEditingValue(
    text: widget.questionPreparee ?? '',
    selection: TextSelection.collapsed(offset: (widget.questionPreparee ?? '').length),
  ));
  final ScrollController _defilement = ScrollController();

  // Voix en sortie : la réponse en cours est lue au fil de son arrivée quand [_lireEnCours].
  final LecteurVocal _lecteur = LecteurVocal();
  late final NarrateurReponse _narrateur = NarrateurReponse(_lecteur.dire);
  bool _lireEnCours = false;

  static const _suggestions = [
    'Un anime court pour ce soir',
    'Quoi de neuf cette semaine ?',
    'Un drama dans le genre de ceux que j\'ai',
    'Où regarder la suite de ma dernière série ?',
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // la plateforme dépend de la largeur : lue ici, une seule fois
    _viewmodel ??= ViewmodelAssistant.create(plateforme: _plateforme(MediaQuery.sizeOf(context).width))
      ..then((vm) {
        _vm = vm;
        vm.echanges.addListener(_suivreLeBas);
        vm.echanges.addListener(() => _narrer(vm));
        if (widget.ecouter && CapacitesPlateforme.voixEntree && mounted) _parler(vm);
      });
  }

  static String _plateforme(double largeur) {
    if (CapacitesPlateforme.tv) return 'tv'; // le serveur y fait des réponses plus courtes
    if (CapacitesPlateforme.bureau) return 'pc';
    return largeur >= MiseEnPage.moyenne ? 'tablette' : 'telephone';
  }

  @override
  void dispose() {
    _lecteur.dispose();
    _vm?.dispose();
    _saisie.dispose();
    _defilement.dispose();
    super.dispose();
  }

  /// La conversation suit la réponse qui s'écrit, sauf si l'utilisateur est remonté lire plus haut.
  void _suivreLeBas() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_defilement.hasClients) return;
      final p = _defilement.position;
      if (p.maxScrollExtent - p.pixels < 160) {
        _defilement.animateTo(p.maxScrollExtent, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
      }
    });
  }

  /// Question à la voix : l'écran d'écoute rend le texte relu, envoyé comme dicté.
  Future<void> _parler(ViewmodelAssistant vm) async {
    if (!vm.peutEnvoyer) return;
    await _lecteur.arreter(); // on ne parle pas en même temps que l'assistant
    if (!mounted) return;
    final texte = await ViewEcoute.ouvrir(context);
    if (texte == null || !mounted) return;
    _preparerLecture(SaisieAssistant.voix);
    await vm.envoyer(texte, saisie: SaisieAssistant.voix);
  }

  void _envoyer(ViewmodelAssistant vm) {
    final q = _saisie.text.trim();
    if (q.isEmpty || !vm.peutEnvoyer) return;
    _saisie.clear();
    _preparerLecture(SaisieAssistant.texte);
    vm.envoyer(q);
  }

  /// Nouvelle question : la voix se tait, et la réponse qui vient sera lue ou non selon le réglage.
  void _preparerLecture(SaisieAssistant saisie) {
    unawaited(_lecteur.arreter());
    _narrateur.reinitialiser();
    _lireEnCours = CapacitesPlateforme.voixSortie && Narration.doitLire(ReglageLecture.mode.value, saisie);
  }

  void _narrer(ViewmodelAssistant vm) {
    if (!_lireEnCours || vm.echanges.value.isEmpty) return;
    _narrateur.suivre(vm.echanges.value.last.reponse);
  }

  Future<void> _reessayer(ViewmodelAssistant vm) async {
    final dernier = vm.echanges.value.lastOrNull;
    if (dernier != null) _preparerLecture(dernier.saisie);
    await vm.reessayer();
  }

  void _arreter(ViewmodelAssistant vm) {
    vm.annuler();
    unawaited(_lecteur.arreter());
  }

  /// Bouton haut-parleur : relit toute la réponse (ou coupe la voix si elle parle).
  void _relire(ReponseAssistant r) {
    if (_lecteur.parle.value) {
      unawaited(_lecteur.arreter());
      return;
    }
    _lireEnCours = false; // la réponse en cours n'enchaîne pas derrière
    NarrateurReponse.phrasesDe(r).forEach(_lecteur.dire);
  }

  @override
  Widget build(BuildContext context) {
    if (CapacitesPlateforme.tv) return _buildTv(context);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(children: [
          _Pastille(taille: 36, icone: 22),
          const SizedBox(width: 10),
          const Text('Assistant'),
          if (ConfigAssistant.fauxFlux) ...[
            const SizedBox(width: 8),
            Tooltip(
              message: 'Réponses jouées sur le téléphone (ASSISTANT_SOURCE = faux)',
              child: Chip(label: const Text('démo'), visualDensity: VisualDensity.compact),
            ),
          ],
        ]),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_note),
            tooltip: 'Nouvelle conversation',
            onPressed: () {
              unawaited(_lecteur.arreter());
              _vm?.nouvelleConversation();
            },
          ),
        ],
      ),
      body: FutureBuilder<ViewmodelAssistant>(
        future: _viewmodel,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError || snapshot.data == null) {
            return Center(child: Text('Impossible d\'ouvrir l\'assistant : ${snapshot.error}'));
          }
          final vm = snapshot.data!;
          return ListenableBuilder(
            listenable: Listenable.merge([vm.echanges, vm.enCours, vm.indisponible, vm.enPauseJusqua, vm.bibliotheque]),
            builder: (context, _) => Column(children: [
              Expanded(child: vm.echanges.value.isEmpty ? _premierContact(context) : _conversation(context, vm)),
              _barreSaisie(context, vm),
            ]),
          );
        },
      ),
    );
  }

  /// TV (maquette, écrans 10 à 13) : même ViewModel, autre affichage.
  Widget _buildTv(BuildContext context) {
    return Scaffold(
      body: FutureBuilder<ViewmodelAssistant>(
        future: _viewmodel,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError || snapshot.data == null) {
            return Center(child: Text('Impossible d\'ouvrir l\'assistant : ${snapshot.error}'));
          }
          final vm = snapshot.data!;
          return ListenableBuilder(
            listenable: Listenable.merge([vm.echanges, vm.enCours, vm.indisponible, vm.enPauseJusqua, vm.bibliotheque]),
            builder: (context, _) => CorpsAssistantTv(
              vm: vm,
              saisie: _saisie,
              poser: (q) {
                if (!vm.peutEnvoyer) return;
                _preparerLecture(SaisieAssistant.texte);
                vm.envoyer(q);
              },
              envoyerSaisie: () => _envoyer(vm),
              arreter: () => _arreter(vm),
              nouvelle: () {
                unawaited(_lecteur.arreter());
                vm.nouvelleConversation();
              },
              reessayer: () => _reessayer(vm),
              ouvrir: (o, a) => _ouvrirOeuvre(context, vm, o, a),
            ),
          );
        },
      ),
    );
  }

  // ─── Premier contact (maquette, écran 2) ──────────────────────────────
  Widget _premierContact(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _Pastille(taille: 72, icone: 44),
            const SizedBox(height: 14),
            Text('On regarde quoi ?', style: t.headlineSmall, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(
              'Je connais ta bibliothèque et les catalogues des sites. Je te propose, tu décides : '
              'rien n\'est ajouté sans toi.',
              style: t.bodyMedium?.copyWith(color: c.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 22),
            for (final (i, s) in _suggestions.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Material(
                  color: c.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    // prépare la question sans l'envoyer
                    onTap: () => setState(() => _saisie.text = s),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 52),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        child: Row(children: [
                          Container(
                            width: 30,
                            height: 30,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                                color: c.secondaryContainer, borderRadius: BorderRadius.circular(10)),
                            child: Text('${i + 1}',
                                style: TextStyle(
                                    fontFamily: policeTitres,
                                    fontWeight: FontWeight.w800,
                                    color: c.onSecondaryContainer)),
                          ),
                          const SizedBox(width: 12),
                          Expanded(child: Text(s)),
                          Icon(Icons.chevron_right, color: c.onSurfaceVariant),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }

  // ─── Conversation (maquette, écran 1) ─────────────────────────────────
  Widget _conversation(BuildContext context, ViewmodelAssistant vm) {
    final echanges = vm.echanges.value;
    final indispo = vm.indisponible.value;
    return ListView(
      controller: _defilement,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        for (final (i, e) in echanges.indexed) ...[
          _bulleQuestion(context, e),
          const SizedBox(height: 12),
          _reponse(context, vm, e.reponse, derniere: i == echanges.length - 1),
          const SizedBox(height: 20),
        ],
        if (indispo != null) _panneauIndisponible(context, vm, indispo),
      ],
    );
  }

  Widget _bulleQuestion(BuildContext context, EchangeAssistant e) {
    final c = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 300),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: c.primaryContainer,
            borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(18), topRight: Radius.circular(18),
                bottomLeft: Radius.circular(18), bottomRight: Radius.circular(4)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (e.saisie == SaisieAssistant.voix) ...[
              Icon(Icons.mic_none, size: 16, color: c.onPrimaryContainer, semanticLabel: 'Dicté à la voix'),
              const SizedBox(width: 6),
            ],
            Flexible(child: Text(e.question, style: TextStyle(color: c.onPrimaryContainer, fontSize: 15))),
          ]),
        ),
      ),
    );
  }

  Widget _reponse(BuildContext context, ViewmodelAssistant vm, ReponseAssistant r, {required bool derniere}) {
    final c = Theme.of(context).colorScheme;
    final blocs = PresentationAssistant.blocs(r.segments);
    final etat = PresentationAssistant.etatFin(r);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (blocs.isEmpty && !r.terminee) _ligneAttente(context, 'Je réfléchis…'),
      for (final b in blocs)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: switch (b) {
            BlocSegment(segment: SegmentEtape(:final libelle)) => _ligneAttente(context, libelle),
            BlocSegment(segment: SegmentTexte(:final texte)) =>
              SelectableText(PresentationAssistant.nettoyer(texte), style: const TextStyle(fontSize: 15, height: 1.5)),
            BlocSegment(segment: SegmentOeuvres(:final oeuvres)) => _cartes(context, vm, oeuvres),
            BlocActions(:final actions) => Wrap(spacing: 8, runSpacing: 8, children: [
                for (final a in actions) _boutonAction(context, vm, a, r.segments),
              ]),
            BlocSegment(segment: SegmentAction()) => const SizedBox.shrink(), // regroupées dans BlocActions
          },
        ),
      if (etat != null)
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              border: Border.all(color: c.error.withValues(alpha: 0.5)),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(etat, style: TextStyle(fontSize: 12, color: c.error)),
          ),
          if (derniere && !vm.enCours.value && vm.peutEnvoyer)
            TextButton(onPressed: () => _reessayer(vm), child: const Text('Réessayer')),
        ]),
      if (CapacitesPlateforme.voixSortie && r.terminee && Narration.texteALire(r).isNotEmpty)
        ValueListenableBuilder<bool>(
          valueListenable: _lecteur.parle,
          builder: (context, parle, _) => IconButton(
            visualDensity: VisualDensity.compact,
            icon: Icon(parle ? Icons.stop_circle_outlined : Icons.volume_up_outlined, size: 20),
            tooltip: parle ? 'Couper la voix' : 'Lire la réponse',
            onPressed: () => _relire(r),
          ),
        ),
    ]);
  }

  Widget _ligneAttente(BuildContext context, String texte) {
    final c = Theme.of(context).colorScheme;
    return Row(children: [
      SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2, color: c.primary)),
      const SizedBox(width: 10),
      Expanded(child: Text(texte, style: TextStyle(fontSize: 13, color: c.onSurfaceVariant))),
    ]);
  }

  // ─── Cartes et boutons ────────────────────────────────────────────────
  Widget _cartes(BuildContext context, ViewmodelAssistant vm, List<VersionTrouvee> oeuvres) => SizedBox(
        height: 290,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: oeuvres.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (context, i) => _carte(context, vm, oeuvres[i]),
        ),
      );

  Widget _carte(BuildContext context, ViewmodelAssistant vm, VersionTrouvee o) {
    final c = Theme.of(context).colorScheme;
    final possedee = vm.possedee(o);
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
    return SizedBox(
      width: 150,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _ouvrirOeuvre(context, vm, o, null),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 150,
            height: 225,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              boxShadow: [BoxShadow(color: c.primary.withValues(alpha: 0.18), blurRadius: 18, offset: const Offset(0, 8))],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Stack(fit: StackFit.expand, children: [
                // même Referer que le téléchargement des affiches pour celle du site ; puis l'affiche TMDB de secours
                ImageRepli(
                    adresseSite: o.urlPoster,
                    adresseSecours: o.afficheSecours,
                    enTetesSite: {'Referer': o.urlFiche},
                    cacheWidth: 450,
                    titre: o.titreOeuvre,
                    repli: repli),
                if (possedee)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(8)),
                      child: Text('Dans ta biblio',
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: c.tertiary)),
                    ),
                  ),
              ]),
            ),
          ),
          const SizedBox(height: 8),
          Text(o.titreOeuvre, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w500)),
          const SizedBox(height: 3),
          Row(children: [
            Flexible(
              child: Text(libelleFamille(o.famille, o.nature),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: c.onSurfaceVariant)),
            ),
            for (final l in o.langues) ...[
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(border: Border.all(color: c.outline), borderRadius: BorderRadius.circular(6)),
                child: Text(l.toUpperCase(), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
              ),
            ],
          ]),
        ]),
      ),
    );
  }

  Widget _boutonAction(BuildContext context, ViewmodelAssistant vm, ActionProposee a, List<Segment> segments) {
    final oeuvre = PresentationAssistant.oeuvreDe(a, segments);
    final possedee = oeuvre != null && vm.possedee(oeuvre);
    final libelle = PresentationAssistant.libelle(a, oeuvre, possedee: possedee);
    void agir() => _ouvrirOeuvre(context, vm, oeuvre, a);
    return switch (a.type) {
      TypeAction.regarder => FilledButton.icon(onPressed: agir, icon: const Icon(Icons.play_arrow), label: Text(libelle)),
      TypeAction.ajouter when !possedee =>
        OutlinedButton.icon(onPressed: agir, icon: const Icon(Icons.add), label: Text(libelle)),
      _ => OutlinedButton(onPressed: agir, child: Text(libelle)),
    };
  }

  /// Le LLM propose, l'interface décide : chaque bouton ouvre un écran EXISTANT, où l'utilisateur confirme.
  /// - œuvre de la bibliothèque → son Détail (« Reprendre » y présélectionne l'épisode suivant) ;
  /// - sinon → l'ajout, avec la recherche déjà lancée.
  Future<void> _ouvrirOeuvre(BuildContext context, ViewmodelAssistant vm, VersionTrouvee? o, ActionProposee? a) async {
    final navigateur = Navigator.of(context);
    final locale = await vm.oeuvreLocale(o, a?.cle ?? o!.cle);
    if (!mounted) return;
    if (locale != null) {
      await navigateur.push(MaterialPageRoute(builder: (_) => ViewDetail(oeuvre: locale)));
    } else {
      await navigateur.push(MaterialPageRoute(builder: (_) => ViewAjoutOeuvre(rechercheInitiale: o?.titreOeuvre)));
      await vm.rechargerBibliotheque();
    }
  }

  // ─── Pannes et limites (maquette, écran 4) ────────────────────────────
  Widget _panneauIndisponible(BuildContext context, ViewmodelAssistant vm, Indisponibilite i) {
    final c = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: c.surfaceContainerHigh, borderRadius: BorderRadius.circular(16)),
      child: Column(children: [
        Text('(>_<)', style: TextStyle(fontFamily: policeTitres, fontWeight: FontWeight.w800, fontSize: 22, color: c.primary)),
        const SizedBox(height: 8),
        const Text('L\'assistant ne répond pas', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
        const SizedBox(height: 6),
        Text(i.message, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: c.onSurfaceVariant)),
      ]),
    );
  }

  Widget _barreSaisie(BuildContext context, ViewmodelAssistant vm) {
    final c = Theme.of(context).colorScheme;
    final pause = vm.enPauseJusqua.value;
    final enCours = vm.enCours.value;
    final libre = vm.peutEnvoyer;
    return SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(border: Border(top: BorderSide(color: c.outlineVariant))),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (pause != null && !libre && !enCours)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: c.errorContainer, borderRadius: BorderRadius.circular(12)),
              child: Row(children: [
                Icon(Icons.schedule, size: 18, color: c.onErrorContainer),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('Limite de questions atteinte. Réessaie à ${PresentationAssistant.heure(pause)}.',
                      style: TextStyle(fontSize: 13, color: c.onErrorContainer)),
                ),
              ]),
            ),
          Row(children: [
            Expanded(
              // TV : clavier de l'appli (le clavier du système n'y est pas
              // navigable à la télécommande).
              child: SaisieTv(
                controleur: _saisie,
                titre: 'Ta demande',
                libelleValider: 'Envoyer',
                actif: libre,
                autofocus: widget.questionPreparee != null,
                rayon: BorderRadius.circular(24),
                onValider: (_) => _envoyer(vm),
                champ: TextField(
                controller: _saisie,
                autofocus: widget.questionPreparee != null,
                enabled: libre || enCours,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _envoyer(vm),
                decoration: InputDecoration(
                  hintText: pause != null && !libre
                      ? 'En pause jusqu\'à ${PresentationAssistant.heure(pause)}'
                      : 'Demande un anime, un drama…',
                  filled: true,
                  fillColor: c.surfaceContainerHigh,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                ),
              ),
              ),
            ),
            if (CapacitesPlateforme.voixEntree && !enCours) ...[
              const SizedBox(width: 8),
              IconButton.filledTonal(
                  onPressed: libre ? () => _parler(vm) : null, icon: const Icon(Icons.mic_none), tooltip: 'Parler'),
            ],
            const SizedBox(width: 8),
            enCours
                ? IconButton.filledTonal(
                    onPressed: () => _arreter(vm), icon: const Icon(Icons.stop_rounded), tooltip: 'Arrêter la réponse')
                : IconButton.filled(
                    onPressed: libre ? () => _envoyer(vm) : null,
                    icon: const Icon(Icons.arrow_upward_rounded),
                    tooltip: 'Envoyer'),
          ]),
        ]),
      ),
    );
  }
}

/// L'icône de l'assistant sur sa pastille sombre (jamais sur l'indigo de la marque).
class _Pastille extends StatelessWidget {
  final double taille;
  final double icone;
  const _Pastille({required this.taille, required this.icone});

  @override
  Widget build(BuildContext context) => Container(
        width: taille,
        height: taille,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Theme.of(context).brightness == Brightness.dark
              ? Theme.of(context).colorScheme.surfaceContainerHigh
              : const Color(0xFFF1EEF8),
        ),
        child: IconeAssistant(taille: icone),
      );
}
