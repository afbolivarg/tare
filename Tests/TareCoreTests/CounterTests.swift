// SPDX-License-Identifier: MIT

import Testing

@testable import TareCore

@Suite("Turning counters into rates")
struct CounterTests {
    @Test("The first value is a starting point, not an increase")
    func first() {
        var counter = Counter()
        #expect(counter.advance(to: 5000) == 0)
        #expect(counter.advance(to: 5300) == 300)
    }

    @Test("A counter that starts over does not go negative")
    func restart() {
        var counter = Counter()
        _ = counter.advance(to: 5000)
        #expect(counter.advance(to: 10) == 0)
        #expect(counter.advance(to: 15) == 5)
    }

    @Test("Rates are per second")
    func rate() {
        var counter = TransferCounter()
        _ = counter.advance(incoming: 0, outgoing: 0, over: 0)
        #expect(counter.advance(incoming: 1000, outgoing: 50, over: 2) == TransferRate(incoming: 500, outgoing: 25))
    }
}
