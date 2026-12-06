/*
 * app.js — UI logic for the Phishing Awareness Trainer (EN / FR / AR).
 *
 * Pure vanilla JS, no dependencies, no network calls. Reads content from
 * content.js (window.CONTENT[lang] + window.UI[lang]) and renders views.
 *
 * The "demo login" is intentionally inert: its button handler discards input and
 * reveals a teaching panel. There is no storage, no fetch, no form submission.
 */
(function () {
  "use strict";

  const main = document.getElementById("main");
  const nav = document.getElementById("nav");
  const langbar = document.getElementById("langbar");

  // DOM helpers ------------------------------------------------------------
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
  function list(items) { return el("ul", {}, items.map((t) => el("li", { text: t }))); }

  // ---------------------------------------------------------------- i18n
  const LANGS = ["en", "fr", "ar"];
  let lang = "en";
  let currentView = "home";
  const U = () => window.UI[lang];

  function applyLangContent() {
    const C = window.CONTENT[lang];
    window.ANATOMY = C.ANATOMY;
    window.QUIZ = C.QUIZ;
    window.EXHIBITS = C.EXHIBITS;
    window.CHEATSHEET = C.CHEATSHEET;
  }

  function paintChrome() {
    const u = U();
    document.documentElement.lang = lang;
    document.documentElement.dir = u.dir;
    document.getElementById("brandTitle").textContent = u.brandTitle;
    document.getElementById("brandSub").textContent = u.brandSub;
    document.getElementById("safetyBadge").innerHTML = u.safety;
    const btns = nav.querySelectorAll("button[data-view]");
    btns.forEach((b) => {
      const lbl = b.querySelector(".lbl");
      if (lbl) lbl.textContent = u.nav[b.dataset.view] || b.dataset.view;
    });
    [...langbar.children].forEach((b) =>
      b.classList.toggle("active", b.dataset.lang === lang)
    );
  }

  function setLang(l) {
    if (!window.CONTENT[l]) return;
    lang = l;
    applyLangContent();
    paintChrome();
    // Reset quiz so option order/indices stay consistent with shown language.
    quizState = null;
    stageIndex = Math.min(stageIndex, (window.ANATOMY.length - 1));
    go(currentView);
  }

  function buildLangBar() {
    clear(langbar);
    LANGS.forEach((l) => {
      langbar.appendChild(el("button", {
        class: "langbtn" + (l === lang ? " active" : ""),
        "data-lang": l,
        text: window.UI[l].langName,
        onclick: () => setLang(l),
      }));
    });
  }

  // State ------------------------------------------------------------------
  let stageIndex = 0;

  // Router -----------------------------------------------------------------
  const views = {
    home: renderHome,
    anatomy: renderAnatomy,
    quiz: renderQuiz,
    examples: renderExamples,
    cheatsheet: renderCheatsheet,
    about: renderAbout,
  };

  function go(view) {
    currentView = views[view] ? view : "home";
    [...nav.children].forEach((b) =>
      b.classList.toggle("active", b.dataset.view === currentView)
    );
    clear(main);
    (views[currentView] || renderHome)();
    main.scrollTop = 0;
    window.scrollTo(0, 0);
    try {
      if (location.hash !== "#" + currentView) history.replaceState(null, "", "#" + currentView);
    } catch (e) {
      try { location.hash = currentView; } catch (e2) { /* ignore — routing still works */ }
    }
  }

  nav.addEventListener("click", (e) => {
    const btn = e.target.closest("button[data-view]");
    if (btn) go(btn.dataset.view);
  });

  // ---------------------------------------------------------------- HOME
  function renderHome() {
    const u = U();
    const hero = el("section", { class: "hero" }, [
      el("span", { class: "pill", text: u.heroPill }),
      el("h2", { text: u.heroTitle }),
      el("p", { text: u.heroP1 }),
      el("p", { text: u.heroP2 }),
    ]);

    const tile = (view, ico, title, desc) =>
      el("div", { class: "tile", onclick: () => go(view) }, [
        el("div", { class: "t-ico", text: ico }),
        el("h3", { text: title }),
        el("p", { text: desc }),
      ]);

    const tiles = el("div", { class: "tiles" }, [
      tile("anatomy", "🧩", u.nav.anatomy, u.tiles.anatomy),
      tile("quiz", "🎯", u.nav.quiz, u.tiles.quiz),
      tile("examples", "🖼️", u.nav.examples, u.tiles.examples),
      tile("cheatsheet", "📋", u.nav.cheatsheet, u.tiles.cheatsheet),
      tile("about", "ℹ️", u.nav.about, u.tiles.about),
    ]);

    main.appendChild(el("div", {}, [hero, tiles]));
  }

  // ------------------------------------------------------------- ANATOMY
  function renderAnatomy() {
    const u = U();
    const data = window.ANATOMY;
    stageIndex = Math.max(0, Math.min(stageIndex, data.length - 1));

    main.appendChild(el("h1", { class: "page-title", text: u.anatomyTitle }));
    main.appendChild(el("p", { class: "page-sub", text: u.anatomySub }));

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
      block(u.lblWhat, "tag-what", list(s.what)),
      el("div", { class: "block why" }, [
        el("h4", {}, [el("span", { class: "tag-why", text: u.lblWhy })]),
        el("div", { text: s.why }),
      ]),
      block(u.lblFlags, "tag-flags", list(s.flags)),
      block(u.lblDefense, "tag-defense", list(s.defense)),
    ]);

    if (s.demo) card.appendChild(buildDemo());
    main.appendChild(card);

    main.appendChild(el("div", { class: "nav-arrows" }, [
      el("button", {
        class: "btn ghost", text: u.prev,
        disabled: stageIndex === 0 ? "disabled" : null,
        onclick: () => { if (stageIndex > 0) { stageIndex--; go("anatomy"); } },
      }),
      el("button", {
        class: "btn primary",
        text: stageIndex === data.length - 1 ? u.finishQuiz : u.next,
        onclick: () => {
          if (stageIndex === data.length - 1) go("quiz");
          else { stageIndex++; go("anatomy"); }
        },
      }),
    ]));
  }

  function block(title, tagClass, body) {
    return el("div", { class: "block" }, [
      el("h4", {}, [el("span", { class: tagClass, text: title })]),
      body,
    ]);
  }

  // Inert, watermarked teaching mock-up of a fake login page.
  function buildDemo() {
    const u = U();
    const reveal = el("div", { class: "reveal hidden" }, [
      el("h4", { text: u.revealTitle }),
      el("p", { text: u.revealP }),
      el("ul", {}, u.revealItems.map((t) => el("li", { html: t }))),
    ]);

    const inU = el("input", { type: "text", placeholder: u.demoUser, autocomplete: "off" });
    const inP = el("input", { type: "password", placeholder: u.demoPass, autocomplete: "off" });

    function trigger(e) {
      if (e) e.preventDefault();
      inU.value = ""; // discard — never read, kept, or transmitted
      inP.value = "";
      reveal.classList.remove("hidden");
      reveal.scrollIntoView({ behavior: "smooth", block: "center" });
    }

    return el("div", { class: "block" }, [
      el("h4", {}, [el("span", { class: "tag-what", text: u.demoLabel })]),
      el("div", { class: "demo-wrap" }, [
        el("div", { class: "demo-banner", text: u.demoBanner }),
        el("div", { class: "demo-fb" }, [
          el("div", { class: "demo-watermark", text: u.demoWatermark }),
          el("div", { class: "fakebar", dir: "ltr" }, [
            el("span", { text: "🔒" }),
            el("span", { class: "pad", text: "https://" }),
            el("span", { class: "host", text: "faceb00k-prizes-login.com" }),
            el("span", { class: "pad", text: "/login" }),
          ]),
          el("div", { class: "demo-logo", text: "facebook" }),
          el("form", { class: "demo-card", onsubmit: trigger }, [
            inU, inP,
            el("button", { type: "submit", class: "demo-login", text: u.demoLogin }),
            el("div", { class: "demo-note", text: u.demoNote }),
          ]),
        ]),
      ]),
      reveal,
    ]);
  }

  // ---------------------------------------------------------------- QUIZ
  let quizState = null;
  function freshQuiz() { quizState = { i: 0, score: 0, answered: false }; }

  function renderQuiz() {
    const u = U();
    const bank = window.QUIZ;
    if (!quizState) freshQuiz();
    if (quizState.i >= bank.length) return renderResult();

    const q = bank[quizState.i];

    main.appendChild(el("h1", { class: "page-title", text: u.quizTitle }));
    main.appendChild(el("p", { class: "page-sub", text: u.quizSub }));

    const bar = el("span");
    bar.style.width = Math.round((quizState.i / bank.length) * 100) + "%";
    main.appendChild(el("div", { class: "quiz-top" }, [
      el("div", { class: "progress" }, [bar]),
      el("div", { class: "q-count", text: u.qOf(quizState.i + 1, bank.length) }),
      el("div", { class: "score-chip", text: `${u.scoreLbl} ${quizState.score}` }),
    ]));

    const card = el("section", { class: "card" });
    card.appendChild(el("div", { class: "q-text", text: q.q }));

    const explain = el("div", { class: "explain hidden" }, [
      el("b", { text: u.why }), el("span", { text: q.explain }),
    ]);

    const optButtons = [];
    const opts = el("div", { class: "options" },
      q.options.map((text, idx) => {
        const markSym = String.fromCharCode(65 + idx);
        const btn = el("button", { class: "option", onclick: () => choose(idx) }, [
          el("span", { class: "mark", text: markSym }),
          el("span", { text: text, dir: "auto" }),
        ]);
        optButtons.push(btn);
        return btn;
      })
    );
    card.appendChild(opts);
    card.appendChild(explain);

    const nextBtn = el("button", {
      class: "btn primary", text: u.nextQ, disabled: "disabled",
      onclick: () => { quizState.i++; quizState.answered = false; go("quiz"); },
    });
    card.appendChild(el("div", { class: "nav-arrows" }, [
      el("button", { class: "btn ghost", text: u.restart, onclick: () => { freshQuiz(); go("quiz"); } }),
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
      nextBtn.textContent = quizState.i === bank.length - 1 ? u.seeResults : u.nextQ;
    }
  }

  function renderResult() {
    const u = U();
    const total = window.QUIZ.length;
    const score = quizState.score;
    const pct = Math.round((score / total) * 100);

    const vd = u.verdicts.find((x) => pct >= x.min) || u.verdicts[u.verdicts.length - 1];

    const ring = el("div", { class: "ring" }, [el("div", {}, [el("div", { class: "big", text: pct + "%" })])]);
    ring.style.setProperty("--pct", pct + "%");

    main.appendChild(el("h1", { class: "page-title", text: u.resultsTitle }));
    main.appendChild(el("section", { class: "card result" }, [
      ring,
      el("h2", { text: vd.v }),
      el("p", { class: "page-sub", text: u.gotN(score, total) }),
      el("p", { text: vd.tip }),
      el("div", { class: "row", style: "justify-content:center;margin-top:14px" }, [
        el("button", { class: "btn primary", text: u.tryAgain, onclick: () => { freshQuiz(); go("quiz"); } }),
        el("button", { class: "btn", text: u.reviewAnatomy, onclick: () => { stageIndex = 0; go("anatomy"); } }),
        el("button", { class: "btn ghost", text: u.parentGuide, onclick: () => go("cheatsheet") }),
      ]),
    ]));
  }

  // ------------------------------------------------------------ EXAMPLES
  function renderExamples() {
    const u = U();
    const data = window.EXHIBITS || [];
    main.appendChild(el("h1", { class: "page-title", text: u.examplesTitle }));
    main.appendChild(el("p", { class: "page-sub", text: u.examplesSub }));

    data.forEach((ex) => {
      const card = el("section", { class: "card exhibit" });
      card.appendChild(el("div", { class: "row", style: "gap:8px;align-items:center;flex-wrap:wrap" }, [
        el("span", { class: "verdict " + (ex.verdict === "phish" ? "bad" : "good"),
          text: ex.verdict === "phish" ? u.phishBadge : u.legitBadge }),
        el("h2", { style: "margin:0", text: ex.title }),
      ]));
      if (ex.subtitle) card.appendChild(el("p", { class: "stage-summary", text: ex.subtitle }));

      card.appendChild(renderExhibitBody(ex));

      if (ex.clues && ex.clues.length) {
        card.appendChild(el("div", { class: "block" }, [
          el("h4", {}, [el("span", { class: "tag-flags", text: u.cluesTitle })]),
          el("ul", { class: "clue-list" }, ex.clues.map((c) =>
            el("li", {}, [
              el("code", { class: "clue-on", text: c.on, dir: "auto" }),
              el("span", { text: " — " + c.note }),
            ])
          )),
        ]));
      }
      card.appendChild(el("div", { class: "callout lesson" }, [
        el("b", { text: u.takeaway }), el("span", { text: ex.lesson }),
      ]));
      main.appendChild(card);
    });

    main.appendChild(el("div", { class: "nav-arrows" }, [
      el("button", { class: "btn ghost", text: u.backAnatomy, onclick: () => { stageIndex = 0; go("anatomy"); } }),
      el("button", { class: "btn primary", text: u.testYourself, onclick: () => go("quiz") }),
    ]));
  }

  function renderExhibitBody(ex) {
    if (ex.kind === "sms") {
      return el("div", { class: "exhibit-stage" }, [
        el("div", { class: "phone" }, [
          el("div", { class: "phone-top" }, [
            el("span", { class: "sms-from", text: ex.sender, dir: "ltr" }),
            el("span", { class: "sms-time", text: ex.time }),
          ]),
          el("div", { class: "sms-bubble", text: ex.body, dir: "auto" }),
          el("div", { class: "sms-hint", text: ex.smsHint }),
        ]),
      ]);
    }
    if (ex.kind === "email") {
      return el("div", { class: "exhibit-stage" }, [
        el("div", { class: "email" }, [
          el("div", { class: "email-subject", text: ex.subject, dir: "auto" }),
          el("div", { class: "email-meta" }, [
            el("div", {}, [
              el("span", { class: "from-name", text: ex.fromName }),
              el("span", { class: "from-addr", text: " <" + ex.fromAddr + ">", dir: "ltr" }),
            ]),
            el("div", { class: "to-line", text: ex.toLabel + " " + ex.to, dir: "auto" }),
          ]),
          el("div", { class: "email-body" }, (ex.bodyLines || []).map((t) => el("p", { text: t, dir: "auto" }))),
          el("div", { class: "email-btn-row" }, [el("span", { class: "email-btn", text: ex.button })]),
          el("div", { class: "link-hint", dir: "ltr" }, [
            el("span", { text: ex.linkLabel + " " }),
            el("span", { text: ex.linkHint }),
          ]),
        ]),
      ]);
    }
    if (ex.kind === "url") {
      return el("div", { class: "exhibit-stage" }, [
        el("div", { class: "url-bar", dir: "ltr" },
          ex.parts.map((p) => el("span", { class: "url-part url-" + p.role, text: p.t }))
        ),
        el("div", { class: "url-legend" }, ex.parts.map((p) =>
          el("div", { class: "url-leg-row" }, [
            el("span", { class: "url-chip url-" + p.role, text: p.t, dir: "ltr" }),
            el("span", { text: p.note }),
          ])
        )),
      ]);
    }
    if (ex.kind === "push") {
      return el("div", { class: "exhibit-stage" }, [
        el("div", { class: "push" }, [
          el("div", { class: "push-badge", text: ex.repeats }),
          el("div", { class: "push-app", text: "🔐 " + ex.app }),
          el("div", { class: "push-lines" }, (ex.promptLines || []).map((t, i) =>
            el("div", { class: i === 0 ? "push-title" : "push-sub", text: t, dir: "auto" })
          )),
          el("div", { class: "push-actions" }, [
            el("span", { class: "push-deny", text: ex.deny }),
            el("span", { class: "push-approve", text: ex.approve }),
          ]),
        ]),
      ]);
    }
    return el("div", {});
  }

  // ----------------------------------------------------------- CHEATSHEET
  function renderCheatsheet() {
    const u = U();
    const c = window.CHEATSHEET;
    main.appendChild(el("h1", { class: "page-title", text: c.title }));
    main.appendChild(el("p", { class: "page-sub", text: u.cheatSub }));

    main.appendChild(el("section", { class: "card" }, [
      el("div", { class: "cheat-cols" }, [
        el("div", { class: "cheat-col stop" }, [el("h4", { text: u.cheatStop }), list(c.stop)]),
        el("div", { class: "cheat-col check" }, [el("h4", { text: u.cheatCheck }), list(c.check)]),
        el("div", { class: "cheat-col protect" }, [el("h4", { text: u.cheatProtect }), list(c.protect)]),
      ]),
      el("div", { class: "callout", style: "margin-top:16px" }, [
        el("b", { text: u.cheatRule }), u.cheatRuleBody,
      ]),
      el("button", { class: "btn print-btn", text: u.printBtn, onclick: () => window.print() }),
    ]));
  }

  // --------------------------------------------------------------- ABOUT
  function renderAbout() {
    const u = U();
    main.appendChild(el("h1", { class: "page-title", text: u.aboutTitle }));
    main.appendChild(el("p", { class: "page-sub", text: u.aboutSub }));

    main.appendChild(el("section", { class: "card" }, [
      el("h3", { text: u.aboutSafeTitle }),
      el("ul", {}, u.aboutSafe.map((t) => el("li", { html: t }))),
    ]));

    main.appendChild(el("section", { class: "card" }, [
      el("h3", { text: u.aboutNotTitle }),
      el("p", { text: u.aboutNot }),
    ]));

    main.appendChild(el("section", { class: "card" }, [
      el("h3", { text: u.aboutIfTitle }),
      el("ol", {}, u.aboutIf.map((t) => el("li", { text: t }))),
    ]));
  }

  // Boot -------------------------------------------------------------------
  // Pick a sensible default from the browser, falling back to English.
  const navLang = (navigator.language || "en").slice(0, 2).toLowerCase();
  if (window.CONTENT[navLang]) lang = navLang;

  applyLangContent();
  buildLangBar();
  paintChrome();

  const start = (location.hash || "#home").slice(1);
  go(views[start] ? start : "home");
})();
