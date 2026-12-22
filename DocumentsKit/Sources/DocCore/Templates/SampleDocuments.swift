import Foundation

public enum TravelDocument {
    public static let id = DocumentID(UUID(uuidString: "3C7D1F40-6A2B-4E85-A000-202704100001")!)
    public static let stamp = Timestamp(wallTime: 1, node: Timestamp.zero.node)

    static let contents: [BlockContent] = [
        .text(TextBlock(.title, "Lisbonne en avril")),
        .text(TextBlock(.body, "Neuf jours entre Lisbonne, Sintra et Porto, du 10 au 18 avril 2027. " + StyledText("Tout se fait à pied ou en train", style: InlineStyle(.bold)) + ", avec une seule valise chacun.")),
        .text(TextBlock(.heading, "À réserver")),
        .text(TextBlock(.checkbox, "Vol aller, TAP 204", isChecked: true)),
        .text(TextBlock(.checkbox, "Hôtel à l’Alfama, trois nuits", isChecked: true)),
        .text(TextBlock(.checkbox, "Train pour Porto, gare de Santa Apolónia")),
        .text(TextBlock(.checkbox, "Cours de surf à Costa da Caparica")),
        .text(TextBlock(.heading, "Le programme")),
        .table(TableBlock(rows: [
            [TableCell("Date"), TableCell("Étape"), TableCell("Lieu")],
            [TableCell("10 avril"), TableCell("Arrivée et promenade"), TableCell("Alfama")],
            [TableCell("11 avril"), TableCell("Musée de l’azulejo"), TableCell("Xabregas")],
            [TableCell("12 avril"), TableCell("Excursion d’une journée"), TableCell("Sintra")],
            [TableCell("15 avril"), TableCell("Train du matin"), TableCell("Porto")],
        ], widths: [0.22, 0.46, 0.32])),
        .text(TextBlock(.heading, "Sur place")),
        .text(TextBlock(.body, "Le tram 28 est bondé dès neuf heures. Mieux vaut le prendre tôt, depuis Campo de Ourique, et redescendre à pied par les belvédères.")),
        .text(TextBlock(.quote, "Le meilleur pastel de nata est celui qu’on mange debout, encore tiède.")),
        .text(TextBlock(.body, "Prévoir des chaussures qui tiennent sur les pavés, et une veste pour les soirs de vent.")),
    ]

    public static func make(now: Date = Date()) -> TextDocument {
        TextDocument(id: id, created: now, contents: contents, stamp: stamp, fixedIDs: true)
    }
}

public enum SampleLetter {
    public static let id = DocumentID(UUID(uuidString: "3C7D1F40-6A2B-4E85-A000-202701120002")!)

    static let sender = Sender(
        name: "Claire Monnier",
        address: "Rue du Lac 12",
        city: "1400 Yverdon-les-Bains",
        email: "claire.monnier@example.ch"
    )

    static let letter = Letter(
        sender: sender.lines,
        recipient: ["Atelier Rochat Sàrl", "Monsieur Luc Rochat", "Avenue de la Gare 8", "1003 Lausanne"],
        placeAndDate: "Yverdon-les-Bains, le 12 janvier 2027",
        subject: "Rénovation de la cuisine : confirmation de votre offre",
        salutation: "Monsieur,",
        body: [
            "Je vous remercie de votre visite du 7 janvier et de l’offre que vous m’avez envoyée le lendemain. Je l’accepte telle quelle, pour un montant de CHF 18’400.–, pose comprise.",
            "Comme convenu, les travaux commenceront le lundi 1er mars et dureront deux semaines. L’appartement sera vide pendant cette période. Je vous remettrai une clé la semaine précédente.",
            "Pourriez-vous me confirmer ces dates par écrit et me dire quand vous souhaitez recevoir l’acompte ?",
        ],
        closing: "Je vous prie d’agréer, Monsieur, mes salutations distinguées.",
        signature: "Claire Monnier"
    )

    public static func make(now: Date = Date()) -> TextDocument {
        TextDocument(id: id, created: now, contents: letter.blocks, stamp: TravelDocument.stamp, fixedIDs: true)
    }
}
