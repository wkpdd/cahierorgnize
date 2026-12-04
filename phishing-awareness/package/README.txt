===========================================================================
  PHISHING AWARENESS TRAINER  -  offline, defensive security education
===========================================================================

WHAT THIS IS
  A self-contained teaching tool that shows how fake-login ("phishing") scams
  work and drills you on how to spot them. Built for parents, families,
  classrooms, and anyone who wants to stay safe online.

  Two modules:
    1. Attack anatomy  - a step-by-step walkthrough of how a fake-login attack
       is built and run, with the red flags and the defence at every stage.
    2. Spot the phish  - a scored quiz with an explanation after each answer.
  Plus a printable parents' 60-second guide.


---------------------------------------------------------------------------
HOW TO RUN IT  -  pick ONE, no installation needed
---------------------------------------------------------------------------

  EASIEST (works everywhere, no Python):
      Double-click:  index.html
      It opens in your web browser. That's it.

  Or use the shortcut for your system (also just opens index.html):
      Windows ...... double-click  start-windows.bat
      macOS ........ double-click  start-macos.command
      Linux ........ run           ./start-linux.sh

  OPTIONAL (a small local web server, if you prefer one):
      Install nothing. Just run:
          python trainer.py
      ...then open the address it prints (e.g. http://127.0.0.1:8777/).
      Works with Python 2.7 and Python 3.x. Press Ctrl+C to stop.


---------------------------------------------------------------------------
IS IT SAFE?  -  yes, by design
---------------------------------------------------------------------------
  * It NEVER collects, stores, or sends any password. The one demo "login"
    screen is an inert, watermarked mock-up: whatever you type is discarded
    the instant you click, and a teaching panel appears instead.
  * It makes NO internet connections. You can run it with the internet off.
  * No tracking, no accounts, no data leaves your computer.

  This is the DEFENSIVE side only. It will not help build, host, or run a real
  phishing page or collect anyone's credentials. For authorised phishing
  simulations at work, use a sanctioned platform (e.g. GoPhish) with written
  approval and informed participants.


---------------------------------------------------------------------------
WHAT'S IN THIS FOLDER
---------------------------------------------------------------------------
  index.html ............. the whole app in one file - just open it
  trainer.py ............. optional local-server launcher (no installs)
  start-windows.bat ...... Windows double-click shortcut
  start-macos.command .... macOS double-click shortcut
  start-linux.sh ......... Linux shortcut
  README.txt ............. this file

Requirements: any modern web browser. (Python only if you choose trainer.py.)
===========================================================================
