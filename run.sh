#!/bin/bash
# Builds a debug TheeJ.app in .cache/run and runs it here, quitting any running copy first so the new build takes over.
set -e
cd "$(dirname "$0")"
# core.hooksPath is local config and does not survive a clone, so point it at the versioned
# hooks (commits to main and dev, and a branch called beta, are blocked) the first time anyone runs this.
if [[ -d .git && -d .githooks && "$(git config --get core.hooksPath || true)" != ".githooks" ]]; then
    git config core.hooksPath .githooks
    echo "Enabled the repository git hooks."
fi
./scripts/build.sh --fast
# Only now, so a failed build leaves the running copy alone.
# Quit, not pkill: a killed copy counts as a crash, so the LaunchAgent would start it again.
# -U: another user's copy is theirs, and can't be quit from here.
if pgrep -x -U "$(id -u)" TheeJ >/dev/null; then osascript -e 'quit app id "com.zolfer.theej"'; fi
while pgrep -x -U "$(id -u)" TheeJ >/dev/null; do sleep 0.2; done
# Opened by macOS, not run from this shell: macOS would hold the terminal responsible for TheeJ and ask
# whether the terminal may record audio, so no app's knob would work. The output still comes here, and
# Control-C still quits it.
output=()
if [ -t 0 ] && [ -t 1 ]; then output=(--stdout "$(tty)" --stderr "$(tty)"); fi
trap 'osascript -e "quit app id \"com.zolfer.theej\""' INT TERM
open -W "${output[@]}" .cache/run/TheeJ.app --args "$@"
