// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Combine
import CoreLocation
import Intents

// MARK: - Focus

/// Whether a Focus is on, with its name and symbol. The Focus store under
/// ~/Library/DoNotDisturb names the mode (readable with Full Disk Access);
/// otherwise the system's Focus status says only whether one is on.
final class NotchFocusService: ObservableObject {
    static let shared = NotchFocusService()

    @Published private(set) var isFocused = false
    @Published private(set) var modeName = ""
    @Published private(set) var symbol = "moon.fill"
    /// A Focus turning on or off after the first reading: on, name, symbol.
    var onChange: ((Bool, String, String) -> Void)?

    private var timer: Timer?
    private var readOnce = false
    private var users = Set<String>()
    private let queue = DispatchQueue(label: "notch.focus", qos: .utility)

    private init() {}

    /// Reads while anything shows a Focus: the island's notice or the lock
    /// screen's widgets. Each asks under its own name.
    func setNeeded(_ needed: Bool, by user: String) {
        if needed { users.insert(user) } else { users.remove(user) }
        if users.isEmpty {
            timer?.invalidate()
            timer = nil
            readOnce = false
        } else if timer == nil {
            refresh()
            let timer = Timer(timeInterval: 2.5, repeats: true) { [weak self] _ in self?.refresh() }
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
    }

    /// Asks for Focus status, only ever when the person turns something on.
    func requestAccess() {
        queue.async {
            if INFocusStatusCenter.default.authorizationStatus == .notDetermined {
                INFocusStatusCenter.default.requestAuthorization { _ in self.refresh() }
            }
        }
    }

    /// Everything here reads the disk or asks the privacy daemon, off the main thread.
    private func refresh() {
        queue.async { [weak self] in
            guard let self else { return }
            var focused: Bool?
            var name = ""
            var symbolName = "moon.fill"
            let base = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/DoNotDisturb/DB")
            if let data = try? Data(contentsOf: base.appendingPathComponent("Assertions.json")),
               let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let entries = root["data"] as? [[String: Any]] {
                let records = entries.flatMap { ($0["storeAssertionRecords"] as? [[String: Any]]) ?? [] }
                focused = !records.isEmpty
                if let modeID = (records.first?["assertionDetails"] as? [String: Any])?["assertionDetailsModeIdentifier"] as? String,
                   let configurationData = try? Data(contentsOf: base.appendingPathComponent("ModeConfigurations.json")),
                   let configuration = try? JSONSerialization.jsonObject(with: configurationData) as? [String: Any],
                   let list = configuration["data"] as? [[String: Any]],
                   let modes = list.first?["modeConfigurations"] as? [String: Any],
                   let mode = (modes[modeID] as? [String: Any])?["mode"] as? [String: Any] {
                    name = mode["name"] as? String ?? name
                    symbolName = mode["symbolImageName"] as? String ?? symbolName
                }
            }
            if focused == nil, INFocusStatusCenter.default.authorizationStatus == .authorized {
                focused = INFocusStatusCenter.default.focusStatus.isFocused
            }
            guard let focused else { return }
            let symbol = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil) != nil ? symbolName : "moon.fill"
            DispatchQueue.main.async {
                let first = !self.readOnce
                self.readOnce = true
                guard focused != self.isFocused || name != self.modeName || symbol != self.symbol else { return }
                let changed = focused != self.isFocused
                self.isFocused = focused
                self.modeName = name
                self.symbol = symbol
                if !first, changed { self.onChange?(focused, name, symbol) }
            }
        }
    }
}

// MARK: - Weather

