import Foundation

/// Past a "-" is a beta of the version before it: 4.0.0-beta.1, then 4.0.0-beta.2, then 4.0.0. What follows the "-" is compared
/// too, so all betas of one version share a name.
func isNewer(_ remote: String, than local: String) -> Bool {
    let r = remote.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
    let l = local.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
    let order = r[0].compare(l[0], options: .numeric)
    if order != .orderedSame { return order == .orderedDescending }
    switch (r.count, l.count) {
    case (1, 2): return true
    case (2, 2): return r[1].compare(l[1], options: .numeric) == .orderedDescending
    default: return false
    }
}

/// A version with a "-" is a beta of the version before it.
func isBeta(_ version: String) -> Bool { version.contains("-") }

/// "1.7.0" gives "1.7.1": the version the test notification offers, so it reads like a real one.
func nextPatch(_ version: String) -> String {
    var parts = version.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) ?? 0 }
    parts[parts.count - 1] += 1
    return parts.map(String.init).joined(separator: ".")
}

/// The newest version in GitHub's list of releases, its betas among them: tag v4.0.0-beta.3 is 4.0.0-beta.3.
func newestVersion(inReleases data: Data) -> String? {
    guard let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return nil }
    return list.compactMap { ($0["tag_name"] as? String).map { String($0.dropFirst()) } }.max { isNewer($1, than: $0) }
}

/// A beta turns About's "Check for beta releases" on, unless it is already set. Nothing removes the setting, so every version after it,
/// final ones included, keeps the switch and what it was set to.
func rememberBeta(_ version: String, in defaults: UserDefaults) {
    if isBeta(version) && defaults.object(forKey: "checkBetas") == nil { defaults.set(true, forKey: "checkBetas") }
}

/// Without the setting, so for who never ran a beta, no.
func checksBetas(_ defaults: UserDefaults) -> Bool { defaults.bool(forKey: "checkBetas") }

/// `every` 0 means never.
func updateCheckIsDue(last: Date?, every: TimeInterval, now: Date) -> Bool {
    every > 0 && now.timeIntervalSince(last ?? .distantPast) >= every
}

