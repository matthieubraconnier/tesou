# T’es où ? Je suis là !

**Rassurer plutôt que surveiller.**

TesOu est une future application mobile familiale pour envoyer, en très peu
d’actions, de petits signes rassurants à ses proches. Le partage y est
volontaire et respectueux de la vie privée.

## État du projet

La version 0.31.0 utilise Supabase pour créer une identité
anonyme sur chaque installation et associer deux proches par code.
La connexion nécessite le service TesOu, la table `profiles` et la fonction
`connect_by_code`. Les tests Flutter utilisent une identité simulée.

Les boutons « Coucou », « Je suis là », « Je pars » et « Bien arrivé » envoient le signe choisi au seul duo sélectionné.
Le serveur confirme l’enregistrement, sans garantie de lecture. Les signes ordinaires ne transmettent aucune position. Le partage de position est une option séparée, à durée limitée, disponible après confirmation. Les notifications sont facultatives.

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

## Mises à jour Android privées

Les APK debug des demandes de fusion utilisent des signatures temporaires.
Ne pas désinstaller une application contenant des données à conserver.
La première installation durable nécessite une transition depuis le debug.
Une clé de signature ne restaure aucune session perdue.

1. Sur un PC Windows de confiance avec .NET Framework 4.8, désactiver la
   synchronisation et l’historique du presse-papiers. Exécuter sur ce PC
   le script local scripts/Prepare-TesOu.ps1 après relecture.
2. Sauvegarder TesOu.p12 hors du PC dans un emplacement chiffré et son mot de
   passe séparément. La copie DPAPI est liée au profil Windows.
3. Pour enregistrer la signature, utiliser GitHub CLI connecté à github.com
   avec un compte administrateur du dépôt. Depuis Windows PowerShell, exécuter
   `./scripts/Prepare-TesOu.ps1 -Publish`. Cette option peut aussi servir dès
   la première exécution. Le script demande confirmation avant enregistrement
   dans matthieubraconnier/tesou. Le mot de passe seul passe par le presse-papiers.
   GitHub CLI reçoit le secret par entrée standard. Une empreinte différente ou
   un secret isolé bloque la procédure. Ne jamais coller le secret dans le chat.
4. Après revue et fusion humaine, lancer TesOu Android signed depuis main.
   Conserver ce workflow pour maintenir les numéros de version croissants.
   Seul TesOu-signed contient le paquet à distribuer.
5. Pour la recette, installer deux builds signés successifs sur un appareil
   de test sans désinstallation. Vérifier le code, les duos, les surnoms et
   la réception des notifications. Ne pas remplacer un certificat perdu.

## Transfert facultatif

Créer un code de secours à partir de la version 0.8 avant toute désinstallation.
Ce secret est valable une seule fois et sa régénération invalide le précédent.
Le saisir sur une installation vierge, avant toute nouvelle association ou
création de code de secours. Le serveur transfère les relations et les signes
vers le nouveau profil anonyme et retire le jeton de notification précédent.
Les surnoms locaux ne suivent pas. Le transfert ne supprime pas les données
locales d’un téléphone perdu. Les versions antérieures ne génèrent pas de code.

## Repères de la version 0.9

Accueil permet de choisir le destinataire et d’envoyer les quatre signes.
Le départ ou l’arrivée affiché correspond au dernier de ces deux signes
envoyé à cette personne, avec sa date. Aucun suivi de position.
Proches regroupe les duos, les surnoms et le code de partage.
Réglages contient les notifications Android et le code de secours.
Changer d’onglet efface la sélection du destinataire.

## Version 0.10

Appliquer la migration duo_summary avant installation. Dans Proches, toucher un
nom sélectionne le destinataire sur l’accueil. Le crayon permet de le renommer.
Une fois le duo choisi, l’accueil montre le dernier signe de cette personne
et les derniers départs ou arrivées déclarés dans chaque sens. Désélectionner
le duo rétablit le dernier signe global. Ces horaires correspondent aux
déclarations des proches et ne permettent pas de connaître leur position.

## Version 0.11

