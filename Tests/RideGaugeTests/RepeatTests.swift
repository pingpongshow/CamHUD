import AppKit
import XCTest
@testable import GaugeKit
@testable import TelemetryKit

final class RepeatTests: XCTestCase {
    /// The same moment must always look the same, or exports would flicker.
    func testDrawingTwiceLooksTheSame() throws {
        let e = OptionProbe.sample, size = CGSize(width: 800, height: 500)
        for g in GaugeTests.everything where ProcessInfo.processInfo.environment["ONLY"].map({ g.name.contains($0) }) ?? true {
            var g = g; g.size = 0.8
            let made = LockedList(); let one = ProcessInfo.processInfo.environment["ONE"] != nil; let draw: @Sendable (Int) -> Void = { _ in made.add(GaugeRenderer.image(g, e, at: 60.3, canvas: size)!.image) }
            if one { (0..<12).forEach(draw) } else { DispatchQueue.concurrentPerform(iterations: 12, execute: draw) }
            let a = made.all[0]; var worst = 0
            for b in made.all.dropFirst() { worst = max(worst, OptionProbe.difference(a, b).worst) }
            if worst > 3, let f = ProcessInfo.processInfo.environment["RIDEGAUGE_SHEET"] { let n = g.name.filter(\.isLetter); for (i, m) in ([a] + made.all.filter { OptionProbe.difference(a, $0).worst > 3 }.prefix(1)).enumerated() { try NSBitmapImageRep(cgImage: m).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(f)/rep-\(n)-\(i).png")) } }
            if worst > 0 { print("REPEAT \(g.name): \(worst)") }
            XCTAssertLessThanOrEqual(worst, 3, g.name)
        }
    }
}
final class LockedList: @unchecked Sendable { private let l = NSLock(); private(set) var all: [CGImage] = []; func add(_ i: CGImage) { l.withLock { all.append(i) } } }
