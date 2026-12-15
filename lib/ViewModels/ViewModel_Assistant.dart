import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:unistream/Models/Ajout_Oeuvre.dart';
import 'package:unistream/Models/Assistant.dart';
import 'package:unistream/Services/Databases/Ajout_Oeuvre_Manager.dart';
import 'package:unistream/Services/Databases/Historique_Manager.dart';
import 'package:unistream/Services/Databases/Oeuvre_Lien_Manager.dart';
import 'package:unistream/Services/Features/Ajout_Oeuvre/Convertisseur_Ajout.dart';
import 'package:unistream/Services/Features/Assistant/Assembleur_Reponse.dart';
import 'package:unistream/Services/Features/Assistant/Faux_Flux_Assistant.dart';
import 'package:unistream/Services/Features/Assistant/Presentation_Assistant.dart';
import 'package:unistream/Services/Features/Assistant/Requete_Assistant.dart';
import 'package:unistream/Services/Features/Assistant/Source_Assistant.dart';
import 'package:unistream/Services/Features/Bibliotheque/Filtre_Bibliotheque.dart';
import 'package:unistream/Services/Features/Recherche/Source_Recherche.dart';
import 'package:unistream/Services/Features/Bibliotheque/Lecture_Bibliotheque.dart';
import 'package:unistream/Services/Features/Synchronisation/Api_Unistream.dart';

/// Ce que l'appli sait de l'assistant. « Le serveur dit non » et « le serveur ne dit rien » sont deux
/// choses : la première masque l'entrée (règle du 08/12), la seconde la garde et l'écran le dit.
enum EtatAssistant {
  oui,
  non,
  /// Aucune réponse de /v1/sante (redémarrage, Wi-Fi) : nouvel essai automatique.
  muet,
}

/// Disponibilité de l'assistant, UNE source pour toutes ses entrées (barre du haut, Détail, recherche,
/// tuile de l'Accueil) : elles apparaissent et disparaissent ensemble.
/// Faux flux : toujours disponible. Serveur : le champ `assistant` de /v1/sante.
class DisponibiliteAssistant {
  static final ValueNotifier<EtatAssistant> etat = ValueNotifier(ConfigAssistant.fauxFlux
      ? EtatAssistant.oui
      : (ApiUnistreamConfig.configuree ? EtatAssistant.muet : EtatAssistant.non));

  /// Ce que suivent les entrées : visibles sauf si le serveur a dit non.
  static final ValueNotifier<bool> disponible = ValueNotifier(etat.value != EtatAssistant.non);

  /// Nouvel essai tant que le serveur est muet : 15 s, 30 s, 1 min, puis toutes les 2 min.
  static Timer? _relance;
  static int _essais = 0;
  static Future<void>? _enCours;

  static Duration delaiRelance(int essai) {
    const plafond = Duration(minutes: 2);
    final d = const Duration(seconds: 15) * (1 << essai.clamp(0, 4));
    return d > plafond ? plafond : d;
  }

  static bool get relanceProgrammee => _relance?.isActive ?? false;

  static void arreterRelances() {
    _relance?.cancel();
    _relance = null;
    _essais = 0;
  }

  static void _poser(EtatAssistant e) {
    etat.value = e;
    disponible.value = e != EtatAssistant.non;
  }

  /// Au démarrage, au retour sur l'écran principal, à l'ouverture de l'assistant, puis tout seul tant
  /// que le serveur est muet. Serveur muet après un « non » : on reste sur « non » (pas de clignotement).
  static Future<void> verifier([ApiUnistream? api, bool relancer = true]) =>
      _enCours ??= _verifier(api, relancer).whenComplete(() => _enCours = null);

