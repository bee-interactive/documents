import AgentKit
import DocCore

public enum DocumentTool: String, AgentTool {
    case listDocuments = "list_documents"
    case readDocument = "read_document"
    case createDocument = "create_document"
    case createLetter = "create_letter"
    case fillFields = "fill_fields"
    case insertBlocks = "insert_blocks"
    case replaceBlocks = "replace_blocks"
    case replaceText = "replace_text"
    case deleteBlocks = "delete_blocks"
    case moveBlocks = "move_blocks"
    case formatBlocks = "format_blocks"
    case updateDocument = "update_document"
    case showDocument = "show_document"

    public static let app = AgentApp(name: "documents", title: "Documents")

    public static let kinds = named(TextKind.allCases)
    public static let alignments = named(ParagraphAlignment.allCases)
    public static let formats = named(PageFormat.allCases)
    public static let fonts = named(DocumentFont.allCases)
    public static let templates = named(LetterTemplate.allCases)
    public static let inkNames = ["gray", "red", "orange", "green", "blue", "purple", "pink"]
    public static let highlightNames = ["gray", "green", "yellow", "blue", "pink", "purple", "orange"]
    public static let inks = Dictionary(uniqueKeysWithValues: zip(inkNames, TextColor.inks))
    public static let highlights = Dictionary(uniqueKeysWithValues: zip(highlightNames, TextColor.highlights))

    static func named<Value: RawRepresentable<String>>(_ values: [Value]) -> [String: Value] {
        Dictionary(uniqueKeysWithValues: values.map { ($0.rawValue, $0) })
    }

    public static let instructions = """
    Documents est l’app de traitement de texte ouverte sur ce Mac. Chaque appel modifie le document sous les yeux de la personne, \
    qui peut l’annuler avec Cmd-Z. Un document est une suite de blocs : paragraphes, titres, éléments de liste, tableaux, images. \
    Chaque bloc a un identifiant, donné par read_document. Modifie seulement les blocs concernés, ne réécris jamais tout un document. \
    Le contenu s’écrit en Markdown : # titre, ## sous-titre, ### intertitre, **gras**, *italique*, <u>souligné</u>, ~~barré~~, \
    [lien](https://…), - puce, 1. numéro, - [ ] case à cocher, > citation, tableaux, --- pour un séparateur, \
    <div style="page-break-after: always"></div> pour un saut de page. Une ligne vide sépare deux paragraphes. \
    Couleurs et alignements passent par format_blocks. {{Nom du client}} est un champ à compléter, que fill_fields remplit. \
    Le premier texte du document lui donne son titre. Pour une lettre, pars de create_letter : \
    l’expéditeur vient des réglages de l’app, ne le demande pas et ne l’invente pas. \
    Ne remplis pas un champ dont tu ignores la valeur : laisse-le et signale-le. \
    Après create_document ou create_letter, appelle show_document pour l’afficher.
    """

    public var title: String {
        switch self {
        case .listDocuments: "Lister les documents"
        case .readDocument: "Lire un document"
        case .createDocument: "Créer un document"
        case .createLetter: "Créer une lettre"
        case .fillFields: "Compléter les champs"
        case .insertBlocks: "Ajouter du contenu"
        case .replaceBlocks: "Réécrire des blocs"
        case .replaceText: "Remplacer un texte"
        case .deleteBlocks: "Supprimer des blocs"
        case .moveBlocks: "Déplacer des blocs"
        case .formatBlocks: "Mettre en forme"
        case .updateDocument: "Modifier un document"
        case .showDocument: "Afficher un document"
        }
    }

    public var summary: String {
        switch self {
        case .listDocuments:
            "Liste les documents, du plus récemment modifié au plus ancien, et indique lequel est affiché."
        case .readDocument:
            "Lit les blocs d’un document. `fields` liste les champs encore vides. Si `next` est présent, la suite se lit avec `from`."
        case .createDocument:
            "Crée un document, avec un contenu facultatif. Renvoie son identifiant."
        case .createLetter:
            "Crée une lettre à la suisse, avec l’expéditeur, la date du jour et les formules de politesse. Renvoie les champs encore vides."
        case .fillFields:
            "Remplit des champs {{…}}. Un champ présent plusieurs fois est rempli partout. Renvoie les champs encore vides."
        case .insertBlocks:
            "Ajoute du contenu avant ou après un bloc, ou à la fin du document."
        case .replaceBlocks:
            "Réécrit des blocs. L’alignement et les couleurs du texte inchangé sont conservés. Un bloc peut devenir plusieurs blocs."
        case .replaceText:
            "Remplace chaque occurrence exacte d’un texte, sans toucher à sa mise en forme."
        case .deleteBlocks:
            "Supprime des blocs."
        case .moveBlocks:
            "Déplace des blocs, dans l’ordre donné, avant ou après un autre."
        case .formatBlocks:
            "Change l’apparence de blocs, ou seulement d’un texte dans ces blocs. Seules les propriétés données changent."
        case .updateDocument:
            "Change le titre, le format de page ou la police d’un document."
        case .showDocument:
            "Affiche un document dans la fenêtre de Documents."
        }
    }

