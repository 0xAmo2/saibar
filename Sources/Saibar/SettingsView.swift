import ServiceManagement
import SwiftUI

/// One entry in the sidebar. To add a page: add a case here, an icon in
/// art/icons, then its view to the switch in `SettingsView`.
enum SettingsPage: String, CaseIterable, Identifiable {
    case home = "Home", shop = "Shop"
    case island = "Island", music = "Music", timer = "Timer", battery = "Battery", planner = "Planner", prayer = "Prayer", agents = "AI Agents", updates = "Updates", general = "General"

    var id: Self { self }

    var icon: String {
        switch self {
        case .updates: "update"
        default: String(describing: self)
        }
    }

    var isPlay: Bool { self == .home || self == .shop }
}

/// Which page Settings shows, so the menu bar can open it on a given page.
@MainActor
@Observable
final class SettingsNavigation {
    var page = SettingsPage.home
    var shopKind = DanaItem.Kind.shell
}

/// Colours of the game-style Settings window.
enum Theme {
    static let window = Color(red: 0.047, green: 0.102, blue: 0.125)
    static let rail = Color(red: 0.035, green: 0.082, blue: 0.102)
    static let panel = Color(red: 0.071, green: 0.145, blue: 0.173)
    static let panel2 = Color(red: 0.09, green: 0.188, blue: 0.224)
    static let well = Color(red: 0.039, green: 0.09, blue: 0.11)
    static let line = Color(red: 0.141, green: 0.259, blue: 0.298)
    static let ink = Color(red: 0.925, green: 0.969, blue: 0.965)
    static let soft = Color(red: 0.604, green: 0.714, blue: 0.722)
    static let lagoon = Color(red: 0.451, green: 0.859, blue: 0.82)
    static let gold = Color(red: 0.949, green: 0.757, blue: 0.306)
    static let red = Color(red: 0.878, green: 0.129, blue: 0.227)

    static func rarity(_ rarity: DanaItem.Rarity) -> Color {
        switch rarity {
        case .common: Color(red: 0.56, green: 0.7, blue: 0.69)
        case .rare: Color(red: 0.35, green: 0.66, blue: 1)
        case .epic: Color(red: 0.72, green: 0.51, blue: 1)
        case .legendary: gold
        }
    }

    static func title(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy, design: .rounded) }
}

struct SettingsView: View {
    @Bindable var settings: AppSettings
    let model: IslandModel
    @Bindable var navigation: SettingsNavigation
    @State private var toast: String?

