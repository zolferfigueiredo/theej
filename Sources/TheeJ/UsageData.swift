import Foundation

/// What TheeJ tells stats.zolfer.com to count the copies in use: that this one was installed, updated or used this week.
/// Settings and the README say this is all that's sent, so change them with it.
struct UsageMessage: Equatable {
    let event: String
    let id: String
    let version: String
    var previous: String?

    var body: String {
        let os = ProcessInfo.processInfo.operatingSystemVersion
        #if arch(arm64)
            let arch = "arm64"
        #else
            let arch = "x64"
        #endif
        return "app=theej&event=\(event)&id=\(id)&version=\(version)" + (previous.map { "&previous=\($0)" } ?? "")
            + "&os=mac&os_version=\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)&arch=\(arch)"
    }
}

/// A debug build (run.sh, the tests) sends nothing, unless STATS_URL names a server to try it on.
private let usageURL: URL? = {
    #if DEBUG
        ProcessInfo.processInfo.environment["STATS_URL"].flatMap { URL(string: $0) }
    #else
        URL(string: "https://stats.zolfer.com/")
    #endif
}()

/// True once the server has it. Offline or refused, it's simply due again at the next hourly check.
@Sendable func sendUsage(_ message: UsageMessage) async -> Bool {
    guard let usageURL else { return false }
    var request = URLRequest(url: usageURL, timeoutInterval: 15)
    request.httpMethod = "POST"
    request.httpBody = Data(message.body.utf8)
    let response = try? await URLSession(configuration: .ephemeral).data(for: request).1
    return (response as? HTTPURLResponse)?.statusCode == 204
}

func sendsUsageData(_ defaults: UserDefaults = prefs) -> Bool { defaults.object(forKey: "usageData") as? Bool ?? true }

/// Off also forgets the ID, so a copy turned on again can't be told to be the same one.
func setUsageData(_ on: Bool, in defaults: UserDefaults = prefs) {
    defaults.set(on, forKey: "usageData")
    if !on { for key in ["usageID", "usageVersion", "usageWeek"] { defaults.removeObject(forKey: key) } }
}

/// Sends what's due, if anything: `installed` once, `updated` once per version, else `active` once a week (from Sunday, UTC).
@MainActor func reportUsage(
    version: String = appVersion, now: Date = .now, in defaults: UserDefaults = prefs, send: (UsageMessage) async -> Bool = sendUsage
) async {
    guard sendsUsageData(defaults) else { return }
    // Sunday on every Mac, whatever its own week starts with: the server counts all copies by the same week.
    var calendar = Calendar(identifier: .gregorian)
    calendar.firstWeekday = 1
    calendar.timeZone = .gmt
    let week = calendar.dateInterval(of: .weekOfYear, for: now)?.start
    let reported = defaults.string(forKey: "usageVersion")
    let event =
        switch reported {
        case nil: "installed"
        case version: "active"
        default: "updated"
        }
    guard event != "active" || defaults.object(forKey: "usageWeek") as? Date != week else { return }
    let id = defaults.string(forKey: "usageID") ?? UUID().uuidString.lowercased()
    defaults.set(id, forKey: "usageID")
    let sent = await send(UsageMessage(event: event, id: id, version: version, previous: event == "updated" ? reported : nil))
    // Turned off while it was being sent: stay forgotten.
    guard sent, defaults.string(forKey: "usageID") == id else { return }
    defaults.set(version, forKey: "usageVersion")
    defaults.set(week, forKey: "usageWeek")
}