    public var isReadOnly: Bool {
        self == .listDocuments || self == .readDocument
    }

    public var isDestructive: Bool {
        self == .deleteBlocks || self == .replaceBlocks || self == .replaceText
    }

    public var required: [String] {
        switch self {
        case .listDocuments, .createDocument: []
        case .createLetter: ["template"]
        case .readDocument, .updateDocument, .showDocument: ["document"]
        case .fillFields: ["document", "fields"]
        case .insertBlocks: ["document", "markdown"]
        case .replaceBlocks: ["document", "edits"]
        case .replaceText: ["document", "find", "replacement"]
        case .deleteBlocks, .moveBlocks, .formatBlocks: ["document", "blocks"]
        }
    }

    public var properties: [String: JSONValue] {
        let document = Self.field("string", "Identifiant donné par list_documents ou à la création.")
        let after = Self.field("string", "Identifiant du bloc qui précède.")
        let before = Self.field("string", "Identifiant du bloc qui suit.")
        let markdown = Self.field("string", "Contenu en Markdown.")
        let fields: JSONValue = [
            "type": "object",
            "additionalProperties": ["type": "string"],
            "description": "Valeur en Markdown par nom de champ. Une ligne vide sépare deux paragraphes. \"\" retire un champ inutile.",
        ]
        let blocks: JSONValue = ["type": "array", "items": ["type": "string"], "minItems": 1, "description": "Identifiants de blocs."]
        switch self {
        case .listDocuments:
            return ["query": Self.field("string", "Ne garde que les documents qui contiennent ce texte.")]
        case .readDocument:
            return [
                "document": document,
                "query": Self.field("string", "Ne renvoie que les blocs qui contiennent ce texte."),
                "from": Self.field("string", "Identifiant du premier bloc à lire."),
                "styles": Self.field("boolean", "Renvoie aussi les couleurs et les surlignages. false par défaut."),
            ]
        case .createDocument:
            return [
                "markdown": markdown,
                "title": Self.field("string", "Seulement si le titre doit différer du premier texte."),
                "format": Self.choice(Self.formats.keys.sorted(), "Format de page. a4 par défaut."),
                "font": Self.choice(Self.fonts.keys.sorted()),
            ]
        case .createLetter:
            return ["template": Self.choice(Self.templates.keys.sorted(), Self.templateGuide), "fields": fields]
        case .fillFields:
            return ["document": document, "fields": fields]
        case .insertBlocks:
            return ["document": document, "markdown": markdown, "after": after, "before": before]
        case .replaceBlocks:
            return [
                "document": document,
                "edits": [
                    "type": "array",
                    "minItems": 1,
                    "items": [
                        "type": "object",
                        "properties": ["block": Self.field("string", "Identifiant du bloc."), "markdown": markdown],
                        "required": ["block", "markdown"],
                        "additionalProperties": false,
                    ],
                ],
            ]
        case .replaceText:
            return [
                "document": document,
                "find": Self.field("string", "Texte exact, sans Markdown."),
                "replacement": Self.field("string", "Texte simple."),
                "blocks": ["type": "array", "items": ["type": "string"], "description": "Limite le remplacement à ces blocs."],
            ]
        case .deleteBlocks:
            return ["document": document, "blocks": blocks]
        case .moveBlocks:
            return ["document": document, "blocks": blocks, "after": after, "before": before]
        case .formatBlocks:
            return [
                "document": document,
                "blocks": blocks,
                "text": Self.field("string", "Limite le gras, l’italique et les couleurs à ce texte exact."),
                "style": Self.choice(Self.kinds.keys.sorted(), "Style de paragraphe."),
                "alignment": Self.choice(Self.alignments.keys.sorted()),
                "level": ["type": "integer", "minimum": 0, "maximum": .number(.init(TextKind.maximumLevel)), "description": "Niveau dans une liste."],
                "checked": Self.field("boolean", "Coche ou décoche une case."),
                "bold": ["type": "boolean"],
                "italic": ["type": "boolean"],
                "underline": ["type": "boolean"],
                "strikethrough": ["type": "boolean"],
                "text_color": Self.clearableChoice(Self.inkNames, "Couleur du texte. null pour l’enlever."),
                "highlight": Self.clearableChoice(Self.highlightNames, "Surlignage. null pour l’enlever."),
            ]
        case .updateDocument:
            return [
                "document": document,
                "title": ["type": ["string", "null"], "description": "Nouveau titre. null pour reprendre le premier texte."],
                "format": Self.choice(Self.formats.keys.sorted()),
                "font": Self.choice(Self.fonts.keys.sorted()),
            ]
        case .showDocument:
            return ["document": document]
        }
    }

    static var templateGuide: String {
        LetterTemplate.allCases.map { template in
            let engine = DocumentEngine(document: TextDocument(contents: template.letter(sender: .complete).blocks), clock: HybridLogicalClock(node: DocumentID().uuid))
            return "\(template.rawValue) (\(template.title)) a pour champs : \(engine.fields.joined(separator: ", "))."
        }.joined(separator: " ")
    }
}

extension Sender {
    static let complete = Sender(name: "-", address: "-", city: "-")
}
