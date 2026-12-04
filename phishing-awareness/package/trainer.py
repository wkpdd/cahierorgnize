#!/usr/bin/env python
# -*- coding: utf-8 -*-
"""
Phishing Awareness Trainer - OPTIONAL offline launcher.

YOU PROBABLY DON'T NEED THIS. The simplest way to use this tool is to just
double-click "index.html" and it opens in your web browser. No Python required.

This script is a convenience for people who prefer to run it as a tiny local
web server instead. It uses ONLY the Python standard library (nothing to
install) and is written to work on old and new Python alike (Python 2.7 and
Python 3.x).

It serves the files in this same folder to your own browser over 127.0.0.1 and
makes no internet connections. It stores nothing and captures nothing.

Usage:
    python trainer.py                # start, then open the printed address
    python trainer.py --no-browser   # do not auto-open a browser
    python trainer.py --port 8123    # choose a port

Press Ctrl+C to stop.
"""

from __future__ import print_function

import argparse
import os
import socket
import sys
import threading
import webbrowser

# --- Cross-version imports (Python 2 and 3) --------------------------------
try:                      # Python 3
    from http.server import SimpleHTTPRequestHandler, HTTPServer
except ImportError:       # Python 2
    from SimpleHTTPServer import SimpleHTTPRequestHandler
    from BaseHTTPServer import HTTPServer

try:                      # Python 3
    from socketserver import ThreadingMixIn
except ImportError:       # Python 2
    from SocketServer import ThreadingMixIn

HERE = os.path.dirname(os.path.abspath(__file__))


class ThreadingHTTPServerCompat(ThreadingMixIn, HTTPServer):
    """A threaded HTTP server that works on every Python 3.x and 2.7."""
    daemon_threads = True
    allow_reuse_address = True


class Handler(SimpleHTTPRequestHandler):
    """Serve the current directory, quietly, with safe local headers."""

    def end_headers(self):
        # Local teaching tool: don't cache, don't leak referrers, lock down
        # what the page may do. Call the base explicitly so this works on
        # both Python 2 (old-style classes) and Python 3.
        self.send_header("Cache-Control", "no-store")
        self.send_header("Referrer-Policy", "no-referrer")
        self.send_header(
            "Content-Security-Policy",
            "default-src 'self'; img-src 'self' data:; "
            "style-src 'self' 'unsafe-inline'; script-src 'self' 'unsafe-inline'; "
            "connect-src 'self'; base-uri 'none'; form-action 'none'"
        )
        SimpleHTTPRequestHandler.end_headers(self)

    def log_message(self, *args):
        pass  # keep the console quiet


def find_free_port(host, preferred):
    s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    try:
        s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        s.bind((host, preferred))
        s.close()
        return preferred
    except socket.error:
        try:
            s.close()
        except Exception:
            pass
    s2 = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    s2.bind((host, 0))
    port = s2.getsockname()[1]
    s2.close()
    return port


def open_browser_later(url):
    def _open():
        try:
            webbrowser.open(url)
        except Exception:
            pass
    threading.Timer(0.7, _open).start()


def main():
    parser = argparse.ArgumentParser(
        description="Offline phishing-awareness trainer (defensive education)."
    )
    parser.add_argument("--host", default="127.0.0.1",
                        help="Interface to bind (default 127.0.0.1, this computer only).")
    parser.add_argument("--port", type=int, default=8777,
                        help="Preferred port (default 8777; picks another if busy).")
    parser.add_argument("--no-browser", action="store_true",
                        help="Do not open a web browser automatically.")
    args = parser.parse_args()

    index = os.path.join(HERE, "index.html")
    if not os.path.isfile(index):
        sys.stderr.write("ERROR: index.html not found next to trainer.py\n")
        return 2

    # Serve this script's own folder.
    os.chdir(HERE)

    port = find_free_port(args.host, args.port)
    httpd = ThreadingHTTPServerCompat((args.host, port), Handler)

    shown_host = "127.0.0.1" if args.host in ("127.0.0.1", "0.0.0.0") else args.host
    url = "http://{0}:{1}/".format(shown_host, port)

    print("")
    print("  Phishing Awareness Trainer  (offline, defensive education)")
    print("  ----------------------------------------------------------")
    print("  Open in your browser: " + url)
    print("  (Tip: you can also just double-click index.html - no Python needed.)")
    print("  This tool stores nothing and makes no internet connections.")
    print("  Press Ctrl+C to stop.")
    print("")

    if not args.no_browser:
        open_browser_later(url)

    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        print("\nStopping. Bye.")
    finally:
        try:
            httpd.server_close()
        except Exception:
            pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
