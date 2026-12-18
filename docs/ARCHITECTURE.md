# Architecture

TesOu utilise Flutter et Material 3, avec Android comme première cible.
L’organisation reste légère par fonctionnalités, sans créer de couches tant
qu’aucun besoin concret ne les justifie.

## Organisation de `lib/`

- `app/` assemble l’application : widget racine et thème global ;
- `core/exchange/` conserve le modèle et le transport local historiques,
  couverts par leurs tests mais non utilisés par la connexion Supabase actuelle ;
- `features/home/` regroupe les trois onglets et leurs parcours : journal,
  réponses, position ponctuelle, groupes, portraits, notifications et secours ;
- `shared/` reste réservé aux éléments ayant plusieurs usages réels ;
- `main.dart` reste le point d’entrée minimal.

Les services et composants propres à ces parcours restent dans `home/`.
Ils ne sont pas déplacés vers `core/` ou `shared/` uniquement pour répartir les
fichiers. L’identité de production est assemblée dans `home_screen.dart` ; les
tests injectent une identité et, si nécessaire, des services simulés.

## Dépendances

| Dépendance | Besoin |
| --- | --- |
| `material_ui` | Composants Material 3. |
| `supabase_flutter` | Session anonyme, association, signes et appels serveur. |
| `shared_preferences` | Choix locaux, sans transfert au serveur. |
| `firebase_core`, `firebase_messaging` | Notifications Android facultatives. |
| `geolocator` | Lecture unique d’une position après action volontaire. |
| `url_launcher` | Ouverture explicite du point dans une carte externe. |
| `app_links` | Réception d’un lien d’invitation au démarrage ou quand TesOu est ouvert. |
| `qr_flutter` | Dessin du QR code dans TesOu, à partir du même lien que le partage. |

Le sélecteur de portraits Android utilise le canal natif `tesou/portrait`.
Il renvoie une vignette JPEG réencodée, sans conserver l’original. Les autres
plateformes proposent les avatars, en attendant un sélecteur natif approprié.

Toute nouvelle dépendance doit répondre à un besoin concret que le SDK Flutter
ne satisfait pas simplement. Une fonctionnalité peut utiliser `core/` ou
`shared/`, mais jamais les détails internes d’une autre fonctionnalité.

## Serveur et données

`supabase/migrations/` versionne les tables, les règles d’accès et les fonctions
serveur. Les lectures et écritures sont limitées au profil et aux duos concernés.
Les coordonnées ponctuelles sont séparées des signes, leur accès expire au
serveur et une tâche planifiée nettoie les lignes expirées.

`supabase/functions/notify-here/` envoie les alertes génériques à partir d’un
signe enregistré. Un échec de notification ne doit pas réémettre le signe.
Les secrets serveur et de signature ne sont jamais intégrés à l’application.

Les invitations de duo contiennent une valeur aléatoire dans le fragment du
lien et le serveur ne stocke que son empreinte. La page web ne lit pas ce
fragment. L’acceptation vérifie l’expiration, lie l’invitation à un seul
destinataire et utilise le parcours d’association existant dans la même
transaction. Le renouvellement du code de partage invalide les invitations
précédentes du profil.

## Vérification

Les tests Flutter couvrent la logique et les parcours simulés, les tests SQL
les règles serveur, et la CI Android la compilation, les signatures et les
mises à jour sur émulateur avec des certificats jetables.
`docs/RECETTE_ANDROID.md` sépare ces résultats des essais sur appareils physiques,
encore nécessaires avant diffusion.

## Ajouter une fonctionnalité

1. Créer `lib/features/<nom_de_fonctionnalite>/`.
2. Y regrouper son interface et, lorsque le besoin apparaît, sa logique et ses
   modèles dans des sous-dossiers explicites.
3. Exposer seulement les widgets ou services nécessaires à l’assemblage.
4. Ajouter les tests correspondants sous `test/features/<nom>/`.
5. Ne déplacer un composant vers `shared/` qu’après l’apparition d’un second
   usage réel ; ne créer une abstraction dans `core/` que pour un besoin
   transversal avéré.
