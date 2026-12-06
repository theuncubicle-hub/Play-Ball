import Foundation
import SwiftUI

/// Settings shared by the iPhone app, the watch app and the complications
/// through the App Group, and synced between phone and watch.
enum SkyMode: String, CaseIterable, Identifiable, Codable {
    case realTime, alwaysDay, alwaysNight
    var id: String { rawValue }
    var label: String {
        switch self {
        case .realTime: return "Follow my local time"
        case .alwaysDay: return "Always day game"
        case .alwaysNight: return "Always night game"
        }
    }
    /// Whether the park should be lit for a night game at `date`.
    func isNight(at date: Date = Date()) -> Bool {
        switch self {
        case .alwaysDay: return false
        case .alwaysNight: return true
        case .realTime:
            let h = Calendar.current.component(.hour, from: date)
            return h < 6 || h >= 18
        }
    }
}

enum Shared {
    static let appGroup = "group.com.theuncubicle.playball"
    static var defaults: UserDefaults { UserDefaults(suiteName: appGroup) ?? .standard }

    enum Key {
        static let sky = "skyMode"
        static let sound = "soundOn"
        static let haptics = "hapticsOn"
        static let birthdayOn = "birthdayOn"
        static let birthdayMonth = "birthdayMonth"
        static let birthdayDay = "birthdayDay"
        static let eggsFound = "eggsFound"
        static let eggsOften = "eggsOften"
        static let realWeather = "realWeather"
        static let park = "park"
    }

    static var syncedKeys: [String] {
        [Key.sky, Key.sound, Key.haptics, Key.birthdayOn, Key.birthdayMonth, Key.birthdayDay, Key.eggsFound, Key.eggsOften, Key.realWeather]
    }
}

enum StadiumText {
    static func time(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = .current
        f.setLocalizedDateFormatFromTemplate("jmm")
        return f.string(from: d).replacingOccurrences(of: " AM", with: "").replacingOccurrences(of: " PM", with: "")
    }
    static func date(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = .current
        f.setLocalizedDateFormatFromTemplate("EEEMMMd")
        return f.string(from: d).uppercased().replacingOccurrences(of: ",", with: "")
    }
    static func nextTopOfHour(after d: Date = Date()) -> Date {
        let cal = Calendar.current
        let start = cal.dateInterval(of: .hour, for: d)?.start ?? d
        return start.addingTimeInterval(3600)
    }
}
