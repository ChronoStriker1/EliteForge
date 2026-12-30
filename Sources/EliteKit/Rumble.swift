import Foundation

/// Runs rumbles that can overlap, such as Buzz pressed during a motor test.
/// The motors stop when the newest rumble that actually started ends.
@MainActor
public final class RumbleSequencer {
    private var generation = 0

    public init() {}

    /// Starts the motors, waits `duration`, then stops them unless a newer
    /// rumble has started by then. A start that throws counts for nothing,
    /// so the rumble already playing still stops on time.
    public func play(for duration: Duration, start: () async throws -> Void, stop: () async throws -> Void) async throws {
        try await start()
        generation += 1
        let mine = generation
        try await Task.sleep(for: duration)
        if mine == generation { try await stop() }
    }
}

public struct KeepaliveGate: Sendable {
    private var blockedUntil = Date.distantPast

    public init() {}

    public mutating func noteSent(_ frame: GIPFrame, at now: Date = Date()) {
        guard frame.command == GIPCommand.rumble, frame.payload.count >= 6 else { return }
        let active = frame.payload[1] & 0x0F != 0 && frame.payload[2...5].contains(where: { $0 > 0 })
        guard active else {
            blockedUntil = .distantPast
            return
        }
        if frame.payload.count >= 9 {
            let on = Double(frame.payload[6]) * 0.01
            let off = Double(frame.payload[7]) * 0.01
            let repeats = Double(frame.payload[8])
            let duration = on > 0 ? (repeats + 1) * on + repeats * off : 0
            blockedUntil = duration > 0 ? now.addingTimeInterval(duration) : .distantPast
        } else {
            blockedUntil = .distantFuture
        }
    }

    public func shouldSend(at now: Date = Date()) -> Bool {
        now >= blockedUntil
    }
}
