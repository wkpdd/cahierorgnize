/*
 * content.js — all educational text for the trainer, kept separate from UI logic.
 *
 * Nothing here captures input. The "anatomy" section describes attacker behaviour
 * so learners can recognise and defend against it; it is intentionally conceptual
 * and contains no working attack code.
 */

/* ------------------------------------------------------------------ *
 * MODULE 1 — Phishing Anatomy Explainer
 * Each stage: what happens, why it works on people, the red flags a
 * target can see, and the defence that stops it.
 * ------------------------------------------------------------------ */
window.ANATOMY = [
  {
    id: "recon",
    phase: "Stage 1",
    title: "Target selection & recon",
    icon: "🎯",
    summary:
      "The attacker picks who to hit and gathers public details to make the lure believable.",
    what: [
      "Chooses a group that is busy, trusting, and valuable — e.g. parents, who manage family accounts and are reachable through school groups and community chats.",
      "Scrapes public info: names, a school's name, a child's team, recent events, profile photos — anything that makes a message feel personally addressed.",
      "Buys or reuses a list of phone numbers / emails, often leaked in an unrelated breach.",
    ],
    why:
      "A message that knows your name, your kid's school, or a recent event feels legitimate. Personalisation lowers suspicion before the real ask even arrives.",
    flags: [
      "A 'prize' or 'alert' that arrives out of nowhere but somehow knows a personal detail.",
      "Contact on a channel the real organisation never uses to reach you.",
    ],
    defense: [
      "Lock down social profiles; limit what's public (friends-only, hide contact info).",
      "Assume details about you are find-able — treat 'they know my name' as zero proof of legitimacy.",
    ],
  },
  {
    id: "lure",
    phase: "Stage 2",
    title: "The lure (the bait message)",
    icon: "✉️",
    summary:
      "A message — SMS, email, DM, or WhatsApp — dangles a reward or a threat and pushes you to click fast.",
    what: [
      "Common hooks: 'You've won a gift card', 'Your account will be disabled', 'Someone logged into your Facebook', 'Claim your child's school prize'.",
      "Sender is spoofed or look-alike: a display name of 'Facebook Security' over a random address, or a number that isn't the real service.",
      "A short link (bit.ly, or a look-alike domain) hides where the click really goes.",
    ],
    why:
      "Two levers do the work: urgency ('act in 24 hours') shuts down careful thinking, and emotion (a prize, or fear for an account) makes you want it to be true.",
    flags: [
      "Urgency + reward/threat in the same message.",
      "Greeting is generic ('Dear user') or oddly over-personalised.",
      "Link text and real destination differ — hover (desktop) or long-press (mobile) to preview.",
      "Small grammar/spacing errors, or a brand logo that's slightly off.",
    ],
    defense: [
      "Never click links in unexpected prize/alert messages. Go to the site yourself by typing the address or using your own bookmark/app.",
      "Verify through a second channel: call the known number, open the official app.",
      "Report & delete. Forward suspicious SMS to your carrier's spam number; report phishing email in your mail app.",
    ],
  },
  {
    id: "domain",
    phase: "Stage 3",
    title: "The look-alike address",
    icon: "🔗",
    summary:
      "The link leads to a web address that is close to the real one but not the real one.",
    what: [
      "Tricks include extra words (facebook-security-login.com), swapped characters (faceb00k.com), and look-alike letters from other alphabets (homoglyphs).",
      "The real brand name is often pushed into a subdomain or path: facebook.com.verify-login.ru — the actual site is verify-login.ru.",
      "A padlock (HTTPS) may still show — it only means the connection is encrypted, not that the site is honest.",
    ],
    why:
      "People read the familiar word ('facebook') and stop. We skim addresses; attackers rely on that skim.",
    flags: [
      "The registrable domain (the part right before .com/.net, plus that ending) is NOT the brand you expect.",
      "Extra hyphens, numbers-as-letters, or an unusual country ending.",
      "The real login domain for Facebook is facebook.com — not any variation of it.",
    ],
    defense: [
      "Read the address right-to-left: find the .com (or .org, etc.), and the word immediately before it is the true owner.",
      "Use a password manager — it will refuse to autofill on a look-alike domain, which is a loud warning.",
      "On mobile, tap the address bar to see the full URL; don't trust the truncated version.",
    ],
  },
  {
    id: "page",
    phase: "Stage 4",
    title: "The fake login page",
    icon: "🪪",
    summary:
      "A pixel-for-pixel copy of the real login screen, built to make you type your username and password.",
    what: [
      "Attackers copy the real page's look (often by saving its public HTML/CSS) so it is visually identical.",
      "What they CAN'T copy is the real web address, a valid certificate for that real address, or your password manager's trust in it.",
      "The page's only job is to receive what you type — the next stage explains where it goes.",
    ],
    why:
      "Visual trust is powerful: if it looks exactly right, we assume it is right, especially under the urgency planted earlier.",
    flags: [
      "The address bar is the ground truth — the page's looks are not. Check it every time before typing a password.",
      "Your password manager doesn't offer to fill in the saved login.",
      "Odd behaviour: it 'accepts' any password, or asks for extra info the real site never would (full card number, PIN, 2FA seed).",
    ],
    defense: [
      "Make checking the address bar a habit before any password.",
      "Turn on a passkey or phishing-resistant 2FA (security key / passkeys) — these are bound to the real domain and simply won't work on a fake one.",
      "If in doubt, close the tab and reach the service through its app or your own bookmark.",
    ],
    demo: true, // UI renders the inert, watermarked teaching mock-up here.
  },
  {
    id: "capture",
    phase: "Stage 5",
    title: "Credential capture (conceptual)",
    icon: "📥",
    summary:
      "Whatever you type on the fake page is sent to the attacker instead of to the real service.",
    what: [
      "Conceptually, the fake page hands the typed text to a server the attacker controls, which records it.",
      "More advanced kits relay your input to the real site live and even forward a one-time 2FA code you enter — this is why SMS codes alone aren't enough.",
      "We describe this only so you understand the risk. This trainer implements none of it and captures nothing.",
    ],
    why:
      "By the time text is submitted, the victim believes they are simply logging in. There is no visible 'theft' moment — that's what makes it effective.",
    flags: [
      "You can't see capture happen — which is exactly why you must stop earlier, at the link or the address bar.",
      "Being asked to re-enter a password 'because it didn't work' (a sign your first entry was harvested).",
    ],
    defense: [
      "Phishing-resistant 2FA (passkeys / hardware security keys) defeats even live-relay kits, because the credential is cryptographically tied to the real domain.",
      "Never type a password you reached by clicking a message link.",
      "Use unique passwords per site (a manager does this) so one capture can't unlock others.",
    ],
  },
  {
    id: "redirect",
    phase: "Stage 6",
    title: "The redirect (covering tracks)",
    icon: "↪️",
    summary:
      "After capture, the fake page bounces you to the real website so nothing seems wrong.",
    what: [
      "You're sent to the genuine site — often its normal login or home page.",
      "Frequently you now appear 'logged out', so you log in again on the REAL site and it works — reinforcing the belief that nothing bad happened.",
      "The attacker already has what they typed; the smooth hand-off buys them time before you suspect anything.",
    ],
    why:
      "A seamless ending removes the moment of doubt. 'It just logged me in, so it must have been fine' is the exact feeling the redirect manufactures.",
    flags: [
      "You suddenly have to log in 'again' right after clicking a message link.",
      "A brief flash to an odd address before the real site loads.",
    ],
    defense: [
      "Treat 'had to log in twice after a link' as a reason to change your password immediately from the real app.",
      "Check your account's active-sessions / login-alerts page after anything suspicious.",
    ],
  },
  {
    id: "takeover",
    phase: "Stage 7",
    title: "Account takeover & spread",
    icon: "🔥",
    summary:
      "With working credentials, the attacker logs in and uses the account — often to attack the victim's own contacts.",
    what: [
      "They may change the password/recovery details to lock the owner out, read private messages, or scam the victim's friends and family from a trusted account.",
      "A parent's account becomes a springboard: the same prize message now goes to their contacts, from someone those people trust.",
      "Stolen logins reused on other sites (email, banking) open far bigger doors — the real reason to never reuse passwords.",
    ],
    why:
      "A message from a real, known account spreads faster and fools more people than any stranger could — the attack compounds.",
    flags: [
      "Friends mention odd messages 'from you'.",
      "Login alerts from unfamiliar devices/locations; settings or recovery email changed without you.",
    ],
    defense: [
      "If you suspect compromise: change the password from the real app, sign out all sessions, check recovery email/phone, enable passkeys/2FA.",
      "Warn your contacts so the spread stops with you.",
      "Never reuse the compromised password anywhere else — change it everywhere it was reused.",
    ],
  },
];

