import Foundation

/// What can go on a page of the island.
enum BlockKind: String, Codable, CaseIterable, Identifiable {
    case dana, limits, sessions, music, timer, battery, today, meetings, tasks, notes, clock, prayer

    var id: Self { self }

    var name: String {
        switch self {
        case .dana: "Dana and agents"
        case .limits: "Agent limits"
        case .sessions: "Conversations"
        case .music: "Music"
        case .timer: "Timer"
        case .battery: "Battery"
        case .today: "Today"
        case .meetings: "Meetings"
        case .tasks: "Tasks"
        case .notes: "Notes"
        case .clock: "Clock"
        case .prayer: "Prayer times"
        }
    }

    var detail: String {
        switch self {
        case .dana: "Her mood and what agents are doing"
        case .limits: "5-hour and weekly use"
        case .sessions: "Each agent conversation, with Go to"
        case .music: "Now playing, with controls"
        case .timer: "Quick timers"
        case .battery: "Level and charging"
        case .today: "Next meeting, or tasks left"
        case .meetings: "Next call with Join, and the rest"
        case .tasks: "Add and tick off today’s tasks"
        case .notes: "Write an idea, see recent ones"
        case .clock: "The time, big"
        case .prayer: "Next prayer, or all five"
        }
    }

    var group: String {
        switch self {
        case .dana, .limits, .sessions: "Agents"
        case .music, .timer, .battery: "Everyday"
        case .today, .meetings, .tasks, .notes: "Planner"
        case .clock, .prayer: "Time"
        }
    }

    /// The name of its icon in `Art`.
    var icon: String {
        switch self {
        case .dana: "pearl"
        case .limits, .sessions: "agents"
        case .music: "music"
        case .timer: "timer"
        case .battery: "battery"
        case .today: "planner"
        case .meetings: "video"
        case .tasks: "check"
        case .notes: "note"
        case .clock: "clock"
        case .prayer: "prayer"
        }
    }

    /// Sizes that suit it, smallest first; the first in `defaultSize` order is used when added.
    var sizes: [BlockSize] {
        switch self {
        case .dana: [.small, .wide, .large]
        case .limits: [.small, .wide, .tall]
        case .sessions: [.wide, .large, .full]
        case .music: [.small, .wide, .tall, .large]
        case .timer: [.small, .wide]
        case .battery: [.small]
        case .today: [.wide]
        case .meetings: [.small, .wide, .large, .full]
        case .tasks: [.wide, .large, .full]
        case .notes: [.wide, .large, .full]
        case .clock: [.small, .tall, .large]
        case .prayer: [.small, .wide, .large]
        }
    }

    var defaultSize: BlockSize {
        switch self {
        case .limits, .battery, .clock: .small
        case .sessions, .tasks, .notes: .large
        default: .wide
        }
    }

    /// Choices in its settings. A toggle has no `choices`.
    var options: [BlockOption] {
        switch self {
        case .dana: [BlockOption(key: "limits", title: "Show limits", on: true)]
        case .limits: [BlockOption(key: "agent", title: "Agent", choices: ["Closest"] + AgentKind.allCases.map(\.name), value: "Closest")]
        case .music: [BlockOption(key: "cover", title: "Show the cover", on: true), BlockOption(key: "controls", title: "Show controls", on: true)]
        case .meetings: [BlockOption(key: "join", title: "Join button", on: true)]
        case .tasks: [BlockOption(key: "add", title: "Add-a-task field", on: true), BlockOption(key: "done", title: "Show finished tasks", on: true)]
        case .notes: [BlockOption(key: "field", title: "Writing field", on: true)]
        case .clock: [BlockOption(key: "seconds", title: "Seconds", on: false), BlockOption(key: "hijri", title: "Hijri date", on: true)]
        case .prayer: [BlockOption(key: "all", title: "All five prayers", on: true)]
        default: []
        }
    }
}

struct BlockOption: Equatable {
    let key: String
    let title: String
    var choices: [String]? = nil
    let value: String

    init(key: String, title: String, on: Bool) {
        self.key = key; self.title = title; value = on ? "on" : "off"
    }

    init(key: String, title: String, choices: [String], value: String) {
        self.key = key; self.title = title; self.choices = choices; self.value = value
    }
}

/// Columns and rows on the page's 4 by 4 grid.
enum BlockSize: String, Codable, CaseIterable, Identifiable {
    case small, wide, tall, large, full

