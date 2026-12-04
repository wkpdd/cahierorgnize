#!/usr/bin/env python3
"""
build_package.py - assemble the distributable offline package and zip it.

It takes the modular source in web/ and produces a SINGLE self-contained
index.html (CSS + JS + content all inlined), then bundles it with the optional
cross-version launcher and the double-click shortcuts into one zip that needs
no installation and runs fully offline.

    python3 build_package.py

Outputs:
    build/phishing-awareness-trainer/         (the unzipped package)
    dist/phishing-awareness-trainer.zip       (the deliverable)
"""

import os
import re
import shutil
import stat
import zipfile

ROOT = os.path.dirname(os.path.abspath(__file__))
WEB = os.path.join(ROOT, "web")
PKG = os.path.join(ROOT, "package")
BUILD = os.path.join(ROOT, "build")
DIST = os.path.join(ROOT, "dist")
NAME = "phishing-awareness-trainer"


def read(path):
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


def build_self_contained_html():
    """Inline style.css, content.js and app.js into index.html."""
    html = read(os.path.join(WEB, "index.html"))
    css = read(os.path.join(WEB, "style.css"))
    content_js = read(os.path.join(WEB, "content.js"))
    app_js = read(os.path.join(WEB, "app.js"))

    # Replace the stylesheet link with an inline <style>.
    html, n_css = re.subn(
        r'<link[^>]*href="style\.css"[^>]*>',
        "<style>\n" + css + "\n</style>",
        html,
    )
    # Replace external scripts with inline ones (content first, then app).
    html, n_c = re.subn(
        r'<script[^>]*src="content\.js"[^>]*>\s*</script>',
        "<script>\n" + content_js + "\n</script>",
        html,
    )
    html, n_a = re.subn(
        r'<script[^>]*src="app\.js"[^>]*>\s*</script>',
        "<script>\n" + app_js + "\n</script>",
        html,
    )

    if not (n_css == 1 and n_c == 1 and n_a == 1):
        raise SystemExit(
            "Inlining failed (css=%d content=%d app=%d). "
            "Check the tags in web/index.html." % (n_css, n_c, n_a)
        )

    # A small banner comment at the very top.
    banner = (
        "<!-- Phishing Awareness Trainer - self-contained, fully offline.\n"
        "     This single file is the whole app. Open it in any browser.\n"
        "     It captures nothing and makes no network connections. -->\n"
    )
    return banner + html


def main():
    if os.path.isdir(BUILD):
        shutil.rmtree(BUILD)
    pkg_dir = os.path.join(BUILD, NAME)
    os.makedirs(pkg_dir)

    # 1) the self-contained page
    with open(os.path.join(pkg_dir, "index.html"), "w", encoding="utf-8") as f:
        f.write(build_self_contained_html())

    # 2) copy the launcher + shortcuts + readme from package/
    for fname in ("trainer.py", "README.txt",
                  "start-windows.bat", "start-macos.command", "start-linux.sh"):
        shutil.copy2(os.path.join(PKG, fname), os.path.join(pkg_dir, fname))

    # 3) make the shell shortcuts executable
    for fname in ("start-macos.command", "start-linux.sh", "trainer.py"):
        p = os.path.join(pkg_dir, fname)
        os.chmod(p, os.stat(p).st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)

    # 4) zip it (preserving the executable bit on unix entries)
    if not os.path.isdir(DIST):
        os.makedirs(DIST)
    zip_path = os.path.join(DIST, NAME + ".zip")
    if os.path.exists(zip_path):
        os.remove(zip_path)

    with zipfile.ZipFile(zip_path, "w", zipfile.ZIP_DEFLATED) as zf:
        for base, _dirs, files in os.walk(pkg_dir):
            for fname in sorted(files):
                full = os.path.join(base, fname)
                arc = os.path.relpath(full, BUILD)  # keep top folder in the zip
                zi = zipfile.ZipInfo(arc)
                zi.compress_type = zipfile.ZIP_DEFLATED
                mode = os.stat(full).st_mode
                zi.external_attr = (mode & 0xFFFF) << 16
                with open(full, "rb") as fh:
                    zf.writestr(zi, fh.read())

    size = os.path.getsize(zip_path)
    print("Built: %s (%d bytes, %.1f KB)" % (zip_path, size, size / 1024.0))
    print("Unzipped package: %s" % pkg_dir)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