    var body: some View {
        HStack(spacing: 0) {
            rail
            Rectangle().fill(Theme.line).frame(width: 1)
            VStack(spacing: 0) {
                HUD(model: model)
                Rectangle().fill(Theme.line).frame(height: 1)
                ScrollView {
                    page.padding(20).frame(maxWidth: .infinity, alignment: .leading)
                }
                .id(navigation.page)
            }
        }
        .frame(width: 1060, height: 680)
        .background(Theme.window)
        .foregroundStyle(Theme.ink)
        .tint(Theme.lagoon)
        .preferredColorScheme(.dark)
        .overlay(alignment: .bottom) {
            if let toast {
                Text(toast)
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Theme.window, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.gold))
                    .shadow(radius: 16)
                    .padding(.bottom, 22)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    private var rail: some View {
        VStack(spacing: 2) {
            ForEach(SettingsPage.allCases) { page in
                if page == .home || page == .island {
                    Text(page.isPlay ? "PLAY" : "OPTIONS")
                        .font(.system(size: 9.5, weight: .semibold)).kerning(1)
                        .foregroundStyle(Theme.soft.opacity(0.6))
                        .padding(.top, page.isPlay ? 4 : 6).padding(.bottom, 1)
                }
                Button { navigation.page = page } label: {
                    VStack(spacing: 3) {
                        ArtIcon(name: page.icon, size: 27)
                            .opacity(navigation.page == page ? 1 : 0.8)
                            .shadow(color: navigation.page == page ? Theme.lagoon.opacity(0.45) : .clear, radius: 8)
                            .overlay(alignment: .topTrailing) {
                                if page == .island {
                                    Text("NEW").font(.system(size: 7, weight: .heavy)).foregroundStyle(Color(red: 0.02, green: 0.19, blue: 0.2))
                                        .padding(.horizontal, 3).padding(.vertical, 1)
                                        .background(Theme.lagoon, in: Capsule())
                                        .offset(x: 12, y: -3)
                                }
                            }
                        Text(page.rawValue).font(.system(size: 11, weight: .medium))
                            .foregroundStyle(navigation.page == page ? Theme.ink : Theme.soft)
                    }
                    .frame(width: 76).padding(.vertical, 2)
                    .background(navigation.page == page ? Color.white.opacity(0.07) : .clear, in: RoundedRectangle(cornerRadius: 12))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(page.rawValue)
                .accessibilityAddTraits(navigation.page == page ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.top, 20) // room for the window buttons
        .frame(width: 92)
        .frame(maxHeight: .infinity)
        .background(Theme.rail)
    }

    @ViewBuilder private var page: some View {
        switch navigation.page {
        case .home: HomePage(model: model, navigation: navigation)
        case .shop: ShopPage(model: model, navigation: navigation, showToast: showToast)
        case .island: IslandEditor(settings: settings, model: model)
        case .music: MusicPage(settings: settings)
        case .timer: TimerPage(settings: settings)
        case .battery: BatteryPage(settings: settings)
        case .planner: PlannerPage(settings: settings, model: model)
        case .prayer: PrayerPage(settings: settings)
        case .agents: AgentsPage(settings: settings, model: model)
        case .updates: UpdatesPage(settings: settings, updater: model.updater)
        case .general: GeneralPage(settings: settings)
        }
    }

    private func showToast(_ text: String) {
        withAnimation(.snappy) { toast = text }
        Task {
            try? await Task.sleep(for: .seconds(2.4))
            withAnimation(.snappy) { if toast == text { toast = nil } }
        }
    }
}

// MARK: - Pieces

/// The bar along the top: rank, daily quest and pearls.
private struct HUD: View {
    let model: IslandModel

    var body: some View {
        let earned = model.agents.pearls
        let rank = PearlRank.of(earned), next = PearlRank.after(earned)
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(RadialGradient(colors: [Color(red: 0.13, green: 0.33, blue: 0.36), Color(red: 0.05, green: 0.16, blue: 0.19)],
                                             center: .center, startRadius: 2, endRadius: 24))
                DanaView(activity: .working, supply: .plenty, size: 40, look: model.wardrobe.look(trying: nil), extras: false, still: true)
                    .offset(y: 2)
            }
            .frame(width: 44, height: 44)
            .clipShape(Circle())
            .overlay(Circle().stroke(Theme.gold, lineWidth: 2))
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    (Text("Rank ").foregroundStyle(Theme.soft) + Text(rank.name).fontWeight(.semibold))
                    Spacer()
                    Text(next.map { "\(earned)/\($0.pearls) to \($0.name)" } ?? "Top rank").foregroundStyle(Theme.soft)
                }
                .font(.system(size: 12))
                Meter(value: next.map { Double(earned - rank.pearls) / Double($0.pearls - rank.pearls) } ?? 1,
                      colors: [Color(red: 0.96, green: 0.82, blue: 0.48), Color(red: 0.95, green: 0.66, blue: 0.31)])
            }
            let done = min(model.agents.tasksToday, AgentMonitor.questGoal)
            HStack(spacing: 8) {
                ArtIcon(name: "quest", size: 24)
                Text(done >= AgentMonitor.questGoal ? "Quest done, +\(AgentMonitor.questReward) pearls" : "Finish \(AgentMonitor.questGoal) tasks today")
                    .font(.system(size: 12))
                Meter(value: Double(done) / Double(AgentMonitor.questGoal), colors: [Theme.lagoon, Color(red: 0.25, green: 0.7, blue: 0.79)])
                    .frame(width: 64)
                Text("\(done)/\(AgentMonitor.questGoal)").font(.system(size: 12, weight: .bold).monospacedDigit())
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line))
            .help("A new quest every day. The reward is added when you finish it.")
            HStack(spacing: 7) {
                PearlDot(size: 20)
                Text("\(model.wardrobe.balance(earned: earned))")
                    .font(Theme.title(22).monospacedDigit())
                    .foregroundStyle(Color(red: 1, green: 0.91, blue: 0.66))
                    .contentTransition(.numericText())
            }
            .padding(.leading, 6).padding(.trailing, 12).padding(.vertical, 5)
            .background(LinearGradient(colors: [Color(red: 0.16, green: 0.13, blue: 0.06), Color(red: 0.1, green: 0.08, blue: 0.04)],
                                       startPoint: .top, endPoint: .bottom), in: Capsule())
            .overlay(Capsule().stroke(Color(red: 0.42, green: 0.33, blue: 0.13)))
            .help("Pearls you can spend")
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(model.wardrobe.balance(earned: earned)) pearls to spend")
        }
        .padding(.horizontal, 18).padding(.vertical, 11)
        .background(LinearGradient(colors: [Color(red: 0.063, green: 0.137, blue: 0.165), Theme.window], startPoint: .top, endPoint: .bottom))
    }
}

struct PearlDot: View {
    var size: CGFloat = 14

    var body: some View {
        Circle()
            .fill(RadialGradient(colors: [.white, Color(red: 0.96, green: 0.91, blue: 0.94), Color(red: 0.78, green: 0.67, blue: 0.79)],
                                 center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: size * 0.7))
            .frame(width: size, height: size)
            .shadow(color: .white.opacity(0.35), radius: size * 0.3)
            .accessibilityHidden(true)
    }
}

private struct Meter: View {
    let value: Double
    let colors: [Color]

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(red: 0.027, green: 0.078, blue: 0.1))
                Capsule().fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(0, min(1, value)) * proxy.size.width)
            }
            .overlay(Capsule().stroke(Theme.line))
        }
        .frame(height: 9)
        .accessibilityHidden(true)
    }
}

struct PageHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(Theme.title(26))
            Spacer()
            Text(subtitle).font(.system(size: 13)).foregroundStyle(Theme.soft)
        }
        .padding(.bottom, 4)
    }
}

struct Card<Content: View>: View {
    var title: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title { Text(title).font(Theme.title(16)) }
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.line))
    }
}

/// A setting: drawn icon, title, a line of explanation, and its control.
private struct OptionRow<Control: View>: View {
    let icon: String
    let title: String
    var detail: String?
    @ViewBuilder let control: Control

    var body: some View {
        HStack(spacing: 12) {
            ArtIcon(name: icon, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13.5, weight: .semibold))
                if let detail {
                    Text(detail).font(.system(size: 12)).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            control
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line))
        .accessibilityElement(children: .combine)
    }
}

/// A big game-style switch.
private struct GameSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                Capsule().fill(configuration.isOn
                               ? AnyShapeStyle(LinearGradient(colors: [Theme.lagoon, Color(red: 0.25, green: 0.7, blue: 0.66)], startPoint: .top, endPoint: .bottom))
                               : AnyShapeStyle(Theme.line))
                Circle().fill(configuration.isOn ? .white : Color(red: 0.85, green: 0.9, blue: 0.9))
                    .padding(3)
                    .shadow(color: .black.opacity(0.3), radius: 1, y: 1)
            }
            .frame(width: 48, height: 28)
            .animation(.snappy(duration: 0.18), value: configuration.isOn)
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

