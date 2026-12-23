import Foundation

public enum TravelDocument {
    static let ids: [DocumentLanguage: DocumentID] = [
        .french: DocumentID(UUID(uuidString: "3C7D1F40-6A2B-4E85-A000-202704100001")!),
        .english: DocumentID(UUID(uuidString: "3C7D1F40-6A2B-4E85-A000-202704100011")!),
    ]
    public static let id = ids[.current]!
    public static let stamp = Timestamp(wallTime: 1, node: Timestamp.zero.node)

    static let french: [BlockContent] = [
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

    static let english: [BlockContent] = [
        .text(TextBlock(.title, "Lisbon in April")),
        .text(TextBlock(.body, "Nine days between Lisbon, Sintra and Porto, from 10 to 18 April 2027. " + StyledText("Everything is on foot or by train", style: InlineStyle(.bold)) + ", with one suitcase each.")),
        .text(TextBlock(.heading, "To book")),
        .text(TextBlock(.checkbox, "Outbound flight, TAP 204", isChecked: true)),
        .text(TextBlock(.checkbox, "Hotel in Alfama, three nights", isChecked: true)),
        .text(TextBlock(.checkbox, "Train to Porto, Santa Apolónia station")),
        .text(TextBlock(.checkbox, "Surf lesson at Costa da Caparica")),
        .text(TextBlock(.heading, "The plan")),
        .table(TableBlock(rows: [
            [TableCell("Date"), TableCell("Stop"), TableCell("Place")],
            [TableCell("10 April"), TableCell("Arrival and a walk"), TableCell("Alfama")],
            [TableCell("11 April"), TableCell("Azulejo museum"), TableCell("Xabregas")],
            [TableCell("12 April"), TableCell("Day trip"), TableCell("Sintra")],
            [TableCell("15 April"), TableCell("Morning train"), TableCell("Porto")],
        ], widths: [0.22, 0.46, 0.32])),
        .text(TextBlock(.heading, "Once there")),
        .text(TextBlock(.body, "Tram 28 is packed by nine o’clock. Better to catch it early, from Campo de Ourique, and walk back down past the viewpoints.")),
        .text(TextBlock(.quote, "The best pastel de nata is the one you eat standing up, still warm.")),
        .text(TextBlock(.body, "Bring shoes that grip on cobblestones, and a jacket for windy evenings.")),
    ]

    public static func make(now: Date = Date(), language: DocumentLanguage = .current) -> TextDocument {
        TextDocument(id: ids[language]!, created: now, contents: language == .french ? french : english, stamp: stamp, fixedIDs: true)
    }
}

public enum SampleLetter {
    static let ids: [DocumentLanguage: DocumentID] = [
        .french: DocumentID(UUID(uuidString: "3C7D1F40-6A2B-4E85-A000-202701120002")!),
        .english: DocumentID(UUID(uuidString: "3C7D1F40-6A2B-4E85-A000-202701120012")!),
    ]
    public static let id = ids[.current]!

    static let sender = Sender(
        name: "Claire Monnier",
        address: "Rue du Lac 12",
        city: "1400 Yverdon-les-Bains",
        email: "claire.monnier@example.ch"
    )

    static let french = Letter(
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

    static let english = Letter(
        sender: sender.lines,
        recipient: ["Atelier Rochat Sàrl", "Mr Luc Rochat", "Avenue de la Gare 8", "1003 Lausanne"],
        placeAndDate: "Yverdon-les-Bains, 12 January 2027",
        subject: "Kitchen renovation: confirmation of your quote",
        salutation: "Dear Mr Rochat,",
        body: [
            "Thank you for your visit on 7 January and for the quote you sent me the next day. I accept it as it stands, for CHF 18,400, installation included.",
            "As agreed, work will start on Monday 1 March and last two weeks. The flat will be empty during that time. I will give you a key the week before.",
            "Could you confirm these dates in writing and let me know when you would like to receive the deposit?",
        ],
        closing: "Yours sincerely,",
        signature: "Claire Monnier"
    )

    public static func make(now: Date = Date(), language: DocumentLanguage = .current) -> TextDocument {
        TextDocument(id: ids[language]!, created: now, contents: (language == .french ? french : english).blocks, stamp: TravelDocument.stamp, fixedIDs: true)
    }
}
