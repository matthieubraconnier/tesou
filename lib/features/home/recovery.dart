import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

String? normalizeRecovery(String input) {
  final key = input.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
  return RegExp(r'^[A-F0-9]{40}$').hasMatch(key) ? key : null;
}

class RecoveryPage extends StatefulWidget {
  const RecoveryPage({super.key, required this.canRestore, this.issue, this.restore});
  final bool canRestore;
  final Future<String> Function()? issue;
  final Future<String> Function(String key)? restore;

  @override
  State<RecoveryPage> createState() => _RecoveryPageState();
}

class _RecoveryPageState extends State<RecoveryPage> {
  final _input = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _secret;
  bool _checking = false;

  void _showCheck(bool enabled) {
    _input.clear();
    setState(() {
      _checking = enabled;
      _error = null;
    });
  }

  void _verify() {
    if (normalizeRecovery(_input.text) != normalizeRecovery(_secret!)) {
      setState(() => _error = 'La copie ne correspond pas. Vérifie les 40 caractères.');
      return;
    }
    _input.clear();
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('Copie identique. Garde-la en lieu sûr.'),
    ));
    Navigator.pop(context);
  }

  Future<void> _leave() async {
    if (_busy || _secret == null) return;
    if (_checking) {
      _showCheck(false);
      return;
    }
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Quitter sans vérifier la copie ?'),
        content: const Text('Tu ne pourras plus afficher ce code.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Rester')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Quitter')),
        ],
      ),
    );
    if (mounted && leave == true) Navigator.pop(context);
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _act(bool create) async {
    if (_busy) return;
    final key = normalizeRecovery(_input.text);
    if (!create && key == null) {
      setState(() => _error = 'Il faut les 40 caractères du code de secours.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(create ? 'Créer un nouveau code ?' : 'Transférer mes duos ?'),
        content: Text(create
            ? 'Tout ancien code de secours cessera de fonctionner. Garde le nouveau en lieu sûr.'
            : 'Ton ancien appareil perdra ses duos et ses signes. Ce code ne pourra servir qu’une fois.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Confirmer')),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (create) {
        final raw = widget.issue != null
            ? await widget.issue!()
            : await Supabase.instance.client.rpc<String>('issue_recovery');
        final value = normalizeRecovery(raw);
        if (value == null) throw StateError('Code incomplet');
        if (!mounted) return;
        _input.clear();
        setState(() => _secret = RegExp('.{5}').allMatches(value).map((m) => m[0]).join('-'));
      } else {
        final code = widget.restore != null
            ? await widget.restore!(key!)
            : await Supabase.instance.client.rpc<String>('restore_duos',
                params: {'recovery_key': key!});
        if (!mounted) return;
        _input.clear();
        Navigator.pop(context, code);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e is PostgrestException && e.message == 'destination not empty'
          ? 'Ce profil est déjà utilisé. Aucun transfert effectué.'
          : create
              ? 'Création non confirmée. Recrée un code dès que la connexion revient.'
              : 'Transfert non confirmé. Vérifie ton profil, le code et ta connexion.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = Theme.of(context).textTheme.titleLarge;
    return PopScope(
      canPop: !_busy && _secret == null,
      onPopInvokedWithResult: (popped, result) {
        if (!popped) _leave();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Code de secours')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          Text('Garder mes duos', style: title),
          const SizedBox(height: 8),
          const Text('Ce code secret récupère tes proches, ton code de partage et tes signes. '
              'Les surnoms et les réglages de notification restent sur le téléphone.'),
          const SizedBox(height: 16),
          if (_checking) ...[
            Text('Vérifier ma copie', style: title),
            const Text('Colle le code sauvegardé dans ton gestionnaire de mots de passe. '
                'La comparaison se fait sur ce téléphone sans utiliser le code.'),
            const SizedBox(height: 12),
            TextField(
              controller: _input,
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'Ma copie', border: OutlineInputBorder()),
            ),
            FilledButton(onPressed: _verify, child: const Text('Comparer')),
            TextButton(onPressed: () => _showCheck(false), child: const Text('Revoir le code')),
          ] else if (_secret != null) ...[
            const Text('Enregistre ce code dans ton gestionnaire de mots de passe. '
                'Il ne sera plus affiché après fermeture. Ne le partage jamais.'),
            const SizedBox(height: 16),
            SelectableText(_secret!, style: const TextStyle(
                fontSize: 20, fontFamily: 'monospace', fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            FilledButton(onPressed: () => _showCheck(true), child: const Text('Vérifier ma copie')),
            TextButton(onPressed: _leave, child: const Text('Quitter sans vérifier')),
          ] else ...[
            if (widget.canRestore) ...[
              Text('Je réinstalle TesOu ou je change de téléphone', style: title),
              const Text('Restaure ton profil avant de créer un nouveau code ou d’associer un proche.'),
              const SizedBox(height: 12),
              TextField(
                controller: _input,
                enabled: !_busy,
                obscureText: true,
                enableSuggestions: false,
                autocorrect: false,
                decoration: const InputDecoration(labelText: 'Mon code de secours', border: OutlineInputBorder()),
              ),
              FilledButton(onPressed: _busy ? null : () => _act(false), child: const Text('Récupérer mes duos')),
              const Divider(height: 36),
            ],
            const Text('Avant de désinstaller TesOu, crée ton code et conserve-le hors de ce téléphone.'),
            OutlinedButton(onPressed: _busy ? null : () => _act(true), child: const Text('Créer mon code de secours')),
          ],
          if (_busy) const LinearProgressIndicator(),
          if (_error != null) Semantics(liveRegion: true, child: Text(_error!)),
        ]),
      ),
    );
  }
}
