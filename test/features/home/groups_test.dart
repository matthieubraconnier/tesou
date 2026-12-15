import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tesou/features/home/groups.dart';

void main() {
  test('un duo peut figurer dans deux groupes, seuls les duos actifs reviennent', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await saveGroups(prefs, {
      'Famille': {'a', 'b'},
      'Maison': {'a'},
    });
    await prefs.reload();
    expect(readGroups(prefs, {'a', 'b'}).length, 2);
    expect(readGroups(prefs, {'b'}), {'Famille': {'b'}});
    expect(readGroups(prefs, {'c'}), isEmpty);
  });

  test('une préférence endommagée laisse les proches accessibles', () async {
    SharedPreferences.setMockInitialValues({'tesou.groups.v1': '{'});
    expect(readGroups(await SharedPreferences.getInstance(), {'a'}), isEmpty);
  });
}
