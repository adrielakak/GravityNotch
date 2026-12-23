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
    "sec.studio": "Studio",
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
    "slide.2": "<b>Music and Playing Next.</b> Hover over the notch: player, lyrics and your queue.",
    "slide.3": "<b>System HUD.</b> Volume and brightness show up in the notch, without the macOS bubbles.",
    "slide.4": "<b>Text capture.</b> Select an area of the screen and the text is already in your clipboard.",
    "slide.5": "<b>AI agents.</b> Claude Code and Antigravity tracked live: step, context, tools and edited file.",
    "studio.title": 'Use GravityNotch <span class="soft">like on your Mac</span>',
    "studio.sub": "Hover the notch to open it, drag a file from the desktop into it, or tap the Mac controls below for HUDs, AirPods and the lock screen.",
    "studio.clock": "Mon 22:15",
    "studio.lock.date": "Monday, December 23",
    "studio.lock.unlock": "Unlock",
    "studio.hint": "Hover the notch to open · Drag a file up into it",
    "studio.drop.cta": "Drop into Shelf",
    "studio.mixing": "Mixing…",
    "studio.cal.month": "Dec 2026",
    "studio.cal.btn": "Calendar",
    "studio.queue.btn": "Playing Next",
    "studio.audio.title": "Audio Output",
    "studio.timer.title": "Timer",
    "studio.timer.focus": "Focus",
    "studio.timer.break": "Break",
    "studio.timer.start": "Start Timer",
    "studio.timer.pause": "Pause",
    "studio.timer.resume": "Resume",
    "studio.timer.stop": "Stop",
    "studio.caf.title": "Caffeine",
    "studio.caf.inf": "Indefinitely ∞",
    "studio.caf.sub": "Keep your Mac awake",
    "studio.caf.on": "Keep Awake",
    "studio.caf.off": "Turn Off",
    "studio.mirror.title": "Mirror",
    "studio.mirror.sub": "FaceTime HD · Preview",
    "studio.clips.search": "Search Clips…",
    "studio.agents.running": "3 running",
    "studio.hud.vol": "Volume",
    "studio.hud.bright": "Brightness",
    "studio.hud.kb": "Backlight",
    "studio.hud.caps": "Caps Lock",
    "studio.dock.vol": "Volume",
    "studio.dock.bright": "Brightness",
    "studio.dock.caps": "Caps Lock",
    "studio.dock.airpods": "AirPods",
    "studio.dock.focus": "Focus",
    "studio.dock.handoff": "iPhone Clip",
    "studio.dock.charge": "Charging",
    "studio.dock.agents": "AI Agents",
    "studio.dock.ocr": "OCR",
    "studio.dock.lock": "Lock Mac",
    "studio.lock.full": "Full screen",
    "studio.lock.card": "Card",
    "studio.themes": "Appearance",
    "studio.colors": "Accent",
    "studio.t.oled": "Pure OLED",
    "studio.t.glow": "Accent Glow",
    "studio.t.sync": "Music Sync",
    "studio.ed.hint": "Drag items on the notch to reorder · × to hide",
    "studio.ed.add": "Add:",
    "studio.ed.btns": "Player Buttons",
    "studio.ed.reset": "Reset layout",
    "studio.ed.pal": "Drag any button onto one of the 6 player slots in the notch above (or click to fill an empty slot):",
    "feat.title": 'And this is <span class="soft">just the beginning</span>',
    "feat.sub": "Native, written in Swift and SwiftUI. Four core pillars in the notch, plus every thoughtful detail around them.",
    "bento.1.k": "Music",
    "bento.1.t": "Lock screen, lyrics &amp; Playing Next",
    "bento.1.d": "Card or full-screen lock screen player inspired by Apple Music, word-by-word synced lyrics (LRCLIB or Apple Music), animated covers, flicker-free cover crossfades, a 6-bar live spectrogram, AutoMix transitions, and a Playing Next queue with mini artwork.",
    "bento.2.k": "AI Agents",
    "bento.2.t": "Claude Code, Codex &amp; Antigravity live",
    "bento.2.d": "Track the active step with a live timer, frozen durations for completed steps, context usage, and per-file diff bars. Click any file to open it in your IDE (or ⌥-click for Finder); stop an agent and the notch clears at once.",
    "bento.3.k": "System &amp; Audio",
    "bento.3.t": "System HUDs, AirPods &amp; notifications",
    "bento.3.d": "Volume, brightness, keyboard backlight and Caps Lock inside the notch (macOS 14 through macOS 27). AirPods Live Activity with battery ring on hover, one-click audio output switching, and Focus, Universal Clipboard and keyboard alerts.",
    "bento.4.k": "Productivity",
    "bento.4.t": "Shelf, Clips &amp; screen OCR",
    "bento.4.d": "Drop files into the Shelf to ZIP, convert to PNG, remove backgrounds, or extract text. Capture text anywhere on screen with Apple Vision, and search or pin your clipboard history in Clips.",
    "extras.title": "Plus the thoughtful details",
    "extras.docs": "Read the full docs",
    "extra.1.t": "6-bar live spectrogram",
    "extra.1.d": "Apple-style Canvas visualizer following your Mac's real audio live and staying flat during silence.",
    "extra.2.t": "Timer",
    "extra.2.d": "Sliding ruler in the notch, live countdown, pause, stop and alarm when time is up.",
    "extra.3.t": "Caffeine",
    "extra.3.d": "Keep your Mac awake from 5 min to 8 h or indefinitely right from the header.",
    "extra.4.t": "Calendar &amp; Reminders",
    "extra.4.d": "Your upcoming events in Home, right next to what's playing or your Playing Next queue.",
    "extra.5.t": "Audio output &amp; Caps Lock",
    "extra.5.d": "Switch audio outputs in one click and keep a subtle indicator when Caps Lock is on.",
    "extra.6.t": "Notch Live Studio",
    "extra.6.d": "Interactive 1:1 preview in Settings: drag tabs, header tools and player buttons, and pick themes, rims and notch colors.",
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
      "lang.short": "EN",
      "studio.n.airpods.t": "AirPods Pro",
      "studio.n.airpods.s": "G 92% · D 94% · B 80%",
      "studio.n.focus.t": "Ne pas déranger",
      "studio.n.focus.on": "Activé",
      "studio.n.focus.off": "Désactivé",
      "studio.n.handoff.t": "iPhone",
      "studio.n.handoff.s": "Copié",
      "studio.n.charge.t": "En charge",
      "studio.n.charge.s": "84%",
      "studio.hud.caps.on": "Activé",
      "studio.hud.caps.off": "Désactivé",
      "studio.toast.ocr": "Texte copié · Apple Vision",
      "studio.toast.caf.on": "Le Mac reste éveillé",
      "studio.toast.caf.off": "Caféine désactivé",
      "studio.toast.airdrop": "AirDrop prêt · Déposez vos fichiers",
      "studio.toast.dropped": "Ajouté au Shelf · {name}",
      "studio.toast.clip": "Copié depuis Clips",
      "studio.toast.ide": "Ouvert dans l'éditeur",
      "studio.out.mac": "Haut-parleurs MacBook Pro",
      "studio.out.int": "Interne",
      "studio.item.shelf": "Shelf",
      "studio.item.clips": "Clips",
      "studio.item.agents": "Agents",
      "studio.item.mirror": "Caméra",
      "studio.item.ocr": "OCR",
      "studio.item.caffeine": "Caféine",
      "studio.item.timer": "Minuteur",
      "studio.item.battery": "Batterie",
      "studio.c.shuffle": "Aléatoire",
      "studio.c.prev": "Précédent",
      "studio.c.play": "Lecture/Pause",
      "studio.c.next": "Suivant",
      "studio.c.queue": "À suivre",
      "studio.c.repeat": "Répéter",
      "studio.c.fav": "Favori",
      "studio.c.vol": "Volume",
      "studio.c.audio": "Sortie audio",
      "studio.toast.reset": "Disposition réinitialisée"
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
      "lang.short": "FR",
      "studio.n.airpods.t": "AirPods Pro",
      "studio.n.airpods.s": "L 92% · R 94% · C 80%",
      "studio.n.focus.t": "Do Not Disturb",
      "studio.n.focus.on": "Focus On",
      "studio.n.focus.off": "Focus Off",
      "studio.n.handoff.t": "iPhone",
      "studio.n.handoff.s": "Copied",
      "studio.n.charge.t": "Charging",
      "studio.n.charge.s": "84%",
      "studio.hud.caps.on": "On",
      "studio.hud.caps.off": "Off",
      "studio.toast.ocr": "Text copied · Apple Vision",
      "studio.toast.caf.on": "Mac stays awake",
      "studio.toast.caf.off": "Caffeine off",
      "studio.toast.airdrop": "AirDrop ready · Drop files here",
      "studio.toast.dropped": "Added to Shelf · {name}",
      "studio.toast.clip": "Copied from Clips",
      "studio.toast.ide": "Opened in IDE",
      "studio.out.mac": "MacBook Pro Speakers",
      "studio.out.int": "Built-in",
      "studio.item.shelf": "Shelf",
      "studio.item.clips": "Clips",
      "studio.item.agents": "Agents",
      "studio.item.mirror": "Camera",
      "studio.item.ocr": "OCR",
      "studio.item.caffeine": "Caffeine",
      "studio.item.timer": "Timer",
      "studio.item.battery": "Battery",
      "studio.c.shuffle": "Shuffle",
      "studio.c.prev": "Previous",
      "studio.c.play": "Play/Pause",
      "studio.c.next": "Next",
      "studio.c.queue": "Playing Next",
      "studio.c.repeat": "Repeat",
      "studio.c.fav": "Favorite",
      "studio.c.vol": "Volume",
      "studio.c.audio": "Audio Output",
      "studio.toast.reset": "Layout reset to defaults"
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
