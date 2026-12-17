import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:material_ui/material_ui.dart';

const _symbols = {
  'ballon': '🎈', 'soleil': '☀️', 'chat': '🐱',
  'renard': '🦊', 'fleur': '🌻', 'étoile': '⭐',
};
const portraitPrefix = 'tesou.portrait.';
const _picker = MethodChannel('tesou/portrait');

class Portrait extends StatelessWidget {
  const Portrait(this.value, {super.key, this.name, this.radius = 20});
  final String? value;
  final String? name;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final initial = name?.characters.firstOrNull?.toUpperCase();
    final fallback = initial == null
        ? Icon(Icons.person_outline_rounded, size: radius * 1.25)
        : Text(initial, style: TextStyle(fontWeight: FontWeight.w900, fontSize: radius));
    final symbol = _symbols[value];
    Widget child = symbol == null ? fallback : Text(symbol, style: TextStyle(fontSize: radius * 1.2));
    if (value?.startsWith('jpeg:') == true) {
      try {
        child = Image.memory(
          base64Decode(value!.substring(5)),
          width: radius * 2, height: radius * 2, fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fallback,
        );
      } on FormatException {
        child = fallback;
      }
    }
    return ExcludeSemantics(child: CircleAvatar(
      radius: radius,
      backgroundColor: const Color(0xFFFFE3A4),
      foregroundColor: const Color(0xFF3B1D33),
      child: ClipOval(child: FittedBox(fit: BoxFit.scaleDown, child: child)),
    ));
  }
}

Future<String?> editPortrait(BuildContext context, String name, String? current) {
  var draft = current ?? '';
  var busy = false;
  var failed = false;
  return showDialog<String>(
    context: context,
    builder: (dialog) => StatefulBuilder(builder: (context, update) {
      Future<void> pick() async {
        update(() { busy = true; failed = false; });
        try {
          final bytes = await _picker.invokeMethod<Uint8List>('choose');
          if (bytes != null && bytes.isNotEmpty && context.mounted) {
            draft = 'jpeg:${base64Encode(bytes)}';
          }
        } catch (_) {
          failed = true;
        } finally {
          if (context.mounted) update(() => busy = false);
        }
      }

      return AlertDialog(
        title: Text('Portrait de $name'),
        scrollable: true,
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Portrait(draft, name: name, radius: 42),
          const SizedBox(height: 12),
          const Text('Visible uniquement sur ce téléphone.'),
          const SizedBox(height: 8),
          Wrap(alignment: WrapAlignment.center, children: [
            for (final entry in _symbols.entries)
              IconButton(
                tooltip: 'Avatar ${entry.key}',
                style: IconButton.styleFrom(
                  backgroundColor: draft == entry.key ? const Color(0xFFFFE3A4) : null,
                ),
                onPressed: busy ? null : () => update(() { draft = entry.key; failed = false; }),
                icon: Text(entry.value, style: const TextStyle(fontSize: 24)),
              ),
          ]),
          if (defaultTargetPlatform == TargetPlatform.android)
            TextButton.icon(
              onPressed: busy ? null : pick,
              icon: const Icon(Icons.photo_outlined),
              label: const Text('Choisir une photo'),
            ),
          if (failed) const Text('Photo illisible. Essaie une autre image.'),
          if (draft.isNotEmpty)
            TextButton(
              onPressed: busy ? null : () => update(() { draft = ''; failed = false; }),
              child: const Text('Retirer le portrait'),
            ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Annuler')),
          FilledButton(
            onPressed: busy || draft == (current ?? '') ? null : () => Navigator.pop(dialog, draft),
            child: const Text('Enregistrer'),
          ),
        ],
      );
    }),
  );
}
