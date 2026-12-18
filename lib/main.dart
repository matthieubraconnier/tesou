import 'package:app_links/app_links.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tesou/app/tesou_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final appLinks = AppLinks();

  await Supabase.initialize(
    url: 'https://pupsvkzbanpfnwssjvfq.supabase.co',
    publishableKey: 'sb_publishable_plGETjmTGoEtsgLJE6RV6w_Bky9mZQ1',
  );

  runApp(
    TesouApp(
      invitationLinks: appLinks.uriLinkStream,
      initialInvitation: await appLinks.getInitialLink(),
    ),
  );
}
