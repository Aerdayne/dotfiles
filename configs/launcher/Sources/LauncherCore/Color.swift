import Foundation

public func hexColor(red: Double, green: Double, blue: Double) -> String {
    let channels = [red, green, blue].map { Int((min(max($0, 0), 1) * 255).rounded()) }
    return "#" + channels.map { String(format: "%02x", $0) }.joined()
}
