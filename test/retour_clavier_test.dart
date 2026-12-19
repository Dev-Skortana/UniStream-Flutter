import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unistream/Views/Helpers/Retour_Clavier.dart';

void main() {
  Future<GlobalKey<NavigatorState>> ouvrirDeuxEcrans(WidgetTester tester) async {
    final GlobalKey<NavigatorState> nav = GlobalKey();
    await tester.pumpWidget(MaterialApp(
      navigatorKey: nav,
      builder: (context, enfant) => RetourClavier(navigateur: nav, child: enfant!),
      home: const Scaffold(body: Text('accueil')),
    ));
    nav.currentState!.push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Focus(autofocus: true, child: Text('fiche')))));
    await tester.pumpAndSettle();
    expect(find.text('fiche'), findsOneWidget);
    return nav;
  }

  testWidgets('Échap revient à l\'écran précédent', (tester) async {
    await ouvrirDeuxEcrans(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('fiche'), findsNothing);
    expect(find.text('accueil'), findsOneWidget);
  });

  testWidgets('Alt + ← revient aussi', (tester) async {
    await ouvrirDeuxEcrans(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pumpAndSettle();
    expect(find.text('accueil'), findsOneWidget);
  });

  testWidgets('sur l\'écran principal, Échap ne fait rien', (tester) async {
    final GlobalKey<NavigatorState> nav = GlobalKey();
    await tester.pumpWidget(MaterialApp(
      navigatorKey: nav,
      builder: (context, enfant) => RetourClavier(navigateur: nav, child: enfant!),
      home: const Scaffold(body: Focus(autofocus: true, child: Text('accueil'))),
    ));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('accueil'), findsOneWidget);
  });
}
