#!/usr/bin/env python3
"""
Phishing Awareness Trainer — fully offline, standard-library only.

A defensive security-education app that teaches people (parents especially) how
credential-phishing attacks work and how to recognise them. It contains TWO modules:

  1. Phishing Anatomy Explainer — a stage-by-stage walkthrough of how a fake
     login attack is built and run, with the red flags and psychology at each step.
  2. Spot the Phish Trainer — a scored quiz that drills the tell-tale signs.

WHAT THIS IS NOT
----------------
This program does not, and is deliberately built so that it cannot, phish anyone:
  * It never collects, stores, transmits, or logs any credential.
  * The only "login" it shows is an inert, watermarked teaching mock-up. When you
    press its button it immediately discards the text and shows an explanation.
  * It makes no outbound network connections. It serves a few local files to your
    own browser over 127.0.0.1 and nothing leaves your machine.

It is intended for awareness training, classrooms, and self-study — the defensive
side of the fence only.

USAGE
-----
    python3 trainer.py                # start, then open the printed URL
    python3 trainer.py --no-browser   # don't auto-open a browser
    python3 trainer.py --port 8123    # pick a port
    python3 trainer.py --host 0.0.0.0 # (advanced) listen on all interfaces

Press Ctrl+C to stop.
"""

from __future__ import annotations

import argparse
import contextlib
import functools
import http.server
import os
import socket
import sys
import threading
import webbrowser

WEB_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "web")


class QuietHandler(http.server.SimpleHTTPRequestHandler):
    """Serve the bundled ``web/`` directory and keep the console tidy.

    Security notes:
      * ``SimpleHTTPRequestHandler`` already refuses to serve paths outside its
        root and rejects ``..`` traversal, so we never reach the rest of the disk.
      * We bind to loopback by default, so the server is not reachable off-box.
    """

    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=WEB_DIR, **kwargs)

    def end_headers(self):
        # These are a local teaching tool; make sure nothing is cached stale and
        # nothing silently reaches the network.
        self.send_header("Cache-Control", "no-store")
        self.send_header("Referrer-Policy", "no-referrer")
        self.send_header(
            "Content-Security-Policy",
            "default-src 'self'; img-src 'self' data:; style-src 'self' 'unsafe-inline'; "
            "script-src 'self'; connect-src 'self'; base-uri 'none'; form-action 'none'",
        )
        super().end_headers()

    def log_message(self, *args):  # noqa: D401 - silence per-request logging
        pass


def _find_free_port(host: str, preferred: int) -> int:
    """Return ``preferred`` if free, otherwise an OS-assigned free port."""
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as probe:
        probe.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        try:
            probe.bind((host, preferred))
            return preferred
        except OSError:
            pass
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as probe:
        probe.bind((host, 0))
        return probe.getsockname()[1]


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Fully-offline phishing-awareness trainer (defensive education).",
    )
    parser.add_argument("--host", default="127.0.0.1",
                        help="Interface to bind (default: 127.0.0.1, loopback only).")
    parser.add_argument("--port", type=int, default=8777,
                        help="Preferred port (default: 8777; auto-picks if busy).")
    parser.add_argument("--no-browser", action="store_true",
                        help="Do not try to open a web browser automatically.")
    args = parser.parse_args(argv)

    if not os.path.isdir(WEB_DIR):
        print(f"ERROR: cannot find bundled web assets at {WEB_DIR}", file=sys.stderr)
        return 2

    port = _find_free_port(args.host, args.port)
    handler = functools.partial(QuietHandler)

    httpd = http.server.ThreadingHTTPServer((args.host, port), handler)
    shown_host = "127.0.0.1" if args.host in ("127.0.0.1", "0.0.0.0") else args.host
    url = f"http://{shown_host}:{port}/"

    banner = (
        "\n  Phishing Awareness Trainer  (offline, defensive education)\n"
        "  ----------------------------------------------------------\n"
        f"  Serving from : {WEB_DIR}\n"
        f"  Open in your browser: {url}\n"
        "  This tool stores nothing and makes no internet connections.\n"
        "  Press Ctrl+C to stop.\n"
    )
    print(banner)

    if not args.no_browser:
        # Open after a short delay so the server is accepting connections.
        threading.Timer(0.6, lambda: _safe_open(url)).start()

    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        print("\nStopping. Bye.")
    finally:
        with contextlib.suppress(Exception):
            httpd.shutdown()
        httpd.server_close()
    return 0


def _safe_open(url: str) -> None:
    with contextlib.suppress(Exception):
        webbrowser.open(url)


if __name__ == "__main__":
    raise SystemExit(main())