    var id: Self { self }
    var name: String { self == .full ? "Full page" : rawValue.capitalized }
    var columns: Int { self == .small || self == .tall ? 2 : 4 }
    var rows: Int { switch self { case .small, .wide: 1; case .tall, .large: 2; case .full: 4 } }
    var cells: Int { columns * rows }
}

struct Block: Codable, Identifiable, Equatable {
    var id = UUID()
    var kind: BlockKind
    var size: BlockSize
    /// Only choices that differ from the defaults are kept.
    var options: [String: String] = [:]

    init(_ kind: BlockKind, _ size: BlockSize? = nil) {
        self.kind = kind
        self.size = size ?? kind.defaultSize
    }

    func value(_ key: String) -> String {
        options[key] ?? kind.options.first { $0.key == key }?.value ?? ""
    }

    func isOn(_ key: String) -> Bool { value(key) == "on" }

    mutating func set(_ key: String, _ value: String) {
        options[key] = kind.options.first { $0.key == key }?.value == value ? nil : value
    }
}

struct LayoutPage: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var isShown = true
    var blocks: [Block] = []
}

/// Where a block sits on the grid.
struct Placement: Equatable {
    var row: Int
    var column: Int
    var size: BlockSize
}

/// The island's pages and what's on them.
struct IslandLayout: Codable, Equatable {
    static let columns = 4
    static let rows = 4

    var pages: [LayoutPage]
    /// Opens on the first page instead of the one last looked at.
    var opensOnFirst = false

    /// Today's island, as it was before pages could be edited.
    static var usual: IslandLayout {
        IslandLayout(pages: [
            LayoutPage(name: "Now", blocks: [Block(.dana, .wide), Block(.music, .wide), Block(.timer, .wide), Block(.today, .wide)]),
            LayoutPage(name: "Agents", blocks: [Block(.sessions, .full)]),
            LayoutPage(name: "Tasks", blocks: [Block(.tasks, .full)]),
            LayoutPage(name: "Meetings", blocks: [Block(.meetings, .full)]),
            LayoutPage(name: "Notes", blocks: [Block(.notes, .full)]),
            LayoutPage(name: "Clock and prayer", blocks: [Block(.clock, .large), Block(.prayer, .large)]),
        ])
    }

    /// Ready-made pages offered by "+ Page".
    static let templates: [(name: String, detail: String, blocks: [(BlockKind, BlockSize)])] = [
        ("Blank page", "Start empty", []),
        ("Focus", "Timer, music and tasks", [(.timer, .wide), (.music, .wide), (.tasks, .large)]),
        ("My day", "Meetings, tasks and prayer", [(.meetings, .wide), (.tasks, .large), (.prayer, .wide)]),
    ]

    /// Places blocks in order, each in the first free spot that fits, on
    /// half-width columns. Returns nil when they don't all fit.
    static func pack(_ blocks: [Block]) -> [Placement]? {
        var used = Array(repeating: Array(repeating: false, count: columns), count: rows)
        var placements: [Placement] = []
        for block in blocks {
            let size = block.size
            var spot: Placement?
            search: for row in 0...(rows - size.rows) {
                for column in stride(from: 0, through: columns - size.columns, by: 2) {
                    let cells = (row..<row + size.rows).flatMap { r in (column..<column + size.columns).map { (r, $0) } }
                    if cells.allSatisfy({ !used[$0.0][$0.1] }) {
                        cells.forEach { used[$0.0][$0.1] = true }
                        spot = Placement(row: row, column: column, size: size)
                        break search
                    }
                }
            }
            guard let spot else { return nil }
            placements.append(spot)
        }
        return placements
    }

    static func fits(_ blocks: [Block]) -> Bool { pack(blocks) != nil }

    /// Rows a page uses, from its packed blocks.
    static func rowsUsed(_ blocks: [Block]) -> Int {
        (pack(blocks) ?? []).map { $0.row + $0.size.rows }.max() ?? 0
    }

    /// The size a new block of this kind gets on these blocks, if any fits.
    static func sizeToAdd(_ kind: BlockKind, to blocks: [Block], at index: Int? = nil) -> BlockSize? {
        let order = [kind.defaultSize] + kind.sizes.reversed().filter { $0 != kind.defaultSize }
        return order.first { size in
            var list = blocks
            list.insert(Block(kind, size), at: min(index ?? list.count, list.count))
            return fits(list)
        }
    }
}