struct Switch: View {
    @Binding var isOn: Bool

    var body: some View {
        Toggle("", isOn: $isOn).toggleStyle(GameSwitch()).labelsHidden()
    }
}

/// A row of choices, one picked.
struct Segments<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [(String, Value)]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { index in
                let (label, value) = options[index]
                Button { selection = value } label: {
                    Text(label)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(selection == value ? Theme.ink : Theme.soft)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(selection == value ? Theme.panel2 : .clear, in: RoundedRectangle(cornerRadius: 8))
                        .shadow(color: selection == value ? .black.opacity(0.35) : .clear, radius: 0, y: 2)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == value ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Theme.well, in: RoundedRectangle(cornerRadius: 11))
        .overlay(RoundedRectangle(cornerRadius: 11).stroke(Theme.line))
    }
}

struct GameButton: ButtonStyle {
    enum Kind { case lagoon, gold, plain, danger, quiet }
    var kind = Kind.plain

    func makeBody(configuration: Configuration) -> some View {
        let (fill, text, edge): (AnyShapeStyle, Color, Color) = switch kind {
        case .lagoon: (AnyShapeStyle(LinearGradient(colors: [Color(red: 0.56, green: 0.94, blue: 0.9), Color(red: 0.31, green: 0.78, blue: 0.73)], startPoint: .top, endPoint: .bottom)),
                       Color(red: 0.02, green: 0.19, blue: 0.2), Color(red: 0.16, green: 0.55, blue: 0.52))
        case .gold: (AnyShapeStyle(LinearGradient(colors: [Color(red: 1, green: 0.85, blue: 0.48), Color(red: 0.91, green: 0.66, blue: 0.23)], startPoint: .top, endPoint: .bottom)),
                     Color(red: 0.23, green: 0.15, blue: 0.02), Color(red: 0.61, green: 0.43, blue: 0.09))
        case .plain: (AnyShapeStyle(Theme.panel2), Theme.ink, .clear)
        case .danger: (AnyShapeStyle(Color(red: 0.23, green: 0.07, blue: 0.1)), Color(red: 1, green: 0.6, blue: 0.65), .clear)
        case .quiet: (AnyShapeStyle(Color(red: 0.1, green: 0.17, blue: 0.2)), Theme.soft, .clear)
        }
        return configuration.label
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(text)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .frame(minHeight: 28)
            .background(fill, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(kind == .plain ? Theme.line : .clear))
            .background(RoundedRectangle(cornerRadius: 10).fill(edge).offset(y: configuration.isPressed ? 0 : 3))
            .offset(y: configuration.isPressed ? 2 : 0)
            .padding(.bottom, 3)
    }
}

/// Dana on the sea floor.
private struct Stage: View {
    let model: IslandModel
    let look: DanaLook
    let tag: String
    var size: CGFloat = 200

    var body: some View {
        LinearGradient(colors: [Color(red: 0.12, green: 0.4, blue: 0.44), Color(red: 0.05, green: 0.23, blue: 0.27), Color(red: 0.03, green: 0.14, blue: 0.16)],
                       startPoint: .top, endPoint: .bottom)
        .frame(maxWidth: .infinity)
        .frame(height: size * 1.04)
        .overlay {
            // Overlays don't change the stage's size, so the sand can be wider than it.
            ZStack {
                Ellipse()
                    .fill(LinearGradient(colors: [Color(red: 0.91, green: 0.84, blue: 0.66), Color(red: 0.73, green: 0.61, blue: 0.39)], startPoint: .top, endPoint: .bottom))
                    .frame(width: size * 1.5, height: size * 0.6)
                    .offset(y: size * 0.58)
                DanaView(activity: model.agents.activity, supply: model.agents.supply == .empty ? .plenty : model.agents.supply,
                         size: size * 0.82, look: look)
                    .offset(y: size * 0.04)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color(red: 0.18, green: 0.36, blue: 0.4)))
        .overlay(alignment: .topLeading) {
            Text(tag).font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 10).padding(.vertical, 3)
                .background(.black.opacity(0.5), in: Capsule())
                .padding(10)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Dana, \(tag.lowercased())")
    }
}

// MARK: - Play

private struct HomePage: View {
    let model: IslandModel
    let navigation: SettingsNavigation

