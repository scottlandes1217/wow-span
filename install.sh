#!/bin/zsh
# Build wow-span and install a LaunchAgent that runs it whenever World of Warcraft is running.
set -e
dir=${0:A:h}
"$dir/build.sh"
plist=~/Library/LaunchAgents/com.scottlandes.wow-span.plist
cat > $plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>com.scottlandes.wow-span</string>
  <key>ProgramArguments</key><array><string>/bin/zsh</string><string>$dir/wow-span-watch.sh</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
</dict></plist>
PLIST
launchctl bootout gui/$(id -u)/com.scottlandes.wow-span 2>/dev/null || true
launchctl bootstrap gui/$(id -u) $plist
echo "Installed. Allow $dir/WowSpan.app in Screen & System Audio Recording and Accessibility in System Settings."
echo "The watcher keeps running; after a startup failure, the next WoW launch tries the helper again. See $dir/run.log."
