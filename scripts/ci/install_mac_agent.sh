#!/usr/bin/env bash
# Install scripts/ci/mac_agent.sh as a LaunchAgent of the current user (no sudo).
# It runs every 10 minutes while this user is logged in (the Mac's console user),
# from its own detached worktree on origin/dev, which it keeps up to date by
# itself (TAS-1142). Default: <main checkout>/../worktrees/ci-agent.
#
#   bash scripts/ci/install_mac_agent.sh            # install / update
#   bash scripts/ci/install_mac_agent.sh --remove
set -euo pipefail
LABEL="com.tashil.ci.mac-agent"
PLIST="$HOME/Library/LaunchAgents/${LABEL}.plist"
SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
MAIN="$(cd "$(git -C "$SRC" rev-parse --path-format=absolute --git-common-dir)/.." && pwd)"
REPO="${TASHIL_CI_AGENT_REPO:-$(dirname "$MAIN")/worktrees/ci-agent}"
DOMAIN="gui/$(id -u)"

if [[ "${1:-}" != "--remove" ]]; then
  git -C "$SRC" fetch origin dev --quiet
  if [[ ! -e "$REPO" ]]; then
    git -C "$MAIN" worktree add --quiet --detach "$REPO" origin/dev
  elif git -C "$REPO" symbolic-ref -q HEAD >/dev/null || [[ -n "$(git -C "$REPO" status --porcelain --untracked-files=no)" ]]; then
    echo "$REPO is on a branch or has local changes; the agent could not update it. Nothing changed." >&2
    exit 1
  else
    git -C "$REPO" checkout --quiet --detach origin/dev
  fi
fi
# A clean checkout has no gitignored keys: local_ci.sh takes them from
# ~/.tashil-ci-files (values are never printed). ProcessType below is Standard:
# as Background, macOS throttled the Xcode build to 43 minutes.
if [[ "${1:-}" != "--remove" ]]; then
  FILES="$HOME/.tashil-ci-files"
  mkdir -p "$FILES" && chmod 700 "$FILES"
  keep() { # <file in a checkout> <name in $FILES> <text it must hold>
    [[ -f "$FILES/$2" ]] && return 0
    local d
    while IFS= read -r d; do
      if grep -q "$3" "$d/$1" 2>/dev/null; then
        cp "$d/$1" "$FILES/$2" && chmod 600 "$FILES/$2"
        return 0
      fi
    done < <(git -C "$MAIN" worktree list --porcelain | sed -n 's/^worktree //p')
    echo "WARNING: no $1 found; put it at $FILES/$2 or the mac-gate build fails" >&2
  }
  keep ios/config/dev/GoogleService-Info.plist ios-dev-GoogleService-Info.plist tashil-dev
  keep android/local.properties android-local.properties '^devMapsAndroidKey='
fi
launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true
if [[ "${1:-}" == "--remove" ]]; then
  rm -f "$PLIST"
  echo "removed $LABEL"
  exit 0
fi

TOOLS="$HOME/toolchains/flutter-3.50.1/bin:$HOME/.pub-cache/bin:$HOME/.maestro/bin:$HOME/Library/Android/sdk/platform-tools"
mkdir -p "$HOME/Library/LaunchAgents" /Users/Shared/tashil-ci/state
cat >"$PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key><string>${LABEL}</string>
	<key>ProgramArguments</key>
	<array>
		<string>/bin/bash</string>
		<string>${REPO}/scripts/ci/mac_agent.sh</string>
	</array>
	<key>EnvironmentVariables</key>
	<dict>
		<key>TASHIL_CI_REPO</key><string>${REPO}</string>
		<key>PATH</key><string>${TOOLS}:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin</string>
		<key>LANG</key><string>en_US.UTF-8</string>
		<key>LC_ALL</key><string>en_US.UTF-8</string>
	</dict>
	<key>StartInterval</key><integer>600</integer>
	<key>RunAtLoad</key><true/>
	<key>ProcessType</key><string>Standard</string>
	<key>StandardOutPath</key><string>/Users/Shared/tashil-ci/state/mac_agent.stdout.log</string>
	<key>StandardErrorPath</key><string>/Users/Shared/tashil-ci/state/mac_agent.stderr.log</string>
</dict>
</plist>
PLIST
plutil -lint "$PLIST"
launchctl bootstrap "$DOMAIN" "$PLIST"
launchctl print "$DOMAIN/$LABEL" | grep -E "^\s*(state|run interval) ="
echo "OK: $LABEL runs every 10 min from $REPO (log: /Users/Shared/tashil-ci/state/mac_agent.log)"