    var body: some View {
        let wardrobe = model.wardrobe, settings = model.settings
        let city = PrayerCity.named(settings.prayerCity)
        let today = settings.specialDays ? SpecialDay.on(Date(), in: city) : nil
        VStack(alignment: .leading, spacing: 14) {
            PageHeader(title: "Dana’s room", subtitle: "Click a slot to change it.")
            HStack(alignment: .top, spacing: 16) {
                VStack(spacing: 14) {
                    Stage(model: model, look: model.danaLook, tag: today.map { "Dressed up for \($0.rawValue)" } ?? "Wearing now")
                    Card {
                        HStack {
                            stat("\(model.agents.pearls)", "Pearls earned")
                            stat("\(model.agents.tasksToday)", "Tasks today")
                            stat("\(wardrobe.owned.count)/\(DanaItem.all.count)", "Items owned")
                        }
                    }
                }
                .frame(width: 290)
                VStack(spacing: 14) {
                    Card(title: "Wearing") {
                        HStack(spacing: 8) {
                            slot(wardrobe.shell, "Shell", .shell)
                            slot(wardrobe.accessory, "Accessory", .accessory)
                            slot(wardrobe.friend, "Friend", .friend)
                        }
                    }
                    Card(title: today == nil ? "Next special day" : "Today") { specialDay(city: city) }
                    Card(title: "Badges") {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 8)], spacing: 8) {
                            ForEach(badges, id: \.name) { badge in
                                VStack(spacing: 4) {
                                    ArtIcon(name: badge.earned ? badge.icon : "lock", size: 40)
                                    Text(badge.name).font(.system(size: 11)).multilineTextAlignment(.center)
                                        .foregroundStyle(badge.earned ? Theme.ink : Theme.soft)
                                }
                                .frame(maxWidth: .infinity).padding(.vertical, 8)
                                .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 12))
                                .opacity(badge.earned ? 1 : 0.5)
                                .help(badge.how)
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel("\(badge.name), \(badge.earned ? "earned" : "locked: \(badge.how)")")
                            }
                        }
                    }
                }
            }
        }
    }

    private var badges: [(name: String, icon: String, earned: Bool, how: String)] {
        let pearls = model.agents.pearls, owned = model.wardrobe.owned
        return [
            ("First pearl", "pearl", pearls >= 1, "Let an agent finish a task."),
            ("10 pearls", "star", pearls >= 10, "Earn 10 pearls."),
            ("Night owl", "moon", model.agents.nightOwl, "Finish a task after midnight."),
            ("First buy", "bag", owned.count > 1, "Buy something in the shop."),
            ("100 pearls", "medal", pearls >= 100, "Earn 100 pearls."),
            ("Collector", "crown", owned.count >= 10, "Own 10 items."),
            ("Find the dugong", "wave", owned.contains("dugong"), "Bring home the rarest friend.")
        ]
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(Theme.title(24).monospacedDigit())
            Text(label).font(.system(size: 11.5)).foregroundStyle(Theme.soft)
        }
        .frame(maxWidth: .infinity)
    }

    private func slot(_ id: String?, _ label: String, _ kind: DanaItem.Kind) -> some View {
        let item = id.flatMap(DanaItem.named)
        return Button {
            navigation.shopKind = item?.kind ?? kind
            navigation.page = .shop
        } label: {
            VStack(spacing: 2) {
                Group {
                    if let item {
                        DanaView(activity: .working, supply: .plenty, size: 60, look: thumbnail(item), extras: false, still: true)
                    } else {
                        Image(systemName: "plus").font(.system(size: 20, weight: .bold)).foregroundStyle(Theme.soft)
                    }
                }
                .frame(height: 66)
                Text(item?.name ?? "Empty").font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                Text(label).font(.system(size: 11.5)).foregroundStyle(Theme.soft)
            }
            .frame(maxWidth: .infinity).padding(8)
            .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(label): \(item?.name ?? "empty"). Opens the shop.")
    }

    @ViewBuilder private func specialDay(city: PrayerCity) -> some View {
        if !model.settings.specialDays {
            Text("Special days are off. Turn them on in AI Agents.").foregroundStyle(Theme.soft)
        } else if let next = SpecialDay.next(after: Date(), in: city) {
            HStack(spacing: 14) {
                DanaView(activity: .working, supply: .plenty, size: 64,
                         look: DanaLook(shell: next.day.shell, layers: next.day.layers), extras: false, still: true)
                    .frame(width: 80)
                VStack(alignment: .leading, spacing: 3) {
                    Text(next.days == 0 ? "Today!" : next.days == 1 ? "Tomorrow" : "In \(next.days) days")
                        .font(Theme.title(22)).foregroundStyle(Theme.lagoon)
                    Text(next.day.rawValue).font(.system(size: 14, weight: .semibold))
                    Text(next.days == 0 ? "Dana is dressed up for the day, for free."
                                        : "From \(next.start.formatted(.dateTime.day().month(.wide))). Dana dresses up by herself, for free.")
                        .font(.system(size: 12.5)).foregroundStyle(Theme.soft)
                }
            }
        }
    }
}

/// How an item looks on its own, for thumbnails.
private func thumbnail(_ item: DanaItem) -> DanaLook {
    item.kind == .shell ? DanaLook(shell: DanaLook.Shell(rawValue: item.id) ?? .classic) : DanaLook(layers: [item.id])
}

private struct ShopPage: View {
    let model: IslandModel
    @Bindable var navigation: SettingsNavigation
    let showToast: (String) -> Void
    @State private var trying: DanaItem?
    @State private var ownedOnly = false