Après avoir choisi un proche, toucher « Voir le journal » sous le dernier signe. Les 30 derniers signes du duo sont chargés à la demande, sans stockage local supplémentaire. Chaque ligne indique qui a envoyé le signe et à quelle heure locale. Aucun trajet n’est déduit automatiquement.

## Test automatique de mise à jour Android

La vérification sur émulateur Android 14 utilise deux compilations du même
code Flutter avec des numéros successifs et une clé jetable commune. Elle
vérifie le refus d'une autre signature, puis la présence d'un fichier témoin
privé après la mise à jour. Aucun profil réel n'est utilisé. Ce test ne
vérifie ni la reconnexion au serveur ni les notifications. Les deux APK
signés pour ce contrôle restent sur la machine de test.

### Reprendre la préparation de la signature sous Windows

Avec le même compte Windows, relancer le script reprend la clé existante.
En cas de fichier manquant ou illisible, conserver le dossier et arrêter la
procédure. Le script demande le chemin complet de la copie de TesOu.p12
sur un support externe chiffré. Il compare le contenu des fichiers mais ne
peut pas garantir que le support est distinct ou chiffré. Conserver le mot
de passe séparément. Ne transmettre ni le fichier ni le secret par messagerie.

## Version 0.12

Après création du code de secours, « Vérifier ma copie » compare les 40 caractères localement. La vérification ne consomme pas le code et ne garantit pas sa disponibilité future. Le retour demande confirmation avant de masquer le code.

## Version 0.13

En cas de réponse perdue après restauration, TesOu relit le code de partage du profil. La vérification ne renvoie jamais le code de secours. Si le réseau est indisponible, toucher « Vérifier mon profil » au retour de la connexion.

## Version 0.14

Chaque signe porte un identifiant unique. Après une réponse réseau perdue, TesOu recherche ce signe dans le duo sans refaire l’envoi. En cas de doute, consulter le journal avant de renvoyer le signe.

## Version 0.15

Accueil avec initiales locales et destinataire explicite, journal intégré au dernier signe. Les trajets restent accessibles en dessous. La capture de démonstration utilise un point d’entrée séparé et trois profils fictifs.

## Version 0.16

La désactivation des notifications est mémorisée avant le retrait du jeton. Si le réseau est indisponible, la suppression est retentée au retour dans TesOu et après une minute. Des alertes restent possibles avant confirmation.

## Version 0.17

La page de secours active la protection des captures Android. Le code affiché se masque à la perte de focus. Android 13 et ultérieur reçoit aussi la consigne de masquer l’aperçu de TesOu dans les applications récentes. Le presse-papiers reste sous le contrôle du téléphone.

## Version 0.18

Les deux appareils doivent disposer de la version 0.18 pour échanger les nouveaux signes. Choisir un duo puis « T’es où ? ». La réponse est facultative. Les lieux sont des messages choisis manuellement, sans coordonnées GPS. L’alerte sur écran verrouillé reste générique. Appliquer where_types puis where_signs avant le déploiement. La fonction duo_summary historique reste inchangée.

## Version 0.19

Un point d’interrogation marque chaque duo dont le dernier signe reçu est une question sans réponse confirmée via « Répondre ». Seule la date de la question traitée est mémorisée localement par duo. Ce repère ne suit pas une réinstallation et ne constitue pas un accusé de lecture. Les anciens échanges restent consultables dans le journal.

## Version 0.20

Une nouvelle réception ne masque plus la question précédente. La dernière demande du duo reste accessible parmi les 30 signes du journal. Les réponses manuelles de lieu ou de trajet proposées par la feuille de réponse la clôturent. Pour « Je suis là », le statut reste local afin de distinguer les envois spontanés. Appliquer duo_questions avant installation.

## Version 0.21

Dans Proches, le bouton de retrait demande confirmation. Le retrait coupe les échanges du duo et renouvelle le code de partage de la personne qui le demande. Les anciens signes restent en base et peuvent réapparaître après une nouvelle association. Ce retrait ne bloque pas définitivement la personne. Appliquer disconnect_duo avant installation.

## Préparation Google Play

