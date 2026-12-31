import Foundation
import Testing
@testable import TheeJ

private let start = Date(timeIntervalSince1970: 1_798_700_400)  // Thursday, 2026-12-31 07:00 UTC
private let hour = 3600.0, day = 86400.0, week = 7 * day

/// One copy of TheeJ, and what stats.zolfer.com would have got from it.
@MainActor private final class Copy {
    let defaults: UserDefaults
    var online = true
    var got: [UsageMessage] = []
    var events: [String] { got.map(\.event) }

    init(_ name: String = #function) { defaults = TheeJTests.defaults("usage.\(name)") }

    func check(_ version: String = "1.0.0", after time: Double) async {
        await reportUsage(version: version, now: start + time, in: defaults) { message in
            if online { got.append(message) }
            return online
        }
    }
}

@MainActor @Test func theFirstLaunchIsReportedAtOnceAndOnlyOnce() async {
    let copy = Copy()
    #expect(sendsUsageData(copy.defaults))  // on by default
    for time in [0, 1, hour] { await copy.check(after: time) }
    #expect(copy.events == ["installed"])
}

@MainActor @Test func laterLaunchesAreReportedOnceAWeekUnderTheSameID() async {
    let copy = Copy()
    // The rest of that week, over New Year: nothing more.
    for time in [0, hour, day, 2 * day + 16 * hour] { await copy.check(after: time) }
    #expect(copy.events == ["installed"])
    // Sunday at 00:00 UTC starts the next one.
    for time in [2 * day + 17 * hour, 5 * day, week, 2 * week] { await copy.check(after: time) }
    #expect(copy.events == ["installed", "active", "active"])
    #expect(Set(copy.got.map(\.id)).count == 1)
}

@MainActor @Test func aNewVersionIsReportedOnceAndKeepsTheID() async {
    let copy = Copy()
    await copy.check(after: 0)
    for time in [2 * hour, 3 * hour] { await copy.check("1.1.0", after: time) }
    #expect(copy.events == ["installed", "updated"])
    #expect(copy.got[1].version == "1.1.0" && copy.got[1].previous == "1.0.0" && copy.got[1].id == copy.got[0].id)
    await copy.check("1.1.0", after: week)
    #expect(copy.events.last == "active")
}

@MainActor @Test func offSendsNothingAndForgetsTheID() async {
    let copy = Copy()
    await copy.check(after: 0)
    setUsageData(false, in: copy.defaults)
    for time in [hour, week] { await copy.check("1.1.0", after: time) }
    #expect(copy.events == ["installed"] && copy.defaults.string(forKey: "usageID") == nil)
    setUsageData(true, in: copy.defaults)
    await copy.check("1.1.0", after: week)
    #expect(copy.events == ["installed", "installed"] && copy.got[0].id != copy.got[1].id)
}

@MainActor @Test func turnedOffWhileSendingStaysForgotten() async {
    let copy = Copy()
    await reportUsage(version: "1.0.0", now: start, in: copy.defaults) { _ in
        setUsageData(false, in: copy.defaults)
        return true
    }
    #expect(copy.defaults.string(forKey: "usageID") == nil && copy.defaults.string(forKey: "usageVersion") == nil)
}

@MainActor @Test func offlineItTriesAgainLaterAndLosesNothing() async {
    let copy = Copy()
    copy.online = false
    for time in [0, hour] { await copy.check(after: time) }
    copy.online = true
    await copy.check(after: 2 * hour)
    copy.online = false
    await copy.check("1.1.0", after: 3 * hour)
    copy.online = true
    await copy.check("1.1.0", after: 4 * hour)
    #expect(copy.events == ["installed", "updated"] && copy.got[1].previous == "1.0.0")
}

@Test func aMessageHoldsOnlyWhatSettingsSays() {
    let body = UsageMessage(event: "updated", id: "1", version: "1.1.0", previous: "1.0.0").body
    let fields = body.split(separator: "&").map { $0.split(separator: "=")[0] }
    #expect(fields == ["app", "event", "id", "version", "previous", "os", "os_version", "arch"])
    #expect(!body.contains(NSUserName()) && !body.contains(ProcessInfo.processInfo.hostName))
}

@Test func aTestBuildSendsNothing() async {
    guard ProcessInfo.processInfo.environment["STATS_URL"] == nil else { return }
    #expect(await sendUsage(UsageMessage(event: "active", id: UUID().uuidString, version: "0.0.0")) == false)
}

/// Against the real server's code: `STATS_URL=http://127.0.0.1:8029/ swift test --filter theServerKeepsIt`, with
/// the stats project's run.sh running.
@Test(.enabled(if: ProcessInfo.processInfo.environment["STATS_URL"] != nil)) func theServerKeepsIt() async {
    let id = UUID().uuidString.lowercased()
    #expect(await sendUsage(UsageMessage(event: "installed", id: id, version: "4.0.0-beta.4")))
    #expect(await sendUsage(UsageMessage(event: "updated", id: id, version: "4.0.0-beta.5", previous: "4.0.0-beta.4")))
    #expect(await sendUsage(UsageMessage(event: "active", id: id, version: "not a version")) == false)
}
