import DocCore
import Foundation

enum DateLabel {
    static func text(for date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        if calendar.isDate(date, inSameDayAs: now) {
            return time(date, calendar: calendar)
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return String(localized: "Hier")
        }
        return day(date, calendar: calendar)
    }

    static func time(_ date: Date, calendar: Calendar = .current, language: DocumentLanguage = .current, locale: Locale = .current) -> String {
        guard language == .french else {
            return date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, calendar: calendar, timeZone: calendar.timeZone))
        }
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }

    static func day(_ date: Date, calendar: Calendar = .current, language: DocumentLanguage = .current, locale: Locale = .current) -> String {
        guard language == .french else {
            return date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, locale: locale, calendar: calendar, timeZone: calendar.timeZone))
        }
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%02d.%02d.%02d", parts.day ?? 0, parts.month ?? 0, (parts.year ?? 0) % 100)
    }

    static func moment(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        let time = time(date, calendar: calendar)
        if calendar.isDate(date, inSameDayAs: now) {
            return String(localized: "Aujourd’hui, \(time)")
        }
        return "\(text(for: date, now: now, calendar: calendar)), \(time)"
    }
}
