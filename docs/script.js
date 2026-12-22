(() => {
  document.documentElement.classList.add("js");
  const reduceMotionQuery = window.matchMedia("(prefers-reduced-motion: reduce)");
  const reduceMotion = reduceMotionQuery.matches;
  const i18n = window.gnI18n || { t: (k) => k, onChange: () => {} };
  const t = i18n.t;

  const root = document.documentElement;
  const themeMeta = document.querySelector('meta[name="theme-color"]');
  const nav = document.getElementById("nav");
  const hero = document.querySelector(".hero");
  const heroScreen = document.querySelector(".screen");
  const heroVideo = document.querySelector(".screen-video");
  if (hero) {
    const tryPlayHero = () => {
      if (!heroVideo || reduceMotion) return;
      heroVideo.muted = true;
      heroVideo.defaultMuted = true;
      const p = heroVideo.play();
      if (p && typeof p.catch === "function") {
        p.then(() => {
          heroScreen?.classList.remove("is-paused");
        }).catch(() => {
          heroScreen?.classList.add("is-paused");
        });
      }
    };

    new IntersectionObserver(([entry]) => {
      nav?.classList.toggle("light", !entry.isIntersecting);
      if (!heroVideo || reduceMotion) return;
      if (entry.isIntersecting) tryPlayHero();
      else heroVideo.pause();
    }, { rootMargin: "-60px 0px 0px 0px" }).observe(hero);

    if (heroVideo && !reduceMotion) {
      heroVideo.addEventListener("play", () => heroScreen?.classList.remove("is-paused"));
      heroScreen?.addEventListener("click", () => {
        if (heroVideo.paused) tryPlayHero();
      });
      const resumeOnGesture = () => {
        if (heroScreen?.classList.contains("is-paused") && heroVideo.paused && hero.getBoundingClientRect().bottom > 60) {
          tryPlayHero();
        }
      };
      document.addEventListener("click", resumeOnGesture, { passive: true });
      document.addEventListener("touchend", resumeOnGesture, { passive: true });
    }

    let tintPending = false;
    let lastAtHero = null;
    let heroBottomThreshold = hero.offsetTop + hero.offsetHeight - 2;
    const measureHero = () => {
      heroBottomThreshold = hero.offsetTop + hero.offsetHeight - 2;
    };
    const updateHeroTint = () => {
      tintPending = false;
      const atHero = window.scrollY < heroBottomThreshold;
      if (atHero === lastAtHero) return;
      lastAtHero = atHero;
      root.classList.toggle("at-hero", atHero);
      if (themeMeta) themeMeta.content = atHero ? "#070910" : "#f5f5f7";
    };
    const scheduleHeroTint = () => {
      if (!tintPending) {
        tintPending = true;
        requestAnimationFrame(updateHeroTint);
      }
    };
    window.addEventListener("scroll", scheduleHeroTint, { passive: true });
    window.addEventListener("resize", () => { measureHero(); scheduleHeroTint(); }, { passive: true });
    window.addEventListener("pageshow", () => { measureHero(); updateHeroTint(); });
    i18n.onChange(() => { measureHero(); scheduleHeroTint(); });
    updateHeroTint();
  }
  if (heroVideo && reduceMotion) {
    heroVideo.removeAttribute("autoplay");
    heroVideo.pause();
    heroVideo.controls = true;
  }

  /* Dynamic Island / GravityNotch morphic navbar */
  const sectionWrap = document.getElementById("island-section-wrap");
  const indexEl = document.getElementById("island-index");
  const nameEl = document.getElementById("island-section-name");
  const percentEl = document.getElementById("island-percent");
  const progressBar = document.getElementById("island-progress-bar");
  const statusBtn = document.getElementById("island-status");

  if (nav && indexEl && nameEl && percentEl && progressBar && statusBtn) {
    const navLinks = [...nav.querySelectorAll(".nav-links a[data-section]")];
    // A page can declare its own tracked sections with data-island-index (the docs page does)
    const declared = [...document.querySelectorAll("[data-island-index]")]
      .map((el) => ({ id: el.id, index: el.dataset.islandIndex }));
    const sections = (declared.length ? declared : [
      { id: "hero", index: "00" },
      { id: "demo", index: "01" },
      { id: "studio", index: "02" },
      { id: "features", index: "03" },
      { id: "install", index: "04" },
      { id: "faq", index: "05" }
    ]).map((s) => ({ ...s, el: document.getElementById(s.id) })).filter((s) => s.el);

    const hoverMedia = window.matchMedia("(hover: hover) and (pointer: fine)");
    let lastSectionId = null;
    let lastScrollY = window.scrollY;
    let openedAtScrollY = 0;
    let rafPending = false;
    let lastInputWasKeyboard = false;
    let lastCompact = null;
    let lastPercent = -1;
    let lastRatioStr = "";
    let cachedDocHeight = 0;
    let cachedMaxScroll = 0;
    let cachedViewportH = window.innerHeight;
    let cachedSectionTops = [];

    const getDocTop = (el) => {
      let top = 0, node = el;
      while (node) { top += node.offsetTop; node = node.offsetParent; }
      return top;
    };

    const measureLayout = () => {
      cachedViewportH = window.innerHeight;
      cachedDocHeight = document.documentElement.scrollHeight;
      cachedMaxScroll = Math.max(0, cachedDocHeight - cachedViewportH);
      cachedSectionTops = sections.map((s) => getDocTop(s.el));
    };

    const getActiveSection = (scrollY) => {
      if (cachedMaxScroll > 0 && cachedViewportH + scrollY >= cachedDocHeight - 24) {
        return sections[sections.length - 1];
      }
      const probeY = scrollY + cachedViewportH * 0.35;
      let current = sections[0];
      for (let i = 0; i < sections.length; i++) {
        if (cachedSectionTops[i] <= probeY) current = sections[i];
      }
      return current;
    };

    const updateIsland = () => {
      rafPending = false;
      const scrollY = window.scrollY;
      const direction = scrollY >= lastScrollY ? 1 : -1;
      lastScrollY = scrollY;

      const isCompact = scrollY > 80;
      if (isCompact !== lastCompact) {
        lastCompact = isCompact;
        nav.classList.toggle("island-compact", isCompact);
      }
      if (!isCompact) {
        if (nav.classList.contains("island-open")) nav.classList.remove("island-open");
      } else if (!hoverMedia.matches && nav.classList.contains("island-open") && Math.abs(scrollY - openedAtScrollY) > 50) {
        nav.classList.remove("island-open");
      }

      const ratio = cachedMaxScroll > 0 ? Math.min(1, Math.max(0, scrollY / cachedMaxScroll)) : 0;
      const ratioStr = ratio.toFixed(4);
      if (ratioStr !== lastRatioStr) {
        lastRatioStr = ratioStr;
        progressBar.style.transform = `scaleX(${ratioStr})`;
      }
      const percent = Math.round(ratio * 100);
      if (percent !== lastPercent) {
        lastPercent = percent;
        percentEl.textContent = `${percent}%`;
      }

      if (!sections.length) return;
      const active = getActiveSection(scrollY);
      if (active.id !== lastSectionId) {
        navLinks.forEach((link) => {
          link.classList.toggle("active-nav", link.dataset.section === active.id);
        });
        indexEl.textContent = active.index;
        const label = t(`sec.${active.id}`);
        nameEl.textContent = label;
        statusBtn.setAttribute("aria-label", t("status.label", { label }));
        if (lastSectionId !== null && sectionWrap && !reduceMotion && sectionWrap.animate) {
          sectionWrap.animate(
            [{ transform: `translateY(${direction * 5}px)`, opacity: 0 }, { transform: "translateY(0)", opacity: 1 }],
            { duration: 180, easing: "cubic-bezier(0.22, 1, 0.36, 1)" }
          );
        }
        lastSectionId = active.id;
      }
    };

    const scheduleUpdate = () => {
      if (!rafPending) {
        rafPending = true;
        requestAnimationFrame(updateIsland);
      }
    };

    document.addEventListener("keydown", (e) => {
      if (e.key === "Tab" || e.key === "Enter" || e.key === " ") lastInputWasKeyboard = true;
    }, true);
    document.addEventListener("pointerdown", () => { lastInputWasKeyboard = false; }, true);

    i18n.onChange(() => { lastSectionId = undefined; measureLayout(); scheduleUpdate(); });
    window.addEventListener("scroll", scheduleUpdate, { passive: true });
    window.addEventListener("resize", () => { measureLayout(); scheduleUpdate(); }, { passive: true });
    window.addEventListener("load", () => { measureLayout(); scheduleUpdate(); }, { once: true });
    if ("ResizeObserver" in window) {
      let roTimer = 0;
      new ResizeObserver(() => {
        clearTimeout(roTimer);
        roTimer = setTimeout(() => { measureLayout(); scheduleUpdate(); }, 120);
      }).observe(document.body);
    }
    measureLayout();

    nav.addEventListener("pointerenter", (e) => {
      if (hoverMedia.matches && e.pointerType !== "touch" && nav.classList.contains("island-compact")) {
        nav.classList.add("island-open");
      }
    });
    nav.addEventListener("pointerleave", (e) => {
      if (hoverMedia.matches && e.pointerType !== "touch") {
        nav.classList.remove("island-open");
      }
    });

    nav.addEventListener("click", (e) => {
      if (nav.classList.contains("island-compact") && !nav.classList.contains("island-open")) {
        e.preventDefault();
        e.stopPropagation();
        nav.classList.add("island-open");
        openedAtScrollY = window.scrollY;
        if (!lastInputWasKeyboard && document.activeElement && nav.contains(document.activeElement)) {
          document.activeElement.blur();
        }
      }
    }, true);

    const brandLink = nav.querySelector(".brand");
    brandLink?.addEventListener("click", () => {
      nav.classList.remove("island-open");
      if (!lastInputWasKeyboard) brandLink.blur();
    });

    statusBtn.addEventListener("keydown", (e) => {
      if (e.key === "Enter" || e.key === " ") {
        e.preventDefault();
        if (nav.classList.contains("island-compact")) {
          nav.classList.toggle("island-open");
          if (nav.classList.contains("island-open")) openedAtScrollY = window.scrollY;
        }
      }
    });

    nav.querySelectorAll(".nav-links a, .nav-cta").forEach((link) => {
      link.addEventListener("click", (e) => {
        nav.classList.remove("island-open");
        if (!lastInputWasKeyboard || e.detail > 0) e.currentTarget.blur();
      });
    });

    document.addEventListener("pointerdown", (e) => {
      if (!nav.contains(e.target)) {
        nav.classList.remove("island-open");
        if (document.activeElement && nav.contains(document.activeElement)) {
          document.activeElement.blur();
        }
      }
    });

    updateIsland();
  }

  const rail = document.getElementById("rail");
  const dotsEl = document.getElementById("dots");
  if (rail && dotsEl) {
    const slides = [...rail.querySelectorAll(".slide")];
    const videos = slides.map((s) => s.querySelector("video"));
    const toggle = document.getElementById("playpause");
    let active = -1;
    let playing = !reduceMotion;
    let inView = false;
    let programmaticScroll = false;
    let settleTimer = 0;

    const dots = slides.map((_, i) => {
      const b = document.createElement("button");
      b.type = "button";
      b.setAttribute("role", "tab");
      b.setAttribute("aria-label", t("dot.label", { n: i + 1 }));
      b.addEventListener("click", () => goTo(i));
      dotsEl.appendChild(b);
      return b;
    });

    const offsetOf = (i) => slides[i].offsetLeft - slides[0].offsetLeft;

    let tickRaf = 0;
    let lastProgressStr = "";

    const stopTick = () => {
      if (tickRaf) {
        cancelAnimationFrame(tickRaf);
        tickRaf = 0;
      }
    };

    const tick = () => {
      tickRaf = 0;
      if (!playing || !inView || document.hidden) return;
      const v = videos[active];
      if (v && v.duration) {
        const p = (v.currentTime / v.duration).toFixed(3);
        if (p !== lastProgressStr) {
          lastProgressStr = p;
          dots[active].style.setProperty("--p", p);
        }
      }
      tickRaf = requestAnimationFrame(tick);
    };

    const syncTick = () => {
      if (playing && inView && !document.hidden) {
        if (!tickRaf) tickRaf = requestAnimationFrame(tick);
      } else {
        stopTick();
      }
    };

    const syncPlayback = () => {
      videos.forEach((v, i) => {
        if (!v) return;
        if (i === active && playing && inView && !document.hidden) v.play().catch(() => {});
        else v.pause();
      });
      syncTick();
    };

    const activate = (i) => {
      if (i === active) return;
      const prev = videos[active];
      if (prev) { prev.pause(); prev.currentTime = 0; }
      dots[active]?.style.setProperty("--p", 0);
      lastProgressStr = "";
      active = i;
      slides.forEach((s, j) => s.classList.toggle("is-active", j === i));
      dots.forEach((d, j) => d.setAttribute("aria-selected", String(j === i)));
      const next = videos[(i + 1) % videos.length];
      if (next && next.preload === "none") next.preload = "auto";
      const cur = videos[i];
      if (cur) { cur.preload = "auto"; cur.currentTime = 0; }
      syncPlayback();
    };

    const goTo = (i) => {
      const n = (i + slides.length) % slides.length;
      activate(n);
      programmaticScroll = true;
      rail.scrollTo({ left: offsetOf(n), behavior: reduceMotion ? "auto" : "smooth" });
      clearTimeout(settleTimer);
      settleTimer = setTimeout(() => { programmaticScroll = false; }, 900);
    };

    const nearest = () => {
      const max = rail.scrollWidth - rail.clientWidth;
      if (rail.scrollLeft >= max - 4) return slides.length - 1;
      let best = 0, bestDist = Infinity;
      slides.forEach((_, i) => {
        const d = Math.abs(offsetOf(i) - rail.scrollLeft);
        if (d < bestDist) { bestDist = d; best = i; }
      });
      return best;
    };

    rail.addEventListener("scroll", () => {
      clearTimeout(settleTimer);
      settleTimer = setTimeout(() => {
        if (!programmaticScroll) activate(nearest());
        programmaticScroll = false;
      }, 140);
    }, { passive: true });

    videos.forEach((v, i) => {
      if (!v) return;
      v.addEventListener("ended", () => {
        if (i !== active) return;
        if (playing) goTo(active + 1);
      });
    });

    const setPlaying = (p) => {
      playing = p;
      toggle?.classList.toggle("paused", !p);
      toggle?.setAttribute("aria-label", t(p ? "play.pause" : "play.play"));
      syncPlayback();
    };
    toggle?.addEventListener("click", () => setPlaying(!playing));
    document.getElementById("prev")?.addEventListener("click", () => goTo(active - 1));
    document.getElementById("next")?.addEventListener("click", () => goTo(active + 1));
    slides.forEach((slide, i) => {
      slide.querySelector(".media")?.addEventListener("click", () => {
        const v = videos[i];
        if (!v || reduceMotion) return;
        if (i !== active) goTo(i);
        else if (v.paused && playing) v.play().catch(() => {});
      });
    });

    new IntersectionObserver(([entry]) => {
      inView = entry.isIntersecting;
      syncPlayback();
    }, { threshold: 0.35 }).observe(rail);

    document.addEventListener("visibilitychange", () => {
      if (document.hidden) {
        stopTick();
        videos.forEach((v) => v?.pause());
      } else {
        syncPlayback();
      }
    });

    i18n.onChange(() => {
      dots.forEach((b, i) => b.setAttribute("aria-label", t("dot.label", { n: i + 1 })));
      toggle?.setAttribute("aria-label", t(playing ? "play.pause" : "play.play"));
    });
    setPlaying(playing);
    activate(0);
  }

  /* ---------- Notch Live Studio (Interactive Sandbox) ---------- */
  const studio = document.getElementById("live-studio");
  if (studio) {
    const stage = document.getElementById("studio-stage");
    const simNotch = document.getElementById("sim-notch");
    const modeBtns = [...studio.querySelectorAll("[data-studio-mode]")];
    const themeBtns = [...studio.querySelectorAll("[data-studio-theme]")];
    const swatchBtns = [...studio.querySelectorAll(".sw[data-color]")];
    const tabBtns = [...studio.querySelectorAll("[data-sim-tab]")];
    const panels = [...studio.querySelectorAll("[data-sim-panel]")];
    const autoBtn = document.getElementById("studio-auto-btn");

    // Music DOM
    const coverEl = document.getElementById("sim-cover");
    const coverArtEl = coverEl?.querySelector(".sim-cover-art");
    const closedArtEl = document.getElementById("sim-closed-art");
    const titleEl = document.getElementById("sim-title");
    const artistEl = document.getElementById("sim-artist");
    const lyricEl = document.getElementById("sim-lyric");
    const barFillEl = document.getElementById("sim-bar-fill");
    const curTimeEl = document.getElementById("sim-t-cur");
    const durTimeEl = document.getElementById("sim-t-dur");
    const playBtn = document.getElementById("sim-play");
    const prevBtn = document.getElementById("sim-prev");
    const nextBtn = document.getElementById("sim-next");
    const automixBtn = document.getElementById("sim-automix-btn");
    const nextTrackChip = document.getElementById("studio-next-track");
    const triggerMixChip = document.getElementById("studio-trigger-mix");
    const closedPlayChip = document.getElementById("studio-closed-play");
    const closedMixChip = document.getElementById("studio-closed-mix");

    // Header tool DOM
    const ocrToolBtn = document.getElementById("sim-tool-ocr");
    const caffeineToolBtn = document.getElementById("sim-tool-caffeine");
    const timerToolBtn = document.getElementById("sim-tool-timer");
    const timerBtnDefaultHTML = timerToolBtn?.innerHTML || "";

    // Calendar, Agent, HUD, Notifs DOM
    const calDayEls = [...studio.querySelectorAll(".sim-cal-days span")];
    const calEvTitle = studio.querySelector(".sim-cal-ev-body b");
    const calEvSub = studio.querySelector(".sim-cal-ev-body span");
    const calEvStart = studio.querySelector(".sim-cal-ev-time b");
    const calEvEnd = studio.querySelector(".sim-cal-ev-time span");
    const agentTimerEl = document.getElementById("sim-agent-timer");
    const agentStepEl = studio.querySelector(".sim-agent-step");

    const hudBtns = [...studio.querySelectorAll("[data-hud-kind]")];
    const hudSlider = document.getElementById("studio-hud-slider");
    const hudIcoEl = document.getElementById("sim-hud-ico");
    const hudLabelEl = document.getElementById("sim-hud-label");
    const hudFillEl = document.getElementById("sim-hud-fill");
    const hudPctEl = document.getElementById("sim-hud-pct");

    const notifBtns = [...studio.querySelectorAll("[data-notif-kind]")];
    const notifIcoEl = document.getElementById("sim-notif-ico");
    const notifTitleEl = document.getElementById("sim-notif-title");
    const notifSubEl = document.getElementById("sim-notif-sub");
    const notifRingEl = document.getElementById("sim-ring-arc");
    const notifBadgeEl = document.getElementById("sim-notif-badge");

    const clipSwatchCardText = studio.querySelector(".sim-clip-card:last-child p");
    const spectrumCanvas = document.getElementById("sim-spectrum");

    // Stage ephemeral toast + OCR scan overlay
    const toastEl = document.createElement("div");
    toastEl.className = "studio-toast";
    toastEl.setAttribute("role", "status");
    toastEl.setAttribute("aria-live", "polite");
    stage?.appendChild(toastEl);

    const scanEl = document.createElement("div");
    scanEl.className = "studio-scan";
    scanEl.setAttribute("aria-hidden", "true");
    stage?.appendChild(scanEl);

    let toastTimer = 0;
    const showToast = (msg) => {
      if (!toastEl) return;
      toastEl.textContent = msg;
      toastEl.classList.add("is-show");
      clearTimeout(toastTimer);
      toastTimer = setTimeout(() => toastEl.classList.remove("is-show"), 1850);
    };

    const TRACKS = [
      {
        title: "Midnight City",
        artist: "M83",
        duration: 243,
        albumColor: "#60a5fa",
        art: "radial-gradient(circle at 28% 26%, #93c5fd 0%, transparent 52%), radial-gradient(circle at 78% 76%, #ec4899 0%, transparent 54%), linear-gradient(135deg, #1d4ed8 0%, #312e81 55%, #0f172a 100%)",
        lyrics: [
          "Waiting in a car, waiting for a ride in the dark…",
          "The night city grows, look and see her eyes, they glow",
          "Waiting in a car, waiting for a ride in the dark",
          "Drinking in the lounge, following the neon signs"
        ]
      },
      {
        title: "Resonance",
        artist: "HOME",
        duration: 212,
        albumColor: "#f472b6",
        art: "radial-gradient(circle at 24% 28%, #fda4af 0%, transparent 52%), radial-gradient(circle at 76% 74%, #f59e0b 0%, transparent 56%), linear-gradient(135deg, #9d174d 0%, #4c1d95 55%, #111827 100%)",
        lyrics: [
          "Analog warmth drifting across late-night synths…",
          "Soft arpeggios shimmering in 4:4 stereo",
          "Tape saturation · lossless ambient pulse",
          "Floating smoothly into the next transition…"
        ]
      },
      {
        title: "Veridis Quo",
        artist: "Daft Punk",
        duration: 345,
        albumColor: "#34d399",
        art: "radial-gradient(circle at 30% 24%, #6ee7b7 0%, transparent 52%), radial-gradient(circle at 76% 78%, #38bdf8 0%, transparent 56%), linear-gradient(135deg, #047857 0%, #115e59 52%, #090d16 100%)",
        lyrics: [
          "Classic organ chords echoing through the notch…",
          "Discovery · Paris 2001 · Synced waveform",
          "Crisp 6-bar Canvas spectrogram following live audio",
          "Zero flicker cover crossfade ready"
        ]
      },
      {
        title: "Nightcall",
        artist: "Kavinsky",
        duration: 258,
        albumColor: "#fb923c",
        art: "radial-gradient(circle at 26% 24%, #fdba74 0%, transparent 50%), radial-gradient(circle at 78% 76%, #e11d48 0%, transparent 55%), linear-gradient(135deg, #9a3412 0%, #450a0a 56%, #09090b 100%)",
        lyrics: [
          "I'm giving you a nightcall to tell you how I feel…",
          "I wanna drive you through the night, down the hills",
          "There's something inside you, it's hard to explain",
          "They're talking about you, boy, but you're still the same"
        ]
      }
    ];

    const CAL_EVENTS = [
      { title: "Sprint Planning", sub: "Linear · Room A", start: "10:00", end: "10:45" },
      { title: "SwiftUI CoreAudio", sub: "Pair Coding", start: "11:30", end: "12:15" },
      { title: "Design Review", sub: "Studio · 303", start: "14:30", end: "15:30" },
      { title: "Release v1.8.1", sub: "GitHub · Tap", start: "16:00", end: "16:30" },
      { title: "Demo Friday", sub: "All-hands", start: "17:00", end: "17:45" }
    ];

    const AGENT_STEPS = [
      { verb: "Editing", file: "NotchLiveStudioView.swift" },
      { verb: "Running", file: "swift build -c release" },
      { verb: "Checking", file: "MusicSpectrogramView.swift" }
    ];

    const HUD_ICONS = {
      volume: '<path fill="currentColor" d="M4 9h4l5-4v14l-5-4H4z"/><path d="M16 8.5a5 5 0 0 1 0 7M18.5 6a8.5 8.5 0 0 1 0 12" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round"/>',
      brightness: '<circle cx="12" cy="12" r="4.2" fill="currentColor"/><path d="M12 2.5v2.4M12 19.1v2.4M4.9 4.9l1.7 1.7M17.4 17.4l1.7 1.7M2.5 12h2.4M19.1 12h2.4M4.9 19.1l1.7-1.7M17.4 6.6l1.7-1.7" stroke="currentColor" stroke-width="1.9" stroke-linecap="round"/>'
    };

    const NOTIF_META = {
      airpods: {
        icon: '<svg viewBox="0 0 24 24" width="16" height="16"><path d="M7.5 4a3.5 3.5 0 0 0-3.5 3.5V9a3.5 3.5 0 0 0 2 3.16V19a1.5 1.5 0 0 0 3 0V7.5A3.5 3.5 0 0 0 7.5 4zM16.5 4A3.5 3.5 0 0 1 20 7.5V9a3.5 3.5 0 0 1-2 3.16V19a1.5 1.5 0 0 1-3 0V7.5A3.5 3.5 0 0 1 16.5 4z" fill="currentColor"/></svg>',
        titleKey: "studio.n.airpods.t",
        subKey: "studio.n.airpods.s",
        stroke: "#34d399",
        offset: 7,
        badge: "92%"
      },
      focus: {
        icon: '<svg viewBox="0 0 24 24" width="15" height="15"><path d="M20 14.5A8.5 8.5 0 0 1 9.5 4a7 7 0 1 0 10.5 10.5z" fill="currentColor"/></svg>',
        titleKey: "studio.n.focus.t",
        subKey: "studio.n.focus.s",
        stroke: "#818cf8",
        offset: 0,
        badge: "ON"
      },
      handoff: {
        icon: '<svg viewBox="0 0 24 24" width="15" height="15"><rect x="7" y="2.5" width="10" height="19" rx="2.2" fill="none" stroke="currentColor" stroke-width="1.9"/><path d="M10.5 18h3" stroke="currentColor" stroke-width="1.9" stroke-linecap="round"/></svg>',
        titleKey: "studio.n.handoff.t",
        subKey: "studio.n.handoff.s",
        stroke: "#60a5fa",
        offset: 18,
        badge: "⌘V"
      }
    };

    // State
    let mode = "open";
    let tab = "home";
    let theme = "oled";
    let trackIdx = 0;
    let trackElapsed = 74;
    let lyricIdx = 0;
    let isPlaying = true;
    let isAutomix = false;
    let automixTimer = 0;
    let hudKind = "volume";
    let hudValue = 68;
    let notifKind = "airpods";
    let agentSeconds = 14;
    let agentStepIdx = 0;
    let countdownActive = false;
    let countdownRemaining = 300;
    let studioInView = false;
    let autoDemo = !reduceMotion;
    let demoStep = 0;
    let demoTimer = 0;
    let secInterval = 0;

    const fmtTime = (sec) => {
      const m = Math.floor(sec / 60);
      const s = Math.floor(sec % 60);
      return `${m}:${String(s).padStart(2, "0")}`;
    };

    const setAutoDemo = (on) => {
      autoDemo = Boolean(on) && !reduceMotion;
      autoBtn?.classList.toggle("is-on", autoDemo);
      autoBtn?.setAttribute("aria-pressed", String(autoDemo));
      clearTimeout(demoTimer);
      if (autoDemo && studioInView && !document.hidden) scheduleNextDemoStep(2600);
    };

    const pauseAutoOnUserAction = () => {
      if (autoDemo) setAutoDemo(false);
    };

    const applyTrack = (animate = false) => {
      const tr = TRACKS[trackIdx];
      studio.style.setProperty("--studio-album", tr.albumColor);
      if (animate && coverEl) {
        coverEl.classList.add("is-switching");
        setTimeout(() => coverEl.classList.remove("is-switching"), 240);
      }
      if (coverArtEl) coverArtEl.style.background = tr.art;
      if (closedArtEl) closedArtEl.style.background = tr.art;
      if (titleEl) titleEl.textContent = tr.title;
      if (artistEl) artistEl.textContent = tr.artist;
      if (lyricEl) lyricEl.textContent = tr.lyrics[lyricIdx % tr.lyrics.length];
      if (durTimeEl) durTimeEl.textContent = fmtTime(tr.duration);
      updateProgress();
    };

    const updateProgress = () => {
      const tr = TRACKS[trackIdx];
      const ratio = Math.min(1, Math.max(0, trackElapsed / tr.duration));
      if (barFillEl) barFillEl.style.transform = `scaleX(${ratio.toFixed(4)})`;
      if (curTimeEl) curTimeEl.textContent = fmtTime(trackElapsed);
    };

    const setPlayingState = (next) => {
      isPlaying = next;
      playBtn?.classList.toggle("is-paused", !isPlaying);
      coverEl?.classList.toggle("is-paused", !isPlaying);
      syncSpectrumLoop();
    };

    const switchTrack = (delta) => {
      trackIdx = (trackIdx + delta + TRACKS.length) % TRACKS.length;
      trackElapsed = Math.floor(TRACKS[trackIdx].duration * 0.22);
      lyricIdx = 0;
      applyTrack(true);
    };

    const triggerAutoMix = () => {
      clearTimeout(automixTimer);
      isAutomix = true;
      if (!isPlaying) setPlayingState(true);
      simNotch?.classList.add("is-automix");
      syncSpectrumLoop();
      automixTimer = setTimeout(() => {
        switchTrack(1);
        setTimeout(() => {
          isAutomix = false;
          simNotch?.classList.remove("is-automix");
        }, 1250);
      }, 1050);
    };

    const setMode = (nextMode) => {
      mode = nextMode;
      studio.dataset.mode = mode;
      modeBtns.forEach((b) => b.setAttribute("aria-selected", String(b.dataset.studioMode === mode)));
      syncSpectrumLoop();
    };

    const setTab = (nextTab) => {
      tab = nextTab;
      tabBtns.forEach((b) => b.classList.toggle("is-active", b.dataset.simTab === tab));
      panels.forEach((p) => p.classList.toggle("is-active", p.dataset.simPanel === tab));
    };

    const setTheme = (nextTheme) => {
      theme = nextTheme;
      studio.dataset.theme = theme;
      themeBtns.forEach((b) => b.classList.toggle("is-active", b.dataset.studioTheme === theme));
    };

    const setAccent = (hex) => {
      studio.style.setProperty("--studio-accent", hex);
      swatchBtns.forEach((b) => b.classList.toggle("is-active", b.dataset.color === hex));
      if (clipSwatchCardText) clipSwatchCardText.textContent = hex.toUpperCase();
    };

    const setHud = (kind, val) => {
      hudKind = kind;
      if (typeof val === "number") hudValue = Math.max(0, Math.min(100, Math.round(val)));
      hudBtns.forEach((b) => b.classList.toggle("is-active", b.dataset.hudKind === hudKind));
      if (hudIcoEl) hudIcoEl.innerHTML = HUD_ICONS[hudKind] || HUD_ICONS.volume;
      if (hudLabelEl) hudLabelEl.textContent = t(hudKind === "brightness" ? "studio.hud.bright" : "studio.hud.vol");
      if (hudFillEl) hudFillEl.style.transform = `scaleX(${(hudValue / 100).toFixed(3)})`;
      if (hudPctEl) hudPctEl.textContent = `${hudValue}%`;
      if (hudSlider && Number(hudSlider.value) !== hudValue) hudSlider.value = String(hudValue);
    };

    const setNotif = (kind) => {
      notifKind = kind;
      const meta = NOTIF_META[kind] || NOTIF_META.airpods;
      notifBtns.forEach((b) => b.classList.toggle("is-active", b.dataset.notifKind === kind));
      if (notifIcoEl) notifIcoEl.innerHTML = meta.icon;
      if (notifTitleEl) notifTitleEl.textContent = t(meta.titleKey);
      if (notifSubEl) notifSubEl.textContent = t(meta.subKey);
      if (notifRingEl) {
        notifRingEl.setAttribute("stroke", meta.stroke);
        notifRingEl.setAttribute("stroke-dashoffset", String(meta.offset));
      }
      if (notifBadgeEl) notifBadgeEl.textContent = meta.badge;
    };

    // 6-Bar Apple-style Canvas Spectrogram (runs ONLY while Closed mode & visible)
    let specRaf = 0;
    const BAR_COUNT = 6;
    const barHeights = new Float32Array(BAR_COUNT).fill(0.14);
    const barTargets = new Float32Array(BAR_COUNT).fill(0.14);
    const barPhases = [0.2, 1.3, 2.5, 0.8, 3.1, 1.9];
    const barWeights = [0.68, 0.94, 1.0, 0.9, 0.78, 0.6];

    const stopSpectrum = () => {
      if (specRaf) {
        cancelAnimationFrame(specRaf);
        specRaf = 0;
      }
    };

    const renderSpectrum = (now) => {
      specRaf = 0;
      if (!spectrumCanvas) return;
      const dpr = Math.min(window.devicePixelRatio || 1, 2);
      const cssW = 34;
      const cssH = 22;
      if (spectrumCanvas.width !== cssW * dpr || spectrumCanvas.height !== cssH * dpr) {
        spectrumCanvas.width = cssW * dpr;
        spectrumCanvas.height = cssH * dpr;
      }
      const ctx = spectrumCanvas.getContext("2d");
      if (!ctx) return;

      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      ctx.clearRect(0, 0, cssW, cssH);

      const sec = now * 0.001;
      const boost = isAutomix ? 1.24 : 1.0;
      const color = getComputedStyle(studio).getPropertyValue("--studio-album").trim() || "#60a5fa";

      let stillMoving = false;
      const barW = 3.2;
      const gap = 2.6;
      const totalW = BAR_COUNT * barW + (BAR_COUNT - 1) * gap;
      const startX = (cssW - totalW) * 0.5;
      const maxH = 16;
      const minH = 2.6;

      ctx.fillStyle = color;
      for (let i = 0; i < BAR_COUNT; i++) {
        if (isPlaying && !reduceMotion) {
          const wave =
            0.5 +
            0.3 * Math.sin(sec * (4.2 + i * 0.65) + barPhases[i]) +
            0.2 * Math.cos(sec * (7.1 - i * 0.45) + barPhases[i] * 1.7);
          barTargets[i] = Math.min(1, Math.max(0.14, wave * barWeights[i] * boost));
          stillMoving = true;
        } else {
          barTargets[i] = 0.0;
        }
        const lerp = isPlaying ? 0.24 : 0.16;
        barHeights[i] += (barTargets[i] - barHeights[i]) * lerp;
        if (!isPlaying && barHeights[i] > 0.015) stillMoving = true;

        const h = minH + barHeights[i] * (maxH - minH);
        const x = startX + i * (barW + gap);
        const y = (cssH - h) * 0.5;
        ctx.beginPath();
        ctx.roundRect(x, y, barW, h, barW * 0.5);
        ctx.fill();
      }

      if (studioInView && !document.hidden && mode === "closed" && stillMoving) {
        specRaf = requestAnimationFrame(renderSpectrum);
      }
    };

    const syncSpectrumLoop = () => {
      if (studioInView && !document.hidden && mode === "closed") {
        if (!specRaf) specRaf = requestAnimationFrame(renderSpectrum);
      } else {
        stopSpectrum();
      }
    };

    // 1-second lightweight heartbeat while Studio is in view
    const startClock = () => {
      if (secInterval) return;
      secInterval = setInterval(() => {
        if (!studioInView || document.hidden) return;
        if (isPlaying) {
          trackElapsed += 1;
          if (trackElapsed >= TRACKS[trackIdx].duration) {
            switchTrack(1);
          } else {
            updateProgress();
            if (trackElapsed % 4 === 0 && lyricEl) {
              lyricIdx = (lyricIdx + 1) % TRACKS[trackIdx].lyrics.length;
              lyricEl.style.opacity = "0";
              setTimeout(() => {
                lyricEl.textContent = TRACKS[trackIdx].lyrics[lyricIdx];
                lyricEl.style.opacity = "1";
              }, 160);
            }
          }
        }
        agentSeconds += 1;
        if (agentTimerEl) agentTimerEl.textContent = `${agentSeconds}s`;
        if (agentSeconds % 7 === 0 && agentStepEl) {
          agentStepIdx = (agentStepIdx + 1) % AGENT_STEPS.length;
          const st = AGENT_STEPS[agentStepIdx];
          agentStepEl.innerHTML = `${st.verb} <code>${st.file}</code>`;
        }
        if (countdownActive && timerToolBtn) {
          countdownRemaining = Math.max(0, countdownRemaining - 1);
          if (countdownRemaining === 0) countdownRemaining = 300;
          const span = timerToolBtn.querySelector("span");
          if (span) span.textContent = fmtTime(countdownRemaining);
        }
      }, 1000);
    };

    const stopClock = () => {
      if (secInterval) {
        clearInterval(secInterval);
        secInterval = 0;
      }
    };

    // Choreographed Auto Demo (runs while visible until user interacts)
    const DEMO_STEPS = [
      { delay: 3200, run: () => { setMode("open"); setTab("agents"); } },
      { delay: 3000, run: () => { setMode("open"); setTab("shelf"); } },
      { delay: 2800, run: () => { setMode("open"); setTab("clips"); } },
      { delay: 3200, run: () => { setMode("closed"); triggerAutoMix(); } },
      { delay: 2600, run: () => { setMode("hud"); setHud("volume", 82); } },
      { delay: 2000, run: () => { setMode("hud"); setHud("brightness", 64); } },
      { delay: 2500, run: () => { setMode("notifs"); setNotif("airpods"); } },
      { delay: 2300, run: () => { setMode("notifs"); setNotif("focus"); } },
      { delay: 2300, run: () => { setMode("notifs"); setNotif("handoff"); } },
      { delay: 3400, run: () => { setTheme("sync"); setMode("open"); setTab("home"); } },
      { delay: 3000, run: () => { setTheme("rim"); switchTrack(1); } },
      { delay: 3200, run: () => { setTheme("oled"); setMode("open"); setTab("home"); } }
    ];

    const scheduleNextDemoStep = (waitMs) => {
      clearTimeout(demoTimer);
      if (!autoDemo || !studioInView || document.hidden) return;
      demoTimer = setTimeout(() => {
        if (!autoDemo || !studioInView || document.hidden) return;
        const step = DEMO_STEPS[demoStep % DEMO_STEPS.length];
        demoStep += 1;
        step.run();
        scheduleNextDemoStep(step.delay);
      }, waitMs);
    };

    // Bind controls
    modeBtns.forEach((b) => b.addEventListener("click", () => {
      pauseAutoOnUserAction();
      setMode(b.dataset.studioMode);
    }));

    tabBtns.forEach((b) => b.addEventListener("click", () => {
      pauseAutoOnUserAction();
      setMode("open");
      setTab(b.dataset.simTab);
    }));

    themeBtns.forEach((b) => b.addEventListener("click", () => {
      pauseAutoOnUserAction();
      setTheme(b.dataset.studioTheme);
    }));

    swatchBtns.forEach((b) => b.addEventListener("click", () => {
      pauseAutoOnUserAction();
      setAccent(b.dataset.color);
    }));

    autoBtn?.addEventListener("click", () => setAutoDemo(!autoDemo));

    playBtn?.addEventListener("click", () => { pauseAutoOnUserAction(); setPlayingState(!isPlaying); });
    closedPlayChip?.addEventListener("click", () => { pauseAutoOnUserAction(); setPlayingState(!isPlaying); });
    prevBtn?.addEventListener("click", () => { pauseAutoOnUserAction(); switchTrack(-1); });
    nextBtn?.addEventListener("click", () => { pauseAutoOnUserAction(); switchTrack(1); });
    nextTrackChip?.addEventListener("click", () => { pauseAutoOnUserAction(); switchTrack(1); });
    automixBtn?.addEventListener("click", () => { pauseAutoOnUserAction(); triggerAutoMix(); });
    triggerMixChip?.addEventListener("click", () => { pauseAutoOnUserAction(); triggerAutoMix(); });
    closedMixChip?.addEventListener("click", () => { pauseAutoOnUserAction(); triggerAutoMix(); });

    ocrToolBtn?.addEventListener("click", () => {
      pauseAutoOnUserAction();
      scanEl.classList.remove("is-active");
      void scanEl.offsetWidth;
      scanEl.classList.add("is-active");
      showToast(i18n.lang === "en" ? "Text captured · Apple Vision" : "Texte capturé · Apple Vision");
    });

    caffeineToolBtn?.addEventListener("click", () => {
      pauseAutoOnUserAction();
      const on = caffeineToolBtn.classList.toggle("is-on");
      caffeineToolBtn.setAttribute("aria-pressed", String(on));
      showToast(on
        ? (i18n.lang === "en" ? "Caffeine active · Mac stays awake" : "Caffeine actif · Mac éveillé")
        : (i18n.lang === "en" ? "Caffeine off" : "Caffeine désactivé"));
    });

    timerToolBtn?.addEventListener("click", () => {
      pauseAutoOnUserAction();
      countdownActive = !countdownActive;
      timerToolBtn.classList.toggle("is-on", countdownActive);
      timerToolBtn.setAttribute("aria-pressed", String(countdownActive));
      if (countdownActive) {
        countdownRemaining = 299;
        timerToolBtn.innerHTML = `${timerBtnDefaultHTML}<span>${fmtTime(countdownRemaining)}</span>`;
      } else {
        timerToolBtn.innerHTML = timerBtnDefaultHTML;
      }
    });

    calDayEls.forEach((dayEl, idx) => {
      dayEl.addEventListener("click", () => {
        pauseAutoOnUserAction();
        calDayEls.forEach((el, j) => el.classList.toggle("is-today", j === idx));
        const ev = CAL_EVENTS[idx] || CAL_EVENTS[2];
        if (calEvTitle) calEvTitle.textContent = ev.title;
        if (calEvSub) calEvSub.textContent = ev.sub;
        if (calEvStart) calEvStart.textContent = ev.start;
        if (calEvEnd) calEvEnd.textContent = ev.end;
      });
    });

    studio.querySelector(".sim-drop-zone")?.addEventListener("click", () => {
      pauseAutoOnUserAction();
      showToast(i18n.lang === "en" ? "AirDrop ready · Drop files here" : "AirDrop prêt · Déposez vos fichiers");
    });

    studio.querySelectorAll(".sim-file-acts span").forEach((chip) => {
      chip.addEventListener("click", () => {
        pauseAutoOnUserAction();
        const act = chip.textContent.trim();
        const file = chip.closest(".sim-file")?.querySelector("b")?.textContent || "File";
        showToast(`${act} · ${file} ✓`);
      });
    });

    studio.querySelectorAll(".sim-clip-card").forEach((card) => {
      card.addEventListener("click", () => {
        pauseAutoOnUserAction();
        showToast(i18n.lang === "en" ? "Copied from Clips ✓" : "Copié depuis Clips ✓");
      });
    });

    hudBtns.forEach((b) => b.addEventListener("click", () => {
      pauseAutoOnUserAction();
      setHud(b.dataset.hudKind, b.dataset.hudKind === "brightness" ? 76 : 68);
    }));

    hudSlider?.addEventListener("input", () => {
      pauseAutoOnUserAction();
      setHud(hudKind, Number(hudSlider.value));
    });

    notifBtns.forEach((b) => b.addEventListener("click", () => {
      pauseAutoOnUserAction();
      setNotif(b.dataset.notifKind);
    }));

    i18n.onChange(() => {
      setHud(hudKind, hudValue);
      setNotif(notifKind);
    });

    // Visibility & lifecycle gating (zero idle CPU when scrolled away or tab hidden)
    const onStudioVisibility = (visible) => {
      studioInView = visible;
      studio.classList.toggle("is-inview", visible && !document.hidden);
      if (visible && !document.hidden) {
        startClock();
        syncSpectrumLoop();
        if (autoDemo) scheduleNextDemoStep(2200);
      } else {
        stopClock();
        stopSpectrum();
        clearTimeout(demoTimer);
      }
    };

    if ("IntersectionObserver" in window) {
      new IntersectionObserver(([entry]) => {
        onStudioVisibility(entry.isIntersecting);
      }, { threshold: 0.2 }).observe(studio);
    } else {
      onStudioVisibility(true);
    }

    document.addEventListener("visibilitychange", () => {
      onStudioVisibility(studioInView);
    });

    // Initial render
    applyTrack(false);
    setMode("open");
    setTab("home");
    setTheme("oled");
    setHud("volume", 68);
    setNotif("airpods");
    setAutoDemo(!reduceMotion);
  }

  /* Pause Bento micro-animations when scrolled offscreen */
  const bentoCore = document.querySelector(".bento-core");
  if (bentoCore && "IntersectionObserver" in window) {
    new IntersectionObserver(([entry]) => {
      bentoCore.classList.toggle("is-inview", entry.isIntersecting);
    }, { threshold: 0.1 }).observe(bentoCore);
  } else if (bentoCore) {
    bentoCore.classList.add("is-inview");
  }

  const writeClipboard = async (text) => {
    if (navigator.clipboard?.writeText) {
      try {
        await navigator.clipboard.writeText(text);
        return;
      } catch {}
    }
    const ta = document.createElement("textarea");
    ta.value = text;
    ta.setAttribute("readonly", "");
    ta.style.position = "fixed";
    ta.style.opacity = "0";
    document.body.appendChild(ta);
    ta.select();
    const ok = document.execCommand("copy");
    ta.remove();
    if (!ok) throw new Error("copy failed");
  };

  document.querySelectorAll(".copy[data-copy]").forEach((copyBtn) => {
    const cmd = document.getElementById(copyBtn.dataset.copy);
    if (!cmd) return;
    copyBtn.addEventListener("click", async () => {
      try {
        await writeClipboard(cmd.textContent.trim());
        copyBtn.textContent = t("copy.done");
      } catch {
        copyBtn.textContent = t("copy.fail");
      }
      setTimeout(() => { copyBtn.textContent = t("inst.copy"); }, 1600);
    });
  });

  document.querySelectorAll(".doc-copy[data-copy-text], .cmd-copy[data-copy-text]").forEach((btn) => {
    let timer = 0;
    const labelSpan = btn.querySelector("span");
    const reset = () => {
      btn.classList.remove("is-copied");
      if (labelSpan) labelSpan.textContent = t("inst.copy");
      btn.setAttribute("aria-label", t("inst.copy"));
    };
    btn.addEventListener("click", async () => {
      const value = btn.dataset.copyText || "";
      if (!value) return;
      clearTimeout(timer);
      try {
        await writeClipboard(value);
        btn.classList.add("is-copied");
        if (labelSpan) labelSpan.textContent = t("copy.done");
        btn.setAttribute("aria-label", t("copy.done"));
      } catch {
        if (labelSpan) labelSpan.textContent = t("copy.fail");
      }
      timer = setTimeout(reset, 1600);
    });
    i18n.onChange(() => {
      if (!btn.classList.contains("is-copied")) reset();
    });
  });

  const revealEls = document.querySelectorAll(".reveal");
  if ("IntersectionObserver" in window && !reduceMotion) {
    const io = new IntersectionObserver((entries) => {
      entries
        .filter((e) => e.isIntersecting)
        .sort((a, b) => a.boundingClientRect.top - b.boundingClientRect.top || a.boundingClientRect.left - b.boundingClientRect.left)
        .forEach((e, i) => {
          e.target.style.setProperty("--reveal-delay", `${Math.min(i, 4) * 45}ms`);
          e.target.classList.add("in");
          e.target.addEventListener("transitionend", () => e.target.style.removeProperty("--reveal-delay"), { once: true });
          io.unobserve(e.target);
        });
    }, { threshold: 0, rootMargin: "0px 0px -8% 0px" });
    revealEls.forEach((el) => io.observe(el));
  } else {
    revealEls.forEach((el) => el.classList.add("in"));
  }

  const ease = "cubic-bezier(0.22, 1, 0.36, 1)";
  const sheet = "cubic-bezier(0.32, 0.72, 0, 1)";
  document.querySelectorAll(".faq details").forEach((d) => {
    const summary = d.querySelector("summary");
    const content = d.querySelector("summary ~ *");
    if (!summary) return;

    let isOpen = d.open;
    let heightAnim = null;
    let contentAnim = null;
    let span = 0;
    let pressTimer = 0;
    let releaseTimer = 0;
    let startX = 0;
    let startY = 0;
    let moved = false;

    d.classList.toggle("is-open", isOpen);

    // Enables native :active states on quick taps in iOS Safari
    summary.addEventListener("touchstart", () => {}, { passive: true });

    const clearPress = () => {
      clearTimeout(pressTimer);
      clearTimeout(releaseTimer);
      d.classList.remove("is-pressed");
    };

    summary.addEventListener("pointerdown", (e) => {
      if (reduceMotionQuery.matches) return;
      if (e.pointerType === "mouse" && e.button !== 0) return;
      clearTimeout(pressTimer);
      clearTimeout(releaseTimer);
      moved = false;
      startX = e.clientX;
      startY = e.clientY;
      if (e.pointerType === "touch") {
        pressTimer = setTimeout(() => { d.classList.add("is-pressed"); }, 40);
      } else {
        d.classList.add("is-pressed");
      }
    });

    summary.addEventListener("pointermove", (e) => {
      if (!moved && Math.hypot(e.clientX - startX, e.clientY - startY) > 8) {
        moved = true;
        clearPress();
      }
    });

    summary.addEventListener("pointercancel", clearPress);
    summary.addEventListener("pointerleave", (e) => {
      if (e.pointerType === "mouse") clearPress();
    });

    summary.addEventListener("pointerup", (e) => {
      clearTimeout(pressTimer);
      if (reduceMotionQuery.matches || moved) {
        clearPress();
        return;
      }
      if (e.pointerType === "touch") {
        if (!d.classList.contains("is-pressed")) d.classList.add("is-pressed");
        releaseTimer = setTimeout(() => { d.classList.remove("is-pressed"); }, 95);
      } else {
        clearPress();
      }
    });

    summary.addEventListener("click", (e) => {
      e.preventDefault();
      const expanding = !isOpen;
      isOpen = expanding;
      d.classList.toggle("is-open", isOpen);

      if (!d.animate) {
        d.open = isOpen;
        return;
      }

      if (reduceMotionQuery.matches) {
        const curOpacity = content && contentAnim
          ? parseFloat(getComputedStyle(content).opacity)
          : (expanding ? 0 : 1);
        heightAnim?.cancel();
        heightAnim = null;
        contentAnim?.cancel();
        contentAnim = null;

        if (expanding) {
          d.open = true;
          if (content) {
            const anim = content.animate(
              { opacity: [Number.isFinite(curOpacity) ? curOpacity : 0, 1] },
              { duration: 200, easing: "ease" }
            );
            contentAnim = anim;
            anim.onfinish = () => { if (contentAnim === anim) contentAnim = null; };
          }
        } else if (content) {
          const anim = content.animate(
            { opacity: [Number.isFinite(curOpacity) ? curOpacity : 1, 0] },
            { duration: 160, easing: "ease", fill: "forwards" }
          );
          contentAnim = anim;
          anim.onfinish = () => {
            if (contentAnim !== anim) return;
            contentAnim = null;
            if (!isOpen) d.open = false;
            anim.cancel();
          };
        } else {
          d.open = false;
        }
        return;
      }

      const wasAnimating = Boolean(heightAnim || contentAnim);

      // Read live presentation values before cancelling running animations
      let fromHeight;
      if (heightAnim) {
        try {
          heightAnim.commitStyles();
          fromHeight = parseFloat(d.style.height);
        } catch {}
        if (!Number.isFinite(fromHeight)) fromHeight = parseFloat(getComputedStyle(d).height);
        heightAnim.cancel();
        d.style.height = "";
        heightAnim = null;
      } else {
        fromHeight = parseFloat(getComputedStyle(d).height);
      }

      let fromOpacity = expanding ? 0 : 1;
      let fromTransform = expanding ? "translateY(-6px)" : "translateY(0px)";
      if (content && contentAnim) {
        const cs = getComputedStyle(content);
        const op = parseFloat(cs.opacity);
        if (Number.isFinite(op)) fromOpacity = op;
        fromTransform = cs.transform === "none" ? "translateY(0px)" : cs.transform;
        contentAnim.cancel();
        contentAnim = null;
      }

      let toHeight;
      if (expanding) {
        d.open = true;
        toHeight = parseFloat(getComputedStyle(d).height);
      } else {
        const dCs = getComputedStyle(d);
        toHeight =
          parseFloat(getComputedStyle(summary).height) +
          parseFloat(dCs.paddingTop) +
          parseFloat(dCs.paddingBottom) +
          parseFloat(dCs.borderTopWidth) +
          parseFloat(dCs.borderBottomWidth);
      }

      const delta = Math.abs(toHeight - fromHeight);
      if (!wasAnimating) span = delta;
      else if (delta > span) span = delta;
      const ratio = span > 0 ? Math.min(1, delta / span) : 1;
      const scaleDuration = (base) => Math.max(150, Math.round(base * (0.4 + 0.6 * ratio)));

      const heightDelay = expanding ? 0 : (fromOpacity > 0.15 ? 40 : 0);
      const heightDuration = scaleDuration(expanding ? 300 : 240);

      const hAnim = d.animate(
        { height: [`${fromHeight}px`, `${toHeight}px`] },
        { duration: heightDuration, delay: heightDelay, easing: ease, fill: "backwards" }
      );
      heightAnim = hAnim;

      let cAnim = null;
      if (content) {
        if (expanding) {
          const contentDelay = fromOpacity < 0.05 && delta > 20 ? 50 : 0;
          const contentDuration = Math.max(140, Math.round(240 * Math.max(0.4, 1 - fromOpacity)));
          cAnim = content.animate(
            {
              opacity: [fromOpacity, 1],
              transform: [fromTransform, "translateY(0px)"]
            },
            { duration: contentDuration, delay: contentDelay, easing: sheet, fill: "backwards" }
          );
          contentAnim = cAnim;
          cAnim.onfinish = () => { if (contentAnim === cAnim) contentAnim = null; };
        } else {
          const contentDuration = Math.max(60, Math.round(130 * Math.max(0.2, fromOpacity)));
          cAnim = content.animate(
            {
              opacity: [fromOpacity, 0],
              transform: [fromTransform, "translateY(-4px)"]
            },
            { duration: contentDuration, easing: "ease-out", fill: "forwards" }
          );
          contentAnim = cAnim;
        }
      }

      hAnim.onfinish = () => {
        if (heightAnim !== hAnim) return;
        heightAnim = null;
        if (!isOpen) {
          // Collapse is complete: hide content in DOM before cancelling forwards-fill
          d.open = false;
          if (contentAnim === cAnim) {
            cAnim?.cancel();
            contentAnim = null;
          }
        }
      };
    });
  });
})();
