import 'package:flutter_test/flutter_test.dart';
import 'package:unistream/Models/Assistant.dart';
import 'package:unistream/Services/Features/Assistant/Assembleur_Reponse.dart';

const ev = EvenementSse.new;

Map<String, dynamic> oeuvre(String cle) => {
      'cle': cle,
      'id_site': 'site',
      'url_fiche': 'https://site.example/$cle',
      'titre': cle,
      'oeuvre_id': 1,
      'famille': 'Anime',
      'langues': ['VF'],
      'score': 10,
    };

ReponseAssistant jouer(List<EvenementSse> evs) =>
    evs.fold(const ReponseAssistant(), AssembleurReponse.appliquer);

String forme(ReponseAssistant r) => r.segments
    .map((s) => switch (s) {
          SegmentEtape(:final libelle) => 'etape($libelle)',
          SegmentTexte(:final texte) => 'texte($texte)',
          SegmentOeuvres(:final oeuvres) => 'oeuvres(${oeuvres.map((o) => o.cle).join(',')})',
          SegmentAction(:final action) => 'action(${action.type.name})',
        })
    .join(' ');

void main() {
  test('debut donne l\'identifiant', () {
    expect(jouer([ev('debut', {'id': 'a1'})]).id, 'a1');
  });

  test('l\'étape est provisoire : remplacée par la suivante, effacée au premier texte', () {
    expect(forme(jouer([ev('etape', {'libelle': 'A'}), ev('etape', {'libelle': 'B'})])), 'etape(B)');
    expect(forme(jouer([ev('etape', {'libelle': 'A'}), ev('texte', {'delta': 'x'})])), 'texte(x)');
  });

  test('les morceaux de texte s\'ajoutent au segment en cours ; un nouveau segment après des cartes', () {
    final r = jouer([
      ev('texte', {'delta': 'Deux '}),
      ev('texte', {'delta': 'idées :'}),
      ev('oeuvres', {'oeuvres': [oeuvre('a'), oeuvre('b')]}),
      ev('texte', {'delta': 'Bon film.'}),
    ]);
    expect(forme(r), 'texte(Deux idées :) oeuvres(a,b) texte(Bon film.)');
    expect(r.texte, 'Deux idées :Bon film.');
    expect(r.clesOeuvres, ['a', 'b']);
  });

  test('une fiche incomplète est écartée, les autres restent ; aucune fiche lisible : pas de segment', () {
    expect(forme(jouer([ev('oeuvres', {'oeuvres': [oeuvre('a'), {'titre': 'sans clé'}]})])), 'oeuvres(a)');
    expect(jouer([ev('oeuvres', {'oeuvres': [{'x': 1}]})]).segments, isEmpty);
  });

  test('actions : type inconnu ou clé absente ignorés, doublon affiché une fois', () {
    final r = jouer([
      ev('action', {'type': 'ajouter', 'cle': 'a'}),
      ev('action', {'type': 'ajouter', 'cle': 'a'}),
      ev('action', {'type': 'teleporter', 'cle': 'a'}),
      ev('action', {'type': 'regarder'}),
      ev('action', {'type': 'regarder', 'cle': 'b', 'saison': 1, 'episode': 4}),
    ]);
    expect(forme(r), 'action(ajouter) action(regarder)');
    final regarder = (r.segments.last as SegmentAction).action;
    expect((regarder.saison, regarder.episode), (1, 4));
  });

  test('contrat du 11/12 : veille « Réflexion… » sans outil, carte hors recherche sans score', () {
    expect(forme(jouer([ev('etape', {'outil': null, 'libelle': 'Réflexion…'})])), 'etape(Réflexion…)');
    final carte = {...oeuvre('n'), 'score': null, 'correspondance': null};
    final r = jouer([ev('oeuvres', {'oeuvres': [carte]})]);
    expect(r.clesOeuvres, ['n']);
    // la veille qui revient après du texte s'efface au morceau suivant
    expect(forme(jouer([ev('texte', {'delta': 'a'}), ev('etape', {'libelle': 'Réflexion…'}), ev('texte', {'delta': 'b'})])),
        'texte(ab)');
  });

  test('évènement inconnu : ignoré (lecteur tolérant)', () {
    expect(forme(jouer([ev('suggestion', {'texte': 'x'}), ev('texte', {'delta': 'ok'})])), 'texte(ok)');
  });

  test('fin : raison connue ; erreur reçue puis fin ; étape restante effacée', () {
    expect(jouer([ev('fin', {'raison': 'termine'})]).fin, FinReponse.termine);
    expect(jouer([ev('fin', {'raison': 'limite_duree'})]).fin, FinReponse.limiteDuree);
    final r = jouer([ev('etape', {'libelle': 'A'}), ev('erreur', {'message': 'Oups'}), ev('fin', {})]);
    expect(r.fin, FinReponse.erreur);
    expect(r.erreur, 'Oups');
    expect(r.segments, isEmpty);
  });

  test('rien ne change après fin', () {
    final r = jouer([ev('fin', {'raison': 'termine'}), ev('texte', {'delta': 'tard'})]);
    expect(r.segments, isEmpty);
  });
}