/// The local temperature and conditions from Open-Meteo, which needs no
/// account or key. The place is the Mac's location, asked for only when the
/// person turns the weather on, or a city they type.
final class NotchWeatherService: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = NotchWeatherService()

    @Published private(set) var temperature: Double?
    @Published private(set) var symbol = "sun.max.fill"
    @Published private(set) var locationName = ""
    @Published private(set) var locationDenied = false

    private let manager = CLLocationManager()
    private var coordinate: CLLocationCoordinate2D?
    private var timer: Timer?
    private var started = false
    private var geocodedCity = ""

    private override init() { super.init() }

    private var defaults: UserDefaults { .standard }
    var isEnabled: Bool { defaults.bool(forKey: DefaultsKey.notchWeatherEnabled) }
    private var usesCity: Bool { defaults.bool(forKey: DefaultsKey.notchWeatherUsesCity) }
    private var city: String { (defaults.string(forKey: DefaultsKey.notchWeatherCity) ?? "").trimmingCharacters(in: .whitespaces) }

    /// Follows the weather's settings; `askPermission` only when the person
    /// has just turned it on.
    func syncWithPreferences(askPermission: Bool = false) {
        guard isEnabled else {
            timer?.invalidate()
            timer = nil
            started = false
            return
        }
        if !started {
            started = true
            manager.delegate = self
            manager.desiredAccuracy = kCLLocationAccuracyKilometer
            let timer = Timer(timeInterval: 1800, repeats: true) { [weak self] _ in self?.fetch() }
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
        if usesCity {
            guard !city.isEmpty else { return }
            if city != geocodedCity || coordinate == nil { geocode(city) } else { fetch() }
            return
        }
        geocodedCity = ""
        switch manager.authorizationStatus {
        case .notDetermined:
            if askPermission { manager.requestWhenInUseAuthorization() }
        case .denied, .restricted:
            locationDenied = true
        default:
            locationDenied = false
            manager.requestLocation()
        }
    }

    func displayTemperature() -> String? {
        guard let temperature else { return nil }
        let value = defaults.bool(forKey: DefaultsKey.notchWeatherFahrenheit) ? temperature * 9 / 5 + 32 : temperature
        return "\(Int(value.rounded()))°"
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case .authorized, .authorizedAlways:
            locationDenied = false
            if isEnabled, !usesCity { manager.requestLocation() }
        case .denied, .restricted:
            locationDenied = true
        default: break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        coordinate = location.coordinate
        CLGeocoder().reverseGeocodeLocation(location) { [weak self] marks, _ in
            if let city = marks?.first?.locality { self?.locationName = city }
        }
        fetch()
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}

    private func geocode(_ city: String) {
        guard var components = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search") else { return }
        components.queryItems = [URLQueryItem(name: "name", value: city), URLQueryItem(name: "count", value: "1")]
        guard let url = components.url else { return }
        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let data, let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let result = (root["results"] as? [[String: Any]])?.first,
                  let latitude = result["latitude"] as? Double, let longitude = result["longitude"] as? Double else { return }
            DispatchQueue.main.async {
                self?.geocodedCity = city
                self?.coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
                self?.locationName = result["name"] as? String ?? city
                self?.fetch()
            }
        }.resume()
    }

    func fetch() {
        guard isEnabled, let coordinate,
              var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast") else { return }
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), coordinate.latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), coordinate.longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,weather_code,is_day"),
        ]
        guard let url = components.url else { return }
        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let data, let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let current = root["current"] as? [String: Any] else { return }
            let temperature = current["temperature_2m"] as? Double
            let code = current["weather_code"] as? Int ?? 0
            let day = (current["is_day"] as? Int ?? 1) == 1
            DispatchQueue.main.async {
                self?.temperature = temperature
                self?.symbol = Self.symbol(code: code, day: day)
            }
        }.resume()
    }

    /// The SF Symbol for a WMO weather code.
    static func symbol(code: Int, day: Bool) -> String {
        switch code {
        case 0: return day ? "sun.max.fill" : "moon.stars.fill"
        case 1, 2: return day ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51...57: return "cloud.drizzle.fill"
        case 61...65, 80...81: return "cloud.rain.fill"
        case 66, 67, 82: return "cloud.heavyrain.fill"
        case 71...77, 85, 86: return "cloud.snow.fill"
        case 95...99: return "cloud.bolt.rain.fill"
        default: return "cloud.fill"
        }
    }
}
