import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef Groups = Map<String, Set<String>>;
const _key = 'tesou.groups.v1';

Groups readGroups(SharedPreferences prefs, Set<String> active) {
  final groups = <String, Set<String>>{};
  try {
    final raw = jsonDecode(prefs.getString(_key) ?? '{}');
    if (raw is Map<String, dynamic>) {
      for (final entry in raw.entries) {
        final ids = entry.value;
        if (ids is! List) continue;
        final members = ids.whereType<String>().where(active.contains).toSet();
        if (members.isNotEmpty) groups[entry.key] = members;
      }
    }
  } on FormatException {
    // A damaged local filter must not block access to the inbox.
  }
  return groups;
}

Future<bool> saveGroups(SharedPreferences prefs, Groups groups) =>
    prefs.setString(_key, jsonEncode(groups.map((k, v) => MapEntry(k, v.toList()))));

Future<Groups?> editGroup(BuildContext context, Groups groups,
    Map<String, String> labels, String? original) {
  var name = original ?? '';
  final members = {...?groups[original]};
  var deleting = false;
  return showDialog<Groups>(
    context: context,
    builder: (dialog) => StatefulBuilder(builder: (context, update) {
      if (deleting) {
        return AlertDialog(
          scrollable: true,
          title: Text('Supprimer « $original » ?'),
          content: const Text('Tes proches resteront associés.'),
          actions: [
            TextButton(onPressed: () => update(() => deleting = false), child: const Text('Retour')),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, {...groups}..remove(original)),
              child: const Text('Supprimer'),
            ),
          ],
        );
      }
      final clean = name.trim();
      final duplicate = ['Tous', ...groups.keys.where((key) => key != original)]
          .any((key) => key.toLowerCase() == clean.toLowerCase());
      return AlertDialog(
        scrollable: true,
        title: Text(original == null ? 'Nouveau groupe' : 'Modifier le groupe'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Visible sur ce téléphone uniquement. Chaque signe reste individuel.'),
          TextFormField(
            initialValue: name,
            maxLength: 24,
            decoration: InputDecoration(
              labelText: 'Nom du groupe',
              errorText: duplicate ? 'Nom déjà utilisé' : null,
            ),
            onChanged: (value) => update(() => name = value),
          ),
          for (final entry in labels.entries)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(entry.value),
              value: members.contains(entry.key),
              onChanged: (checked) => update(() {
                if (checked == true) {
                  members.add(entry.key);
                } else {
                  members.remove(entry.key);
                }
              }),
            ),
        ]),
        actions: [
          if (original != null)
            TextButton(onPressed: () => update(() => deleting = true), child: const Text('Supprimer le groupe')),
          TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Annuler')),
          FilledButton(
            onPressed: clean.isEmpty || duplicate || members.isEmpty ? null : () {
              final result = {...groups}..remove(original);
              result[clean] = members;
              Navigator.pop(dialog, result);
            },
            child: const Text('Enregistrer'),
          ),
        ],
      );
    }),
  );
}