/* ------------------------------------------------------------------ *
 * MODULE 2 — Spot the Phish quiz bank
 * type: "choice"  -> options[], answer index, explain
 * ------------------------------------------------------------------ */
window.QUIZ = [
  {
    q: "Which address is the REAL Facebook login page?",
    options: [
      "https://facebook.com/login",
      "https://facebook.com.secure-login.ru/",
      "https://faceb00k-login.com/",
      "https://login-facebook-security.com/",
    ],
    answer: 0,
    explain:
      "Read right-to-left to find the real owner: the word just before the ending (.com) is the owner. Only the first has 'facebook' as that owner. In #2 the owner is 'secure-login.ru'; #3 uses zeros for o's; #4 is a different domain entirely.",
  },
  {
    q: "A text says: 'CONGRATS! Your child's school selected you for a 500 gift card. Claim in 2 hours: bit.ly/xz9q'. What's the biggest red flag?",
    options: [
      "It mentions a gift card",
      "Reward + tight deadline + a shortened link you can't verify",
      "It was sent by SMS",
      "It uses capital letters",
    ],
    answer: 1,
    explain:
      "The combination is the tell: an unexpected reward, artificial urgency ('2 hours'), and a hidden destination (shortened link). Any one is a caution; all three together is a classic lure. Go to the school's known contact directly instead of clicking.",
  },
  {
    q: "You're on a login page. The design looks perfect. What is the single most reliable thing to check before typing your password?",
    options: [
      "That there's a padlock icon",
      "That the logo looks correct",
      "The actual web address in the address bar",
      "That the page loaded quickly",
    ],
    answer: 2,
    explain:
      "Looks can be copied pixel-for-pixel; a padlock only means the connection is encrypted, not that the site is honest. The address bar — the true domain — is the ground truth a fake page cannot fake.",
  },
  {
    q: "Your password manager normally fills your Facebook login automatically, but on this page it won't offer to. What does that most likely mean?",
    options: [
      "The password manager is broken",
      "You should type the password manually",
      "The page's domain doesn't match the real one — likely a fake",
      "Facebook changed its login",
    ],
    answer: 2,
    explain:
      "A password manager ties each saved login to the exact real domain. If it won't autofill, the domain is different — a strong signal you're on a look-alike. Treat the silence as a warning, not an inconvenience.",
  },
  {
    q: "Which login protection would still keep you safe even on a convincing fake page that relays your 2FA code in real time?",
    options: [
      "An SMS one-time code",
      "A passkey or hardware security key",
      "A longer password",
      "A secret security question",
    ],
    answer: 1,
    explain:
      "Passkeys and hardware security keys are bound to the real website's domain, so they simply won't authenticate to a fake one — defeating even live-relay attacks. SMS codes, passwords, and security answers can all be typed into a fake page and forwarded.",
  },
  {
    q: "An email from 'Facebook Security' <alerts@fb-secure-team.com> says your account will be deleted unless you confirm your password via the button. Best response?",
    options: [
      "Click the button and confirm quickly to save the account",
      "Reply asking if it's real",
      "Ignore the button; open the Facebook app yourself and check for any real alerts",
      "Forward it to all your friends as a warning",
    ],
    answer: 2,
    explain:
      "Never act through the message's own button. Reach the service independently — open the official app or type the address yourself. The sender domain (fb-secure-team.com) isn't Facebook, and real services don't ask you to 'confirm your password' by email.",
  },
  {
    q: "Right after clicking a 'prize' link and logging in, you're bounced to the normal Facebook site and asked to log in AGAIN, which works fine. What should you suspect?",
    options: [
      "Nothing — it logged in, so it's fine",
      "Facebook was just slow",
      "The first page may have been fake and captured your password",
      "Your internet dropped",
    ],
    answer: 2,
    explain:
      "A redirect that makes you 'log in again' on the real site is a known cover-up move: the first (fake) page already captured your password. Change your password from the real app and sign out all sessions immediately.",
  },
  {
    q: "Which habit most reduces the damage if ONE of your passwords is ever phished?",
    options: [
      "Changing your password every week",
      "Using a unique password for every site (e.g. via a password manager)",
      "Using a very long password everywhere",
      "Never writing passwords down",
    ],
    answer: 1,
    explain:
      "Unique-per-site passwords mean a single stolen login can't be reused to open your other accounts (email, bank). A password manager makes this practical. Reuse is what turns one phish into a cascade.",
  },
  {
    q: "On your phone, a link shows 'facebook.com' as the link text. How do you see where it REALLY goes before tapping?",
    options: [
      "Tap it quickly and watch",
      "Long-press the link to preview the actual URL",
      "Trust the visible text",
      "Screenshot it",
    ],
    answer: 1,
    explain:
      "Link TEXT can say anything; it's not the destination. Long-press (iOS/Android) to preview the real URL without opening it. On desktop, hover to see it in the status bar.",
  },
  {
    q: "A relative's Facebook messages you a 'funny video' link that then asks you to 'log in to continue watching.' What's the safest read?",
    options: [
      "It's from family, so it's safe to log in",
      "Their account may be compromised; don't log in via that link",
      "Log in but with a fake password first",
      "Share it onward to check if others see it too",
    ],
    answer: 1,
    explain:
      "A trusted account can be the attacker. Legitimate videos don't make you re-enter your Facebook password. Don't log in through the link; message your relative another way to warn them their account may be hijacked.",
  },
];

/* Short, printable cheat-sheet aimed at parents / less-technical users. */
window.CHEATSHEET = {
  title: "The 60-second parent's guide",
  stop: [
    "Didn't ask for it? Prize or scary warning out of the blue → slow down.",
    "Urgency is a weapon. 'Act now / 24 hours' is designed to stop you thinking.",
    "Never log in from a link. Open the real app or type the address yourself.",
  ],
  check: [
    "Read the web address: the word right before .com is the true owner.",
    "A padlock ≠ safe. It only means 'encrypted', not 'honest'.",
    "Password manager won't autofill? That's a warning the site is fake.",
  ],
  protect: [
    "Turn on passkeys / a security key — they can't be phished.",
    "Use a different password for every site.",
    "If you slipped: change the password in the real app, sign out all devices, tell your contacts.",
  ],
};
