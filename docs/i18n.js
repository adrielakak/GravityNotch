(() => {
  const GH = "https://github.com/TheBoredTeam/boring.notch";

  const EN = {
    "meta.title": "GravityNotch, the Dynamic Island for your Mac",
    "meta.desc": "GravityNotch turns your MacBook notch into a control center: music, lyrics on the lock screen, system HUD, text capture and AI agent tracking. Free and open source.",
    "nav.home": "GravityNotch, home",
    "nav.tagline": "The control center in your notch",
    "nav.open": "Open navigation",
    "nav.main": "Main navigation",
    "nav.cta": "Download",
    "sec.demo": "In action",
    "sec.features": "Features",
    "sec.install": "Install",
    "hero.video": "Demo: music, volume, brightness and AI agent activity appear in the notch",
    "hero.eyebrow": '<span class="dot"></span> Free and open source',
    "hero.title": '<span class="soft">The Dynamic Island</span> your Mac was missing',
    "hero.lede": "Music, live lyrics, system HUD, text capture, AI agent tracking and a customizable Notch Live Studio. Everything lives in the notch, nothing clutters the Dock.",
    "hero.fine": "macOS 14 Sonoma or later · Apple Silicon and Intel",
    "cta.download": "Download for macOS",
    "cta.code": "View the code",
    "demo.title": 'One notch, <span class="soft">all your tools</span>',
    "demo.sub": "Each tool shows up at the right moment, then tucks back into the notch. Filmed as is on a MacBook.",
    "demo.carousel": "carousel",
    "demo.choose": "Choose a slide",
    "demo.prev": "Previous",
    "demo.next": "Next",
    "slide.1": "<b>Lock screen.</b> Artwork (animated with Apple Music only), controls and synced lyrics, even while your Mac is locked, as a card or full screen.",
    "slide.2": "<b>Closed-notch synced lyrics.</b> Smooth word-by-word glide right under the camera, retracting cleanly back into the notch as soon as playback stops.",
    "slide.3": "<b>Music, lyrics &amp; Calendar.</b> Hover over the notch: player, live lyrics, custom header buttons and today's events.",
    "slide.4": "<b>System HUD.</b> Volume and brightness show up in the notch, without the macOS bubbles.",
    "slide.5": "<b>Text capture.</b> Select an area of the screen and the text is already in your clipboard.",
    "slide.6": "<b>AI agents.</b> Claude Code and Antigravity tracked live: step, context, tools, edited file and in-notch approvals.",
    "feat.title": 'And this is <span class="soft">just the beginning</span>',
    "feat.sub": "Native, written in Swift and SwiftUI. Four core pillars in the notch, plus every thoughtful detail around them.",
    "bento.1.k": "Music",
    "bento.1.t": "Lock screen, lyrics &amp; Playing Next",
    "bento.1.d": "Your Apple Music, Spotify or YouTube Music player right in the notch and on the lock screen.",
    "bento.1.p1": "Full-screen or card lock screen player with animated artwork",
    "bento.1.p2": "Word-by-word synced lyrics in both closed and open notch (LRCLIB or Apple Music)",
    "bento.1.p3": "6-bar real-time spectrogram, AutoMix and Playing Next queue",
    "bento.1.alt": "GravityNotch full-screen lock screen player with synced lyrics",
    "bento.2.k": "AI Agents",
    "bento.2.t": "Claude Code, Codex &amp; Antigravity live",
    "bento.2.d": "Keep an eye on your local coding agents without leaving your active window.",
    "bento.2.p1": "Active step with live timer, frozen durations and Allow/Deny approvals inside the notch",
    "bento.2.p2": "Subtle brand dot on the spectrogram while playing, green checkmark when done",
    "bento.2.p3": "Context window, per-file diff bars and one-click open in your IDE",
    "bento.2.alt": "Live AI agent tracking inside the GravityNotch notch",
    "bento.3.k": "System &amp; Audio",
    "bento.3.t": "System HUDs, AirPods &amp; notifications",
    "bento.3.d": "Replaces floating macOS bubbles with native feedback anchored in the notch.",
    "bento.3.p1": "Volume, brightness, keyboard backlight and Caps Lock (macOS 14 to 27)",
    "bento.3.p2": "AirPods Live Activity with battery ring on hover",
    "bento.3.p3": "One-click audio output switch, Focus and Universal Clipboard alerts",
    "bento.3.alt": "Volume and brightness HUDs inside the GravityNotch notch",
    "bento.4.k": "Productivity",
    "bento.4.t": "Shelf, Clips &amp; screen OCR",
    "bento.4.d": "A quick staging shelf and everyday utilities floating above every window.",
    "bento.4.p1": "Drop files into the Shelf to ZIP, convert to PNG or remove backgrounds",
    "bento.4.p2": "Near-instant screen OCR powered by Apple Vision (100% local)",
    "bento.4.p3": "Searchable Clips clipboard history with pinned items",
    "bento.4.alt": "Screen OCR text capture and productivity tools in GravityNotch",
    "extras.title": "Plus the thoughtful details",
    "extras.docs": "Read the full docs",
    "extra.1.t": "6-bar live spectrogram",
    "extra.1.d": "Apple-style Canvas visualizer following your Mac's real audio live and staying flat during silence.",
    "extra.2.t": "Timer &amp; Duo Glance",
    "extra.2.d": "Sliding ruler in the notch, countdown paired side by side with Music or an AI agent.",
    "extra.3.t": "Caffeine",
    "extra.3.d": "Keep your Mac awake from 5 min to 8 h or indefinitely right from the header.",
    "extra.4.t": "Calendar &amp; Reminders",
    "extra.4.d": "Your upcoming events in Home, right next to what's playing or your Playing Next queue.",
    "extra.5.t": "Audio output &amp; Caps Lock",
    "extra.5.d": "Switch audio outputs in one click and keep a subtle indicator when Caps Lock is on.",
    "extra.6.t": "Notch Live Studio",
    "extra.6.d": "Interactive 1:1 preview in Settings: drag tabs, header tools and buttons, and customize themes, rims and header button colors.",
    "trust.kicker": "Built to last",
    "trust.title": "Free, open source and 100% local.",
    "trust.sub": "No paid license, no account to create, no hidden cloud server. Every macOS permission stays strictly on your machine.",
    "trust.link": "Read privacy details",
    "trust.1.t": "$0 forever · GPL-3.0",
    "trust.1.d": "No subscription, no per-Mac license, and auditable source code anytime on GitHub.",
    "trust.2.t": "Zero accounts, zero telemetry",
    "trust.2.d": "Your Shelf, clipboard history, calendar, OCR captures and AI agents never leave your Mac.",
    "trust.3.t": "With or without a notch",
    "trust.3.d": "Native Swift &amp; SwiftUI for MacBook, iMac, Mac mini and external displays, Apple Silicon and Intel.",
    "inst.title": 'Installed <span class="soft">in a minute</span>',
    "inst.sub": "The app isn't signed with a paid Apple certificate, so macOS blocks the first launch. Here is how to allow it.",
    "step.1.t": "Install and try opening",
    "step.1.d": "Open <code>GravityNotch.dmg</code>, drag the app to <b>Applications</b>, launch it once and dismiss the warning.",
    "step.2.t": "Allow in System Settings",
    "step.2.d": "Open <b>System Settings</b> → <b>Privacy &amp; Security</b>, scroll <b>all the way down</b> and click <b>Open Anyway</b>.",
    "step.3.t": "Allow Accessibility",
    "step.3.d": "Follow the startup guide to enable Accessibility (required for the volume and brightness HUDs). On macOS 27, it is called \"Device Control and Data Access\".",
    "inst.brew": "# Or with Homebrew: launch the app once, then steps 2 and 3",
    "inst.comment": "# If the \"Open Anyway\" button doesn't appear",
    "inst.copy": "Copy",
    "faq.title": 'Frequently asked <span class="soft">questions</span>',
    "faq.1.q": "Is GravityNotch really free?",
    "faq.1.a": "Yes. The code is released under the GNU GPL v3.0 license: you can use, read, modify and redistribute it under the terms of the license.",
    "faq.2.q": "Do I need a MacBook with a notch?",
    "faq.2.a": "No. On a display without a notch, GravityNotch shows a virtual island at the top of the screen.",
    "faq.3.q": "Which macOS versions are supported?",
    "faq.3.a": "macOS 14 Sonoma, macOS 15 Sequoia, macOS 26 Tahoe and macOS 27 Golden Gate, on both Apple Silicon and Intel.",
    "faq.4.q": "Why does the app ask for Accessibility?",
    "faq.4.a": "To intercept the volume, brightness and keyboard backlight keys and show their HUD in the notch instead of the macOS bubbles. On macOS 27, Apple renamed this permission \"Device Control and Data Access\", in System Settings &gt; Privacy &amp; Security.",
    "faq.5.q": "How is it related to Boring Notch?",
    "faq.5.a": `GravityNotch is a fork of <a href="${GH}" target="_blank" rel="noopener">boring.notch</a> by TheBoredTeam, who built the original architecture. GravityNotch adds the lock screen, Playing Next, OCR, Clips, Agents and more.`,
    "faq.6.q": "Where do the lyrics come from?",
    "faq.6.a": "By default from LRCLIB, a free and open source lyrics library that works for everyone, with Spotify, YouTube Music or Apple Music: lines are timed, and so are words when LRCLIB has a word synced version (otherwise they are estimated). In Settings &gt; Media &gt; Lyrics you can pick Apple Music to get the exact lyrics and timing of the Music app, syllable by syllable. It needs an Apple Music subscription and a one-time sign in to your Apple Account. This source goes through the Apple Music web player, not an official API: it may stop working if Apple changes it, and LRCLIB then takes over.",
    "faq.7.q": "Why does macOS ask for my password for the keychain?",
    "faq.7.a": "Only if you use Apple Music lyrics, and one last time. Versions 1.3.0 and 1.3.1 kept your Apple Music session in the macOS keychain, which asked for your password again after every update, since GravityNotch isn't signed with a paid Apple certificate. Since 1.3.2, the session (an access token, never your Apple Account password) is kept in a private GravityNotch file: the first time you open 1.3.2, macOS asks for your password one last time to move it out of the keychain, then never again. With LRCLIB, nothing is ever asked.",
    "faq.8.q": "Why does Apple's AirPods banner show on macOS 27?",
    "faq.8.a": `Up to macOS 26, GravityNotch hides Apple's "Connected" banner and shows its own animation in the notch. macOS 27 no longer lets any app hide this banner, so it shows next to the animation. Details in <a href="https://github.com/adrielakak/GravityNotch/issues/18" target="_blank" rel="noopener">issue #18</a>.`,
    "final.title": "Your notch can do so much more.",
    "final.sub": "Download GravityNotch and finally put it to work.",
    "final.all": "All releases",
    "footer.text": `Fork of <a href="${GH}" target="_blank" rel="noopener">boring.notch</a>, distributed under the GPL-3.0 license. Not affiliated with Apple.`,
    "footer.bug": "Report a bug",
    "nav.docs": "Docs",
    "docs.meta.title": "GravityNotch documentation",
    "docs.meta.desc": "Everything about GravityNotch: install, permissions, music, lyrics, lock screen, HUDs, tools, AI agents, privacy and troubleshooting.",
    "docs.tagline": "Documentation",
    "docs.eyebrow": "Documentation · version 1.8",
    "docs.title": `<span class="soft">Everything about</span> GravityNotch`,
    "docs.lede": "Install, permissions, every feature and every setting, what stays on your Mac and what goes over the Internet. For the curious, in plain words.",
    "docs.q1": "Install",
    "docs.q2": "Permissions",
    "docs.q2href": "#permissions-en",
    "docs.q3": "Privacy",
    "docs.q4": "Troubleshooting",
    "docs.toc": "Contents",
    "dnav.home": "Home",
    "dnav.start": "Start",
    "dnav.music": "Music",
    "dnav.tools": "Tools",
    "dnav.agents": "Agents",
    "dnav.help": "Help",
    "sec.intro": "Introduction",
    "sec.start": "Getting started",
    "sec.notch": "The notch",
    "sec.music": "Music",
    "sec.lyrics": "Lyrics",
    "sec.lockscreen": "Lock screen",
    "sec.hud": "HUDs and audio",
    "sec.tools": "Tools",
    "sec.agents": "AI agents",
    "sec.privacy": "Privacy",
    "sec.trouble": "Troubleshooting"
  };

  const DYNAMIC = {
    fr: {
      "sec.hero": "Intro",
      "sec.faq": "FAQ",
      "status.label": "Section actuelle : {label}. Ouvrir la navigation",
      "slide.of": "{n} sur {total}",
      "slide.role": "diapositive",
      "dot.label": "Diapositive {n}",
      "play.pause": "Mettre en pause",
      "play.play": "Lire",
      "copy.done": "Copié",
      "copy.fail": "Échec",
      "lang.switch": "Switch to English",
      "lang.short": "EN"
    },
    en: {
      "sec.hero": "Intro",
      "sec.faq": "FAQ",
      "status.label": "Current section: {label}. Open navigation",
      "slide.of": "{n} of {total}",
      "slide.role": "slide",
      "dot.label": "Slide {n}",
      "play.pause": "Pause",
      "play.play": "Play",
      "copy.done": "Copied",
      "copy.fail": "Failed",
      "lang.switch": "Passer en français",
      "lang.short": "FR"
    }
  };

  const textNodes = [...document.querySelectorAll("[data-i18n]")];
  const attrNodes = [...document.querySelectorAll("[data-i18n-attr]")].map((el) => ({
    el,
    pairs: el.dataset.i18nAttr.split(";").map((p) => p.split(":"))
  }));

  const FR = {};
  textNodes.forEach((el) => { FR[el.dataset.i18n] ??= el.innerHTML; });
  attrNodes.forEach(({ el, pairs }) => pairs.forEach(([attr, key]) => { FR[key] ??= el.getAttribute(attr); }));
  const DICT = { fr: FR, en: EN };

  const listeners = [];
  let lang = "fr";

  const t = (key, vars = {}) => {
    const raw = DYNAMIC[lang][key] ?? DICT[lang][key] ?? FR[key] ?? key;
    return raw.replace(/\{(\w+)\}/g, (_, k) => vars[k] ?? "");
  };

  const apply = (next) => {
    lang = next === "en" ? "en" : "fr";
    document.documentElement.lang = lang;
    textNodes.forEach((el) => {
      const html = DICT[lang][el.dataset.i18n];
      if (html != null && el.innerHTML !== html) el.innerHTML = html;
    });
    attrNodes.forEach(({ el, pairs }) => pairs.forEach(([attr, key]) => {
      const v = DICT[lang][key];
      if (v != null) el.setAttribute(attr, v);
    }));
    const slides = [...document.querySelectorAll(".slide")];
    slides.forEach((s, i) => {
      s.setAttribute("aria-roledescription", t("slide.role"));
      s.setAttribute("aria-label", t("slide.of", { n: i + 1, total: slides.length }));
    });
    const toggle = document.getElementById("lang-toggle");
    if (toggle) {
      toggle.textContent = t("lang.short");
      toggle.setAttribute("aria-label", t("lang.switch"));
      toggle.lang = lang === "fr" ? "en" : "fr";
    }
    listeners.forEach((fn) => fn(lang));
  };

  const readStored = () => { try { return localStorage.getItem("gn-lang"); } catch { return null; } };
  const store = (v) => { try { localStorage.setItem("gn-lang", v); } catch {} };

  const fromUrl = new URLSearchParams(location.search).get("lang");
  const fromBrowser = (navigator.languages?.[0] || navigator.language || "fr").toLowerCase().startsWith("fr") ? "fr" : "en";
  const initial = ["fr", "en"].includes(fromUrl) ? fromUrl : (readStored() || fromBrowser);

  window.gnI18n = {
    t,
    get lang() { return lang; },
    onChange: (fn) => listeners.push(fn),
    set: (next) => { store(next); apply(next); }
  };

  document.getElementById("lang-toggle")?.addEventListener("click", () => {
    window.gnI18n.set(lang === "fr" ? "en" : "fr");
  });

  apply(initial);
})();