    var body: some View {
        let wardrobe = model.wardrobe
        let items = DanaItem.all.filter { $0.kind == navigation.shopKind && (!ownedOnly || wardrobe.owned.contains($0.id)) }
        VStack(alignment: .leading, spacing: 14) {
            PageHeader(title: "Pearl shop", subtitle: "Every finished task earns a pearl.")
            HStack(alignment: .top, spacing: 16) {
                VStack(spacing: 12) {
                    Stage(model: model, look: wardrobe.look(trying: trying), tag: trying == nil ? "Wearing now" : "Trying on", size: 210)
                    Card {
                        VStack(spacing: 6) {
                            Text(trying?.name ?? "Pick an item").font(Theme.title(19))
                            Text(trying?.note ?? "Click any item to see it on Dana before you buy it.")
                                .font(.system(size: 12.5)).foregroundStyle(Theme.soft).multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                            if let trying { action(for: trying).padding(.top, 4) }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(width: 250)
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 6) {
                        ForEach(DanaItem.Kind.allCases, id: \.self) { kind in
                            Button {
                                navigation.shopKind = kind
                                trying = nil
                            } label: {
                                HStack(spacing: 4) {
                                    Text(kind.rawValue)
                                    Text("\(DanaItem.all.filter { $0.kind == kind }.count)").opacity(0.6)
                                }
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(navigation.shopKind == kind ? Color(red: 0.02, green: 0.15, blue: 0.16) : Theme.ink)
                                .padding(.horizontal, 12).padding(.vertical, 6)
                                .background(navigation.shopKind == kind ? AnyShapeStyle(Theme.lagoon) : AnyShapeStyle(Theme.panel), in: Capsule())
                                .overlay(Capsule().stroke(navigation.shopKind == kind ? .clear : Theme.line))
                                .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(navigation.shopKind == kind ? .isSelected : [])
                        }
                        Spacer()
                        Text("Owned only").font(.system(size: 12)).foregroundStyle(Theme.soft)
                        Switch(isOn: $ownedOnly).scaleEffect(0.8)
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 136), spacing: 10)], spacing: 10) {
                        ForEach(items) { item in card(item) }
                    }
                    if items.isEmpty {
                        Text("Nothing owned here yet.").foregroundStyle(Theme.soft).padding(.top, 20)
                    }
                }
            }
        }
    }

    private func card(_ item: DanaItem) -> some View {
        let color = Theme.rarity(item.rarity)
        return VStack(spacing: 4) {
            DanaView(activity: .working, supply: .plenty, size: 86, look: thumbnail(item), extras: false, still: true)
                .frame(maxWidth: .infinity).frame(height: 104)
                .background(RadialGradient(colors: [color.opacity(0.22), Theme.well], center: .center, startRadius: 4, endRadius: 70),
                            in: RoundedRectangle(cornerRadius: 12))
            Text(item.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
            Text(item.rarity.rawValue.uppercased()).font(.system(size: 9.5, weight: .bold)).kerning(0.6).foregroundStyle(color)
            action(for: item)
        }
        .padding(8)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16))
        .overlay(alignment: .top) { UnevenRoundedRectangle(topLeadingRadius: 16, topTrailingRadius: 16).fill(color).frame(height: 3) }
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(trying == item ? Theme.lagoon : Theme.line, lineWidth: trying == item ? 2 : 1))
        .contentShape(RoundedRectangle(cornerRadius: 16))
        .onTapGesture { trying = item }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(item.name), \(item.rarity.rawValue)")
        .accessibilityAction(named: "Try on") { trying = item }
    }

    @ViewBuilder private func action(for item: DanaItem) -> some View {
        let wardrobe = model.wardrobe, earned = model.agents.pearls
        let balance = wardrobe.balance(earned: earned)
        Group {
            if wardrobe.owned.contains(item.id) {
                if wardrobe.isWearing(item) {
                    if item.slot == .shell {
                        Button("Wearing") {}.buttonStyle(GameButton(kind: .quiet)).disabled(true)
                    } else {
                        Button("Take off") { wardrobe.takeOff(item.slot) }.buttonStyle(GameButton(kind: .quiet))
                    }
                } else {
                    Button("Wear") { wardrobe.wear(item); trying = item }.buttonStyle(GameButton(kind: .lagoon))
                }
            } else if balance >= item.price {
                Button {
                    if wardrobe.buy(item, earned: earned) {
                        trying = item
                        showToast("Dana got the \(item.name)! −\(item.price) pearls")
                    }
                } label: {
                    HStack(spacing: 5) { Text("Buy"); PearlDot(size: 12); Text("\(item.price)") }
                }
                .buttonStyle(GameButton(kind: .gold))
                .accessibilityLabel("Buy for \(item.price) pearls")
            } else {
                Button {} label: {
                    HStack(spacing: 4) { Image(systemName: "lock.fill").font(.system(size: 10)); Text("\(item.price - balance) more") }
                }
                .buttonStyle(GameButton(kind: .quiet)).disabled(true)
                .accessibilityLabel("Needs \(item.price - balance) more pearls")
            }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Options

private struct MusicPage: View {
    @Bindable var settings: AppSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            PageHeader(title: "Music", subtitle: "What’s playing, with its cover and buttons.")
            OptionRow(icon: "music", title: "Show what’s playing", detail: "Song, artist and buttons in the open island.") { Switch(isOn: $settings.showMusic) }
            Group {
                OptionRow(icon: "beside", title: "Show on the closed island", detail: "Keeps the cover visible while music plays.") { Switch(isOn: $settings.musicBesideNotch) }
                OptionRow(icon: "image", title: "Find song covers online",
                          detail: "When a player gives no cover, as Chrome doesn't, sends its title and artist to YouTube.") { Switch(isOn: $settings.findArtwork) }
            }
            .disabled(!settings.showMusic).opacity(settings.showMusic ? 1 : 0.5)
        }
    }
}

private struct TimerPage: View {
    @Bindable var settings: AppSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            PageHeader(title: "Timer", subtitle: "A countdown in the island.")
            OptionRow(icon: "timer", title: "Show the timer", detail: "Turning this off stops a running timer.") { Switch(isOn: $settings.showTimer) }
            Group {
                OptionRow(icon: "beside", title: "Countdown on the closed island") { Switch(isOn: $settings.timerBesideNotch) }
                OptionRow(icon: "bell", title: "Sound when finished") {
                    Picker("Sound", selection: $settings.timerSound) {
                        Text("None").tag("")
                        ForEach(["Glass", "Ping", "Hero", "Funk", "Submarine"], id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden().frame(width: 130)
                    .onChange(of: settings.timerSound) { _, sound in NSSound(named: sound)?.play() }
                }
                Card(title: "Quick timers") {
                    HStack(spacing: 10) {
                        ForEach(settings.timerPresets.indices, id: \.self) { index in
                            VStack(spacing: 6) {
                                Text("\(settings.timerPresets[index]) min").font(Theme.title(18).monospacedDigit())
                                Stepper("Minutes for button \(index + 1)", value: $settings.timerPresets[index], in: 1...180).labelsHidden()
                            }
                            .frame(maxWidth: .infinity).padding(.vertical, 8)
                            .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }
            }
            .disabled(!settings.showTimer).opacity(settings.showTimer ? 1 : 0.5)
        }
    }
}

private struct BatteryPage: View {
    @Bindable var settings: AppSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            PageHeader(title: "Battery", subtitle: "Charging and low battery alerts.")
            OptionRow(icon: "battery", title: "Show battery level", detail: "In the open island.") { Switch(isOn: $settings.showBattery) }
            OptionRow(icon: "bolt", title: "When plugged in", detail: "A short charging note on the island.") { Switch(isOn: $settings.showCharging) }
            OptionRow(icon: "low", title: "When the battery is low", detail: "A warning on the island.") { Switch(isOn: $settings.lowBatteryAlert) }
            OptionRow(icon: "low", title: "Low battery level") {
                Segments(selection: $settings.lowBatteryLevel, options: [10, 15, 20, 30, 40].map { ("\($0)%", $0) })
            }
            .disabled(!settings.lowBatteryAlert).opacity(settings.lowBatteryAlert ? 1 : 0.5)
        }
    }
}

