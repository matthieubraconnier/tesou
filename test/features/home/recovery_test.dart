import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tesou/features/home/recovery.dart';

void main() {
  const key = 'ABCDE12345ABCDE12345ABCDE12345ABCDE12345';
  test('refuse le code de partage et accepte un secret groupé', () {
    expect(normalizeRecovery('12345678'), isNull);
    expect(normalizeRecovery('G${key.substring(1)}'), isNull);
    expect(normalizeRecovery('abcde- ${key.substring(5)}'), key);
  });

  testWidgets('annuler ne remplace pas le code', (tester) async {
    var count = 0;
    await tester.pumpWidget(MaterialApp(home: RecoveryPage(
      canRestore: false,
      issue: () async { count++; return key; },
    )));
    expect(find.text('Récupérer mes duos'), findsNothing);
    for (final choice in ['Annuler', 'Confirmer']) {
      await tester.tap(find.text('Créer mon code de secours'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(choice));
      await tester.pumpAndSettle();
      expect(count, choice == 'Annuler' ? 0 : 1);
    }
    expect(find.byType(SelectableText), findsOneWidget);
  });

  testWidgets('un code court ne déclenche aucun transfert', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: RecoveryPage(canRestore: true)));
    await tester.enterText(find.byType(TextField), '12345678');
    await tester.tap(find.text('Récupérer mes duos'));
    await tester.pumpAndSettle();
    expect(find.textContaining('40 caractères'), findsOneWidget);
    expect(find.text('Confirmer'), findsNothing);
  });

  Future<void> create(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(home: Builder(
      builder: (context) => Scaffold(body: TextButton(
        onPressed: () => Navigator.push<String>(context, MaterialPageRoute(
          builder: (_) => RecoveryPage(canRestore: false, issue: () async => key),
        )),
        child: const Text('Ouvrir'),
      )),
    )));
    for (final label in ['Ouvrir', 'Créer mon code de secours', 'Confirmer']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
  }

  testWidgets('la copie est comparée localement sans transfert', (tester) async {
    await create(tester);
    await tester.tap(find.text('Vérifier ma copie'));
    await tester.pumpAndSettle();
    expect(find.byType(SelectableText), findsNothing);
    await tester.enterText(find.byType(TextField), '0${key.substring(1)}');
    await tester.tap(find.text('Comparer'));
    await tester.pumpAndSettle();
    expect(find.textContaining('ne correspond pas'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'abcde- ${key.substring(5)}');
    await tester.tap(find.text('Comparer'));
    await tester.pumpAndSettle();
    expect(find.text('Ouvrir'), findsOneWidget);
    expect(find.textContaining('Copie identique'), findsOneWidget);
  });

  testWidgets('retour conserve le code avant confirmation', (tester) async {
    await create(tester);
    await tester.tap(find.text('Vérifier ma copie'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(SelectableText), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rester'));
    await tester.pumpAndSettle();
    expect(find.byType(SelectableText), findsOneWidget);
    await tester.tap(find.text('Quitter sans vérifier'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quitter'));
    await tester.pumpAndSettle();
    expect(find.text('Ouvrir'), findsOneWidget);
  });
}
