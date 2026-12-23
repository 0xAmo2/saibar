import AppKit
import Observation
import SwiftUI

/// Something Dana can wear, bought with pearls in the shop.
struct DanaItem: Identifiable, Equatable {
    enum Kind: String, CaseIterable { case shell = "Shells", accessory = "Accessories", tech = "Technology", friend = "Friends" }
    enum Slot { case shell, accessory, friend }

    let id: String
    let name: String
    let kind: Kind
    let price: Int
    let note: String

    var slot: Slot {
        switch kind {
        case .shell: .shell
        case .accessory, .tech: .accessory
        case .friend: .friend
        }
    }

    enum Rarity: String { case common = "Common", rare = "Rare", epic = "Epic", legendary = "Legendary" }

    var rarity: Rarity {
        switch price {
        case ...15: .common
        case ...35: .rare
        case ...60: .epic
        default: .legendary
        }
    }

    /// To add an item: add it here and draw its layers in art/dana (see art/README.md).
    static let all: [DanaItem] = [
        .init(id: "classic", name: "Classic", kind: .shell, price: 0, note: "The shell she was born with."),
        .init(id: "coral", name: "Coral red", kind: .shell, price: 15, note: "Bahraini red."),
        .init(id: "night", name: "Night sea", kind: .shell, price: 25, note: "Deep blue, like a night dive."),
        .init(id: "gold", name: "Gold", kind: .shell, price: 60, note: "For the most hardworking agents."),

        .init(id: "fitam", name: "Fitam", kind: .accessory, price: 10, note: "The pearl diver’s wooden nose clip."),
        .init(id: "bow", name: "Red bow", kind: .accessory, price: 10, note: "A bow on top of her shell."),
        .init(id: "karak", name: "Karak tea", kind: .accessory, price: 10, note: "A hot glass of karak."),
        .init(id: "jasmine", name: "Jasmine", kind: .accessory, price: 15, note: "Flowers from a Gulf garden."),
        .init(id: "glasses", name: "Sunglasses", kind: .accessory, price: 20, note: "For summer by the sea."),
        .init(id: "mask", name: "Diving mask", kind: .accessory, price: 20, note: "A mask and snorkel."),
        .init(id: "camera", name: "Camera", kind: .accessory, price: 25, note: "For capturing the moment."),
        .init(id: "dallah", name: "Dallah", kind: .accessory, price: 25, note: "The Arabic coffee pot."),
        .init(id: "cap", name: "Captain’s cap", kind: .accessory, price: 30, note: "For the nokhada, the boat’s captain."),
        .init(id: "necklace", name: "Gold necklace", kind: .accessory, price: 40, note: "Gulf gold with coins."),
        .init(id: "crown", name: "Pearl crown", kind: .accessory, price: 50, note: "The queen of the pearls."),
        .init(id: "falcon", name: "Falcon", kind: .accessory, price: 80, note: "A hooded falcon on her shell."),

        .init(id: "antennas", name: "Robot antennas", kind: .tech, price: 15, note: "Glowing antennas on her head."),
        .init(id: "controller", name: "Game controller", kind: .tech, price: 20, note: "For game nights."),
        .init(id: "ar", name: "Smart glasses", kind: .tech, price: 25, note: "See-through, with a little display."),
        .init(id: "laptop", name: "Laptop", kind: .tech, price: 30, note: "She types along while agents work."),
        .init(id: "vr", name: "VR headset", kind: .tech, price: 35, note: "For exploring virtual worlds."),

        .init(id: "fish", name: "Little fish", kind: .friend, price: 30, note: "They swim around her."),
        .init(id: "crab", name: "Crab", kind: .friend, price: 40, note: "Walks sideways beside her."),
        .init(id: "drone", name: "Drone", kind: .friend, price: 60, note: "Hovers above her shell."),
        .init(id: "turtle", name: "Sea turtle", kind: .friend, price: 70, note: "Swims slowly beside her."),
        .init(id: "robot", name: "Robot", kind: .friend, price: 90, note: "A tiny robot helper."),
        .init(id: "dugong", name: "Dugong", kind: .friend, price: 100, note: "A sea cow, rare in the world and at home in Bahrain.")
    ]

