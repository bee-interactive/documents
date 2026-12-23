# Documents

Documents pour macOS : on ouvre, on clique un document, on écrit. Pas de fichiers à gérer, pas de bouton Enregistrer, pas de compte. L'interface n'existe qu'en français.

![Documents](docs/documents.png)

## Prérequis

- macOS 26, Xcode 27, Swift 6
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) : le projet Xcode est généré depuis `project.yml` et n'est pas versionné

```sh
xcodegen generate
xcodebuild -project Documents.xcodeproj -scheme Documents -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO build
```

Sans signature, l'app fonctionne en local, sans iCloud.

### Signer avec son équipe

Créer `Local.xcconfig` à la racine, non versionné :

```
DEVELOPMENT_TEAM=ABCDE12345
DOCUMENTS_NOTARY_PROFILE=mon-profil
```

Le conteneur iCloud et l'identifiant `swiss.interactive.documents` appartiennent à Bee Interactive. Pour synchroniser avec une autre équipe, les remplacer dans `project.yml`, `Documents.entitlements`, `CloudRecords.swift` et `NetworkMonitor.swift`.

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
xcodebuild -project Documents.xcodeproj -scheme Documents -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO test
```

## Assistants (MCP)

`Documents.app/Contents/MacOS/Documents mcp` parle MCP sur l'entrée et la sortie standard. Ce processus transmet chaque appel à l'app par un socket Unix placé dans son conteneur (`Data/agent.sock`), et ouvre l'app en arrière-plan si elle est fermée. Seule l'app touche aux documents.

```sh
claude mcp add --scope user documents -- /Applications/Documents.app/Contents/MacOS/Documents mcp
```

- L'accès est fermé par défaut : Réglages → Assistants. « Connecter » demande l'accès au dossier de Claude, puis ajoute le serveur à `claude_desktop_config.json`.
- Un appel = une étape d'annulation. Aucun outil ne met un document à la corbeille.
- Ce qu'un assistant lit est envoyé à son fournisseur.
- Protocole et liaison : paquet [AgentKit](https://github.com/bee-interactive/agentkit).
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

Déploiement du schéma en production : [docs/cloudkit.md](docs/cloudkit.md).

## Icône

`Documents/AppIcon.icon` s'ouvre et se modifie dans Icon Composer.

## Version distribuée

```sh
scripts/release.sh
```

Le script archive, signe, notarise et vérifie `build/release/Documents.app`. L'équipe et le profil de notarisation viennent de `Local.xcconfig`.

## Licence

[MIT](LICENSE). Le nom et le logo Bee Interactive (`BeeMark`, `BeeWordmark`) n'en font pas partie.