#if canImport(AppKit)
    import AppKit
    import UserNotifications

    /// Updates come from the GitHub releases that release.sh publishes. Launch argument `-updateSite http://localhost:8022/`
    /// tests against the website's run.sh instead, which serves latest.json and the DMG.
    let testSite = prefs.string(forKey: "updateSite").flatMap(URL.init(string:))
    let releases = URL(string: "https://github.com/zolferfigueiredo/theej/releases")!

    /// release.sh uploads the DMG under its version: TheeJ-1.2.3.dmg in release v1.2.3.
    func dmgURL(_ version: String) -> URL {
        testSite?.appending(path: "TheeJ-\(version).dmg")
            ?? releases.appending(path: "download/v\(version)/TheeJ-\(version).dmg")
    }

    /// The version in the newest release's latest.json, and that file for its notes, or nil when it can't be reached. Drafts and
    /// pre-releases never count as latest, so a TheeJ that looks for betas reads the list of releases instead, to find the next beta
    /// as well as the release after them, then that release's own latest.json, whose notes include the betas'.
    func latestRelease() async -> (version: String, json: Data?)? {
        if checksBetas(prefs) && testSite == nil {
            guard let list = await fetch(URL(string: "https://api.github.com/repos/zolferfigueiredo/theej/releases")!),
                let version = newestVersion(inReleases: list)
            else { return nil }
            return (version, await fetch(releases.appending(path: "download/v\(version)/latest.json")))
        }
        guard let json = await fetch((testSite ?? releases.appending(path: "latest/download")).appending(path: "latest.json")),
            let version = (try? JSONSerialization.jsonObject(with: json) as? [String: Any])?["version"] as? String
        else { return nil }
        return (version, json)
    }

    private func fetch(_ url: URL) async -> Data? {
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        guard let (data, response) = try? await URLSession.shared.data(for: request),
            (response as? HTTPURLResponse)?.statusCode == 200
        else { return nil }
        return data
    }

    /// One version's lines from release-notes/<version>.json, which release.sh gathers into latest.json.
    struct ReleaseNote: Equatable {
        let version: String
        let date: String?
        let lines: [String]
    }

    /// The notes of the versions after `installed` up to `latest`, newest first, in `language`, else in English.
    func releaseNotes(in json: Data?, after installed: String, upTo latest: String, language: String) -> [ReleaseNote] {
        guard let json, let notes = (try? JSONSerialization.jsonObject(with: json) as? [String: Any])?["notes"] as? [[String: Any]]
        else { return [] }
        return notes.compactMap { note in
            guard let version = note["version"] as? String, isNewer(version, than: installed), !isNewer(version, than: latest),
                let lines = (note[language] ?? note["en"]) as? [String], !lines.isEmpty
            else { return nil }
            return ReleaseNote(version: version, date: note["date"] as? String, lines: lines)
        }.sorted { isNewer($0.version, than: $1.version) }
    }

    /// The notes under the update question, as iTerm2 shows them before it updates: each version in bold, its day, its lines.
    func releaseNotesView(_ notes: [ReleaseNote]) -> NSView? {
        guard !notes.isEmpty else { return nil }
        let language = Language.current
        let size = NSFont.smallSystemFontSize
        let bullets = NSMutableParagraphStyle()
        bullets.tabStops = [NSTextTab(textAlignment: .left, location: 12)]
        bullets.headIndent = 12  // a wrapped line starts under the text, not under the bullet
        bullets.paragraphSpacing = 2
        let text = NSMutableAttributedString()
        for note in notes {
            let heading = (text.length > 0 ? "\n\n" : "") + tr("version", ["version": note.version], in: language)
            text.append(NSAttributedString(string: heading, attributes: [.font: NSFont.boldSystemFont(ofSize: size), .foregroundColor: NSColor.labelColor]))
            // The day as written in the file, read and shown in UTC so no time zone moves it to the day before or after.
            if let day = note.date.flatMap({ try? Date($0 + "T00:00:00Z", strategy: .iso8601) }) {
                let style = Date.FormatStyle(date: .long, time: .omitted, locale: Locale(identifier: language.rawValue), timeZone: .gmt)
                text.append(
                    NSAttributedString(
                        string: "   " + day.formatted(style),
                        attributes: [.font: NSFont.systemFont(ofSize: size), .foregroundColor: NSColor.secondaryLabelColor]))
            }
            text.append(
                NSAttributedString(
                    string: "\n" + note.lines.map { "•\t" + $0 }.joined(separator: "\n"),
                    attributes: [.font: NSFont.systemFont(ofSize: size), .foregroundColor: NSColor.labelColor, .paragraphStyle: bullets]))
        }
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 380, height: 240))
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .bezelBorder
        let view = NSTextView(frame: NSRect(origin: .zero, size: scroll.contentSize))
        view.autoresizingMask = .width
        view.isEditable = false
        view.drawsBackground = false
        view.textContainerInset = NSSize(width: 6, height: 8)
        view.textStorage?.setAttributedString(text)
        scroll.documentView = view
        // As tall as the notes, up to 240 pt, then it scrolls.
        if let layout = view.layoutManager, let container = view.textContainer {
            layout.ensureLayout(for: container)
            scroll.frame.size.height = min(240, layout.usedRect(for: container).height + 2 * view.textContainerInset.height + 4)
        }
        return scroll
    }

    struct UpdateError: LocalizedError {
        let errorDescription: String?
    }

    /// Only builds signed by this team install. A valid signature alone would accept anyone's app.
    let teamRequirement = #"=anchor apple generic and certificate leaf[subject.OU] = "497V6MCDS8""#

    /// Opens this app again once this process has quit. A copy started while this one still runs would
    /// find it running, hand over to it and quit, leaving no TheeJ at all.
    func relaunchWhenQuit() throws {
        // The PID and the app path go in as $0 and $1, never spliced into the script.
        _ = try Process.run(
            URL(fileURLWithPath: "/bin/sh"),
            arguments: [
                "-c", #"while kill -0 "$0" 2>/dev/null; do sleep 0.2; done; open "$1""#,
                "\(getpid())", Bundle.main.bundlePath,
            ])
    }

    /// "Update available!" over "Install version 1.2.1 now", for the menu item that replaces Check for updates.
    func updateAvailableTitle(_ version: String) -> NSAttributedString {
        let bold = NSFontManager.shared.convert(NSFont.menuFont(ofSize: 0), toHaveTrait: .boldFontMask)
        let title = NSMutableAttributedString(string: tr("update_available") + "\n", attributes: [.font: bold])
        title.append(
            NSAttributedString(
                string: tr("install_now", ["version": version]),
                attributes: [
                    .font: NSFont.menuFont(ofSize: NSFont.smallSystemFontSize),
                    .foregroundColor: NSColor.secondaryLabelColor,
                ]))
        return title
    }

    /// The filled download arrow in the accent color, so the item stands out.
    func updateAvailableIcon() -> NSImage? {
        NSImage(systemSymbolName: "arrow.down.circle.fill", accessibilityDescription: tr("update_available"))?
            .withSymbolConfiguration(.init(paletteColors: [.controlAccentColor]))
    }

    /// The newer version a check found, while this one is still older.
    func availableUpdate() -> String? {
        prefs.string(forKey: "availableVersion").flatMap { isNewer($0, than: appVersion) ? $0 : nil }
    }

    /// While an update installs: what it's doing, a loading bar, and Reopen once the new version is in place.
    final class UpdateProgress: NSObject {
        private let window = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
        private let status = NSTextField(labelWithString: "")
        private let bar = NSProgressIndicator()
        private let reopen = NSButton(title: tr("reopen"), target: nil, action: nil)
        /// The window outlives the code that started the update, and its Reopen button needs this object
        /// alive: held only by a local variable, it was gone by the time Reopen was clicked.
        private static var open: UpdateProgress?

        /// What the update underway says it is doing, nil when there is none. The window stays up until
        /// Reopen, so an installed update counts too: nothing may start a second install meanwhile.
        static var underway: String? { open?.status.stringValue }

        init(_ title: String) {
            super.init()
            let heading = NSTextField(labelWithString: title)
            heading.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
            status.textColor = .secondaryLabelColor
            status.lineBreakMode = .byTruncatingTail  // one line, never wider than the bar
            bar.style = .bar
            bar.isIndeterminate = true
            bar.widthAnchor.constraint(equalToConstant: 300).isActive = true
            reopen.target = self
            reopen.action = #selector(relaunch)
            reopen.keyEquivalent = "\r"
            reopen.isEnabled = false  // until the new version is in place
            let buttons = NSStackView()
            buttons.setViews([reopen], in: .trailing)
            let text = NSStackView(views: [heading, status, bar, buttons])
            text.orientation = .vertical
            text.alignment = .leading
            text.setCustomSpacing(16, after: bar)
            buttons.widthAnchor.constraint(equalTo: bar.widthAnchor).isActive = true
            status.widthAnchor.constraint(equalTo: bar.widthAnchor).isActive = true
            let icon = NSImageView(image: NSApp.applicationIconImage)
            icon.imageScaling = .scaleProportionallyUpOrDown  // fill the 64 pt box whatever size the image says it is
            icon.widthAnchor.constraint(equalToConstant: 64).isActive = true
            icon.heightAnchor.constraint(equalToConstant: 64).isActive = true
            let row = NSStackView(views: [icon, text])
            row.alignment = .top
            row.spacing = 16
            row.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
            /// The stack only applies its inset on the edge it aligns (the top), so the bottom margin is pinned here.
            row.bottomAnchor.constraint(greaterThanOrEqualTo: text.bottomAnchor, constant: 20).isActive = true
            window.contentView = row
            window.setContentSize(row.fittingSize)
            window.isReleasedWhenClosed = false
            window.center()
            bar.startAnimation(nil)
        }

        func show() {
            Self.open = self
            NSApp.activate()
            window.makeKeyAndOrderFront(nil)
        }

        func step(_ text: String) { status.stringValue = text }

        /// The new version is in place: the bar fills and Reopen starts it.
        func done(_ text: String) {
            status.stringValue = text
            bar.stopAnimation(nil)
            bar.isIndeterminate = false
            bar.doubleValue = bar.maxValue
            reopen.isEnabled = true
        }

        func close() {
            window.close()
            Self.open = nil
        }

        @objc private func relaunch() {
            do {
                try relaunchWhenQuit()
                NSApp.terminate(nil)
            } catch {
                status.stringValue = tr("reopen_failed", ["error": error.localizedDescription])
            }
        }
    }

    /// An automatic check tells about a new version once, as a notification, instead of interrupting with
    /// an alert. False when notifications aren't allowed, so the caller falls back to the alert.
    func notifyUpdate(_ version: String) async -> Bool {
        if prefs.string(forKey: "notifiedVersion") == version { return true }
        guard await showUpdateNotification(version) else { return false }
        prefs.set(version, forKey: "notifiedVersion")
        return true
    }

    /// "… is available", every time. Launch argument `-testNotifications YES` shows it without an update.
    func showUpdateNotification(_ version: String) async -> Bool {
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return false }
        let content = UNMutableNotificationContent()
        content.title = tr("available", ["version": version])
        content.body = tr("click_to_update", ["version": appVersion])
        content.sound = .default
        return (try? await center.add(UNNotificationRequest(identifier: "update", content: content, trigger: nil))) != nil
    }

    /// Replaces the running bundle with the one in the DMG for `version`. The caller relaunches.
    /// URLSession downloads carry no quarantine flag, so the new copy opens without the Gatekeeper prompt.
    func install(_ version: String, step: @MainActor (String) -> Void) async throws {
        let files = FileManager.default
        let work = try files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: Bundle.main.bundleURL, create: true)
        defer { try? files.removeItem(at: work) }

        await step(tr("downloading", ["version": version]))
        let (download, response) = try await URLSession.shared.download(from: dmgURL(version))
        let dmg = work.appending(path: "update.dmg")
        try files.moveItem(at: download, to: dmg)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw UpdateError(errorDescription: tr("download_failed")) }

        let mount = work.appending(path: "mount")
        try files.createDirectory(at: mount, withIntermediateDirectories: true)
        try await run("/usr/bin/hdiutil", "attach", dmg.path, "-nobrowse", "-readonly", "-noautoopen", "-mountpoint", mount.path)
        let fresh = work.appending(path: "\(appName).app")
        do {
            try await run("/usr/bin/ditto", mount.appending(path: "\(appName).app").path, fresh.path)
        } catch {
            try? await run("/usr/bin/hdiutil", "detach", mount.path, "-force")
            throw error
        }
        try? await run("/usr/bin/hdiutil", "detach", mount.path, "-force")

        await step(tr("checking_signature"))
        do {
            try await run("/usr/bin/codesign", "--verify", "--strict", "-R" + teamRequirement, fresh.path)
        } catch {
            throw UpdateError(errorDescription: tr("not_signed"))
        }
        let info = Bundle(url: fresh)?.infoDictionary
        guard info?["CFBundleIdentifier"] as? String == Bundle.main.bundleIdentifier,
            info?["CFBundleShortVersionString"] as? String == version
        else {
            throw UpdateError(errorDescription: tr("wrong_download", ["version": version]))
        }
        await step(tr("installing"))
        _ = try files.replaceItemAt(Bundle.main.bundleURL, withItemAt: fresh)
    }

    private func run(_ tool: String, _ arguments: String...) async throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            process.terminationHandler = { process in
                if process.terminationStatus == 0 { done.resume() } else { done.resume(throwing: UpdateError(errorDescription: tr("tool_failed", ["tool": (tool as NSString).lastPathComponent, "code": process.terminationStatus]))) }
            }
            do { try process.run() } catch { done.resume(throwing: error) }
        }
    }

    extension MenuBar {
        @objc func autoCheck() {
            Task { await reportUsage() }
            let every = TimeInterval(prefs.integer(forKey: "updateEvery"))
            guard updateCheckIsDue(last: prefs.object(forKey: "lastUpdateCheck") as? Date, every: every, now: .now) else { return }
            checkForUpdates(quiet: true)
        }

        @objc func checkNow() { checkForUpdates(quiet: false) }

        /// Once, right after a self-update relaunched into this version.
        func showUpdateComplete() {
            guard let version = prefs.string(forKey: "updatedTo") else { return }
            prefs.removeObject(forKey: "updatedTo")
            guard version == appVersion else { return }
            alert(tr("update_complete"), tr("now_using", ["version": appVersion]), tr("ok"))
        }

        /// Quiet checks only speak up when there is a new version.
        func checkForUpdates(quiet: Bool) {
            guard !checking, UpdateProgress.underway == nil else { return }
            checking = true
            Task { @MainActor in
                defer { checking = false }
                guard let (latest, json) = await latestRelease() else {
                    print("update check failed")
                    if !quiet { alert(tr("check_failed"), tr("check_connection"), tr("ok")) }
                    return
                }
                prefs.set(Date.now, forKey: "lastUpdateCheck")
                prefs.set(latest, forKey: "availableVersion")
                guard isNewer(latest, than: appVersion) else {
                    if !quiet { alert(tr("up_to_date"), tr("newest", ["version": appVersion]), tr("ok")) }
                    return
                }
                if quiet, await notifyUpdate(latest) { return }
                let notes = releaseNotes(in: json, after: appVersion, upTo: latest, language: Language.current.rawValue)
                guard
                    alert(
                        tr("available", ["version": latest]), tr("update_question", ["version": appVersion]), tr("update_now"), tr("later"),
                        accessory: releaseNotesView(notes))
                else { return }
                let progress = UpdateProgress(tr("updating_to", ["version": latest]))
                do {
                    guard Bundle.main.bundlePath.hasPrefix("/Applications/") else {
                        throw UpdateError(errorDescription: tr("applications_only"))
                    }
                    progress.show()
                    try await install(latest) { progress.step($0) }
                    prefs.set(latest, forKey: "updatedTo")
                    progress.done(tr("installed", ["version": latest]))
                } catch {
                    progress.close()
                    print("update: \(error.localizedDescription)")
                    if alert(tr("update_failed"), error.localizedDescription, tr("download"), tr("cancel")) {
                        NSWorkspace.shared.open(dmgURL(latest))
                    }
                }
            }
        }

        /// True when the first button was clicked.
        @discardableResult
        func alert(_ title: String, _ text: String, _ buttons: String..., accessory: NSView? = nil) -> Bool {
            let alert = NSAlert()
            alert.messageText = title
            alert.informativeText = text
            alert.accessoryView = accessory
            buttons.forEach { alert.addButton(withTitle: $0) }
            NSApp.activate()
            return alert.runModal() == .alertFirstButtonReturn
        }
    }

    extension MenuBar: UNUserNotificationCenterDelegate {
        /// Clicking "… is available" checks again, which offers Update Now.
        func userNotificationCenter(
            _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
            withCompletionHandler done: @escaping () -> Void
        ) {
            if response.notification.request.identifier == "update" { DispatchQueue.main.async { self.checkNow() } }
            done()
        }

        /// Shown even while the app is in front.
        func userNotificationCenter(
            _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
            withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void
        ) {
            done([.banner, .sound])
        }
    }
#endif