private struct PlannerPage: View {
    @Bindable var settings: AppSettings
    let model: IslandModel

    var body: some View {
        let meetings = model.meetings
        VStack(alignment: .leading, spacing: 10) {
            PageHeader(title: "Planner", subtitle: "Tasks, meetings and notes in the island.")
            OptionRow(icon: "check", title: "Tasks", detail: "Add a task and press Return. Kept on this Mac; finished ones clear at midnight. Place it in Settings → Island.") {
                Switch(isOn: $settings.showTasks)
            }
            OptionRow(icon: "planner", title: "Meetings", detail: meetingDetail(meetings.access)) {
                HStack(spacing: 10) {
                    if settings.showMeetings && meetings.access != .granted {
                        Button(meetings.access == .denied ? "Open Settings" : "Allow") { meetings.requestAccess() }
                            .buttonStyle(GameButton(kind: .lagoon))
                    }
                    Switch(isOn: $settings.showMeetings)
                }
            }
            if settings.showMeetings {
                OptionRow(icon: "bell", title: "Remind me", detail: "The closed island shows the meeting this long before it starts.") {
                    Segments(selection: $settings.meetingReminder, options: [("Off", 0), ("1 min", 1), ("5 min", 5), ("10 min", 10)])
                }
                if meetings.access == .granted {
                    Card(title: "Calendars") {
                        let calendars = meetings.calendars
                        if calendars.isEmpty {
                            Text("No calendars yet. Add accounts in the Calendar app.").font(.system(size: 12)).foregroundStyle(Theme.soft)
                        }
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                            ForEach(calendars, id: \.id) { calendar in
                                let shown = !meetings.hidden.contains(calendar.id)
                                Button {
                                    if shown { meetings.hidden.insert(calendar.id) } else { meetings.hidden.remove(calendar.id) }
                                } label: {
                                    HStack(spacing: 8) {
                                        RoundedRectangle(cornerRadius: 4)
                                            .fill(shown ? PlannerStyle.color(calendar.color) : .clear)
                                            .overlay(RoundedRectangle(cornerRadius: 4).stroke(PlannerStyle.color(calendar.color), lineWidth: 1.5))
                                            .overlay { if shown { Image(systemName: "checkmark").font(.system(size: 9, weight: .heavy)).foregroundStyle(.white) } }
                                            .frame(width: 16, height: 16)
                                        Text(calendar.title).font(.system(size: 12.5)).foregroundStyle(shown ? Theme.ink : Theme.soft).lineLimit(1)
                                        Spacer(minLength: 0)
                                    }
                                    .padding(.horizontal, 10).padding(.vertical, 7)
                                    .background(Theme.well, in: RoundedRectangle(cornerRadius: 10))
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(shown ? .isSelected : [])
                            }
                        }
                    }
                }
            }
            OptionRow(icon: "note", title: "Notes", detail: "Quick ideas, kept on this Mac. Hover a note to copy it or make it a task.") {
                Switch(isOn: $settings.showNotes)
            }
            if settings.showNotes {
                OptionRow(icon: "keyboard", title: "Note shortcut  ⌃⌥N", detail: "Control-Option-N opens the island on Notes from any app. Return saves and closes it.") {
                    Switch(isOn: $settings.noteShortcut)
                }
            }
        }
    }

    private func meetingDetail(_ access: MeetingMonitor.Access) -> String {
        switch access {
        case .granted: "Your next meetings from the Calendar app, with Join for Zoom, Meet, Teams and Webex."
        case .notAsked: "Reads the Calendar app, which can include Google and Outlook. Needs your permission."
        case .denied: "Saibar isn’t allowed to read your calendar. Turn it on in System Settings → Privacy & Security → Calendars."
        }
    }
}

private struct PrayerPage: View {
    @Bindable var settings: AppSettings

