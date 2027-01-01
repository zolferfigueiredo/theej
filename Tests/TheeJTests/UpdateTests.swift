import AppKit
import Foundation
import Testing
@testable import TheeJ

@Test(arguments: [
    ("0.1.3", "0.1.2", true),
    ("0.1.10", "0.1.9", true),  // numeric, not alphabetical
    ("1.0.0", "0.9.9", true),
    ("0.1.2", "0.1.2", false),
    ("0.1.1", "0.1.2", false),
    ("2.7.0", "2.7.0-dac-beta.1", true),  // the release after its betas
    ("2.7.0-dac-beta.1", "2.7.0", false),
    ("2.7.0-dac-beta.2", "2.7.0-dac-beta.1", true),
    ("2.7.0-dac-beta.10", "2.7.0-dac-beta.2", true),
    ("2.6.1", "2.7.0-dac-beta.1", false),  // a fix on main isn't offered to the beta
    ("", "2.6.0", false),
])
func newerVersion(remote: String, local: String, expected: Bool) {
    #expect(isNewer(remote, than: local) == expected)
}

@Test func betaFindsTheNewestRelease() {
    let list = #"[{"tag_name": "v2.6.5"}, {"tag_name": "v2.7.0-dac-beta.10"}, {"tag_name": "v2.7.0-dac-beta.9"}]"#
    #expect(newestVersion(inReleases: Data(list.utf8)) == "2.7.0-dac-beta.10")
    #expect(isBeta("2.7.0-dac-beta.1") && !isBeta("2.7.0"))
    #expect(newestVersion(inReleases: Data(#"[{"tag_name": "v2.7.0-dac-beta.3"}, {"tag_name": "v2.7.0"}]"#.utf8)) == "2.7.0")
    #expect(newestVersion(inReleases: Data(#"{"message": "API rate limit exceeded"}"#.utf8)) == nil)
}

@Test func betaSwitchStaysInTheRelease() {
    let mac = defaults("beta")
    rememberBeta("4.0.0-beta.1", in: mac)
    #expect(checksBetas(mac))
    rememberBeta("4.0.0", in: mac)
    #expect(checksBetas(mac))
    mac.set(false, forKey: "checkBetas")
    rememberBeta("4.1.0-beta.1", in: mac)
    #expect(!checksBetas(mac) && mac.object(forKey: "checkBetas") != nil)  // off, and still there to turn on
}

@Test func whoNeverRanABetaIsNotOfferedOne() {
    let mac = defaults("release")
    rememberBeta("4.0.0", in: mac)
    #expect(!checksBetas(mac) && mac.object(forKey: "checkBetas") == nil)  // so there is no switch either
}

@Test func releaseNotesOfTheVersionsAfterThisOne() {
    let json = Data(
        #"""
        {"version": "2.9.0", "notes": [
          {"version": "2.9.0", "date": "2027-01-10", "en": ["Nine"], "fr": ["Neuf"]},
          {"version": "2.8.1", "en": ["Eight one"]},
          {"version": "2.8.0", "date": "2026-12-21", "en": ["Eight"], "fr": ["Huit"]}]}
        """#.utf8)
    #expect(
        releaseNotes(in: json, after: "2.8.0", upTo: "2.9.0", language: "fr") == [
            ReleaseNote(version: "2.9.0", date: "2027-01-10", lines: ["Neuf"]),
            ReleaseNote(version: "2.8.1", date: nil, lines: ["Eight one"]),  // English when the language is missing
        ])
    #expect(releaseNotes(in: json, after: "2.7.1", upTo: "2.8.1", language: "en").map(\.version) == ["2.8.1", "2.8.0"])
    // A release from before the notes, or none fetched.
    #expect(releaseNotes(in: Data(#"{"version": "2.9.0"}"#.utf8), after: "2.8.0", upTo: "2.9.0", language: "en").isEmpty)
    #expect(releaseNotes(in: nil, after: "2.8.0", upTo: "2.9.0", language: "en").isEmpty)
}

@Test func updateCheckSchedule() {
    let now = Date.now, hour: TimeInterval = 3600, day = 24 * hour
    #expect(updateCheckIsDue(last: nil, every: day, now: now))
    #expect(!updateCheckIsDue(last: nil, every: 0, now: now))
    #expect(!updateCheckIsDue(last: now - 23 * hour, every: day, now: now))
    #expect(updateCheckIsDue(last: now - 25 * hour, every: day, now: now))
    #expect(!updateCheckIsDue(last: now - 6 * day, every: 7 * day, now: now))
    #expect(updateCheckIsDue(last: now - 7 * day, every: 7 * day, now: now))
}

@MainActor @Test func menuImagesShowOnMacOS27() {
    guard #available(macOS 27, *) else { return }
    let icon = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    icon.image = NSImage(size: NSSize(width: 16, height: 16))
    let parent = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    parent.submenu = NSMenu()
    parent.submenu?.addItem(icon)
    let menu = NSMenu()
    menu.addItem(parent)
    showImages(menu)
    #expect(icon.value(forKey: "preferredImageVisibility") as? Int == 1)
    #expect(parent.value(forKey: "preferredImageVisibility") as? Int == 0)  // no image, left to AppKit
}

@Test func hourlyIsForBetasUntilItIsPicked() {
    let defaults = UserDefaults(suiteName: "hourly-test")!
    defer { defaults.removePersistentDomain(forName: "hourly-test") }
    #expect(offersHourly("1.0.0-beta.1", defaults) && !offersHourly("1.0.0", defaults))
    setUpdateEvery(3600, in: defaults)
    #expect(defaults.integer(forKey: "updateEvery") == 3600 && offersHourly("1.0.0", defaults))
    setUpdateEvery(86400, in: defaults)
    #expect(defaults.integer(forKey: "updateEvery") == 86400 && offersHourly("1.0.0", defaults))
}
