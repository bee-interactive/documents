# Deploying the CloudKit schema to production

In development, CloudKit creates record types and fields the first time a record is saved. Production only accepts what has been deployed, so do this before distributing any version, and after each new field.

1. Run a Debug build signed with your team (Development environment), on a Mac signed in to iCloud.
2. Create a document, insert an image, then move the document to "Recently Deleted": the `Image` type and the `trashed` field are only created once they have a value.
3. Open the [CloudKit Console](https://icloud.developer.apple.com), container `iCloud.swiss.interactive.documents`, Development environment, Schema → Record Types: check `Document` and its six fields (`title` is encrypted), then `Image` and its `content` field.
4. Optionally, keep a copy of the schema in the repository:

   ```sh
   xcrun cktool save-token --type management
   xcrun cktool export-schema --team-id <team-id> --container-id iCloud.swiss.interactive.documents --environment development --output-file CloudKit/schema.ckdb
   ```

5. In the Console, choose "Deploy Schema Changes…", review the list, then click "Deploy".
6. Builds exported for distribution (Developer ID or App Store) use the Production environment: Xcode switches `aps-environment` and `icloud-container-environment` to it when signing the export.

In production, the schema can only grow: a deployed field or type can no longer be removed, and its type can no longer change. To change the format, add a new field or use `version`, and never modify an existing field.
