// SPDX-License-Identifier: MIT

/// Turns a counter that only grows into a rate.
struct Counter {
    private var previous: UInt64?

    /// The increase since the last value. The first value, and a counter that
    /// started over, count as no increase.
    mutating func advance(to value: UInt64) -> UInt64 {
        defer { previous = value }
        guard let previous, value >= previous else { return 0 }
        return value - previous
    }
}

/// A counter for each direction of a transfer.
struct TransferCounter {
    private var incoming = Counter()
    private var outgoing = Counter()

    mutating func advance(incoming: UInt64, outgoing: UInt64, over seconds: Double) -> TransferRate {
        let received = self.incoming.advance(to: incoming)
        let sent = self.outgoing.advance(to: outgoing)
        guard seconds > 0 else { return TransferRate() }
        return TransferRate(incoming: Double(received) / seconds, outgoing: Double(sent) / seconds)
    }
}
