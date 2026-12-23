# Déployer le schéma CloudKit en production

En développement, CloudKit crée les types et les champs au premier enregistrement. La production n'accepte que ce qui a été déployé : à faire avant toute version distribuée, et après chaque ajout de champ.

1. Lancer une version Debug signée avec l'équipe (environnement Development), connectée à un compte iCloud.
2. Créer un document, y insérer une image, puis le mettre dans « Supprimés récemment » : le type `Image` et le champ `trashed` ne sont créés qu'avec une valeur.
3. Ouvrir le [CloudKit Console](https://icloud.developer.apple.com), conteneur `iCloud.swiss.interactive.documents`, environnement Development, Schema → Record Types : vérifier `Document` et ses six champs (`title` chiffré), puis `Image` et son champ `content`.
4. Optionnel, garder une copie du schéma dans le dépôt :

   ```sh
   xcrun cktool save-token --type management
   xcrun cktool export-schema --team-id <équipe> --container-id iCloud.swiss.interactive.documents --environment development --output-file CloudKit/schema.ckdb
   ```

5. Dans le Console : « Deploy Schema Changes… », relire la liste, puis « Deploy ».
6. Les versions exportées pour la distribution (Developer ID ou App Store) utilisent l'environnement Production : Xcode y passe `aps-environment` et `icloud-container-environment` à la signature d'export.

En production, le schéma ne fait que grandir : un champ ou un type déployé ne peut plus être supprimé ni changer de type. Une évolution du format passe par un nouveau champ ou par `version`, jamais par une modification d'un champ existant.