  static Future<void> _verifier(ApiUnistream? api, bool relancer) async {
    if (ConfigAssistant.fauxFlux) {
      _poser(EtatAssistant.oui);
      return;
    }
    if (api == null && !ApiUnistreamConfig.configuree) {
      _poser(EtatAssistant.non);
      return;
    }
    final sante = await (api ?? ApiUnistream()).santeDetaillee();
    DisponibiliteRecherche.depuisSante(sante); // même réponse, autre capacité (recherche sur les sites)
    final bool? r = sante == null ? null : sante['assistant'] == true;
    debugPrint('[Assistant] /v1/sante : assistant = ${r ?? 'serveur muet'}');
    if (r != null) {
      arreterRelances();
      _poser(r ? EtatAssistant.oui : EtatAssistant.non);
      return;
    }
    if (etat.value != EtatAssistant.non) _poser(EtatAssistant.muet);
    if (!relancer) return;
    _relance?.cancel();
    final d = delaiRelance(_essais++);
    debugPrint('[Assistant] serveur muet : nouvel essai dans ${d.inSeconds} s');
    _relance = Timer(d, () => verifier(api));
  }
}

/// Un refus du serveur qui empêche de poser des questions pour l'instant.
class Indisponibilite {
  final String message;
  final int? statut; // 401, 503… ; null : injoignable ou silence
  const Indisponibilite(this.message, {this.statut});
}

/// ViewModel de l'assistant : envoie une question, assemble la réponse évènement par évènement.
///
/// Le ViewModel n'exécute AUCUNE action proposée : il les expose, la vue les relie aux écrans existants
/// (ajout, Détail, lecture) au toucher de l'utilisateur. Le LLM propose, l'interface décide.
class ViewmodelAssistant {
  final SourceAssistant _source;
  final Future<Map<String, dynamic>?> Function() _resumeBibliotheque;
  final DateTime Function() _maintenant;
  final String plateforme; // telephone · tablette · tv · pc
  final Duration delaiSilence;

  final ValueNotifier<List<EchangeAssistant>> echanges = ValueNotifier(const []);
  final ValueNotifier<bool> enCours = ValueNotifier(false);
  /// 401, 503, injoignable, 15 s de silence : panneau « L'assistant ne répond pas ».
  final ValueNotifier<Indisponibilite?> indisponible = ValueNotifier(null);
  /// 429 : saisie en pause jusqu'à cette heure.
  final ValueNotifier<DateTime?> enPauseJusqua = ValueNotifier(null);
  /// Ce que la bibliothèque contient, pour « Dans ta biblio » sur les cartes.
  final ValueNotifier<EtatBibliotheque> bibliotheque = ValueNotifier(const EtatBibliotheque());

  StreamSubscription<EvenementSse>? _abonnement;
  VoidCallback? _suiviEtat;

  /// Panneau posé tant que /v1/sante ne répond pas ; retiré dès que le serveur revient.
  static const Indisponibilite serveurMuet =
      Indisponibilite('Serveur UniStream injoignable pour l\'instant : nouvel essai automatique.');
  Timer? _silence;
  Timer? _finPause; // efface le bandeau 429 à l'heure dite
  int _requete = 0; // numéro de la question en cours : un évènement d'une question annulée est ignoré

  ViewmodelAssistant({
    required SourceAssistant source,
    required this.plateforme,
    Future<Map<String, dynamic>?> Function()? resumeBibliotheque,
    DateTime Function()? maintenant,
    this.delaiSilence = const Duration(seconds: 15),
  })  : _source = source,
        _resumeBibliotheque = resumeBibliotheque ?? (() async => null),
        _maintenant = maintenant ?? DateTime.now;

  static Future<ViewmodelAssistant> create({required String plateforme}) async {
    final vm = ViewmodelAssistant(
      source: ConfigAssistant.fauxFlux
          // avec un serveur configuré, « cherche … » fait une vraie recherche dans l'index
          ? FauxFluxAssistant(api: ApiUnistreamConfig.configuree ? ApiUnistream() : null)
          : SourceAssistantServeur(),
      plateforme: plateforme,
      resumeBibliotheque: _lireResume,
    );
    try {
      vm.bibliotheque.value = await AjoutOeuvreManager().etatBibliotheque();
    } catch (e) {
      debugPrint('[Assistant] état de la bibliothèque illisible : $e');
    }
    vm.suivreDisponibilite();
    unawaited(DisponibiliteAssistant.verifier());
    return vm;
  }