    var body: some View {
        let city = PrayerCity.named(settings.prayerCity)
        VStack(alignment: .leading, spacing: 10) {
            PageHeader(title: "Prayer", subtitle: "Prayer times in the island, and the alert.")
            OptionRow(icon: "pin", title: "City", detail: "Official times for \(city.country), worked out on your Mac.") {
                Picker("City", selection: $settings.prayerCity) {
                    ForEach(PrayerCity.all) { Text($0.name).tag($0.name) }
                }
                .labelsHidden().frame(width: 150)
            }
            OptionRow(icon: "clock", title: "Clock and prayer blocks", detail: "The time and today’s prayers in the island. Place them in Settings → Island.") { Switch(isOn: $settings.showClock) }
            OptionRow(icon: "bell", title: "Prayer alert", detail: "A note on the island when it’s time to pray.") { Switch(isOn: $settings.prayerAlert) }
            Card {
                TimelineView(.everyMinute) { context in
                    let next = PrayerTimes.next(after: context.date, city: city, method: city.method)
                    // After Isha this is tomorrow's list, so the next prayer is in it.
                    let day = next?.time ?? context.date
                    let times = PrayerTimes(on: day, city: city, method: city.method).times
                    Text("\(Calendar.current.isDate(day, inSameDayAs: context.date) ? "Today" : "Tomorrow") in \(city.name)").font(Theme.title(16)).frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: 6) {
                        ForEach(Prayer.allCases) { prayer in
                            let isNext = next?.prayer == prayer
                            VStack(spacing: 2) {
                                Text(times[prayer].map { clock($0, city.zone) } ?? "–").font(Theme.title(17).monospacedDigit())
                                Text(prayer.rawValue).font(.system(size: 11.5))
                                Text(prayer.arabic).font(.system(size: 12))
                            }
                            .foregroundStyle(isNext ? Theme.lagoon : prayer == .sunrise ? Theme.soft : Theme.ink)
                            .frame(maxWidth: .infinity).padding(.vertical, 8)
                            .background(isNext ? Color(red: 0.11, green: 0.29, blue: 0.32) : Theme.well, in: RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(isNext ? Color(red: 0.25, green: 0.62, blue: 0.6) : Theme.line))
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                Text("Your mosque’s times may differ by a minute or two.").font(.system(size: 12)).foregroundStyle(Theme.soft)
            }
        }
    }

    private func clock(_ time: Date, _ zone: TimeZone) -> String {
        var format = Date.FormatStyle.dateTime.hour(.defaultDigits(amPM: .omitted)).minute()
        format.timeZone = zone
        return time.formatted(format)
    }
}

private struct AgentsPage: View {
    @Bindable var settings: AppSettings
    let model: IslandModel

    private static let moods: [(name: String, activity: AgentMonitor.Activity, supply: AgentMonitor.Supply)] = [
        ("Asleep", .sleeping, .plenty), ("Working", .working, .plenty), ("Needs you", .needsYou, .plenty),
        ("Done", .happy, .plenty), ("Running low", .working, .low), ("Limit", .sleeping, .empty)
    ]

    var body: some View {
        let agents = model.agents
        VStack(alignment: .leading, spacing: 10) {
            PageHeader(title: "AI Agents", subtitle: "Dana watches your agents and earns pearls.")
            ForEach(AgentKind.allCases) { kind in AgentCard(kind: kind, model: model) }
            OptionRow(icon: "pearl", title: "Show Dana", detail: "The pearl who watches your agents.") { Switch(isOn: $settings.showPet) }
            OptionRow(icon: "house", title: "Where she lives") {
                Segments(selection: $settings.petInIsland, options: [("Island", true), ("Screen", false)])
            }
            .disabled(!settings.showPet).opacity(settings.showPet ? 1 : 0.5)
            OptionRow(icon: "star", title: "Dress up on special days",
                      detail: "National Day for your prayer city’s country, Ramadan and Eid.") { Switch(isOn: $settings.specialDays) }
            Card(title: "Try her moods") {
                HStack {
                    ForEach(Self.moods, id: \.name) { mood in
                        Button { agents.showPreview(mood.activity, mood.supply) } label: {
                            VStack(spacing: 4) {
                                DanaView(activity: mood.activity, supply: mood.supply, size: 48, look: model.danaLook, extras: false, still: true)
                                Text(mood.name).font(.system(size: 11)).foregroundStyle(Theme.soft)
                            }
                            .frame(maxWidth: .infinity).padding(.vertical, 6)
                            .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 12))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

}

/// Connects or disconnects one agent, and shows its limits.
private struct AgentCard: View {
    let kind: AgentKind
    let model: IslandModel
    @State private var isConnected: Bool
    @State private var error: String?

    init(kind: AgentKind, model: IslandModel) {
        self.kind = kind
        self.model = model
        _isConnected = State(initialValue: AgentConnector(kind).isConnected)
    }

    var body: some View {
        let connector = AgentConnector(kind)
        let installed = connector.isInstalled
        Card {
            HStack(spacing: 12) {
                AgentBadge(agent: kind, size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(kind.fullName).font(.system(size: 13.5, weight: .semibold))
                    Text(status(installed: installed)).font(.system(size: 12))
                        .foregroundStyle(isConnected ? Theme.lagoon : Theme.soft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Button(isConnected ? "Disconnect" : "Connect") { toggle() }
                    .buttonStyle(GameButton(kind: isConnected ? .danger : .lagoon))
                    .disabled(!installed && !isConnected)
                    .opacity(!installed && !isConnected ? 0.5 : 1)
            }
            if let note = note { Text(note).font(.system(size: 12)).foregroundStyle(Theme.gold).fixedSize(horizontal: false, vertical: true) }
            if let error { Text(error).font(.system(size: 12)).foregroundStyle(Theme.red) }
            if isConnected, let limits = model.agents.limits[kind] {
                HStack(spacing: 16) {
                    LimitBar(title: "5 hours", window: limits.fiveHour)
                    LimitBar(title: "Week", window: limits.sevenDay)
                }
            }
        }
    }

    private func status(installed: Bool) -> String {
        if isConnected {
            switch kind {
            case .claude: return "Connected · terminal, desktop app and editors"
            case .codex: return "Connected · ChatGPT app, Codex CLI and editors"
            case .antigravity: return "Connected · Antigravity app, IDE and CLI"
            }
        }
        guard installed else { return "Not found on this Mac." }
        switch kind {
        case .claude: return "Adds hooks and a status line to ~/.claude/settings.json, after making a backup."
        case .codex: return "Adds hooks to ~/.codex/hooks.json, used by the ChatGPT app, the CLI and editors."
        case .antigravity: return "Adds a hook to ~/.gemini/config/hooks.json, used by the app, the IDE and the CLI."
        }
    }

    private var note: String? {
        guard isConnected else { return nil }
        switch kind {
        case .claude:
            return AgentConnector(.claude).readsLimits ? nil : "You already use another status line, so limits can’t be shown."
        case .codex:
            return "Codex asks before running new hooks: approve Saibar’s once in Codex’s Settings → Hooks, or with /hooks in the CLI."
        case .antigravity:
            return "Antigravity doesn’t say when it’s waiting for you, so Dana shows it working and done."
                + (AntigravityUsage.tool == nil ? " Install the Antigravity CLI to see its limits." : "")
        }
    }

    private func toggle() {
        do {
            if isConnected { try AgentConnector(kind).disconnect() } else { try AgentConnector(kind).connect() }
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
        isConnected = AgentConnector(kind).isConnected
        model.refreshConnections()
    }
}

private struct UpdatesPage: View {
    @Bindable var settings: AppSettings
    let updater: Updater

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            PageHeader(title: "Updates", subtitle: "New versions come from the Saibar project on GitHub.")
            if updater.isConfigured { status } else {
                OptionRow(icon: "update", title: "Saibar \(updater.version)",
                          detail: "Updates switch on once Saibar has a home on GitHub. Its address goes in Info.plist under SaibarRepository.") { EmptyView() }
            }
            OptionRow(icon: "update", title: "Check automatically", detail: "Once a day, with a note on the island when there’s an update.") {
                Switch(isOn: $settings.checkForUpdates)
            }
            .disabled(!updater.isConfigured).opacity(updater.isConfigured ? 1 : 0.5)
            if let page = updater.releasesPage {
                OptionRow(icon: "github", title: "Where updates come from", detail: page.absoluteString.replacingOccurrences(of: "https://", with: "")) {
                    Button("Open") { NSWorkspace.shared.open(page) }.buttonStyle(GameButton())
                }
            }
        }
    }

    @ViewBuilder private var status: some View {
        switch updater.state {
        case .idle, .upToDate, .failed:
            OptionRow(icon: "check", title: "Saibar \(updater.version)", detail: statusLine) {
                Button("Check now") { Task { await updater.check() } }.buttonStyle(GameButton(kind: .lagoon))
            }
        case .checking:
            OptionRow(icon: "update", title: "Saibar \(updater.version)", detail: "Looking for a new version…") {
                ProgressView().controlSize(.small)
            }
        case .available(let release):
            Card {
                HStack(spacing: 12) {
                    ArtIcon(name: "download", size: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Saibar \(release.version) is ready").font(.system(size: 13.5, weight: .semibold))
                        Text("You have \(updater.version)" + (release.size > 0 ? ". About \(ByteCountFormatter.string(fromByteCount: Int64(release.size), countStyle: .file))." : "."))
                            .font(.system(size: 12)).foregroundStyle(Theme.soft)
                    }
                    Spacer()
                    Button("What’s new") { NSWorkspace.shared.open(release.page) }.buttonStyle(GameButton())
                    Button("Update") { Task { await updater.install(release) } }.buttonStyle(GameButton(kind: .lagoon))
                }
                if !release.notes.isEmpty {
                    Text(release.notes.prefix(600)).font(.system(size: 12)).foregroundStyle(Theme.soft).lineLimit(8)
                }
            }
        case .installing(let step):
            OptionRow(icon: "download", title: step, detail: "Saibar will open again by itself.") { ProgressView().controlSize(.small) }
        }
    }

    private var statusLine: String {
        if case .failed(let message) = updater.state { return message }
        let checked = updater.lastChecked.map { "Last checked \($0.formatted(.relative(presentation: .named)))." } ?? "Not checked yet."
        return updater.state == .upToDate ? "You’re up to date. \(checked)" : checked
    }
}

private struct GeneralPage: View {
    @Bindable var settings: AppSettings
    @State private var loginStatus = SMAppService.mainApp.status
    @State private var loginError: String?
    @State private var confirmsReset = false

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            PageHeader(title: "General", subtitle: "How Saibar starts and opens.")
            OptionRow(icon: "power", title: "Launch at login", detail: loginError) {
                HStack {
                    if loginStatus == .requiresApproval {
                        Button("Allow…") { SMAppService.openSystemSettingsLoginItems() }.buttonStyle(GameButton())
                    }
                    Switch(isOn: Binding(get: { loginStatus == .enabled }, set: setLogin))
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                loginStatus = SMAppService.mainApp.status
            }
            OptionRow(icon: "hourglass", title: "Open after hovering for") {
                Segments(selection: $settings.openDelay, options: [("None", 0.0), ("0.2s", 0.2), ("0.5s", 0.5), ("1s", 1.0)])
            }
            OptionRow(icon: "beside", title: "When closed, show activity",
                      detail: "Choose below if the island covers an app’s menus or your menu bar icons.") {
                Segments(selection: $settings.activityBelowNotch, options: [("Beside", false), ("Below", true)])
            }
            OptionRow(icon: "pad", title: "Trackpad feedback", detail: "A small tap when the island opens.") { Switch(isOn: $settings.haptics) }
            OptionRow(icon: "reset", title: "Reset settings", detail: "Saibar \(version). Every page goes back to how it started. Pearls and items stay.") {
                Button("Reset…") { confirmsReset = true }.buttonStyle(GameButton(kind: .danger))
            }
            .confirmationDialog("Reset all settings?", isPresented: $confirmsReset) {
                Button("Reset", role: .destructive) { settings.reset() }
            } message: {
                Text("Every page goes back to its original settings. Your pearls and Dana’s items stay.")
            }
        }
    }

    private func setLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = error.localizedDescription
        }
        loginStatus = SMAppService.mainApp.status
    }
}
