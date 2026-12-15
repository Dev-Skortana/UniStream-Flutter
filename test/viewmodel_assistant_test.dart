import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:unistream/Models/Assistant.dart';
import 'package:unistream/Services/Features/Assistant/Faux_Flux_Assistant.dart';
import 'package:unistream/Services/Features/Assistant/Source_Assistant.dart';
import 'package:unistream/ViewModels/ViewModel_Assistant.dart';

/// Source pilotée par le test : chaque question ouvre un flux qu'on remplit à la main.
class SourceManuelle implements SourceAssistant {
  final corps = <Map<String, dynamic>>[];
  StreamController<EvenementSse>? flux;
  @override
  Future<Stream<EvenementSse>> demander(Map<String, dynamic> c) async {
    corps.add(c);
    flux = StreamController<EvenementSse>();
    return flux!.stream;
  }
}

Future<void> laisserPasser() => Future<void>.delayed(const Duration(milliseconds: 5));

void main() {
  test('scénario du faux flux : segments, actions, fin ; la saisie se libère', () async {
    final vm = ViewmodelAssistant(source: FauxFluxAssistant(pas: Duration.zero), plateforme: 'telephone');
    await vm.envoyer('Un anime court pour ce soir ?');
    expect(vm.enCours.value, isTrue);
    while (vm.enCours.value) {
      await laisserPasser();
    }
    final r = vm.echanges.value.single.reponse;
    expect(r.fin, FinReponse.termine);
    expect(r.segments.whereType<SegmentOeuvres>().single.oeuvres.map((o) => o.titre), ['Frieren', 'Mushishi']);
    expect(r.segments.whereType<SegmentAction>().map((s) => s.action.type), [TypeAction.regarder, TypeAction.ajouter]);
    expect(r.segments.whereType<SegmentEtape>(), isEmpty);
    vm.dispose();
  });

  test('l\'historique de la conversation part avec la question suivante', () async {
    final src = SourceManuelle();
    final vm = ViewmodelAssistant(source: src, plateforme: 'telephone');
    await vm.envoyer('q1', saisie: SaisieAssistant.voix);
    src.flux!
      ..add(const EvenementSse('texte', {'delta': 'r1'}))
      ..add(const EvenementSse('fin', {'raison': 'termine'}));
    await laisserPasser();
    await vm.envoyer('q2');
    expect(src.corps.first['contexte']['saisie'], 'voix');
    expect((src.corps.last['messages'] as List).map((m) => m['content']), ['q1', 'r1', 'q2']);
    vm.dispose();
  });

  test('pas de deuxième question pendant une réponse', () async {
    final src = SourceManuelle();
    final vm = ViewmodelAssistant(source: src, plateforme: 'telephone');
    await vm.envoyer('q1');
    await vm.envoyer('q2');
    expect(src.corps, hasLength(1));
    vm.dispose();
  });

  test('429 : réponse en erreur, saisie en pause jusqu\'à l\'heure dite, puis libre', () async {
    var maintenant = DateTime(2026, 12, 11, 22, 0);
    final vm = ViewmodelAssistant(
        source: FauxFluxAssistant(pas: Duration.zero), plateforme: 'telephone', maintenant: () => maintenant);
    await vm.envoyer('encore une #limite');
    expect(vm.echanges.value.single.reponse.fin, FinReponse.erreur);
    expect(vm.enPauseJusqua.value, DateTime(2026, 12, 11, 22, 18));
    expect(vm.peutEnvoyer, isFalse);
    maintenant = DateTime(2026, 12, 11, 22, 18);
    expect(vm.peutEnvoyer, isTrue);
    expect(vm.indisponible.value, isNull); // une limite n'est pas une panne
    vm.dispose();
  });

  test('503 : panneau « indisponible » avec le statut', () async {
    final vm = ViewmodelAssistant(source: FauxFluxAssistant(pas: Duration.zero), plateforme: 'telephone');
    await vm.envoyer('#panne');
    expect(vm.indisponible.value?.statut, 503);
    expect(vm.enCours.value, isFalse);
    vm.dispose();
  });

  test('silence : sans évènement pendant le délai, l\'appli abandonne', () async {
    final vm = ViewmodelAssistant(
        source: FauxFluxAssistant(pas: Duration.zero),
        plateforme: 'telephone',
        delaiSilence: const Duration(milliseconds: 40));
    await vm.envoyer('#muet');
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(vm.echanges.value.single.reponse.fin, FinReponse.silence);
    expect(vm.indisponible.value, isNotNull);
    expect(vm.enCours.value, isFalse);
    vm.dispose();
  });

  test('annuler : la réponse partielle reste, les évènements suivants sont ignorés', () async {
    final src = SourceManuelle();
    final vm = ViewmodelAssistant(source: src, plateforme: 'telephone');
    await vm.envoyer('q');
    src.flux!.add(const EvenementSse('texte', {'delta': 'début'}));
    await laisserPasser();
    vm.annuler();
    expect(src.flux!.hasListener, isFalse); // connexion fermée : le serveur arrête le modèle
    final r = vm.echanges.value.single.reponse;
    expect((r.fin, r.texte), (FinReponse.interrompue, 'début'));
    expect(vm.enCours.value, isFalse);
    vm.dispose();
  });

  test('flux fermé sans fin : réponse interrompue', () async {
    final src = SourceManuelle();
    final vm = ViewmodelAssistant(source: src, plateforme: 'telephone');
    await vm.envoyer('q');
    await src.flux!.close();
    await laisserPasser();
    expect(vm.echanges.value.single.reponse.fin, FinReponse.interrompue);
    vm.dispose();
  });

  test('réessayer : l\'échange raté est remplacé par une nouvelle tentative', () async {
    final vm = ViewmodelAssistant(source: FauxFluxAssistant(pas: Duration.zero), plateforme: 'telephone');
    await vm.envoyer('#panne puis ok');
    expect(vm.echanges.value.single.reponse.fin, FinReponse.erreur);
    await vm.reessayer();
    expect(vm.echanges.value, hasLength(1)); // toujours une seule question affichée
    expect(vm.echanges.value.single.question, '#panne puis ok');
    vm.dispose();
  });

  test('serveur muet : panneau « injoignable », retiré dès que /v1/sante répond', () {
    final vm = ViewmodelAssistant(source: SourceManuelle(), plateforme: 'telephone');
    DisponibiliteAssistant.etat.value = EtatAssistant.oui;
    vm.suivreDisponibilite();
    expect(vm.indisponible.value, isNull);
    DisponibiliteAssistant.etat.value = EtatAssistant.muet;
    expect(vm.indisponible.value, same(ViewmodelAssistant.serveurMuet));
    DisponibiliteAssistant.etat.value = EtatAssistant.oui;
    expect(vm.indisponible.value, isNull);
    vm.dispose();
    DisponibiliteAssistant.etat.value = EtatAssistant.muet; // après dispose : plus d'écoute, pas d'erreur
  });
}
