/*
 * app.js — UI logic for the Phishing Awareness Trainer.
 *
 * Pure vanilla JS, no dependencies, no network calls. Reads content from
 * content.js (window.ANATOMY, window.QUIZ, window.CHEATSHEET) and renders views.
 *
 * The "demo login" is intentionally inert: its button handler discards input and
 * reveals a teaching panel. There is no storage, no fetch, no form submission.
 */
(function () {
  "use strict";

  const main = document.getElementById("main");
  const nav = document.getElementById("nav");

  // Small DOM helpers ------------------------------------------------------
  function el(tag, attrs, children) {
    const node = document.createElement(tag);
    if (attrs) {
      for (const k in attrs) {
        if (k === "class") node.className = attrs[k];
        else if (k === "html") node.innerHTML = attrs[k];
        else if (k === "text") node.textContent = attrs[k];
        else if (k.startsWith("on") && typeof attrs[k] === "function") {
          node.addEventListener(k.slice(2), attrs[k]);
        } else if (attrs[k] != null) node.setAttribute(k, attrs[k]);
      }
    }
    (children || []).forEach((c) => {
      if (c == null) return;
      node.appendChild(typeof c === "string" ? document.createTextNode(c) : c);
    });
    return node;
  }
  const clear = (n) => { while (n.firstChild) n.removeChild(n.firstChild); };
  function list(items) {
    return el("ul", {}, items.map((t) => el("li", { text: t })));
  }

  // State ------------------------------------------------------------------
  let stageIndex = 0;

  // Router -----------------------------------------------------------------
  const views = {
    home: renderHome,
    anatomy: renderAnatomy,
    quiz: renderQuiz,
    cheatsheet: renderCheatsheet,
    about: renderAbout,
  };

  function go(view) {
    [...nav.children].forEach((b) =>
      b.classList.toggle("active", b.dataset.view === view)
    );
    clear(main);
    (views[view] || renderHome)();
    main.scrollTop = 0;
    window.scrollTo(0, 0);
    // Update the URL hash for deep-linking. Wrapped because some older browsers
    // throw on history.replaceState from a file:// page; navigation still works
    // without it, so we just ignore any failure.
    try {
      if (location.hash !== "#" + view) history.replaceState(null, "", "#" + view);
    } catch (e) {
      try { location.hash = view; } catch (e2) { /* ignore — routing still works */ }
    }
  }

  nav.addEventListener("click", (e) => {
    const btn = e.target.closest("button[data-view]");
    if (btn) go(btn.dataset.view);
  });

  // ---------------------------------------------------------------- HOME
  function renderHome() {
    const hero = el("section", { class: "hero" }, [
      el("span", { class: "pill", text: "Defensive security education" }),
      el("h2", { text: "Learn how fake-login scams work — so they can't fool you." }),
      el("p", {
        text:
          "This trainer breaks down a credential-phishing attack step by step and " +
          "then drills you on spotting the signs. It's built for parents, families, " +
          "classrooms, and anyone who wants to stay safe online.",
      }),
      el("p", {
        text:
          "It is a teaching tool only. It never collects a password and never " +
          "connects to the internet.",
      }),
    ]);

    const tiles = el("div", { class: "tiles" }, [
      el("div", { class: "tile", onclick: () => go("anatomy") }, [
        el("div", { class: "t-ico", text: "🧩" }),
        el("h3", { text: "Attack anatomy" }),
        el("p", { text: "Walk through each stage of a fake-login attack — the lure, the look-alike page, the capture, the redirect — with the red flags and the defence for each." }),
      ]),
      el("div", { class: "tile", onclick: () => go("quiz") }, [
        el("div", { class: "t-ico", text: "🎯" }),
        el("h3", { text: "Spot the phish" }),
        el("p", { text: "A quick scored quiz: real vs. fake addresses, bait messages, and the habits that keep you safe. Explanations after every answer." }),
      ]),
      el("div", { class: "tile", onclick: () => go("cheatsheet") }, [
        el("div", { class: "t-ico", text: "📋" }),
        el("h3", { text: "Parent's 60-second guide" }),
        el("p", { text: "A printable Stop / Check / Protect cheat-sheet to share with family." }),
      ]),
      el("div", { class: "tile", onclick: () => go("about") }, [
        el("div", { class: "t-ico", text: "ℹ️" }),
        el("h3", { text: "About & ethics" }),
        el("p", { text: "Why this tool is safe by design, and what it deliberately does not do." }),
      ]),
    ]);

    main.appendChild(el("div", {}, [hero, tiles]));
  }

  // ------------------------------------------------------------- ANATOMY
  function renderAnatomy() {
    const data = window.ANATOMY;
    stageIndex = Math.max(0, Math.min(stageIndex, data.length - 1));

    main.appendChild(el("h1", { class: "page-title", text: "Anatomy of a fake-login attack" }));
    main.appendChild(el("p", { class: "page-sub", text: "Click through the stages. Each one shows what the attacker does, why it works on people, the red flags you can see, and how to shut it down." }));

    const stepper = el("div", { class: "stepper" },
      data.map((s, i) =>
        el("button", {
          class: "step-dot" + (i === stageIndex ? " active" : (i < stageIndex ? " done" : "")),
          text: (i + 1) + ". " + s.title,
          onclick: () => { stageIndex = i; go("anatomy"); },
        })
      )
    );
    main.appendChild(stepper);

    const s = data[stageIndex];
    const card = el("section", { class: "card" }, [
      el("div", { class: "row" }, [el("span", { class: "pill", text: s.phase })]),
      el("div", { class: "stage-head" }, [
        el("div", { class: "big-ico", text: s.icon }),
        el("h2", { text: s.title }),
      ]),
      el("p", { class: "stage-summary", text: s.summary }),

      block("what", "What happens", "tag-what", list(s.what)),
      el("div", { class: "block why" }, [
        el("h4", {}, [el("span", { class: "tag-why", text: "Why it works ▸" })]),
        el("div", { text: s.why }),
      ]),
      block("flags", "Red flags you can spot", "tag-flags", list(s.flags)),
      block("defense", "How to defend", "tag-defense", list(s.defense)),
    ]);

    if (s.demo) card.appendChild(buildDemo());
    main.appendChild(card);

    main.appendChild(el("div", { class: "nav-arrows" }, [
      el("button", {
        class: "btn ghost", text: "← Previous",
        disabled: stageIndex === 0 ? "disabled" : null,
        onclick: () => { if (stageIndex > 0) { stageIndex--; go("anatomy"); } },
      }),
      el("button", {
        class: "btn primary",
        text: stageIndex === data.length - 1 ? "Finish → Try the quiz" : "Next stage →",
        onclick: () => {
          if (stageIndex === data.length - 1) go("quiz");
          else { stageIndex++; go("anatomy"); }
        },
      }),
    ]));
  }

  function block(id, title, tagClass, body) {
    return el("div", { class: "block" }, [
      el("h4", {}, [el("span", { class: tagClass, text: title })]),
      body,
    ]);
  }

  // Inert, watermarked teaching mock-up of a fake login page.
  function buildDemo() {
    const reveal = el("div", { class: "reveal hidden" }, [
      el("h4", { text: "☝️ Freeze — this is the teaching moment." }),
      el("p", { text: "Nothing you typed was saved, sent, or read — this mock-up has no capture code at all. On a REAL fake page, that click would have handed your password to an attacker. Here's what would have warned you:" }),
      el("ul", {}, [
        el("li", { html: "The address isn't <b>facebook.com</b> — it's a look-alike (see the red part of the fake address bar above)." }),
        el("li", { text: "Your password manager would not have offered to autofill this page." }),
        el("li", { text: "You arrived here by clicking a link in an unexpected 'prize' message — the real tell." }),
        el("li", { text: "A passkey or security key would simply refuse to work on this domain." }),
      ]),
    ]);

    const inU = el("input", { type: "text", placeholder: "Email or phone number", autocomplete: "off" });
    const inP = el("input", { type: "password", placeholder: "Password", autocomplete: "off" });

    function trigger(e) {
      if (e) e.preventDefault();
      // Discard whatever was typed. We never read, keep, or transmit it.
      inU.value = "";
      inP.value = "";
      reveal.classList.remove("hidden");
      reveal.scrollIntoView({ behavior: "smooth", block: "center" });
    }

    return el("div", { class: "block" }, [
      el("h4", {}, [el("span", { class: "tag-what", text: "Inert demonstration (safe)" })]),
      el("div", { class: "demo-wrap" }, [
        el("div", { class: "demo-banner", text: "⚠ SIMULATION — NOT A REAL LOGIN · nothing is captured, stored, or sent · do not type a real password" }),
        el("div", { class: "demo-fb" }, [
          el("div", { class: "demo-watermark", text: "TRAINING SIMULATION" }),
          el("div", { class: "fakebar" }, [
            el("span", { text: "🔒" }),
            el("span", { class: "pad", text: "https://" }),
            el("span", { class: "host", text: "faceb00k-prizes-login.com" }),
            el("span", { class: "pad", text: "/login" }),
          ]),
          el("div", { class: "demo-logo", text: "facebook" }),
          el("form", { class: "demo-card", onsubmit: trigger }, [
            inU,
            inP,
            el("button", { type: "submit", class: "demo-login", text: "Log in" }),
            el("div", { class: "demo-note", text: "Try typing anything and pressing Log in — see what happens." }),
          ]),
        ]),
      ]),
      reveal,
    ]);
  }

  // ---------------------------------------------------------------- QUIZ
  let quizState = null;
  function freshQuiz() {
    quizState = { i: 0, score: 0, answered: false };
  }

  function renderQuiz() {
    const bank = window.QUIZ;
    if (!quizState) freshQuiz();
    if (quizState.i >= bank.length) return renderResult();

    const q = bank[quizState.i];

    main.appendChild(el("h1", { class: "page-title", text: "Spot the phish" }));
    main.appendChild(el("p", { class: "page-sub", text: "Pick the best answer. You'll see an explanation after each one." }));

    const bar = el("span");
    bar.style.width = Math.round((quizState.i / bank.length) * 100) + "%";
    main.appendChild(el("div", { class: "quiz-top" }, [
      el("div", { class: "progress" }, [bar]),
      el("div", { class: "q-count", text: `Question ${quizState.i + 1} of ${bank.length}` }),
      el("div", { class: "score-chip", text: `Score: ${quizState.score}` }),
    ]));

    const card = el("section", { class: "card" });
    card.appendChild(el("div", { class: "q-text", text: q.q }));

    const explain = el("div", { class: "explain hidden" }, [
      el("b", { text: "Why: " }), el("span", { text: q.explain }),
    ]);

    const optButtons = [];
    const opts = el("div", { class: "options" },
      q.options.map((text, idx) => {
        const markSym = String.fromCharCode(65 + idx); // A, B, C...
        const btn = el("button", {
          class: "option",
          onclick: () => choose(idx),
        }, [
          el("span", { class: "mark", text: markSym }),
          el("span", { text: text }),
        ]);
        optButtons.push(btn);
        return btn;
      })
    );
    card.appendChild(opts);
    card.appendChild(explain);

    const nextBtn = el("button", {
      class: "btn primary", text: "Next →", disabled: "disabled",
      onclick: () => { quizState.i++; quizState.answered = false; go("quiz"); },
    });
    card.appendChild(el("div", { class: "nav-arrows" }, [
      el("button", { class: "btn ghost", text: "Restart quiz", onclick: () => { freshQuiz(); go("quiz"); } }),
      nextBtn,
    ]));

    main.appendChild(card);

    function choose(idx) {
      if (quizState.answered) return;
      quizState.answered = true;
      const correct = q.answer;
      if (idx === correct) quizState.score++;
      optButtons.forEach((b, i) => {
        b.disabled = "disabled";
        if (i === correct) b.classList.add("correct");
        else if (i === idx) b.classList.add("wrong");
        else b.classList.add("dim");
        const mk = b.querySelector(".mark");
        if (i === correct) mk.textContent = "✓";
        else if (i === idx) mk.textContent = "✕";
      });
      explain.classList.remove("hidden");
      nextBtn.removeAttribute("disabled");
      nextBtn.textContent = quizState.i === bank.length - 1 ? "See results →" : "Next →";
    }
  }

  function renderResult() {
    const total = window.QUIZ.length;
    const score = quizState.score;
    const pct = Math.round((score / total) * 100);

    let verdict, tip;
    if (pct >= 90) { verdict = "Phish-spotting pro 🛡️"; tip = "Excellent. Share the parent's guide with someone who'd benefit."; }
    else if (pct >= 70) { verdict = "Solid instincts 👍"; tip = "Good eye. Revisit the attack anatomy for the few that slipped through."; }
    else if (pct >= 50) { verdict = "Getting there 🧠"; tip = "Worth another pass through the anatomy section — especially the address-bar and 2FA stages."; }
    else { verdict = "Let's build this up 🌱"; tip = "No worries — start with the attack anatomy walkthrough, then try again. These skills come fast."; }

    const ring = el("div", { class: "ring" }, [el("div", {}, [el("div", { class: "big", text: pct + "%" })])]);
    ring.style.setProperty("--pct", pct + "%");

    main.appendChild(el("h1", { class: "page-title", text: "Your results" }));
    main.appendChild(el("section", { class: "card result" }, [
      ring,
      el("h2", { text: verdict }),
      el("p", { class: "page-sub", text: `You got ${score} of ${total} correct.` }),
      el("p", { text: tip }),
      el("div", { class: "row", style: "justify-content:center;margin-top:14px" }, [
        el("button", { class: "btn primary", text: "Try again", onclick: () => { freshQuiz(); go("quiz"); } }),
        el("button", { class: "btn", text: "Review the anatomy", onclick: () => { stageIndex = 0; go("anatomy"); } }),
        el("button", { class: "btn ghost", text: "Parent's guide", onclick: () => go("cheatsheet") }),
      ]),
    ]));
  }

  // ----------------------------------------------------------- CHEATSHEET
  function renderCheatsheet() {
    const c = window.CHEATSHEET;
    main.appendChild(el("h1", { class: "page-title", text: c.title }));
    main.appendChild(el("p", { class: "page-sub", text: "Three moves that stop almost every fake-login scam. Print it, pin it to the fridge, share it." }));

    main.appendChild(el("section", { class: "card" }, [
      el("div", { class: "cheat-cols" }, [
        el("div", { class: "cheat-col stop" }, [el("h4", { text: "① STOP" }), list(c.stop)]),
        el("div", { class: "cheat-col check" }, [el("h4", { text: "② CHECK" }), list(c.check)]),
        el("div", { class: "cheat-col protect" }, [el("h4", { text: "③ PROTECT" }), list(c.protect)]),
      ]),
      el("div", { class: "callout", style: "margin-top:16px" }, [
        el("b", { text: "One rule to remember: " }),
        "Never log in from a link someone sent you. Open the real app, or type the address yourself.",
      ]),
      el("button", { class: "btn print-btn", text: "🖨️ Print this guide", onclick: () => window.print() }),
    ]));
  }

  // --------------------------------------------------------------- ABOUT
  function renderAbout() {
    main.appendChild(el("h1", { class: "page-title", text: "About & ethics" }));
    main.appendChild(el("p", { class: "page-sub", text: "A defensive education tool — and only that." }));

    main.appendChild(el("section", { class: "card" }, [
      el("h3", { text: "Safe by design" }),
      el("ul", {}, [
        el("li", { html: "<b>No capture.</b> There is no code anywhere in this app that stores, logs, or transmits a password. The one demo login discards input the instant you press the button." }),
        el("li", { html: "<b>No network.</b> It runs on your own machine (localhost) and makes no outbound connections. You can run it with your internet switched off." }),
        el("li", { html: "<b>No real brand assets.</b> The demo screen is a generic look-alike for teaching, clearly watermarked as a simulation." }),
      ]),
    ]));

    main.appendChild(el("section", { class: "card" }, [
      el("h3", { text: "What this tool deliberately will not do" }),
      el("p", { text: "It will not help build, host, or operate a working phishing page, clone a real site's live login, or collect anyone's credentials. Those cause real harm to real people. If you need authorised phishing-simulation exercises at work, use a sanctioned platform (e.g. GoPhish or your provider) with written management approval and informed participants." }),
    ]));

    main.appendChild(el("section", { class: "card" }, [
      el("h3", { text: "If you think you were phished" }),
      el("ol", {}, [
        el("li", { text: "Change the account's password from the official app — not from any link." }),
        el("li", { text: "Sign out of all sessions / devices in the account's security settings." }),
        el("li", { text: "Turn on a passkey or security key, and check your recovery email and phone." }),
        el("li", { text: "Change that password anywhere else you reused it." }),
        el("li", { text: "Warn your contacts, so the scam doesn't spread from your account." }),
      ]),
    ]));
  }

  // Boot -------------------------------------------------------------------
  const start = (location.hash || "#home").slice(1);
  go(views[start] ? start : "home");
})();
