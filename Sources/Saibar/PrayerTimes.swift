import Foundation

enum Prayer: String, CaseIterable, Identifiable {
    case fajr = "Fajr", sunrise = "Sunrise", dhuhr = "Dhuhr", asr = "Asr", maghrib = "Maghrib", isha = "Isha"

    var id: Self { self }

    var arabic: String {
        switch self {
        case .fajr: "الفجر"
        case .sunrise: "الشروق"
        case .dhuhr: "الظهر"
        case .asr: "العصر"
        case .maghrib: "المغرب"
        case .isha: "العشاء"
        }
    }
}

/// How dawn and night are defined: the sun's angle below the horizon, in
/// degrees, or for Isha a fixed time after Maghrib.
struct PrayerMethod {
    enum Isha { case angle(Double), minutes(Double) }

    var fajr: Double
    var isha: Isha
    /// Nil when Maghrib is at sunset.
    var maghrib: Double?
    /// Umm al-Qura adds half an hour before Isha in Ramadan.
    var laterIshaInRamadan = false

    static let ummAlQura = PrayerMethod(fajr: 18.5, isha: .minutes(90), laterIshaInRamadan: true)
}

/// To add a city: add a line to `all`.
struct PrayerCity: Identifiable {
    let name: String
    let latitude: Double
    let longitude: Double
    let timeZone: String
    let country: String
    let method: PrayerMethod

    var id: String { name }
    var zone: TimeZone { TimeZone(identifier: timeZone) ?? .current }

    static func named(_ name: String) -> PrayerCity { all.first { $0.name == name } ?? all[0] }

    static let all = [
        PrayerCity(name: "Manama", latitude: 26.2235, longitude: 50.5876, timeZone: "Asia/Bahrain", country: "Bahrain", method: .ummAlQura),
        PrayerCity(name: "Riyadh", latitude: 24.7136, longitude: 46.6753, timeZone: "Asia/Riyadh", country: "Saudi Arabia", method: .ummAlQura),
        PrayerCity(name: "Makkah", latitude: 21.4225, longitude: 39.8262, timeZone: "Asia/Riyadh", country: "Saudi Arabia", method: .ummAlQura),
        PrayerCity(name: "Madinah", latitude: 24.4672, longitude: 39.6111, timeZone: "Asia/Riyadh", country: "Saudi Arabia", method: .ummAlQura),
        PrayerCity(name: "Jeddah", latitude: 21.4858, longitude: 39.1925, timeZone: "Asia/Riyadh", country: "Saudi Arabia", method: .ummAlQura),
        PrayerCity(name: "Dammam", latitude: 26.4207, longitude: 50.0888, timeZone: "Asia/Riyadh", country: "Saudi Arabia", method: .ummAlQura),
        PrayerCity(name: "Kuwait City", latitude: 29.3759, longitude: 47.9774, timeZone: "Asia/Kuwait", country: "Kuwait",
                   method: PrayerMethod(fajr: 18, isha: .angle(17.5))),
        PrayerCity(name: "Doha", latitude: 25.2854, longitude: 51.5310, timeZone: "Asia/Qatar", country: "Qatar",
                   method: PrayerMethod(fajr: 18, isha: .minutes(90)))
    ]
}

/// One day's times for a city, worked out on this Mac from the sun's position.
struct PrayerTimes {
    let times: [Prayer: Date]

    /// `date` is any moment in the wanted day, in the city's own time zone.
    init(on date: Date, city: PrayerCity, method: PrayerMethod) {
        var local = Calendar(identifier: .gregorian)
        local.timeZone = city.zone
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        let midnight = utc.date(from: local.dateComponents([.year, .month, .day], from: date)) ?? date
        let days = midnight.timeIntervalSince1970 / 86400 - 10957.5 // since noon on 1 January 2000

        // Hours after midnight UTC. Each starts from a guess and is refined,
        // because the sun moves a little during the day.
        func solve(_ guess: Double, _ hour: (Sun) -> Double) -> Double {
            var result = guess
            for _ in 0..<3 { result = hour(Sun(days: days + result / 24)) }
            return result
        }
        func noon(_ sun: Sun) -> Double { 12 - city.longitude / 15 - sun.equationOfTime }
        func below(_ angle: Double, _ side: Double) -> (Sun) -> Double {
            { noon($0) + side * $0.hours(toAltitude: -angle, latitude: city.latitude) }
        }

        let middle = 12 - city.longitude / 15
        let horizon = 0.833 // refraction, plus half the sun's width
        var hours: [Prayer: Double] = [
            .fajr: solve(middle - 7, below(method.fajr, -1)),
            .sunrise: solve(middle - 6, below(horizon, -1)),
            .dhuhr: solve(middle, noon),
            // When a shadow is as long as its object, on top of its noon length.
            .asr: solve(middle + 3) { sun in
                let altitude = atan(1 / (1 + tan(abs(city.latitude - sun.declination) * .pi / 180))) * 180 / .pi
                return noon(sun) + sun.hours(toAltitude: altitude, latitude: city.latitude)
            },
            .maghrib: solve(middle + 6, below(method.maghrib ?? horizon, 1))
        ]
        switch method.isha {
        case .angle(let angle): hours[.isha] = solve(middle + 7, below(angle, 1))
        case .minutes(let minutes):
            var hijri = Calendar(identifier: .islamicUmmAlQura)
            hijri.timeZone = city.zone
            let isRamadan = hijri.component(.month, from: date) == 9
            hours[.isha] = hours[.maghrib]! + (minutes + (isRamadan && method.laterIshaInRamadan ? 30 : 0)) / 60
        }
        times = hours.mapValues { midnight.addingTimeInterval(($0 * 60).rounded() * 60) }
    }

    /// The first prayer after `date`, which may be tomorrow's Fajr.
    static func next(after date: Date, city: PrayerCity, method: PrayerMethod) -> (prayer: Prayer, time: Date)? {
        for day in [date, date.addingTimeInterval(86400)] {
            let times = PrayerTimes(on: day, city: city, method: method).times
            for prayer in Prayer.allCases where prayer != .sunrise {
                if let time = times[prayer], time > date { return (prayer, time) }
            }
        }
        return nil
    }
}

/// Position of the sun, using the U.S. Naval Observatory's short formula.
private struct Sun {
    let declination: Double // degrees
    let equationOfTime: Double // hours

    init(days: Double) {
        let rad = Double.pi / 180
        let anomaly = (357.529 + 0.98560028 * days) * rad
        let mean = (280.459 + 0.98564736 * days).truncatingRemainder(dividingBy: 360)
        let longitude = (mean + 1.915 * sin(anomaly) + 0.020 * sin(2 * anomaly)) * rad
        let tilt = (23.439 - 0.00000036 * days) * rad
        declination = asin(sin(tilt) * sin(longitude)) / rad
        let ascension = atan2(cos(tilt) * sin(longitude), cos(longitude)) / rad
        equationOfTime = (mean - ascension).remainder(dividingBy: 360) / 15
    }

    /// Hours between noon and the sun reaching `altitude` degrees.
    func hours(toAltitude altitude: Double, latitude: Double) -> Double {
        let rad = Double.pi / 180
        let cosine = (sin(altitude * rad) - sin(latitude * rad) * sin(declination * rad))
            / (cos(latitude * rad) * cos(declination * rad))
        return acos(min(1, max(-1, cosine))) / rad / 15
    }
}
