import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistream/Views/Helpers/Defilement_Focus.dart';

void main() {
  testWidgets('la flèche bas fait défiler la liste en douceur', (tester) async {
    final ScrollController defilement = ScrollController();
    await tester.pumpWidget(MaterialApp(
      home: FocusTraversalGroup(
        policy: DefilementFocus.politique(),
        // Align : sans lui, l'écran impose ses contraintes serrées (800×600)
        // et la hauteur de 300 est ignorée ; les 5 premières rangées
        // tiendraient à l'écran et rien ne défilerait.
        child: Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
          height: 300,
          child: ListView(
            controller: defilement,
            children: [
              for (int i = 0; i < 20; i++)
                Focus(
                  autofocus: i == 0,
                  child: const SizedBox(height: 120),
                ),
            ],
          ),
        ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    // Trois descentes : la 3e rangée sort de l'écran, la liste doit suivre.
    for (int i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    final double avant = defilement.offset;
    expect(avant, greaterThan(0));

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final double milieu = defilement.offset;
    await tester.pumpAndSettle();
    final double apres = defilement.offset;

    // En cours d'animation : ni au départ, ni déjà arrivé.
    expect(milieu, greaterThan(avant));
    expect(milieu, lessThan(apres));
  });
}
