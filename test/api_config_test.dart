import 'package:flutter_test/flutter_test.dart';
import 'package:unistream/Services/Features/Synchronisation/Api_Unistream.dart';

void main() {
  group('trace [Config]', () {
    test('lancé sans config.json : le dit, avec la commande', () {
      expect(ApiUnistreamConfig.resume(url: '', cle: ''), contains('--dart-define-from-file=config.json'));
    });
    test('une seule valeur manque : laquelle', () {
      expect(ApiUnistreamConfig.resume(url: '', cle: 'x'), contains('UNISTREAM_API_URL'));
      expect(ApiUnistreamConfig.resume(url: 'http://h:8090', cle: ''), contains('UNISTREAM_API_CLE'));
    });
    test('configuré : l\'adresse, jamais la clé', () {
      final r = ApiUnistreamConfig.resume(url: 'http://h:8090', cle: 'secret-123');
      expect(r, contains('http://h:8090'));
      expect(r, isNot(contains('secret-123')));
    });
  });
}