    static func named(_ id: String) -> DanaItem? { all.first { $0.id == id } }
}

/// Days when Dana dresses up by herself.
enum SpecialDay: String {
    case nationalDay = "National Day", ramadan = "Ramadan", eid = "Eid"

    var shell: DanaLook.Shell {
        switch self {
        case .nationalDay: .coral
        case .ramadan: .night
        case .eid: .gold
        }
    }

    var layers: [String] {
        switch self {
        case .nationalDay: ["national"]
        case .ramadan: ["ramadan"]
        case .eid: ["eid"]
        }
    }

    /// National days by country, as month and days.
    private static let nationalDays: [String: (month: Int, days: ClosedRange<Int>)] = [
        "Bahrain": (12, 16...17), "Saudi Arabia": (9, 23...23), "Kuwait": (2, 25...26), "Qatar": (12, 18...18)
    ]

    /// The special day on `date` in `city`, if there is one. Islamic dates come
    /// from the Umm al-Qura calendar, so they can be a day off the local moon sighting.
    static func on(_ date: Date, in city: PrayerCity) -> SpecialDay? {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = city.zone
        var hijri = Calendar(identifier: .islamicUmmAlQura)
        hijri.timeZone = city.zone
        let day = gregorian.dateComponents([.month, .day], from: date)
        if let national = nationalDays[city.country], day.month == national.month, national.days.contains(day.day ?? 0) {
            return .nationalDay
        }
        let islamic = hijri.dateComponents([.month, .day], from: date)
        switch (islamic.month ?? 0, islamic.day ?? 0) {
        case (9, _): return .ramadan
        case (10, 1...3), (12, 10...13): return .eid
        default: return nil
        }
    }

    /// The next special day from `date`, with how many days away it is.
    static func next(after date: Date, in city: PrayerCity) -> (day: SpecialDay, start: Date, days: Int)? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = city.zone
        let today = calendar.startOfDay(for: date)
        for offset in 0..<400 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today)?.addingTimeInterval(12 * 3600),
                  let special = on(day, in: city) else { continue }
            return (special, day, offset)
        }
        return nil
    }
}

/// What Dana is wearing right now.
struct DanaLook: Equatable {
    enum Shell: String { case classic, coral, night, gold }
    enum Glow { case none, golden, rose }

    var shell = Shell.classic
    /// Item ids, drawn in order. Each has layers named id-back, id-crest, id-face and id-front.
    var layers: [String] = []
    var glow = Glow.none

    static let plain = DanaLook()
}

/// Pearl ranks, named after Gulf pearl grades.
struct PearlRank: Equatable {
    let name: String
    let pearls: Int

    static let all = [PearlRank(name: "Pearl", pearls: 0), PearlRank(name: "Golwah", pearls: 100), PearlRank(name: "Jiwan", pearls: 500)]

    static func of(_ pearls: Int) -> PearlRank { all.last { pearls >= $0.pearls } ?? all[0] }
    static func after(_ pearls: Int) -> PearlRank? { all.first { $0.pearls > pearls } }
}

