#!/bin/bash
# Phishing Awareness Trainer - Linux launcher.
# Opens index.html in your default browser. No install, no internet.
DIR="$(cd "$(dirname "$0")" && pwd)"
URL="file://$DIR/index.html"
if command -v xdg-open >/dev/null 2>&1; then xdg-open "$URL"
elif command -v gio >/dev/null 2>&1; then gio open "$URL"
elif command -v firefox >/dev/null 2>&1; then firefox "$URL"
else echo "Please open this file in your browser: $DIR/index.html"
fi
