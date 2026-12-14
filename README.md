# T’es où ? Je suis là !

**Rassurer plutôt que surveiller.**

TesOu est une future application mobile familiale pour envoyer, en très peu
d’actions, de petits signes rassurants à ses proches. Le partage y est
volontaire et respectueux de la vie privée.

## État du projet

La version 0.5 en cours de test utilise Supabase pour créer une identité
anonyme sur chaque installation et associer deux proches par code.
La connexion nécessite le service TesOu, la table `profiles` et la fonction
`connect_by_code`. Les tests Flutter utilisent une identité simulée.

Le bouton « Je suis là » est un essai local. Il ne prévient personne.
Aucune position GPS n’est collectée.

### Vérification sur deux appareils Android

1. Installer le même APK de test sur deux appareils connectés à Internet.
2. Vérifier que chacun reçoit son propre code et que les codes diffèrent.
3. Avec l’accord des deux personnes, saisir le code du second sur le premier
   et appuyer sur « Associer ce proche ». Vérifier la confirmation.
4. Essayer « Je suis là » et vérifier que le message précise qu’il n’y a
   aucun envoi. Ne pas utiliser cette version pour signaler une arrivée réelle.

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
