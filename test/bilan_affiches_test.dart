import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistream/Services/Features/Download_Picture/Picture_Downloader.dart';

void main() {
  late List<String> traces;
  late DebugPrintCallback avant;

  setUp(() {
    traces = [];
    avant = debugPrint;
    debugPrint = (String? m, {int? wrapWidth}) => traces.add(m ?? '');
    BilanAffiches.silence = const Duration(milliseconds: 20);
  });
  tearDown(() => debugPrint = avant);

  test('une série d\'affiches donne une seule trace, après un silence', () async {
    for (var i = 0; i < 400; i++) {
      BilanAffiches.uneDePlus();
    }
    expect(traces, isEmpty, reason: 'rien tant que la série continue');
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(traces, ['[Affiches] 400 enregistrées']);
  });

  test('deux séries séparées : deux traces, le compte repart de zéro', () async {
    BilanAffiches.uneDePlus();
    await Future<void>.delayed(const Duration(milliseconds: 60));
    BilanAffiches.uneDePlus();
    BilanAffiches.uneDePlus();
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(traces, ['[Affiches] 1 enregistrée', '[Affiches] 2 enregistrées']);
  });
}
