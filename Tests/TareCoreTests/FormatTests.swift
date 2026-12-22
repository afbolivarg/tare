// SPDX-License-Identifier: MIT

import Foundation
import Testing

@testable import TareCore

@Suite("Formatting")
struct FormatTests {
    private let point = Locale.current.decimalSeparator ?? "."

    @Test("Shares")
    func percent() {
        #expect(Format.percent(0) == "0%")
        #expect(Format.percent(0.004) == "0\(point)4%")
        #expect(Format.percent(0.0999) == "10%")
        #expect(Format.percent(1) == "100%")
        #expect(Format.wholePercent(0.004) == "0%")
    }

    @Test("Memory counts in 1,024s and storage in 1,000s")
    func sizes() {
        #expect(Format.memory(17_179_869_184) == "16\(point)0 GB")
        #expect(Format.memory(512) == "512 bytes")
        #expect(Format.storage(994_662_584_320) == "995 GB")
    }

    @Test("Units roll over instead of reaching four digits")
    func rollover() {
        #expect(Format.memory(1_048_575) == "1\(point)00 MB")
        #expect(Format.memory(1_048_576_000) == "0\(point)98 GB")
        #expect(Format.storage(999_999) == "1\(point)00 MB")
    }

    @Test("Rates")
    func rates() {
        #expect(Format.rate(0) == "0 KB/s")
        #expect(Format.rate(99) == "0 KB/s")
        #expect(Format.rate(400) == "1 KB/s")
        #expect(Format.rate(3_100_000) == "3\(point)10 MB/s")
    }

    @Test("Power")
    func power() {
        #expect(Format.power(0) == "0 W")
        #expect(Format.power(0.427) == "427 mW")
        #expect(Format.power(12.4) == "12\(point)4 W")
    }

    @Test("Temperatures and durations")
    func others() {
        #expect(Format.temperature(50, fahrenheit: false) == "50°C")
        #expect(Format.temperature(50, fahrenheit: true) == "122°F")
        #expect(Format.duration(minutes: 12) == "12m")
        #expect(Format.duration(minutes: 212) == "3h 32m")
        #expect(Format.duration(minutes: 4560) == "3d 4h")
    }

    @Test("Values that are not numbers")
    func invalid() {
        #expect(Format.decimal(.nan, places: 1) == "–")
        #expect(Format.decimal(.infinity, places: 0) == "–")
    }
}
