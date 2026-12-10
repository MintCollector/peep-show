import Foundation

/// Passes a value on only when it differs from the last one passed on.
struct Changes<Value: Equatable> {
    private var last: Value?
    private let onChange: @Sendable (Value) -> Void

    init(_ onChange: @escaping @Sendable (Value) -> Void) {
        self.onChange = onChange
    }

    mutating func send(_ value: Value) {
        guard value != last else { return }
        last = value
        onChange(value)
    }
}

/// A timer that runs `handler` on `queue` every `interval` seconds, first after `delay`.
func repeatingTimer(on queue: DispatchQueue, every interval: Double, after delay: Double = 0,
                    leeway: DispatchTimeInterval, _ handler: @escaping @Sendable () -> Void) -> DispatchSourceTimer {
    let t = DispatchSource.makeTimerSource(queue: queue)
    t.schedule(deadline: .now() + delay, repeating: interval, leeway: leeway)
    t.setEventHandler(handler: handler)
    t.resume()
    return t
}