  /// Serveur muet : l'écran le dit au lieu de laisser poser une question vouée à l'échec ; le panneau
  /// s'efface tout seul quand /v1/sante répond de nouveau.
  void suivreDisponibilite() {
    void suivre() {
      final e = DisponibiliteAssistant.etat.value;
      if (e == EtatAssistant.muet && !enCours.value && indisponible.value == null) {
        indisponible.value = serveurMuet;
      } else if (e != EtatAssistant.muet && identical(indisponible.value, serveurMuet)) {
        indisponible.value = null;
      }
    }

    _suiviEtat = suivre;
    DisponibiliteAssistant.etat.addListener(suivre);
    suivre();
  }

  /// Résumé envoyé avec chaque question. En cas d'échec, la question part sans : mieux vaut une réponse
  /// moins personnelle que pas de réponse.
  static Future<Map<String, dynamic>?> _lireResume() async {
    try {
      final contenu = await LectureBibliotheque.toutes();
      final liens = {
        for (final l in await OeuvreLienManager().getList()) l['Titre'] as String: l['Cle_Fiche'] as String?
      };
      return RequeteAssistant.resumeBibliotheque(
        [for (final o in contenu.oeuvres) (titre: o.video.titre, famille: o.famille, cle: liens[o.video.titre])],
        await HistoriqueManager().suivis(),
      );
    } catch (e) {
      debugPrint('[Assistant] résumé de la bibliothèque impossible : $e');
      return null;
    }
  }

  bool possedee(VersionTrouvee v) => ConvertisseurAjout.possedee(v, bibliotheque.value);

  /// L'œuvre de la bibliothèque reliée à cette fiche (Oeuvres_Liens), pour ouvrir son Détail ; null si
  /// elle n'y est pas. Lu à la demande : seulement au toucher d'un bouton « Reprendre » ou « Voir ».
  Future<OeuvreBibliotheque?> oeuvreLocale(VersionTrouvee? v, String cle) async {
    final liens = await OeuvreLienManager().getList();
    final titres = {
      for (final l in liens)
        if (l['Cle_Fiche'] == cle || (v != null && l['Id_Oeuvre'] == v.idOeuvre)) l['Titre'] as String
    };
    if (titres.isEmpty) return null;
    final contenu = await LectureBibliotheque.toutes();
    return contenu.oeuvres.where((o) => titres.contains(o.video.titre)).firstOrNull;
  }

  /// Rafraîchit « Dans ta biblio » après un ajout fait depuis l'assistant.
  Future<void> rechargerBibliotheque() async {
    try {
      bibliotheque.value = await AjoutOeuvreManager().etatBibliotheque();
    } catch (_) {}
  }

  /// Vrai quand une question peut partir maintenant (pas de réponse en cours, pas de pause 429).
  /// Sans effet de bord : la vue l'appelle pendant sa construction.
  bool get peutEnvoyer {
    final p = enPauseJusqua.value;
    return !enCours.value && (p == null || !_maintenant().isBefore(p));
  }

  Future<void> envoyer(String texte, {SaisieAssistant saisie = SaisieAssistant.texte}) async {
    final q = texte.trim();
    if (q.isEmpty || !peutEnvoyer) return;
    final numero = ++_requete;
    final historique = echanges.value;
    enCours.value = true;
    indisponible.value = null;
    enPauseJusqua.value = null; // pause échue (peutEnvoyer l'a vérifié)
    echanges.value = [...historique, EchangeAssistant(q, saisie, const ReponseAssistant())];
    _armerSilence(numero);

    final corps = RequeteAssistant.corps(
      historique: historique,
      question: q,
      saisie: saisie,
      plateforme: plateforme,
      bibliotheque: await _resumeBibliotheque(),
    );
    if (numero != _requete) return; // annulée pendant la lecture de la bibliothèque

    final Stream<EvenementSse> flux;
    try {
      flux = await _source.demander(corps);
    } on ApiUnistreamException catch (e) {
      if (numero == _requete) _refus(e);
      return;
    } catch (e) {
      if (numero == _requete) _refus(ApiUnistreamException('Erreur inattendue : $e'));
      return;
    }
    if (numero != _requete) {
      unawaited(flux.listen(null).cancel()); // annulée pendant la connexion : on ferme le flux tout de suite
      return;
    }

    _abonnement = flux.listen(
      (ev) {
        if (numero != _requete) return;
        _armerSilence(numero);
        _majReponse(AssembleurReponse.appliquer(_derniere, ev));
        if (_derniere.terminee) {
          _signalerTextePollue(_derniere);
          _terminer();
        }
      },
      onError: (Object e) {
        if (numero != _requete) return;
        _majReponse(_derniere.copier(fin: FinReponse.interrompue, erreur: 'Connexion perdue ($e)'));
        _terminer();
      },
      onDone: () {
        if (numero != _requete || _derniere.terminee) return;
        _majReponse(_derniere.copier(fin: FinReponse.interrompue, erreur: 'Le serveur a fermé la réponse.'));
        _terminer();
      },
      cancelOnError: true,
    );
  }

