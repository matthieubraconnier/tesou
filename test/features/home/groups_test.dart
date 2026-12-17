import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tesou/features/home/groups.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tesou/app/theme/tesou_theme.dart';

void main() {
  testWidgets(
    'confirmation de suppression accessible à 200 % avec le clavier',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const name = 'Famille et amis proches';
      final groups = <String, Set<String>>{
        name: {'a'},
      };
      Groups? result;
      await tester.pumpWidget(
        MaterialApp(
          theme: TesouTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(2),
              viewInsets: const EdgeInsets.only(bottom: 220),
            ),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  result = await editGroup(context, groups, {
                    'a': 'Un proche au très long surnom',
                  }, name);
                },
                child: const Text('Ouvrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Ouvrir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Supprimer le groupe'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Retour'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      expect(result, isNull);
      expect(groups[name], {'a'});
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'un duo peut figurer dans deux groupes, seuls les duos actifs reviennent',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await saveGroups(prefs, {
        'Famille': {'a', 'b'},
        'Maison': {'a'},
      });
      await prefs.reload();
      expect(readGroups(prefs, {'a', 'b'}).length, 2);
      expect(readGroups(prefs, {'b'}), {
        'Famille': {'b'},
      });
      expect(readGroups(prefs, {'c'}), isEmpty);
    },
  );

  test('une préférence endommagée laisse les proches accessibles', () async {
    SharedPreferences.setMockInitialValues({'tesou.groups.v1': '{'});
    expect(readGroups(await SharedPreferences.getInstance(), {'a'}), isEmpty);
  });
}