/// Dana's shop: what is owned, what she wears, and pearls spent.
@MainActor
@Observable
final class Wardrobe {
    private(set) var owned: Set<String> { didSet { defaults.set(Array(owned).sorted(), forKey: "wardrobe.owned") } }
    private(set) var shell: String { didSet { defaults.set(shell, forKey: "wardrobe.shell") } }
    private(set) var accessory: String? { didSet { defaults.set(accessory, forKey: "wardrobe.accessory") } }
    private(set) var friend: String? { didSet { defaults.set(friend, forKey: "wardrobe.friend") } }
    private(set) var spent: Int { didSet { defaults.set(spent, forKey: "wardrobe.spent") } }

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        owned = Set(defaults.stringArray(forKey: "wardrobe.owned") ?? []).union(["classic"])
        shell = defaults.string(forKey: "wardrobe.shell") ?? "classic"
        accessory = defaults.string(forKey: "wardrobe.accessory")
        friend = defaults.string(forKey: "wardrobe.friend")
        spent = defaults.integer(forKey: "wardrobe.spent")
    }

    func balance(earned: Int) -> Int { max(0, earned - spent) }

    func isWearing(_ item: DanaItem) -> Bool {
        switch item.slot {
        case .shell: shell == item.id
        case .accessory: accessory == item.id
        case .friend: friend == item.id
        }
    }

    /// Buys and puts on `item`. Returns false if there aren't enough pearls.
    @discardableResult
    func buy(_ item: DanaItem, earned: Int) -> Bool {
        guard !owned.contains(item.id), balance(earned: earned) >= item.price else { return false }
        spent += item.price
        owned.insert(item.id)
        wear(item)
        return true
    }

    func wear(_ item: DanaItem) {
        guard owned.contains(item.id) else { return }
        switch item.slot {
        case .shell: shell = item.id
        case .accessory: accessory = item.id
        case .friend: friend = item.id
        }
    }

    func takeOff(_ slot: DanaItem.Slot) {
        switch slot {
        case .shell: shell = "classic"
        case .accessory: accessory = nil
        case .friend: friend = nil
        }
    }

    /// What she wears with `item` tried on, for the shop's preview.
    func look(trying item: DanaItem?) -> DanaLook {
        var shell = self.shell, accessory = self.accessory, friend = self.friend
        if let item {
            switch item.slot {
            case .shell: shell = item.id
            case .accessory: accessory = item.id
            case .friend: friend = item.id
            }
        }
        return DanaLook(shell: DanaLook.Shell(rawValue: shell) ?? .classic, layers: [accessory, friend].compactMap { $0 })
    }

    /// Her look right now: a special day first, then anything Saibar is doing
    /// (music, a timer, the middle of the night), then her own outfit.
    func look(earned: Int, special: SpecialDay?, playingMusic: Bool, timing: Bool, now: Date = Date()) -> DanaLook {
        var look = look(trying: nil)
        let hour = Calendar.current.component(.hour, from: now)
        let smart = playingMusic ? "phones" : timing ? "hourglass" : hour < 5 ? "nightcap" : nil
        if let special {
            look.shell = special.shell
            look.layers = special.layers + [friend].compactMap { $0 }
        } else if let smart {
            look.layers = [smart] + [friend].compactMap { $0 }
        }
        look.glow = earned >= 500 ? .rose : earned >= 100 ? .golden : .none
        return look
    }
}

/// Drawings from art/, turned into images once and kept.
@MainActor
enum ArtImage {
    private static var cache: [String: NSImage] = [:]

    /// A layer of Dana, or nil if that item has no such layer.
    static func dana(_ name: String) -> NSImage? { image("dana/" + name, Art.dana[name], pixels: CGSize(width: 504, height: 480)) }

    static func icon(_ name: String) -> NSImage? { image("icons/" + name, Art.icons[name], pixels: CGSize(width: 96, height: 96)) }

    private static func image(_ key: String, _ svg: String?, pixels: CGSize) -> NSImage? {
        if let hit = cache[key] { return hit }
        guard let svg, let vector = NSImage(data: Data(svg.utf8)),
              let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(pixels.width), pixelsHigh: Int(pixels.height),
                                            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        vector.draw(in: NSRect(origin: .zero, size: pixels))
        NSGraphicsContext.restoreGraphicsState()
        let image = NSImage(size: NSSize(width: pixels.width / 2, height: pixels.height / 2))
        image.addRepresentation(bitmap)
        cache[key] = image
        return image
    }
}

/// One of the drawn icons from art/icons.
struct ArtIcon: View {
    let name: String
    var size: CGFloat = 32

    var body: some View {
        Group {
            if let image = ArtImage.icon(name) {
                Image(nsImage: image).resizable().interpolation(.high)
            } else {
                RoundedRectangle(cornerRadius: size * 0.28).fill(.gray)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
