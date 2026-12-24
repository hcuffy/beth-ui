import Foundation
import Observation

@MainActor
@Observable
public final class VacationSettings {
    public static let modeKey = "vacationModeEnabled"
    public static let messageKey = "vacationMessage"
    public static let returnDateEnabledKey = "vacationReturnDateEnabled"
    public static let returnDateKey = "vacationReturnDate"

    @ObservationIgnored private let userDefaults: UserDefaults

    public var isEnabled: Bool {
        didSet { userDefaults.set(isEnabled, forKey: Self.modeKey) }
    }

    public var message: String {
        didSet {
            if message.count > VacationReplyTemplate.maximumLength { message = String(message.prefix(VacationReplyTemplate.maximumLength)) }
            userDefaults.set(message, forKey: Self.messageKey)
        }
    }

    public var returnDateEnabled: Bool {
        didSet { userDefaults.set(returnDateEnabled, forKey: Self.returnDateEnabledKey) }
    }

    public var returnDate: Date? {
        didSet { userDefaults.set(returnDate, forKey: Self.returnDateKey) }
    }

    public init(userDefaults: UserDefaults) {
        self.userDefaults = userDefaults
        isEnabled = userDefaults.bool(forKey: Self.modeKey)
        message = String((userDefaults.string(forKey: Self.messageKey) ?? "").prefix(VacationReplyTemplate.maximumLength))
        returnDateEnabled = userDefaults.bool(forKey: Self.returnDateEnabledKey)
        returnDate = userDefaults.object(forKey: Self.returnDateKey) as? Date
    }

    public var customMessage: String? {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    public var effectiveReturnDate: Date? {
        returnDateEnabled ? returnDate : nil
    }

    public func resetMessage() {
        message = ""
    }

    public func setReturnDateEnabled(_ enabled: Bool, now: Date, calendar: Calendar) {
        if enabled, returnDate == nil || returnDate.map({ VacationSchedule.hasEnded(returnDate: $0, at: now, calendar: calendar) }) == true {
            returnDate = VacationSchedule.suggestedReturnDate(after: now, calendar: calendar)
        }
        returnDateEnabled = enabled
    }

    public func hasEnded(at now: Date, calendar: Calendar) -> Bool {
        VacationSchedule.hasEnded(returnDate: effectiveReturnDate, at: now, calendar: calendar)
    }

    public func isActive(at now: Date, calendar: Calendar) -> Bool {
        isEnabled && !hasEnded(at: now, calendar: calendar)
    }
}
