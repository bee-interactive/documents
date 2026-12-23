struct LetterWording {
    let titles: [LetterTemplate: String]
    let place: String
    let recipient: [String]
    let message: String
    let greeting: String
    let regards: String
    let salutation: String
    let closing: String
    let subject: String
    let registered: String
    let termination: String
    let contract: String
    let reference: String
    let number: String
    let notice: String
    let terminationDate: String
    let alternative: String
    let confirmation: String

    static func words(in language: DocumentLanguage) -> LetterWording {
        switch language {
        case .french: french
        case .english: english
        }
    }

    static let french = LetterWording(
        titles: [.simple: "Lettre simple", .professional: "Lettre professionnelle", .termination: "Résiliation"],
        place: "Lieu",
        recipient: ["Entreprise", "Nom du destinataire", "Rue et numéro", "NPA et localité"],
        message: "Votre message",
        greeting: "Chère Madame, cher Monsieur,",
        regards: "Avec mes meilleures salutations",
        salutation: "Madame, Monsieur,",
        closing: "Je vous prie d’agréer, Madame, Monsieur, mes salutations distinguées.",
        subject: "Objet de la lettre",
        registered: "Recommandé",
        termination: "Résiliation du contrat ",
        contract: "Nom du contrat",
        reference: "Numéro de client ou de contrat : ",
        number: "Numéro",
        notice: "Par la présente, je résilie le contrat mentionné ci-dessus avec effet au ",
        terminationDate: "Date de résiliation",
        alternative: "Si cette date ne peut pas être retenue, je vous prie de considérer cette résiliation comme valable pour la prochaine échéance possible.",
        confirmation: "Je vous remercie de me confirmer par écrit la réception de cette lettre ainsi que la date de fin du contrat."
    )

    static let english = LetterWording(
        titles: [.simple: "Simple Letter", .professional: "Business Letter", .termination: "Contract Termination"],
        place: "Place",
        recipient: ["Company", "Recipient name", "Street and number", "Postcode and town"],
        message: "Your message",
        greeting: "Hello,",
        regards: "Kind regards,",
        salutation: "Dear Sir or Madam,",
        closing: "Yours faithfully,",
        subject: "Subject of the letter",
        registered: "Registered mail",
        termination: "Termination of contract ",
        contract: "Contract name",
        reference: "Customer or contract number: ",
        number: "Number",
        notice: "I hereby terminate the contract mentioned above with effect from ",
        terminationDate: "Termination date",
        alternative: "If this date is not possible, please treat this termination as valid for the next possible date.",
        confirmation: "Please confirm in writing that you have received this letter, along with the end date of the contract."
    )
}
