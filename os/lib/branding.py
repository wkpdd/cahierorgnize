#!/usr/bin/env python3
"""Generate every piece of artwork for the OS from os/config.env.

    python3 os/lib/branding.py OS_DIR OUT_DIR

Needs rsvg-convert (librsvg2-bin) and fonts (DejaVu/Noto). Your own artwork wins:
os/branding/logo.svg replaces the generated logo, os/branding/wallpaper.png the wallpaper.
"""
import base64
import math
import os
import random
import shutil
import subprocess
import sys
from html import escape

OS_DIR, OUT = sys.argv[1], sys.argv[2]
FONT = "'Noto Sans', 'DejaVu Sans', sans-serif"


def load_config():
    cfg = {}
    out = subprocess.run(
        ["bash", "-c", f"set -a; source '{OS_DIR}/config.env'; env -0"],
        check=True, capture_output=True,
    ).stdout.decode()
    for item in out.split("\0"):
        if "=" in item:
            k, v = item.split("=", 1)
            if k.startswith(("BRAND_", "UBUNTU_")):
                cfg[k] = v
    return cfg


C = load_config()
NAME = C["BRAND_NAME"]
ACCENT, ACCENT2, DARK = C["BRAND_ACCENT"], C["BRAND_ACCENT2"], C["BRAND_DARK"]


def mix(a, b, t):
    """Blend two #rrggbb colors."""
    pa = [int(a[i:i + 2], 16) for i in (1, 3, 5)]
    pb = [int(b[i:i + 2], 16) for i in (1, 3, 5)]
    return "#" + "".join(f"{round(x + (y - x) * t):02x}" for x, y in zip(pa, pb))


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


def trim(png_path, pad=8):
    subprocess.run(["convert", png_path, "-trim", "+repage", "-bordercolor", "none", "-border", str(pad), png_path],
                   check=True)


def png(svg_path, png_path, width, height=None):
    os.makedirs(os.path.dirname(png_path), exist_ok=True)
    args = ["rsvg-convert", "-w", str(width)]
    if height:
        args += ["-h", str(height)]
    subprocess.run(args + ["-o", png_path, svg_path], check=True)


# ---------------------------------------------------------------- logo
def logo_svg():
    """A rounded square with a gradient and the brand's initial."""
    initial = escape(NAME.strip()[0].upper())
    return f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="512" height="512">
  <defs>
    <linearGradient id="g" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="{ACCENT}"/><stop offset="1" stop-color="{ACCENT2}"/>
    </linearGradient>
    <linearGradient id="shine" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#ffffff" stop-opacity=".28"/><stop offset=".5" stop-color="#ffffff" stop-opacity="0"/>
    </linearGradient>
  </defs>
  <rect x="16" y="16" width="480" height="480" rx="120" fill="url(#g)"/>
  <rect x="16" y="16" width="480" height="480" rx="120" fill="url(#shine)"/>
  <path d="M120 392 L392 120" stroke="#ffffff" stroke-opacity=".12" stroke-width="64" stroke-linecap="round"/>
  <text x="256" y="256" dy=".355em" text-anchor="middle" font-family="{FONT}" font-weight="800"
        font-size="300" fill="#ffffff">{initial}</text>
</svg>"""


def wordmark_svg(logo_file, color, subtitle=None):
    """Logo + name side by side (for boot splash and installer)."""
    name = escape(NAME)
    # generous: trim() cuts the empty space afterwards
    width = max(240 + 80 * len(NAME), 240 + 18 * len(subtitle or ""))
    data = base64.b64encode(open(logo_file, "rb").read()).decode()
    sub = ""
    if subtitle:
        sub = (f'<text x="196" y="150" font-family="{FONT}" font-size="30" fill="{color}" '
               f'fill-opacity=".72">{escape(subtitle)}</text>')
    return f"""<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink"
     viewBox="0 0 {width} 180" width="{width}" height="180">
  <image x="0" y="10" width="160" height="160" xlink:href="data:image/png;base64,{data}"/>
  <text x="192" y="{98 if subtitle else 112}" font-family="{FONT}" font-weight="700" font-size="96"
        letter-spacing="-1" fill="{color}">{name}</text>
  {sub}
