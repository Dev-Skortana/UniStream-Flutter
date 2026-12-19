import 'package:flutter_test/flutter_test.dart';
import 'package:unistream/Services/Features/Assistant/Saisie_Vocale.dart';

void main() {
  test('langue : fr_FR d\'abord, puis un autre français, puis celle du système', () {
    expect(SaisieVocale.choisirLangue(['en_US', 'fr_CA', 'fr_FR'], 'en_US'), 'fr_FR');
    expect(SaisieVocale.choisirLangue(['en-US', 'fr-FR'], null), 'fr-FR'); // Windows écrit avec un tiret
    expect(SaisieVocale.choisirLangue(['en_US', 'fr_BE'], 'en_US'), 'fr_BE');
    expect(SaisieVocale.choisirLangue(['en_US'], 'en_US'), 'en_US');
  });

  test('niveau sonore ramené à 0..1', () {
    expect(SaisieVocale.normaliserNiveau(-2), 0);
    expect(SaisieVocale.normaliserNiveau(-10), 0);
    expect(SaisieVocale.normaliserNiveau(10), 1);
    expect(SaisieVocale.normaliserNiveau(4), closeTo(0.5, 1e-9));
  });

  test('erreurs Android en phrases ; un code inconnu reste lisible', () {
    expect(SaisieVocale.messageErreur('error_no_match'), contains('rien entendu'));
    expect(SaisieVocale.messageErreur('error_permission'), contains('micro'));
    expect(SaisieVocale.messageErreur('error_inconnue'), contains('error_inconnue'));
  });
}
