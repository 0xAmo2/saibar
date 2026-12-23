import AppKit
import Observation

@MainActor
@Observable
final class CountdownTimer {
    enum Phase { case idle, running, paused, finished }

    private(set) var phase = Phase.idle
    private(set) var remaining: TimeInterval = 0
    @ObservationIgnored var sound = ""
    @ObservationIgnored private var endDate = Date()
    @ObservationIgnored private var ticker: Timer?

    var label: String {
        let seconds = Int(remaining.rounded(.up))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    func start(minutes: Int) {
        run(for: TimeInterval(minutes * 60))
    }

    func togglePause() {
        if phase == .running {
            remaining = max(0, endDate.timeIntervalSinceNow)
            stopTicking()
            phase = .paused
        } else if phase == .paused {
            run(for: remaining)
        }
    }

    func cancel() {
        stopTicking()
        remaining = 0
        phase = .idle
    }

    private func run(for duration: TimeInterval) {
        stopTicking()
        remaining = duration
        // Counting to a fixed date stays accurate across delays and sleep.
        endDate = Date().addingTimeInterval(duration)
        phase = .running
        let ticker = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(ticker, forMode: .common)
        self.ticker = ticker
    }

    private func tick() {
        remaining = max(0, endDate.timeIntervalSinceNow)
        if remaining == 0 {
            stopTicking()
            phase = .finished
            NSSound(named: sound)?.play()
        }
    }

    private func stopTicking() {
        ticker?.invalidate()
        ticker = nil
    }
}