</svg>"""


# ---------------------------------------------------------------- wallpaper
def wallpaper_svg(w, h, seed=7, darker=0.0):
    rnd = random.Random(seed)
    base = mix(DARK, "#000000", darker)
    waves = []
    for i in range(14):
        y0 = h * (0.45 + 0.30 * math.sin(i * 0.45))
        amp = h * (0.10 + 0.012 * i)
        ph = rnd.uniform(0, 1)
        pts = []
        for k in range(0, 9):
            x = w * k / 8
            y = y0 + amp * math.sin(2 * math.pi * (k / 8 * 1.1 + ph))
            pts.append((x, y))
        d = f"M{pts[0][0]:.0f} {pts[0][1]:.0f} " + " ".join(
            f"S{(a[0] + b[0]) / 2:.0f} {b[1]:.0f} {b[0]:.0f} {b[1]:.0f}" for a, b in zip(pts, pts[1:]))
        op = 0.05 + 0.025 * (i % 4)
        waves.append(f'<path d="{d}" fill="none" stroke="url(#line)" stroke-width="{2 + i % 3}" '
                     f'stroke-opacity="{op:.3f}"/>')
    return f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" width="{w}" height="{h}">
  <defs>
    <radialGradient id="glowA" cx=".18" cy=".22" r=".65">
      <stop offset="0" stop-color="{ACCENT}" stop-opacity=".55"/><stop offset="1" stop-color="{ACCENT}" stop-opacity="0"/>
    </radialGradient>
    <radialGradient id="glowB" cx=".88" cy=".86" r=".6">
      <stop offset="0" stop-color="{ACCENT2}" stop-opacity=".40"/><stop offset="1" stop-color="{ACCENT2}" stop-opacity="0"/>
    </radialGradient>
    <linearGradient id="line" x1="0" y1="0" x2="1" y2="0">
      <stop offset="0" stop-color="{ACCENT}"/><stop offset=".5" stop-color="#ffffff"/><stop offset="1" stop-color="{ACCENT2}"/>
    </linearGradient>
    <linearGradient id="shade" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity=".35"/>
    </linearGradient>
  </defs>
  <rect width="{w}" height="{h}" fill="{base}"/>
  <rect width="{w}" height="{h}" fill="url(#glowA)"/>
  <rect width="{w}" height="{h}" fill="url(#glowB)"/>
  {''.join(waves)}
  <rect width="{w}" height="{h}" fill="url(#shade)"/>
</svg>"""


# ---------------------------------------------------------------- GRUB theme
def grub_theme(dest, logo_png):
    os.makedirs(dest, exist_ok=True)
    bg = f"{OUT}/src/grub-bg.svg"
    write(bg, wallpaper_svg(1920, 1080, darker=0.35))
    png(bg, f"{dest}/background.png", 1920, 1080)
    # GRUB draws images at their own size: give it the logo at exactly the 96 px the theme lays out.
    png(f"{OUT}/logo.svg", f"{dest}/logo.png", 96, 96)
    # 9-slice highlight for the selected menu entry
    sel = mix(ACCENT, DARK, 0.15)
    for part in ("c", "n", "s", "e", "w", "ne", "nw", "se", "sw"):
        svg = f'<svg xmlns="http://www.w3.org/2000/svg" width="8" height="8"><rect width="8" height="8" fill="{sel}"/></svg>'
        write(f"{OUT}/src/sel_{part}.svg", svg)
        png(f"{OUT}/src/sel_{part}.svg", f"{dest}/select_{part}.png", 8, 8)
    write(f"{dest}/theme.txt", f"""# GRUB theme for {NAME}
title-text: ""
desktop-image: "background.png"
desktop-color: "{DARK}"
terminal-font: "Unifont Regular 16"
message-font: "DejaVu Sans Regular 16"
message-color: "#ffffff"

+ image {{ left = 50%-48 top = 16% width = 96 height = 96 file = "logo.png" }}
+ label {{ left = 0 top = 16%+112 width = 100% height = 36 align = "center"
          text = "{NAME}" font = "DejaVu Sans Bold 24" color = "#ffffff" }}
+ label {{ left = 0 top = 16%+150 width = 100% height = 24 align = "center"
          text = "{C['BRAND_TAGLINE']}" font = "DejaVu Sans Regular 16" color = "{mix('#ffffff', DARK, 0.4)}" }}
+ boot_menu {{
    left = 50%-320 top = 45% width = 640 height = 300
    item_font = "DejaVu Sans Regular 16" item_color = "#d8dceb"
    selected_item_font = "DejaVu Sans Regular 16" selected_item_color = "#ffffff"
    selected_item_pixmap_style = "select_*.png"
    item_height = 40 item_padding = 16 item_spacing = 6
    icon_width = 0 icon_height = 0 item_icon_space = 0
    scrollbar = false
}}
+ label {{ id = "__timeout__" left = 0 top = 100%-80 width = 100% height = 24 align = "center"
          text = "Starting in %d seconds" font = "DejaVu Sans Regular 13" color = "{mix('#ffffff', DARK, 0.45)}" }}
+ label {{ left = 0 top = 100%-50 width = 100% height = 24 align = "center"
          text = "Enter: start    Arrows: choose    E: edit    C: command line"
          font = "DejaVu Sans Regular 13" color = "{mix('#ffffff', DARK, 0.6)}" }}
""")


