# Decisions

Choices made when a request left a question open.

## Editor

- An empty document always keeps one paragraph, with a fixed identifier: two Macs that start the same empty document do not create two paragraphs.
- Shift+Return inserts a line break in the same paragraph.
- The first row of a table is always the header. Its semibold weight comes from rendering, not from the text.
- Return on a selected image, divider or page break opens a paragraph after the object instead of deleting it.
- The down arrow, or a click below a table, image or divider at the end of the document, opens a paragraph.
- A triple click selects the text of the paragraph, without its ending.
- When the selection mixes several alignments, the toolbar shows that of the first paragraph.
- The spell checker underlines, it never replaces anything by itself. Automatic dashes, predictions and Apple's Writing Tools are turned off in the editor.
- Images are reduced to at most 2400 pixels and 6 MB.

## Window

- A single window and no tabs. Opening a file reuses the window.
- "Close" (Cmd+W) is added to the File menu.
- Narrow window: "Insert" moves into "…" first, then "Lists", then alignment. The style and text formatting always stay visible.
- Settings are split into five tabs in a sidebar: General, Sender, iCloud, Assistants and About. The window has a fixed size and nothing scrolls.
- At launch, the app reopens the last document, unless it is in the trash.

## Letters

- The date is aligned to the right. The address and the signature start at 118 mm.
- A letter whose subject is not filled in is called "Untitled" until it is.
- A place that is not filled in disappears along with the comma that follows it.
- Before printing or exporting, the app gives the number of empty fields and offers to fill them in, continue or cancel.

## Import, export and paste

- Word: headers, footers, notes and text boxes become plain text. Anything that could not be imported is reported.
- Markdown: colors, highlights and image sizes do not exist in this format and are lost. A page break becomes a `div` tag. Images are embedded in the file.
- An imported document takes its first line as its title, not the file name.
- When pasting, text colors are dropped along with fonts, sizes and backgrounds.
- A table copied from a spreadsheet becomes a table. Plain text separated by tabs stays text.

## History and sync

- Before a version is restored, the current one goes into the history: it is always possible to go back.
- Unused images are cleaned up once per launch, after a full sync, or right away without iCloud. An image less than 24 hours old is never deleted.
- The history stays local. A permanently deleted document also loses its history.
- The device identifier is tied to the machine: a Mac cloned with Migration Assistant gets a new one, otherwise two changes to the same paragraph would pass for a single one.
- Changes from other Macs are fetched at launch and each time the app becomes active again, without waiting for a notification.

## Assistants

- An assistant reads and writes Markdown, block by block. No tool rewrites a whole document: colors, highlights, indents and image sizes do not exist in Markdown and would be lost.
- In a rewritten block, colors follow their words.
- An empty letter field is written `{{Field name}}`, in both directions.
- Before an assistant's first change, the document goes into the history. This happens again after 10 minutes without the assistant, or after a manual change.
- A document created by an assistant does not take the place of the one on screen.
- The sender's field is called "Your postcode and town", so that it is not confused with the recipient's.

## Languages

- The app is in French and English. It follows the languages of macOS by default. Any other language gives English.
- The language can be chosen in Settings. The choice is stored where System Settings stores its own per-app language, so both always agree. It applies after a relaunch.
- When relaunching, the new instance waits until the old one has quit: two instances never open the documents at the same time.
- Letters, dates, smart quotes, the spell checker and the sample documents follow the language of the app. An existing document is never translated.
- The English sample documents have their own identifiers: two Macs in two languages do not mix their texts.
- The tools given to assistants are still described in French.
