import XCTest
@testable import GaugeKit
@testable import RenderKit
@testable import TelemetryKit

final class OptionTests: XCTestCase {
    /// Every setting must do something for at least one gauge, and every gauge must offer the basics.
    func testEverySettingWorksSomewhere() throws {
        var used: [GaugeOption: [String]] = [:], table: [(String, String, Set<GaugeOption>)] = []
        for t in GaugeType.all { let s = OptionProbe.options(for: t.make()); table.append((t.group, t.name, s)); for o in s { used[o, default: []].append(t.name) }
            XCTAssertFalse(s.isEmpty, "\(t.name) has no settings") }
        var styles: [(String, Set<GaugeOption>)] = []
        for st in GaugeStyle.allCases { var g = Gauge(); g.style = st; if st == .tilt || st == .positiveNegative { g.metric = "gps lean" }; if st == .compass || st == .protractor { g.metric = "bearing" }
            let s = OptionProbe.options(for: g); styles.append((st.title, s)); for o in s { used[o, default: []].append("style " + st.title) } }
        for m in [ClockMode.time] { var g = Gauge(); g.form = .clock; g.options.clock = m; for o in OptionProbe.options(for: g) { used[o, default: []].append("clock") } }
        for o in GaugeOption.allCases { XCTAssertFalse((used[o] ?? []).isEmpty, "\(o) changes nothing anywhere") }
        guard let folder = ProcessInfo.processInfo.environment["RIDEGAUGE_SHEET"] else { return }
        var x = ""; for (n, s) in styles { x += "STYLE \(n): \(GaugeOption.allCases.filter(s.contains).map(\.rawValue).joined(separator: " "))\n" }
        for (g, n, s) in table { x += "\(g) / \(n): \(GaugeOption.allCases.filter(s.contains).map(\.rawValue).joined(separator: " "))\n" }
        try x.write(toFile: folder + "/options.txt", atomically: true, encoding: .utf8)
    }
    func testFindingSettingsIsQuick() {
        var g = Gauge(); g.style = .stats; g.metric = "power"; let a = Date(); _ = OptionProbe.options(for: g); let d = Date().timeIntervalSince(a); print("settings found in \(Int(d * 1000)) ms"); XCTAssertLessThan(d, 3)
    }
}
