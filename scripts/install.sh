#!/bin/bash
# Builds TheeJ with build.sh, installs it in /Applications (Launch at login needs it there) and opens it with a
# LaunchAgent that starts it at login and again after a crash. `./scripts/install.sh <port>` puts the first DIY board's port
# in the agent, and `./scripts/install.sh --uninstall` removes the agent.
set -e
cd "$(dirname "$0")/.."

LABEL=com.zolfer.theej
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
APP=/Applications/TheeJ.app
EXEC="$APP/Contents/MacOS/TheeJ"
LOG=/tmp/theej.log

if [ "$1" = "--uninstall" ]; then
    launchctl bootout "gui/$UID/$LABEL" 2>/dev/null || true
    rm -f "$PLIST"
    echo "Uninstalled."
    exit 0
fi

# A certificate rather than ad hoc gives TheeJ a Team ID, which Login Items needs to show its name and icon instead of
# "unidentified developer". The Developer ID comes first (it sorts last), so macOS sees the same app as the release.
SIGN_ID=${SIGN_ID-$(security find-identity -v -p codesigning |
    sed -nE 's/.*"((Developer ID Application|Apple Development): .*)"$/\1/p' | sort -r | sed -n 1p)}
[ -n "$SIGN_ID" ] || echo "No certificate found, so signed ad hoc."
SIGN_ID="$SIGN_ID" ./scripts/build.sh

# The agent goes first: while it watches, a killed copy counts as a crash, and it would start it again.
launchctl bootout "gui/$UID/$LABEL" 2>/dev/null || true
# bootout returns before the old agent is gone, and bootstrapping over it fails with error 5.
for _ in $(seq 50); do launchctl print "gui/$UID/$LABEL" >/dev/null 2>&1 || break; sleep 0.2; done

# A manual ./run.sh would fight the agent over the volume. Match the process name, not the
# command line, which would also match this script and run.sh.
pkill -x -U "$(id -u)" TheeJ 2>/dev/null || true
while pgrep -x -U "$(id -u)" TheeJ >/dev/null; do sleep 0.2; done
rm -rf "$APP"
ditto dist/dmg/TheeJ.app "$APP"

mkdir -p "$HOME/Library/LaunchAgents"
cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>$LABEL</string>
    <!-- Login Items shows the app's name and icon for this agent, not a bare executable. -->
    <key>AssociatedBundleIdentifiers</key><string>$LABEL</string>
    <key>ProgramArguments</key>
    <array>
        <string>$EXEC</string>${1:+
        <string>$1</string>}
    </array>
    <key>RunAtLoad</key><true/>
    <key>KeepAlive</key>
    <dict>
        <!-- Restart on a crash, but let Quit in the menu actually quit. -->
        <key>SuccessfulExit</key><false/>
    </dict>
    <key>ThrottleInterval</key><integer>5</integer>
    <key>StandardOutPath</key><string>$LOG</string>
    <key>StandardErrorPath</key><string>$LOG</string>
</dict>
</plist>
EOF

launchctl bootstrap "gui/$UID" "$PLIST"
echo "Installed and running. It will start again at every login."
echo "Logs:      $LOG"
echo "Uninstall: ./scripts/install.sh --uninstall"
