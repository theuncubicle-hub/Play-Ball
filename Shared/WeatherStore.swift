import Foundation
import CoreLocation
import WeatherKit

/// Real weather at the park (Los Angeles), from Apple Weather. Checked at most
/// every 30 minutes; the game shows clouds, rain, a rain delay in heavy rain,
/// fog, wind or snow to match.
final class WeatherStore {
    static let shared = WeatherStore()
    private var lastFetch = Date.distantPast
    private var busy = false
    let park = CLLocation(latitude: 34.0739, longitude: -118.2400)

    var enabled: Bool { Shared.defaults.object(forKey: Shared.Key.realWeather) as? Bool ?? true }

    func refreshIfNeeded() {
        guard !busy else { return }
        if !enabled { GameEngine.shared.weather = "clear"; return }
        if let saved = Shared.defaults.string(forKey: "parkWeather"), GameEngine.shared.weather != saved,
           Date().timeIntervalSince1970 - Shared.defaults.double(forKey: "parkWeatherAt") < 3600 {
            GameEngine.shared.weather = saved
        }
        guard Date().timeIntervalSince(lastFetch) > 1800 else { return }
        busy = true; lastFetch = Date()
        Task {
            defer { busy = false }
            guard let w = try? await WeatherService.shared.weather(for: park, including: .current) else { return }
            let kind = Self.kind(w.condition, wind: w.wind.speed.converted(to: .milesPerHour).value)
            Shared.defaults.set(kind, forKey: "parkWeather")
            Shared.defaults.set(Date().timeIntervalSince1970, forKey: "parkWeatherAt")
            Shared.defaults.set(w.condition.description, forKey: "parkWeatherText")
            await MainActor.run { GameEngine.shared.weather = kind }
        }
    }

    static func kind(_ c: WeatherCondition, wind: Double) -> String {
        switch c {
        case .heavyRain, .thunderstorms, .isolatedThunderstorms, .scatteredThunderstorms, .strongStorms, .tropicalStorm, .hurricane: return "storm"
        case .rain, .drizzle, .sunShowers, .freezingRain, .freezingDrizzle, .sleet, .hail, .wintryMix: return "rain"
        case .snow, .heavySnow, .flurries, .sunFlurries, .blowingSnow, .blizzard: return "snow"
        case .foggy, .haze, .smoky, .blowingDust: return "fog"
        case .windy, .breezy: return "windy"
        case .cloudy, .mostlyCloudy, .partlyCloudy: return wind > 22 ? "windy" : "clouds"
        default: return wind > 22 ? "windy" : "clear"
        }
    }
}
