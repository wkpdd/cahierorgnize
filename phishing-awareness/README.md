# Phishing Awareness Trainer

A **fully offline, defensive** security-education app that teaches people — parents
especially — how credential-phishing ("fake login") scams work, and how to spot and
stop them. It has two modules:

1. **Attack Anatomy Explainer** — a stage-by-stage walkthrough of how a fake-login
   attack is built and run (the lure → look-alike address → fake page → capture →
   redirect → takeover), each with the psychology, the red flags you can see, and the
   defence that stops it. Includes an **inert, watermarked** demo login used purely to
   create a "freeze and look" teaching moment.
2. **Spot the Phish Trainer** — a scored quiz that drills the tell-tale signs
   (real vs. fake web addresses, bait messages, safe habits), with an explanation after
   every answer and a results page.

Plus a printable **parent's 60-second guide** (Stop / Check / Protect).

## Safe by design

This program is built so it **cannot** phish anyone:

- **No capture.** Nothing in the code stores, logs, or transmits any credential. The
  single demo login discards whatever you type the moment you click the button and
  shows a teaching panel instead.
- **No network.** It serves a few local files to your own browser over `127.0.0.1`.
  No CDNs, no external fonts, no outbound connections. Run it with the internet off.
- **No real brand assets.** The demo screen is a generic look-alike, clearly marked
  as a simulation.

It is for awareness training, classrooms, and self-study only. It will **not** help
build, host, or run a working phishing page or collect anyone's credentials.

## Requirements

- **Python 3.9+** (standard library only — nothing to install).
- Any modern web browser.

## Run it

```bash
cd phishing-awareness
python3 trainer.py
```

Then open the URL it prints (default `http://127.0.0.1:8777/`). It also tries to open
your browser automatically.

### Options

```bash
python3 trainer.py --no-browser     # don't auto-open a browser
python3 trainer.py --port 8123      # choose a port (auto-picks another if busy)
python3 trainer.py --host 0.0.0.0   # advanced: listen on all interfaces (LAN)
```

Press `Ctrl+C` to stop.

> Binding to `0.0.0.0` exposes the app to your local network. It's a static teaching
> site with no data collection, but leave the default loopback binding unless you have
> a reason to change it.

## Files

```
phishing-awareness/
├── trainer.py          # stdlib HTTP launcher (opens browser, serves web/)
├── web/
│   ├── index.html      # app shell
│   ├── style.css       # styling (light/dark, responsive, print)
│   ├── app.js          # UI logic — no dependencies, no network
│   └── content.js      # all educational text + quiz bank
└── README.md
```

## For authorised testing

If you run real phishing-simulation exercises at work, use a sanctioned platform
(e.g. GoPhish or your security provider) with **written management approval** and
**informed participants**. This trainer is not that — it's the awareness side only.