def main():
    if os.path.isdir(OUT):
        shutil.rmtree(OUT)
    os.makedirs(f"{OUT}/src")
    custom = f"{OS_DIR}/branding"

    # Logo
    if os.path.isfile(f"{custom}/logo.svg"):
        shutil.copy(f"{custom}/logo.svg", f"{OUT}/logo.svg")
    else:
        write(f"{OUT}/logo.svg", logo_svg())
    for size in (16, 22, 24, 32, 48, 64, 128, 256, 512):
        png(f"{OUT}/logo.svg", f"{OUT}/logo-{size}.png", size, size)
    logo_png = f"{OUT}/logo-256.png"

    # Wordmarks
    write(f"{OUT}/src/wordmark-white.svg", wordmark_svg(os.path.abspath(f"{OUT}/logo-512.png"), "#ffffff"))
    png(f"{OUT}/src/wordmark-white.svg", f"{OUT}/wordmark-white.png", 2 * (240 + 80 * len(NAME)) // 3)
    trim(f"{OUT}/wordmark-white.png")
    write(f"{OUT}/src/wordmark-dark.svg", wordmark_svg(os.path.abspath(f"{OUT}/logo-512.png"), DARK, C["BRAND_TAGLINE"]))
    png(f"{OUT}/src/wordmark-dark.svg", f"{OUT}/wordmark-dark.png",
        max(240 + 80 * len(NAME), 240 + 18 * len(C["BRAND_TAGLINE"])))
    trim(f"{OUT}/wordmark-dark.png")

    # Wallpapers
    if os.path.isfile(f"{custom}/wallpaper.png"):
        shutil.copy(f"{custom}/wallpaper.png", f"{OUT}/wallpaper-3840x2160.png")
        subprocess.run(["convert", f"{custom}/wallpaper.png", "-resize", "1920x1080^", "-gravity", "center",
                        "-extent", "1920x1080", f"{OUT}/wallpaper-1920x1080.png"], check=True)
    else:
        write(f"{OUT}/src/wallpaper.svg", wallpaper_svg(3840, 2160))
        png(f"{OUT}/src/wallpaper.svg", f"{OUT}/wallpaper-3840x2160.png", 3840, 2160)
        png(f"{OUT}/src/wallpaper.svg", f"{OUT}/wallpaper-1920x1080.png", 1920, 1080)
    # Login / lock screen: the same picture, a little darker so text reads well
    write(f"{OUT}/src/login.svg", wallpaper_svg(3840, 2160, darker=0.25))
    if os.path.isfile(f"{custom}/wallpaper.png"):
        shutil.copy(f"{OUT}/wallpaper-3840x2160.png", f"{OUT}/login-3840x2160.png")
    else:
        png(f"{OUT}/src/login.svg", f"{OUT}/login-3840x2160.png", 3840, 2160)

    # Boot splash (Plymouth): the wordmark shown above the spinner
    shutil.copy(f"{OUT}/wordmark-white.png", f"{OUT}/plymouth-watermark.png")

    # Boot menu
    grub_theme(f"{OUT}/grub-theme", logo_png)

    shutil.rmtree(f"{OUT}/src")
    print(f"artwork for {NAME} in {OUT}")


main()
