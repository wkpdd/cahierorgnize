#!/bin/bash
# Phishing Awareness Trainer - macOS launcher.
# Double-click to open index.html in your default browser. No install, no internet.
DIR="$(cd "$(dirname "$0")" && pwd)"
open "$DIR/index.html"
