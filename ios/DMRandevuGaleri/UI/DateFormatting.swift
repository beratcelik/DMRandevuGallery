import Foundation

/// When a video reached us on Instagram, phrased the way the operator thinks about it: today and
/// yesterday are named, anything older gets its date (with the year only when it is not the
/// current one). Returns nil for a missing or unparseable timestamp, so callers can simply omit
/// the label.
func formatSentAt(_ isoTimestamp: String?) -> String? {
    guard let isoTimestamp, !isoTimestamp.isEmpty,
          let date = Formatters.parse(isoTimestamp) else { return nil }

    let calendar = Formatters.calendar
    let time = Formatters.time.string(from: date)

    if calendar.isDateInToday(date) { return "Bugün \(time)" }
    if calendar.isDateInYesterday(date) { return "Dün \(time)" }

    let sameYear = calendar.component(.year, from: date)
        == calendar.component(.year, from: Date())
    let day = sameYear
        ? Formatters.dayMonth.string(from: date)
        : Formatters.dayMonthYear.string(from: date)
    return "\(day) \(time)"
}

/// When a queued Reel is expected to go out (or went out), as the owner plans a week: today,
/// tomorrow and yesterday by name, the coming days of this week by weekday ("Salı 10:00"), anything
/// further by date. Android twin: `formatPublishAt` in DateFormatting.kt.
func formatPublishAt(_ isoTimestamp: String?) -> String? {
    guard let isoTimestamp, !isoTimestamp.isEmpty,
          let date = Formatters.parse(isoTimestamp) else { return nil }

    let calendar = Formatters.calendar
    let time = Formatters.time.string(from: date)

    if calendar.isDateInToday(date) { return "Bugün \(time)" }
    if calendar.isDateInTomorrow(date) { return "Yarın \(time)" }
    if calendar.isDateInYesterday(date) { return "Dün \(time)" }

    let today = calendar.startOfDay(for: Date())
    if let inAWeek = calendar.date(byAdding: .day, value: 7, to: today), date > today, date < inAWeek {
        return "\(Formatters.weekday.string(from: date).capitalized(with: Locale(identifier: "tr_TR"))) \(time)"
    }
    let sameYear = calendar.component(.year, from: date) == calendar.component(.year, from: Date())
    let day = sameYear ? Formatters.dayMonth.string(from: date) : Formatters.dayMonthYear.string(from: date)
    return "\(day) \(time)"
}

/// Bir aboneliğin yenileneceği ya da biteceği gün: "25 Aralık", başka bir yıldaysa "3 Ocak 2027".
/// Tarih yoksa tire; cümle yine okunur kalıyor. Android ikizi: `formatDate`.
func formatDate(_ date: Date?) -> String {
    guard let date else { return "—" }
    let sameYear = Formatters.calendar.component(.year, from: date) == Formatters.calendar.component(.year, from: Date())
    return sameYear ? Formatters.dayMonth.string(from: date) : Formatters.dayMonthYear.string(from: date)
}

private enum Formatters {

    static let calendar = Calendar.current

    static let time = formatter("HH:mm")
    static let dayMonth = formatter("d MMMM")
    static let dayMonthYear = formatter("d MMMM yyyy")
    static let weekday = formatter("EEEE")

    /// The server sends ISO-8601, sometimes with fractional seconds and sometimes without, so
    /// both shapes are tried rather than assuming one.
    static func parse(_ text: String) -> Date? {
        withFraction.date(from: text) ?? plain.date(from: text)
    }

    private static let withFraction: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static let plain = ISO8601DateFormatter()

    private static func formatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.dateFormat = format
        return formatter
    }
}