Le workflow manuel de distribution produit TesOu.apk et TesOu.aab avec le même
numéro de compilation et une somme SHA-256 par fichier. Le paquet AAB est
destiné à la Play Console. Aucun dépôt automatique. La validation sur émulateur
utilise une clé jetable pour le paquet et les APK dérivés. Avant toute diffusion,
vérifier le certificat de signature des applications dans Play Console. Une
clé d’import seule ne garantit pas la compatibilité avec les APK hors boutique.

## Version 0.22

Appliquer active_duo_history pour restreindre les lectures aux duos actifs. Un retrait distant ferme le journal à la prochaine synchronisation réussie. Hors ligne, une page déjà chargée peut rester visible. Les signes sont conservés et redeviennent accessibles en cas de nouvelle association.

## Version 0.23

Sur Android, répondre à « T’es où ? » peut inclure un point fixe après accord.
Geolocator lit une seule position au premier plan sur action explicite.
url_launcher ouvre une carte externe sur demande du destinataire.
Aucun abonnement de position. Aucun point dans le journal, le signal « Je suis là »
et l’alerte restent ordinaires. L’heure du serveur limite la lecture à 15 minutes.
Une tâche planifiée supprime les lignes expirées chaque minute. Les sauvegardes
techniques et les copies faites par le destinataire ne sont pas effacées par
un retrait. Le retrait exige une connexion. Appliquer temporary_point avant
les essais. Vérifier les autorisations et le parcours sur deux appareils réels
avant diffusion. Mettre à jour la déclaration de confidentialité de la boutique.

## Version 0.24

Dans Proches, crée, renomme ou supprime des groupes sur ce téléphone.
Un duo peut figurer dans plusieurs groupes. Les groupes sont des filtres
locaux de la liste des destinataires, sans invitation ni envoi collectif.
Changer de filtre désélectionne le destinataire. Les demandes et partages
restent accessibles. Les groupes vides disparaissent. Les noms et les
identifiants de duo ne sont pas transférés par le code de secours.

## Version 0.25

Dans Proches, touche le portrait à gauche du nom, choisis un avatar ou une
photo, vérifie l’aperçu puis enregistre. Le portrait reste local et ne suit
pas le code de secours. Retirer le portrait conserve le duo et la photo source.
Un duo supprimé perd sa vignette lors du retrait ou à la prochaine actualisation
réussie. Le sélecteur Android fournit une seule image sans permission de lecture
de la galerie. Le canal tesou/portrait renvoie un JPEG carré de 128 pixels
réencodé en mémoire. Aucun original n’est enregistré par TesOu. Sur les autres
plateformes, seuls les avatars sont proposés en attendant un sélecteur natif.

## Version 0.26

Accueil illustré, encre noire et ballon rouge. L’avion en papier accompagne
la question « T’es où ? ». Les quatre signes rapides et les choix de destinataire
restent explicites. En grands caractères, le titre et les actions se réorganisent
sur une colonne. La fresque est intégrée à l’application, sans requête réseau.

## Version 0.27

Sur la fresque d’accueil, la petite fille court avec son chien, le ballon
rouge à la main. La description pour lecteur d’écran suit cette nouvelle
scène. Les commandes et la disposition de la version 0.26 sont conservées.

## Version 0.28

Les onglets Proches et Réglages reprennent la fresque de l’accueil.
Le code à partager est réservé à Proches. Réglages explique le rôle du
code de secours, les données qui restent locales et le partage ponctuel.
Les captures de démonstration utilisent des profils fictifs sans serveur.

## Version 0.29

Le journal et la feuille de réponse reprennent la fresque et les accents rouges
des trois onglets. Dans le journal, le prénom reste dans le contenu défilant
et les signes envoyés et reçus gardent leur auteur et leur heure explicites.
Les quatre réponses volontaires sont présentées séparément du partage de
position. Les parcours restent défilants avec les grands caractères.

## Version 0.30

L’écran du code de secours reprend la fresque et respecte les zones réservées
au système du téléphone. Les boutons des écrans secondaires utilisent le même
rouge que l’accueil. Les confirmations peuvent défiler, y compris leur titre,
pour garder les actions accessibles avec de grands caractères ou le clavier ouvert.
Le code secret reste masqué lors d’une interruption et sa copie se vérifie localement.
Un message d’échec de récupération ou de vérification est amené à l’écran pour
rester lisible après défilement, avec le clavier ou les grands caractères.

