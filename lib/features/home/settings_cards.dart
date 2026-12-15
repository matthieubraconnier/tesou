import 'package:material_ui/material_ui.dart';

const _ink = Color(0xFF1E1D1C);

class SettingsCards extends StatelessWidget {
  const SettingsCards({super.key, required this.recover, required this.showLocation});
  final VoidCallback? recover;
  final bool showLocation;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 16),
      DecoratedBox(
        decoration: BoxDecoration(color: _ink, borderRadius: BorderRadius.circular(18)),
        child: Padding(padding: const EdgeInsets.all(18), child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(children: [
              Icon(Icons.key_rounded, color: Color(0xFFFFCF68)),
              SizedBox(width: 10),
              Expanded(child: Text('Garder mes duos', style: TextStyle(
                color: Color(0xFFFFCF68), fontSize: 20, fontWeight: FontWeight.w900))),
            ]),
            const SizedBox(height: 8),
            const Text('Ton code secret permet de retrouver tes proches et tes signes sur un autre téléphone. Garde-le pour toi.',
              style: TextStyle(color: Colors.white, fontSize: 16)),
            const SizedBox(height: 14),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFFBC1723),
                foregroundColor: Colors.white, disabledForegroundColor: Colors.white70,
                disabledBackgroundColor: Colors.white12, minimumSize: const Size(0, 50),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              onPressed: recover,
              icon: const Icon(Icons.lock_outline_rounded),
              label: const Text('Code de secours', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            ),
          ],
        )),
      ),
      const SizedBox(height: 22),
      const Text('Sur ce téléphone', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
      const SizedBox(height: 6),
      const Text('Les surnoms, les portraits et les groupes restent ici. Le code de secours ne les transfère pas.'),
      if (showLocation) ...[
        const SizedBox(height: 16),
        const Text('Ma position', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
        const SizedBox(height: 6),
        const Text('Tu choisis de partager un point fixe en réponse à « T’es où ? ». Tu peux le retirer avant la fin des 15 minutes.'),
      ],
      const SizedBox(height: 24),
    ]);
  }
}
