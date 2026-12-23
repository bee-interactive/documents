import SwiftUI

struct OnboardingArt: View {
    let step: OnboardingStep

    var body: some View {
        switch step {
        case .welcome: WelcomeArt()
        case .typing: TypingArt()
        case .letters: LetterArt()
        case .everywhere: EverywhereArt()
        }
    }
}

enum ArtScript {
    static func typed(_ text: String, at time: Double, from start: Double, rate: Double = 18) -> String {
        String(text.prefix(max(0, Int((time - start) * rate))))
    }

    static func duration(_ text: String, rate: Double = 18) -> Double {
        Double(text.count) / rate
    }

    static func showsCaret(at time: Double) -> Bool {
        time.truncatingRemainder(dividingBy: 1) < 0.55
    }

    static func progress(_ time: Double, from start: Double, lasting duration: Double) -> Double {
        min(max((time - start) / duration, 0), 1)
    }
}

extension EnvironmentValues {
    @Entry var artTime: Double?
}

struct ArtMotion<Content: View>: View {
    let duration: Double
    @ViewBuilder let content: (Double) -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.artTime) private var fixedTime
    @State private var start = Date()

    var body: some View {
        if let fixedTime {
            content(fixedTime)
        } else if reduceMotion {
            content(duration)
        } else {
            TimelineView(.animation(minimumInterval: 1 / 30)) { context in
                content(max(context.date.timeIntervalSince(start), 0).truncatingRemainder(dividingBy: duration + 2.5))
            }
        }
    }
}

struct ArtFrame<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(Color(Palette.menuBorder))
            }
            .shadow(color: Color(Palette.menuShadow), radius: 10, y: 4)
    }
}

struct ArtPage<Content: View>: View {
    var width: CGFloat
    var height: CGFloat
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
        }
        .padding(18)
        .frame(width: width, height: height, alignment: .topLeading)
        .background(Color(Palette.pageBackground))
        .overlay(Rectangle().strokeBorder(Color(Palette.pageBorder)))
        .shadow(color: Color(Palette.menuShadow), radius: 8, y: 3)
    }
}

struct ArtText: View {
    let text: String
    var size: CGFloat = 11
    var weight: Font.Weight = .regular
    var color = Palette.text
    var caret = false

    var body: some View {
        HStack(spacing: 1) {
            Text(text)
                .font(.custom("Helvetica Neue", fixedSize: size).weight(weight))
                .foregroundStyle(Color(color))
                .lineLimit(1)
                .fixedSize()
            Rectangle()
                .fill(Color(Palette.accent))
                .frame(width: 1.5, height: size + 3)
                .opacity(caret ? 1 : 0)
        }
        .frame(height: size * 1.45)
    }
}

struct WelcomeArt: View {
    static let line = String(localized: "Trois jours pour se perdre dans les ruelles.")

    var body: some View {
        ArtMotion(duration: 4) { time in
            ArtFrame {
                HStack(spacing: 0) {
                    sidebar
                    ZStack(alignment: .top) {
                        Color(Palette.deskBackground)
                        ArtPage(width: 268, height: 240) {
                            ArtText(text: String(localized: "Lisbonne en avril"), size: 16, weight: .bold)
                                .padding(.bottom, 7)
                            ArtText(text: ArtScript.typed(Self.line, at: time, from: 0.6), size: 9.5, caret: ArtScript.showsCaret(at: time))
                                .padding(.bottom, 9)
                            ArtText(text: String(localized: "À voir"), size: 11, weight: .medium)
                                .padding(.bottom, 4)
                            ForEach([String(localized: "Le tram 28"), String(localized: "Le musée de l’Azulejo"), String(localized: "La tour de Belém")], id: \.self) { item in
                                HStack(spacing: 6) {
                                    RoundedRectangle(cornerRadius: 2)
                                        .strokeBorder(Color(Palette.marker), lineWidth: 0.9)
                                        .frame(width: 8.5, height: 8.5)
                                    ArtText(text: item, size: 9.5)
                                }
                                .padding(.bottom, 2)
                            }
                        }
                        .padding(.top, 18)
                    }
                    .clipped()
                }
                .frame(width: 460, height: 206)
            }
        }
    }

    var sidebar: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                ForEach([Palette.trafficClose, Palette.trafficMinimize, Palette.trafficZoom], id: \.self) { color in
                    Circle().fill(Color(color)).frame(width: 8, height: 8)
                }
            }
            .padding(.bottom, 7)
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color(Palette.searchField))
                .frame(height: 18)
                .padding(.bottom, 4)
            document(String(localized: "Lisbonne en avril"), String(localized: "Trois jours pour"), isSelected: true)
            document(String(localized: "Résiliation"), String(localized: "Madame, Monsieur"), isSelected: false)
            document(String(localized: "Recette"), String(localized: "Tarte aux pruneaux"), isSelected: false)
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(width: 150)
        .frame(maxHeight: .infinity)
        .background(Color(Palette.sidebarBackground))
        .overlay(alignment: .trailing) {
            Rectangle().fill(Color(Palette.sidebarBorder)).frame(width: 1)
        }
    }

    func document(_ title: String, _ detail: String, isSelected: Bool) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(Color(Palette.text))
            Text(detail)
                .font(.system(size: 9.5))
                .foregroundStyle(Color(Palette.secondaryText))
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .background {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isSelected ? Color(Palette.sidebarSelection) : .clear)
        }
    }
}