## Préparation des essais réels — 15 décembre 2026

Le serveur a passé les neuf fichiers de tests SQL, dont un nouveau contrôle
d’intégrité des signes. La permission de mise à jour est limitée au marqueur
de lecture du destinataire ; le contenu et les acteurs d’un signe enregistré
sont protégés. Les privilèges d’administration inutiles ont été retirés aux
rôles de l’application. Les données de test ont été annulées en fin de transaction.

Le précontrôle en lecture seule `supabase/checks/readiness.sql` a passé ses
28 vérifications. Le nettoyage programmé des positions expirées est actif et
sa dernière exécution a réussi. Le code de la fonction de notification déployée
correspond au dépôt, avec vérification JWT activée.

Le [parcours complet d’essai Android](docs/RECETTE_ANDROID.md) distingue les
contrôles déjà exécutés de ceux à réaliser sur téléphones : réception des
notifications, autorisations, position et restauration réelle. La signature
durable reste à préparer avant une distribution élargie.

## Version 0.30.1

Les règles Android excluent explicitement les données locales des sauvegardes
cloud et des transferts Android vers Android, en complément de allowBackup=false.
Le contrôle de distribution vérifie aussi les attributs du manifeste compilé.
La configuration des autorisations, des sauvegardes et de l’initialisation
automatique Firebase est contrôlée dans la CI, avec dix tests de garde-fous.
Ces règles ne changent pas la mise à jour normale d’une installation existante.

Sur Android antérieur à 9, le décodage des portraits initialise le facteur
d’échantillonnage à 1 avant de l’utiliser comme diviseur. L’essai réel de sélection
d’une photo sur ces appareils reste dans le parcours manuel.

## Essais réels — 16 décembre 2026

Matthieu a effectué une première passe guidée sur deux téléphones. Les résultats
rapportés couvrent les signes et le journal, les notifications et leur arrêt,
la récupération après réinstallation, les réponses volontaires, le partage de
position et son refus, son retrait et son expiration, les coupures réseau,
les choix locaux, une photo de portrait et les grands caractères.
Le [compte rendu détaillé](docs/ESSAIS_ANDROID_2026-12-16.md) distingue les premiers
échanges avec l’ancienne version des essais après passage des deux appareils
à 0.30.1. Les modèles et versions Android restent à renseigner.

La mise à jour directe de l’ancienne version a été refusée par Android avec
« Application non installée ». Un conflit de signature est suspecté, sans
diagnostic système permettant de le confirmer. L’essai a continué après
confirmation que l’installation ne contenait que des données de test, puis
désinstallation et récupération volontaire du duo et des signes. Ce parcours
réussi ne valide pas une mise à jour sans désinstallation. La signature durable
et son essai de mise à jour restent nécessaires avant distribution.

L’idée d’une carte consultable dans TesOu est consignée dans [V2.md](V2.md),
sans mise en œuvre ni extension du périmètre pendant cette recette.

## Version 0.30.2

L’icône Android représente la petite fille joyeuse avec son ballon-cœur rouge,
sur fond crème. Cinq tailles PNG couvrent les anciens lanceurs ; Android 8 et
ultérieur dispose d’une icône adaptative avec une marge de sécurité pour les
masques circulaires ou arrondis. Le fichier source et l’aperçu sont dans
`assets/branding/`, avec les indications de génération. Le script
`scripts/export_launcher_icons.py` reproduit les tailles et le cadrage avec
Pillow, sans dépendance supplémentaire dans l’application Flutter.

Le changement d’icône sera visible après installation d’une nouvelle version.
La signature durable reste nécessaire pour préparer les mises à jour privées.

## Version 0.31.0

Dans **Proches → Inviter un proche**, partager un lien ou afficher son QR code.
L’invitation est valable 24 h et le duo apparaît après l’acceptation.
Appliquer la migration `duo_invitations` et servir `invitations-web/` sur
`tesou-invitations.vercel.app` avant la recette Android. Le fichier
`assetlinks.json` contient l’empreinte publique du certificat durable.
