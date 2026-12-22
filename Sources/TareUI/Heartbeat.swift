// SPDX-License-Identifier: MIT

import AppKit
import TareCore

/// Takes a sample at a steady pace and hands it over on the main thread.
///
/// The timer has a generous tolerance, so macOS can fire it together with other
/// timers instead of waking the processor only for Tare.
public final class Heartbeat {
    /// Seconds between samples. Zero stops the heart.
    public var interval = 0.0 {
        didSet { if interval != oldValue { restart() } }
    }
    /// What the next samples have to include.
    public var demand: Demand = []
    public var onSample: ((Snapshot) -> Void)?

    private let sampler = Sampler()
    private var timer: Timer?
    private var isSampling = false

    public init() {}

    /// Samples right away, without waiting for the next beat.
    public func sampleNow() {
        // A slow sample is not worth queueing another one behind it.
        guard !isSampling else { return }
        isSampling = true
        Task {
            let snapshot = await sampler.sample(demand)
            isSampling = false
            onSample?(snapshot)
        }
    }

    private func restart() {
        timer?.invalidate()
        timer = nil
        guard interval > 0 else { return }
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.sampleNow() }
        }
        timer.tolerance = interval * 0.2
        // The common modes keep the readings alive while a menu is open.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        sampleNow()
    }
}
