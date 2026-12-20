# CinéScout iOS

Application native SwiftUI pour iOS 17 et versions ultérieures, avec Liquid Glass sur iOS 26.

## Première utilisation

1. Dans **Sélection → Réglages → Jellyfin**, connectez-vous à votre serveur. Le serveur est prérempli. Dans **Jellyfin**, **Actualiser** relance la synchronisation.
2. Dans les [réglages API de TMDb](https://www.themoviedb.org/settings/api), récupérez votre jeton de lecture ou votre clé API v3. Saisissez cette valeur dans **Réglages → TMDb**, puis enregistrez.
3. Dans **Sélection**, fais glisser les affiches et touche la flèche circulaire pour renouveler les propositions. La loupe ouvre la recherche et la roue dentée les réglages.
4. **Explorer** combine 19 genres de films ou 16 genres de séries. Sélectionne « Au moins un » ou « Tous ensemble », exclus des genres et filtre par période, durée des films, langue, note, nombre de votes ou plateformes en France. Les deux catalogues gardent des filtres indépendants pendant la session.
5. Les suggestions utilisent les notes pondérées par le nombre de votes, la diversité des années, genres et formats, et, si activés, les goûts tirés de Jellyfin et des envies. Un appui long sur une affiche permet de demander « Plus comme ça ». Les titres masqués sont restaurables dans Réglages. La recherche directe reste exhaustive.

Le logo Jellyfin identifie l’intégration. Il est fourni par le [projet Jellyfin](https://github.com/jellyfin/jellyfin-ux/blob/master/branding/SVG/icon-transparent.svg) sous [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).

Le mot de passe Jellyfin sert à ouvrir la session. Le jeton Jellyfin et la clé TMDb sont conservés dans le trousseau iOS. CinéScout utilise TMDb et n’est ni approuvé ni certifié par TMDb.

## Recherche et sélections

Dans **Rechercher**, saisis le titre français ou original et choisis **Tout**, **Films**, **Séries** ou **Animes**. La recherche inclut aussi les titres présents dans Jellyfin.

Dans **Sélection**, **Au cinéma** présente les sorties françaises des 35 derniers jours et **En streaming** permet de filtrer par plateforme. Les fiches détaillent les offres en France par type. Les disponibilités proviennent de JustWatch via TMDb. **À redécouvrir** présente des titres plus anciens, des notes de CinéScout et des liens vers les critiques publiées.

## Roulette

Dans **Roulette**, choisis **1**, **3**, **5** ou **10** suggestions, puis sélectionne un ou plusieurs formats et genres. Les notes et nombres de votes proviennent de TMDb. Le tirage privilégie les titres bien notés. Sur dix choix, il vise deux classiques, six titres entre 2000 et les années récentes, et deux sorties des quatre dernières années. Si certaines périodes manquent de candidats, il limite les classiques à deux et les nouveautés à trois. Un tirage comprend au plus une œuvre antérieure à 1980. Les affiches occupent les dix secteurs d’une roue qui accélère puis ralentit. Le repère doré désigne le premier titre, avec un accès direct à sa fiche et aux envies. Les secteurs sans affiche affichent une icône. Le réglage Réduire les animations est pris en compte. L’historique local écarte les titres déjà tirés.

Avant chaque tirage, CinéScout synchronise toutes les vues accessibles au compte Jellyfin, y compris les vues masquées, puis vérifie le catalogue global du même compte. Les identifiants TMDb, le titre et l’année ainsi que les identifiants IMDb et TVDb disponibles servent au rapprochement. Les dossiers auxquels le compte n’a pas accès restent hors de portée. Aucun tirage ne démarre si l’inventaire échoue.

## Disponibilité via Prowlarr

Dans **Réglages → Prowlarr**, entrez l’adresse HTTPS de l’instance et la clé API de **Prowlarr → Paramètres → Général**, puis touchez **Vérifier et enregistrer**. CinéScout consulte les indexeurs torrent pour les films affichés et indique les résultats correspondants ainsi que les seeders signalés. La clé reste dans le trousseau iOS. Les demandes continuent de passer par Seerr.

## Demandes Seerr

Dans **Réglages → Seerr**, indiquez l’adresse HTTPS de votre instance et la clé API affichée dans **Seerr → Paramètres → Général**. Utilisez **Vérifier et enregistrer** pour tester l’accès. La clé donne des droits administrateur et reste dans le trousseau iOS.

Ouvrez un titre pour consulter ses détails TMDb, sa distribution et les suggestions similaires. Demandez un film ou choisissez les saisons d’une série, puis confirmez. Les demandes utilisent le profil standard de Seerr et son statut d’approbation. Seerr doit déjà être configuré avec Radarr pour les films ou Sonarr pour les séries.

## Compilation et installation

Dans GitHub Actions, ouvrez **Build iOS IPA** et choisissez **Run workflow**. Les mises à jour de `main` déclenchent également un build. Dans un run réussi, téléchargez **CineScout-unsigned-IPA** et extrayez `CineScout-unsigned.ipa`.

L’IPA pour iPhone est non signée. Sous Windows, [installez AltStore Classic avec AltServer](https://faq.altstore.io/altstore-classic/how-to-install-altstore-windows). Activez le **Mode développeur** sur l’iPhone, puis ouvrez **My Apps → +** dans AltStore Classic et sélectionnez l’IPA dans Fichiers. Gardez AltServer actif pendant l’installation. Avec un compte Apple gratuit, rafraîchissez la signature avant son expiration.

Pour ouvrir le projet dans Xcode 26 ou plus récent, installez XcodeGen et exécutez `xcodegen generate`. Sélectionnez votre équipe de signature et votre iPhone dans Xcode.