struct TypingArt: View {
    static let lines = [String(localized: "Le premier matin, la ville sent le café"), String(localized: "et le linge propre. Un tram passe,"), String(localized: "presque vide, et grimpe vers le château.")]

    var body: some View {
        ArtMotion(duration: 7.5) { time in
            ArtPage(width: 360, height: 280) {
                ArtText(text: String(localized: "Carnet de voyage"), size: 21, weight: .bold)
                    .padding(.bottom, 12)
                ForEach(Self.lines.indices, id: \.self) { index in
                    let start = 0.5 + Self.lines[..<index].reduce(0) { $0 + ArtScript.duration($1) }
                    let end = start + ArtScript.duration(Self.lines[index])
                    let isCurrent = time >= start && (time < end || index == Self.lines.count - 1)
                    ArtText(text: ArtScript.typed(Self.lines[index], at: time, from: start), size: 14, caret: isCurrent && ArtScript.showsCaret(at: time))
                        .padding(.bottom, 4)
                }
            }
            .offset(y: 34)
        }
    }
}

struct LetterArt: View {
    static let fields = [(String(localized: "Nom du destinataire"), "Garage du Lac SA"), (String(localized: "Rue et numéro"), "Quai Perdonnet 12"), (String(localized: "NPA et localité"), "1800 Vevey")]

    var body: some View {
        ArtMotion(duration: 6.5) { time in
            ArtPage(width: 380, height: 280) {
                HStack(alignment: .top, spacing: 0) {
                    VStack(alignment: .leading, spacing: 2) {
                        ArtText(text: "Camille Rochat")
                        ArtText(text: "Rue du Lac 14")
                        ArtText(text: "1400 Yverdon-les-Bains")
                    }
                    Spacer(minLength: 0)
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(Self.fields.indices, id: \.self) { index in
                            field(index, at: time)
                        }
                    }
                    .frame(width: 142, alignment: .leading)
                    .padding(.top, 30)
                }
                .padding(.bottom, 16)
                ArtText(text: String(localized: "Résiliation de mon contrat"), size: 12, weight: .bold)
                    .padding(.bottom, 8)
                ArtText(text: String(localized: "Madame, Monsieur,"))
                    .padding(.bottom, 6)
                ArtText(text: String(localized: "Je résilie mon contrat pour la prochaine échéance."))
            }
            .offset(y: 30)
        }
    }

    @ViewBuilder func field(_ index: Int, at time: Double) -> some View {
        let start = 1 + Double(index) * 1.6
        let isActive = time >= start && time < start + 1.6
        if time < start {
            ArtText(text: Self.fields[index].0, color: Palette.placeholderText)
                .padding(.horizontal, 3)
                .background(RoundedRectangle(cornerRadius: 3).fill(Color(Palette.placeholderFill)))
        } else {
            ArtText(text: ArtScript.typed(Self.fields[index].1, at: time, from: start, rate: 16), caret: isActive && ArtScript.showsCaret(at: time))
                .padding(.horizontal, 3)
        }
    }
}

struct EverywhereArt: View {
    static let line = String(localized: "Retour dimanche soir.")

    var body: some View {
        ArtMotion(duration: 6) { time in
            HStack(spacing: 0) {
                device("laptopcomputer", text: ArtScript.typed(Self.line, at: time, from: 0.5, rate: 14), caret: ArtScript.showsCaret(at: time))
                ZStack {
                    Rectangle()
                        .fill(Color(Palette.accent).opacity(0.35))
                        .frame(width: 104, height: 2)
                    let progress = ArtScript.progress(time, from: 2.2, lasting: 0.9)
                    Circle()
                        .fill(Color(Palette.accent))
                        .frame(width: 7, height: 7)
                        .offset(x: -52 + 104 * progress)
                        .opacity(progress > 0 && progress < 1 ? 1 : 0)
                    Circle()
                        .fill(Color(Palette.windowBackground))
                        .frame(width: 54, height: 54)
                        .overlay {
                            Circle().strokeBorder(Color(Palette.accent).opacity(0.5), lineWidth: 1.5)
                        }
                    Image(systemName: "icloud.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(Color(Palette.accent))
                }
                .frame(width: 104)
                device("desktopcomputer", text: time > 3.1 ? Self.line : "", caret: false)
            }
        }
    }

    func device(_ symbol: String, text: String, caret: Bool) -> some View {
        VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(Color(Palette.secondaryText))
                .frame(height: 30, alignment: .bottom)
            ArtPage(width: 158, height: 112) {
                ArtText(text: String(localized: "Lisbonne"), size: 13, weight: .bold)
                    .padding(.bottom, 5)
                ArtText(text: String(localized: "Départ jeudi à 7 h 40."), size: 9.5)
                    .padding(.bottom, 2)
                ArtText(text: text, size: 9.5, caret: caret)
            }
        }
    }
}
