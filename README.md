# Documents

Documents pour macOS : on ouvre, on clique un document, on écrit. Pas de fichiers à gérer, pas de bouton Enregistrer, pas de compte.

## Prérequis

- macOS 26, Xcode 27, Swift 6
- [AgentKit](../AgentKit), à côté de ce dépôt
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) : le projet Xcode est généré depuis `project.yml` et n'est pas versionné

```sh
xcodegen generate
open Documents.xcodeproj
```

## Structure

| Dossier | Rôle |
| --- | --- |
| `DocumentsKit/Sources/DocCore` | Modèle (blocs à identifiants stables, horloge hybride, registres), édition, fusion, pagination, modèles de lettres, conversions Word, Markdown et HTML |
| `DocumentsKit/Sources/DocStore` | Archive des documents, images, historique, stockage local, synchronisation CloudKit |
| `DocumentsKit/Sources/DocAgent` | Outils donnés aux assistants, lecture de leurs paramètres, passage du Markdown aux blocs |
| `Documents` | App : fenêtre SwiftUI, éditeur AppKit (TextKit 1), barre latérale, barre d'outils |
| `DocumentsTests`, `DocumentsKit/Tests` | Tests |

Le module Swift de l'app s'appelle `DocumentsApp`. Les choix pris en cours de route sont dans `DECISIONS.md`.

## Tests

```sh
cd DocumentsKit && swift test
xcodebuild -project Documents.xcodeproj -scheme Documents -derivedDataPath build/DerivedData -allowProvisioningUpdates test
```

## Assistants (MCP)

`Documents.app/Contents/MacOS/Documents mcp` parle MCP sur l'entrée et la sortie standard. Ce processus transmet chaque appel à l'app par un socket Unix placé dans son conteneur (`Data/agent.sock`), et ouvre l'app en arrière-plan si elle est fermée. Seule l'app touche aux documents.

```sh
claude mcp add --scope user documents -- /Applications/Documents.app/Contents/MacOS/Documents mcp
```

- L'accès est fermé par défaut : Réglages → Assistants. « Connecter » demande l'accès au dossier de Claude, puis ajoute le serveur à `claude_desktop_config.json`.
- Un appel = une étape d'annulation. Aucun outil ne met un document à la corbeille.
- Protocole et liaison : paquet `AgentKit`.
- Outils : `DocumentTool.swift` (définitions), `AgentDesk.swift` (exécution).

## Stockage local

Tout est dans `~/Library/Containers/swiss.interactive.documents/Data/Library/Application Support/Documents/` :

| Chemin | Contenu |
| --- | --- |
| `Documents/<uuid>.document` | Un document : JSON compact compressé en LZFSE, préfixé `DCMT` et d'un numéro de version |
| `Images/<uuid>` | Une image, référencée par son identifiant |
| `History/<uuid>/` | Les versions d'un document, 50 au maximum, préfixées `DCHV`. Elles restent sur ce Mac |
| `Sync/ledger.plist` | L'état de la synchronisation |

## Synchronisation iCloud

- Conteneur `iCloud.swiss.interactive.documents`, base privée, zone `Documents`, gérée par `CKSyncEngine`.
- Un enregistrement `Document` par document, nommé d'après l'UUID du document :

| Champ | Type | Contenu |
| --- | --- | --- |
| `title` | String chiffrée | Titre |
| `created` | Date/Time | Création |
| `modified` | Date/Time | Dernière modification |
| `trashed` | Date/Time | Date de mise à la corbeille, absent sinon |
| `version` | Int(64) | Version du format de l'archive |
| `content` | Asset | Archive complète du document |

- Un enregistrement `Image` par image, nommé `image-<uuid>` :

| Champ | Type | Contenu |
| --- | --- | --- |
| `content` | Asset | Fichier de l'image |

- Fusion bloc par bloc : chaque bloc est un registre « le plus récent gagne », daté par une horloge logique hybride. Titre, ordre, format, police et corbeille fusionnent de la même manière, avec des pierres tombales pour les suppressions.
- Même paragraphe modifié des deux côtés : la modification la plus récente gagne, l'autre version va dans l'historique.
- Une modification distante du paragraphe en cours d'écriture attend la fin de la frappe.
- Une image n'est supprimée que si aucun document, corbeille et historique compris, ne l'utilise.
- Les modifications partent environ 2 s après la dernière frappe. Un conflit renvoyé par le serveur est fusionné puis renvoyé.
- Changement de compte iCloud : rien n'est mélangé ni effacé sans choix explicite (« Fusionner » ou « Remplacer » dans la barre latérale).
- Sans l'autorisation iCloud, l'app fonctionne entièrement en local.

## Déployer le schéma CloudKit en production

En développement, CloudKit crée les types et les champs au premier enregistrement. La production n'accepte que ce qui a été déployé : à faire avant toute version distribuée, et après chaque ajout de champ.

1. Lancer une version Debug signée avec l'équipe (environnement Development), connectée à un compte iCloud.
2. Créer un document, y insérer une image, puis le mettre dans « Supprimés récemment » : le type `Image` et le champ `trashed` ne sont créés qu'avec une valeur.
3. Ouvrir le [CloudKit Console](https://icloud.developer.apple.com), conteneur `iCloud.swiss.interactive.documents`, environnement Development, Schema → Record Types : vérifier `Document` et ses six champs (`title` chiffré), puis `Image` et son champ `content`.
4. Optionnel, garder une copie du schéma dans le dépôt :

   ```sh
   xcrun cktool save-token --type management
   xcrun cktool export-schema --team-id XXXXXXXXXX --container-id iCloud.swiss.interactive.documents --environment development --output-file CloudKit/schema.ckdb
   ```

5. Dans le Console : « Deploy Schema Changes… », relire la liste, puis « Deploy ».
6. Les versions exportées pour la distribution (Developer ID ou App Store) utilisent l'environnement Production : Xcode y passe `aps-environment` et `icloud-container-environment` à la signature d'export.

En production, le schéma ne fait que grandir : un champ ou un type déployé ne peut plus être supprimé ni changer de type. Une évolution du format passe par un nouveau champ ou par `version`, jamais par une modification d'un champ existant.

## Icône

`Documents/AppIcon.icon` s'ouvre et se modifie dans Icon Composer.

## Version distribuée

```sh
scripts/release.sh
```

Le script archive, signe, notarise et vérifie `build/release/Documents.app`. Le profil de notarisation se change avec `DOCUMENTS_NOTARY_PROFILE`.
