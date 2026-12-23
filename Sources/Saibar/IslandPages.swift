import SwiftUI

/// A page of the open island. To add one: add a case here, include it in
/// `IslandModel.pages`, and add its view to the switch in `PagesView`.
enum IslandPage: String, CaseIterable, Identifiable {
    case now = "Now", agents = "Agents", tasks = "Tasks", meetings = "Meetings", notes = "Notes", clock = "Clock and prayer times"

    var id: Self { self }
}

/// Turns trackpad and mouse scrolling into page turns: one per swipe.
struct PageSwipe {
    private var travel = CGSize.zero
    private var isDone = false
    private var lastClick = Date.distantPast

    /// Returns 1 for the next page, -1 for the previous one, otherwise 0.
    mutating func turn(by delta: CGSize, phase: NSEvent.Phase, momentum: NSEvent.Phase, at time: Date = Date()) -> Int {
        guard momentum.isEmpty else { return 0 }
        if phase.isEmpty { // a mouse wheel, which has no beginning or end
            guard abs(delta.width) > abs(delta.height), time.timeIntervalSince(lastClick) > 0.35 else { return 0 }
            lastClick = time
            return delta.width < 0 ? 1 : -1
        }
        if phase.contains(.began) || phase.contains(.mayBegin) {
            travel = .zero
            isDone = false
        }
        travel.width += delta.width
        travel.height += delta.height
        guard !isDone, abs(travel.width) > 30, abs(travel.width) > abs(travel.height) * 1.5 else { return 0 }
        isDone = true
        return travel.width < 0 ? 1 : -1
    }
}

/// The pages side by side, showing the current one.
struct PagesView: View {
    let model: IslandModel
    let width: CGFloat

    var body: some View {
        let index = model.pages.firstIndex(of: model.page) ?? 0
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(model.pages) { page in
                    Group {
                        switch page {
                        case .now: NowPage(model: model)
                        case .agents: IslandAgentsPage(model: model)
                        case .tasks: TasksPage(model: model)
                        case .meetings: MeetingsPage(model: model)
                        case .notes: NotesPage(model: model)
                        case .clock: ClockPage(settings: model.settings)
                        }
                    }
                    .padding(.horizontal, 22)
                    .frame(width: width)
                    .frame(maxHeight: .infinity)
                    .opacity(page == model.page ? 1 : 0)
                    .allowsHitTesting(page == model.page)
                    .accessibilityHidden(page != model.page)
                }
            }
            .offset(x: -CGFloat(index) * width)
            .frame(width: width, alignment: .leading)
            .clipped()
            if model.pages.count > 1 { dots }
        }
    }

    private var dots: some View {
        HStack(spacing: 0) {
            ForEach(model.pages) { page in
                Button { model.show(page) } label: {
                    Circle()
                        .fill(.white.opacity(page == model.page ? 0.95 : 0.3))
                        .frame(width: 6, height: 6)
                        .frame(width: 16, height: IslandModel.dotsHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(page.rawValue)
                .accessibilityAddTraits(page == model.page ? .isSelected : [])
            }
        }
    }
}

/// The time, the Hijri date, and today's prayers.
private struct ClockPage: View {
    let settings: AppSettings
    private static let accent = Color(red: 0.45, green: 0.86, blue: 0.82)

    var body: some View {
        let city = PrayerCity.named(settings.prayerCity)
        let method = city.method
        TimelineView(.everyMinute) { context in
            let now = context.date
            let next = PrayerTimes.next(after: now, city: city, method: method)
            // After Isha this is tomorrow's list, so the next prayer is in it.
            let times = PrayerTimes(on: next?.time ?? now, city: city, method: method).times
            VStack(spacing: 18) {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(now, format: .dateTime.hour().minute())
                            .font(.system(size: 38, weight: .medium, design: .rounded).monospacedDigit())
                        Text(hijri(now, in: city.zone)).font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
                    }
                    Spacer()
                    if let next {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("\(next.prayer.rawValue) in").font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
                            Text(countdown(from: now, to: next.time))
                                .font(.system(size: 22, weight: .semibold, design: .rounded).monospacedDigit())
                                .foregroundStyle(Self.accent)
                            Text(city.name).font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
                        }
                    }
                }
                HStack(spacing: 4) {
                    ForEach(Prayer.allCases) { prayer in
                        column(prayer, time: times[prayer], zone: city.zone, isNext: prayer == next?.prayer)
                    }
                }
            }
        }
    }

    private func column(_ prayer: Prayer, time: Date?, zone: TimeZone, isNext: Bool) -> some View {
        VStack(spacing: 3) {
            Text(prayer.arabic).font(.system(size: 12, weight: .medium))
            Text(time.map { clock($0, zone) } ?? "–").font(.system(size: 14, weight: .semibold).monospacedDigit())
            Text(prayer.rawValue).font(.system(size: 10)).opacity(0.7)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .foregroundStyle(isNext ? Color.black : .white.opacity(prayer == .sunrise ? 0.5 : 1))
        .background(isNext ? Self.accent : .white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(prayer.rawValue), \(time.map { clock($0, zone) } ?? "unknown")")
    }

    private func clock(_ time: Date, _ zone: TimeZone) -> String {
        var format = Date.FormatStyle.dateTime.hour(.defaultDigits(amPM: .omitted)).minute()
        format.timeZone = zone
        return time.formatted(format)
    }

    private func countdown(from now: Date, to time: Date) -> String {
        let minutes = Int((time.timeIntervalSince(now) / 60).rounded(.up))
        return minutes < 60 ? "\(minutes)m" : "\(minutes / 60)h \(minutes % 60)m"
    }

    private func hijri(_ date: Date, in zone: TimeZone) -> String {
        var format = Date.FormatStyle.dateTime.day().month(.wide).year()
        format.calendar = Calendar(identifier: .islamicUmmAlQura)
        format.timeZone = zone
        return date.formatted(format)
    }
}
