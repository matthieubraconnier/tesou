# T’es où ? Je suis là !

**Rassurer plutôt que surveiller.**

TesOu est une future application mobile familiale pour envoyer, en très peu
d’actions, de petits signes rassurants à ses proches. Le partage y est
volontaire et respectueux de la vie privée.

## État du projet

La version 0.7.0 en cours de test utilise Supabase pour créer une identité
anonyme sur chaque installation et associer deux proches par code.
La connexion nécessite le service TesOu, la table `profiles` et la fonction
`connect_by_code`. Les tests Flutter utilisent une identité simulée.

Les boutons « Coucou », « Je suis là », « Je pars » et « Bien arrivé » envoient le signe choisi au seul duo sélectionné.
Le serveur confirme l’enregistrement, sans garantie de lecture. Aucune
position GPS n’est collectée. La réception nécessite d’ouvrir TesOu.

### Vérification sur deux appareils Android

1. Installer le même APK de test sur deux appareils connectés à Internet.
   La connexion anonyme doit être activée dans Supabase Auth.
2. En privé et d’un commun accord, saisir le code du second sur le premier
   et appuyer sur « Associer ce proche ».
3. Vérifier ensemble que le même numéro de duo apparaît sur les deux écrans.
   Ne sélectionner que ce duo. Envoyer « Je suis là » depuis le premier.
4. Attendre le prochain rafraîchissement (10 secondes hors délai réseau),
   vérifier le numéro et l’heure du signe sur le second puis inverser les rôles.
5. Fermer puis rouvrir TesOu pour vérifier la persistance du dernier signe.
   Les alertes Android sont facultatives et exigent un serveur FCM configuré.

Le crayon permet de nommer chaque duo sur le téléphone. Vider le champ rétablit le numéro. Le paquet `shared_preferences` conserve ces libellés entre les lancements sans les envoyer à Supabase.

## Prérequis

Material 3 utilise le paquet officiel `material_ui` qui remplace l’import Flutter obsolète.
Le client `supabase_flutter` gère les sessions anonymes et les appels au serveur.

- une version stable de Flutter 3.47 ou ultérieure (Dart SDK `>=3.13.0`) ;
- Android Studio et un SDK Android pour exécuter la cible Android ;
- un émulateur Android ou un appareil configuré.

Vérifier l’installation avec `flutter doctor`.

## Commandes utiles

```sh
flutter pub get       # installer les dépendances
dart format .         # formater le code
flutter analyze       # analyser le projet
flutter test          # exécuter les tests
flutter run           # lancer l’application
```

La vision produit et les périmètres envisagés sont détaillés dans
[`VISION.md`](VISION.md), [`V1.md`](V1.md) et [`V2.md`](V2.md).

## Notifications Android

Les paquets firebase_core et firebase_messaging initialisent le client Android
et gèrent les autorisations et le jeton FCM. Les ressources Android reprennent
les identifiants publics du client Firebase. Aucun secret serveur dans l’APK.
L’envoi du signe reste indépendant du succès de la notification.

Déployer les migrations dans l’ordre et la fonction notify-here avec validation JWT.
Le secret Supabase TESOU_FCM_SERVICE_ACCOUNT doit contenir le JSON d’un compte
de service Google dédié à l’envoi FCM sur tesou-eaf12. Ne jamais le commettre.
Le test SQL supabase/tests/push.sql annule ses données en fin de transaction.
Le serveur limite les alertes à une par type, par sens et par duo sur 30 secondes.
Il enregistre le signe même si le service d’alerte est indisponible.
Pour la recette, activer les notifications, mettre TesOu en arrière-plan,
envoyer un signe depuis l’autre appareil, vérifier la notification générique,
puis désactiver les notifications et vérifier l’absence de nouvelle alerte.