  /// Le filet `PresentationAssistant.nettoyer` est devenu un détecteur :
  /// s'il a de quoi agir, le serveur ne tient pas le contrat du 12/12.
  static void _signalerTextePollue(ReponseAssistant r) {
    final texte = r.segments.whereType<SegmentTexte>().map((s) => s.texte).join('\n');
    if (!PresentationAssistant.pollue(texte)) return;
    final extrait = texte.length > 300 ? '${texte.substring(0, 300)}…' : texte;
    debugPrint('[Assistant] texte hors contrat (balise, clé ou appel écrit), réponse ${r.id ?? '?'} : $extrait');
  }

  /// Bouton « Arrêter » : la réponse reste affichée telle quelle, marquée interrompue.
  void annuler() {
    if (!enCours.value) return;
    _requete++;
    _majReponse(_derniere.copier(fin: FinReponse.interrompue));
    _terminer();
  }

  /// « Réessayer » sur la dernière réponse : la même question repart, l'échange raté est retiré.
  Future<void> reessayer() async {
    if (enCours.value || echanges.value.isEmpty) return;
    final dernier = echanges.value.last;
    echanges.value = echanges.value.sublist(0, echanges.value.length - 1);
    await envoyer(dernier.question, saisie: dernier.saisie);
  }

  void nouvelleConversation() {
    annuler();
    echanges.value = const [];
    indisponible.value = null;
  }

  // ─── interne ──────────────────────────────────────────────────────────
  ReponseAssistant get _derniere => echanges.value.last.reponse;

  void _majReponse(ReponseAssistant r) {
    final l = echanges.value;
    echanges.value = [...l.sublist(0, l.length - 1), l.last.avecReponse(r)];
  }

  void _refus(ApiUnistreamException e) {
    if (e.statut == 429) {
      final duree = e.reessayerDans ?? const Duration(hours: 1);
      enPauseJusqua.value = _maintenant().add(duree);
      _finPause?.cancel();
      _finPause = Timer(duree, () => enPauseJusqua.value = null);
    } else {
      indisponible.value = Indisponibilite(e.message, statut: e.statut);
    }
    _majReponse(_derniere.copier(fin: FinReponse.erreur, erreur: e.message));
    _terminer();
  }

  /// 15 s sans aucun évènement (avant le premier comme entre deux) : on abandonne.
  void _armerSilence(int numero) {
    _silence?.cancel();
    _silence = Timer(delaiSilence, () {
      if (numero != _requete || !enCours.value) return;
      _requete++;
      final message = 'L\'assistant ne répond pas (${delaiSilence.inSeconds} s sans nouvelles).';
      indisponible.value = Indisponibilite(message);
      _majReponse(_derniere.copier(fin: FinReponse.silence, erreur: message));
      _terminer();
    });
  }

  void _terminer() {
    _silence?.cancel();
    _silence = null;
    // ferme la connexion : le serveur arrête alors le modèle (pas de crédits dépensés dans le vide)
    unawaited(_abonnement?.cancel());
    _abonnement = null;
    enCours.value = false;
  }

  void dispose() {
    if (_suiviEtat != null) DisponibiliteAssistant.etat.removeListener(_suiviEtat!);
    _requete++;
    _silence?.cancel();
    _finPause?.cancel();
    unawaited(_abonnement?.cancel());
    for (final n in [echanges, enCours, indisponible, enPauseJusqua, bibliotheque]) {
      n.dispose();
    }
  }
}
