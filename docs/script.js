(() => {
  document.documentElement.classList.add("js");
  const reduceMotionQuery = window.matchMedia("(prefers-reduced-motion: reduce)");
  const reduceMotion = reduceMotionQuery.matches;
  const i18n = window.gnI18n || { t: (k) => k, onChange: () => {} };
  const t = i18n.t;

  const root = document.documentElement;
  const isSafariMac = root.classList.contains("safari-mac");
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

    const applyHeroSurface = (atHero) => {
      nav?.classList.toggle("light", !atHero);
      root.classList.toggle("at-hero", atHero);
      if (themeMeta) themeMeta.content = atHero ? "#070910" : "#f5f5f7";
    };
    applyHeroSurface(window.scrollY < hero.offsetHeight - 60);

    new IntersectionObserver(([entry]) => {
      applyHeroSurface(entry.isIntersecting);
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
      const scrollY = Math.max(0, window.scrollY);
      const direction = scrollY >= lastScrollY ? 1 : -1;
      lastScrollY = scrollY;

      const isCompact = lastCompact ? scrollY > 44 : scrollY > 96;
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
        if (lastSectionId !== null && sectionWrap && !reduceMotion && !isSafariMac && sectionWrap.animate) {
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

    let railPlayTimer = 0;
    new IntersectionObserver(([entry]) => {
      clearTimeout(railPlayTimer);
      inView = entry.isIntersecting;
      if (inView) {
        railPlayTimer = setTimeout(syncPlayback, 180);
      } else {
        syncPlayback();
      }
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

  /* ---------- Notch Live Preview (1:1 Hardware & SwiftUI Engine) ---------- */
  const studio = document.getElementById("live-studio");
  if (studio) {
    const stage = document.getElementById("studio-stage");
    const simNotch = document.getElementById("sim-notch");
    const TRACKS = [
      { title: "Love Is A Long Road", artist: "Tom Petty · GTA VI", shortArtist: "Tom Petty", dur: 210, pos: 102, rgb: "218 82 132", art: "assets/studio-cover.jpg", lockBg: "assets/studio-lock-1.jpg", lyrics: ["There was a girl I knew, she said she cared about me", "She tried to make my world the way she thought it should be", "Yeah, we were desperate then to have each other to hold", "But love is a long, long road"] },
      { title: "Midnight City", artist: "M83 · Hurry Up, We're Dreaming", shortArtist: "M83", dur: 243, pos: 84, rgb: "129 140 248", art: "assets/studio-cover-2.jpg", lockBg: "assets/studio-lock-2.jpg", lyrics: ["Waiting in a car, waiting for a ride in the dark", "The night city grows, look and see her eyes, they glow", "Waiting in a car, waiting for the right time"] },
      { title: "Holocene", artist: "Bon Iver · Alpine Sessions", shortArtist: "Bon Iver", dur: 336, pos: 128, rgb: "96 165 250", art: "assets/studio-cover-3.jpg", lockBg: "assets/studio-lock-3.jpg", lyrics: ["Someway, baby, it's part of me, apart from me", "You're laying waste to Halloween", "And at once I knew I was not magnificent"] }
    ];
    const CAL_DAYS = [
      { dFr: "LUN", dEn: "MON", n: "23", evts: [["Design Review · Notch", "10:30"], ["Release v1.8.4 DMG", "16:00"]] },
      { dFr: "MAR", dEn: "TUE", n: "24", evts: [["CoreAudio Latency Sync", "11:00"], ["Lock Screen Lyrics QA", "15:30"]] },
      { dFr: "MER", dEn: "WED", n: "25", evts: [["Winter Break", "All day"]] },
      { dFr: "JEU", dEn: "THU", n: "26", evts: [["Claude Code Hook PR", "14:00"]] },
      { dFr: "VEN", dEn: "FRI", n: "27", evts: [["Safari Compositor Bench", "09:30"], ["Ship Homebrew Cask", "17:00"]] }
    ];
    const CLIPS_DATA = [
      { id: 1, kind: "Swift", pinned: true, text: "brew install --cask adrielakak/tap/gravitynotch" },
      { id: 2, kind: "URL", pinned: false, text: "https://github.com/adrielakak/GravityNotch/releases" },
      { id: 3, kind: "Color", pinned: false, color: "#1219ed", text: "#1219ED · Ultramarine" }
    ];
    const AGENTS_DATA = [
      { id: "claude", pill: "Claude · adriel", name: "Claude Code", ws: "BoringNotch · main", logo: "✻", color: "#d97757", state: "Editing", ctx: "42.8K / 200K · 21%", pct: 21, edits: "6 files", cache: "94%", out: "3.1K", hdr: "Progress · Step #12", file: "NotchView.swift", add: "+148", del: "-32", steps: [["Read NotchCustomizationModels.swift", "0.4s", false], ["Patch 6-bar spectrogram smoothing", "1.8s", false], ["Verify LockScreen lyrics transition", null, true]] },
      { id: "agy", pill: "AGY · Antigravity", name: "Antigravity", ws: "docs · safari-fix", logo: "✦", color: "#3b82f6", state: "Thinking", ctx: "68.4K / 1M · 7%", pct: 14, edits: "3 files", cache: "97%", out: "1.9K", hdr: "Progress · Step #8", file: "styles.css", add: "+96", del: "-142", steps: [["Audit WebKit layer promotion tree", "0.6s", false], ["Remove :not(.in) will-change teardown", "1.1s", false], ["Run headless CDP frame check", null, true]] },
      { id: "codex", pill: "Codex · core", name: "Codex CLI", ws: "AppleMusic · ipc", logo: "⌘", color: "#a855f7", state: "Testing", ctx: "29.1K / 128K · 23%", pct: 23, edits: "2 files", cache: "89%", out: "1.2K", hdr: "Progress · Step #5", file: "MusicController.swift", add: "+54", del: "-11", steps: [["Inspect MediaRemote track change hook", "0.3s", false], ["Crossfade artwork without white flash", "0.9s", false], ["xcodebuild test -scheme GravityNotch", null, true]] }
    ];
    const HUD_META = {
      volume: { key: "studio.hud.vol", val: 68, svg: '<svg viewBox="0 0 20 20" width="15" height="15"><path d="M3.5 7.5h3.2l4.3-3.5v12l-4.3-3.5H3.5z" fill="currentColor"/><path d="M13.5 7.2a4 4 0 0 1 0 5.6M15.6 5.1a7 7 0 0 1 0 9.8" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"/></svg>' },
      brightness: { key: "studio.hud.bright", val: 82, svg: '<svg viewBox="0 0 20 20" width="15" height="15"><circle cx="10" cy="10" r="3.6" fill="currentColor"/><path d="M10 2.3v2.1M10 15.6v2.1M2.3 10h2.1M15.6 10h2.1M4.6 4.6l1.5 1.5M13.9 13.9l1.5 1.5M15.4 4.6l-1.5 1.5M6.1 13.9l-1.5 1.5" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"/></svg>' },
      backlight: { key: "studio.hud.kb", val: 54, svg: '<svg viewBox="0 0 20 20" width="15" height="15"><path d="M4 14.5h12M6 11.5h8M10 4.5v2.2M5.2 6.5l1.4 1.4M14.8 6.5l-1.4 1.4" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"/></svg>' },
      capslock: { key: "studio.hud.caps", val: 100, svg: '<svg viewBox="0 0 20 20" width="15" height="15"><path d="M10 3.5 3.8 10h3.7v4h5v-4h3.7zM6.5 16.5h7" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linejoin="round"/></svg>' }
    };
    const mkRing = (pct) => {
      const c = 2 * Math.PI * 8, off = c * (1 - pct / 100);
      return `<span class="sim-ring-svg"><svg viewBox="0 0 20 20" width="20" height="20"><circle cx="10" cy="10" r="8" fill="none" stroke="rgba(255,255,255,0.18)" stroke-width="2"/><circle cx="10" cy="10" r="8" fill="none" stroke="#29d95c" stroke-width="2" stroke-linecap="round" stroke-dasharray="${c.toFixed(1)}" stroke-dashoffset="${off.toFixed(1)}"/></svg><b>${pct}</b></span>`;
    };
    const NOTIF_META = {
      airpods: {
        tKey: "studio.n.airpods.t", sKey: "studio.n.airpods.s", icoColor: "#fff", subColor: "rgba(255,255,255,0.65)",
        svg: '<svg viewBox="0 0 24 24" width="16" height="16"><path d="M7.5 4.5a3.5 3.5 0 0 0-3.5 3.5v1.3A3.5 3.5 0 0 0 6 12.4V19a1.4 1.4 0 0 0 2.8 0V8a3.5 3.5 0 0 0-1.3-3.5zm9 0A3.5 3.5 0 0 1 20 8v1.3a3.5 3.5 0 0 1-2 3.1V19a1.4 1.4 0 0 1-2.8 0V8a3.5 3.5 0 0 1 1.3-3.5z" fill="currentColor"/></svg>',
        endHtml: () => mkRing(94)
      },
      focus: {
        tKey: "studio.n.focus.t", sKey: () => focusBadge ? "studio.n.focus.on" : "studio.n.focus.off",
        icoColor: () => focusBadge ? "#877aff" : "rgba(255,255,255,0.55)", subColor: () => focusBadge ? "#877aff" : "rgba(255,255,255,0.55)",
        svg: '<svg viewBox="0 0 24 24" width="15" height="15"><path d="M14.5 3.5a7.5 7.5 0 1 0 6 12A6.5 6.5 0 0 1 14.5 3.5z" fill="currentColor"/></svg>',
        endHtml: () => `<span class="sim-glow-dot" style="background:${focusBadge ? "#877aff" : "rgba(255,255,255,0.45)"};box-shadow:0 0 6px ${focusBadge ? "#877aff" : "transparent"}"></span>`
      },
      handoff: {
        tKey: "studio.n.handoff.t", sKey: "studio.n.handoff.s", icoColor: "#5cc7ff", subColor: "#5cc7ff",
        svg: '<svg viewBox="0 0 24 24" width="15" height="15"><rect x="6.5" y="3" width="11" height="18" rx="2.5" fill="none" stroke="currentColor" stroke-width="1.8"/><path d="M10.2 6h3.6" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/></svg>',
        endHtml: () => '<svg viewBox="0 0 20 20" width="14" height="14" style="color:#5cc7ff"><rect x="4.5" y="4" width="11" height="13" rx="2" fill="none" stroke="currentColor" stroke-width="1.7"/><path d="M7.5 4V3a1 1 0 0 1 1-1h3a1 1 0 0 1 1 1v1M7.3 9h5.4M7.3 12.2h3.6" stroke="currentColor" stroke-width="1.5" stroke-linecap="round"/></svg>'
      },
      charging: {
        tKey: "studio.n.charge.t", sKey: "studio.n.charge.s", icoColor: "#34d399", subColor: "rgba(255,255,255,0.78)",
        svg: '<svg viewBox="0 0 24 24" width="14" height="14"><path d="M13 2.5 5.8 13h5.1l-1 8.5L18.2 11h-5.1z" fill="currentColor"/></svg>',
        endHtml: () => '<svg viewBox="0 0 24 12" width="22" height="11"><rect x="1" y="1" width="18" height="10" rx="2.6" fill="none" stroke="rgba(255,255,255,0.75)" stroke-width="1.4"/><rect x="2.8" y="2.8" width="12.5" height="6.4" rx="1.2" fill="#34d399"/><path d="M20.5 4v4a1.6 1.6 0 0 0 0-4z" fill="rgba(255,255,255,0.65)"/></svg>'
      }
    };
    const SHELF_ITEMS = [
      { name: "NotchShot.png", img: "assets/studio-cover.jpg", sel: true },
      { name: "Cover35mm.jpg", img: "assets/studio-cover-2.jpg", sel: false }
    ];
    let mode = "closed", tab = "home", side = "queue", trackIdx = 0, isPlaying = true, shuffleOn = false;
    let trackSec = TRACKS[0].pos, lyricIdx = 0, wordProg = 0.45, autoMixOn = false, sneakPeek = true, focusBadge = false;
    let calIdx = 0, audioId = "airpods", cafActive = false, cafInf = false, cafMins = 60;
    let tmrTotal = 1500, tmrLeft = 1500, tmrPhase = "idle";
    let agentIdx = 0, agentLiveSec = 14, hudKind = "volume", hudVal = 68, capsOn = true, notifKind = "airpods", lockLayout = "full";
    let studioVisible = false, pinnedOpen = false, isDraggingFile = false, justDropped = false;
    let toastTimer = 0, mixTimer = 0, leaveTimer = 0, transientTimer = 0;

    const $ = (id) => document.getElementById(id);
    const hideHint = () => $("sim-hint")?.classList.add("is-gone");
    const fmt = (s) => { const m = Math.floor(Math.abs(s) / 60), r = Math.floor(Math.abs(s) % 60); return `${s < 0 ? "-" : ""}${m}:${String(r).padStart(2, "0")}`; };
    const fmtCaf = (m) => m < 60 ? `${m} min` : (m % 60 === 0 ? `${m / 60} h` : `${Math.floor(m / 60)} h ${String(m % 60).padStart(2, "0")}`);
    const renderShelf = () => {
      const box = $("sim-shelf-files"); if (!box) return;
      box.innerHTML = SHELF_ITEMS.map((it, i) => `<button class="sim-sitem${it.sel ? " is-sel" : ""}" type="button" data-sidx="${i}"><img src="${it.img}" alt="" width="46" height="46"><span>${it.name}</span></button>`).join("");
    };
    const syncTimerUI = () => {
      const active = tmrPhase !== "idle";
      if ($("sim-tmr-readout")) $("sim-tmr-readout").textContent = fmt(tmrLeft);
      if ($("sim-wt-val")) $("sim-wt-val").textContent = fmt(tmrLeft);
      if ($("sim-timer-chip")) { $("sim-timer-chip").hidden = !active; $("sim-timer-chip").textContent = fmt(tmrLeft); }
      if ($("sim-tmr-toggle")) $("sim-tmr-toggle").textContent = t(tmrPhase === "running" ? "studio.timer.pause" : (tmrPhase === "paused" ? "studio.timer.resume" : "studio.timer.start"));
      $("sim-view-timer")?.classList.toggle("is-paused", tmrPhase === "paused");
    };
    const syncCafUI = () => {
      if ($("sim-caf-readout")) $("sim-caf-readout").textContent = cafInf ? "∞" : fmtCaf(cafMins);
      $("sim-caf-inf")?.classList.toggle("is-on", cafInf);
      if ($("sim-caf-toggle")) $("sim-caf-toggle").textContent = t(cafActive ? "studio.caf.off" : "studio.caf.on");
      studio.querySelector('[data-tool="caffeine"]')?.classList.toggle("is-amber", cafActive);
    };
    const TABS_META = {
      home: { svg: '<svg viewBox="0 0 20 20" width="14" height="14"><path d="M3.2 9.2 10 3.6l6.8 5.6v6.6a1.2 1.2 0 0 1-1.2 1.2h-3.6v-4.5H8V17H4.4a1.2 1.2 0 0 1-1.2-1.2z" fill="currentColor"/></svg>' },
      shelf: { key: "studio.item.shelf", svg: '<svg viewBox="0 0 20 20" width="14" height="14"><path d="M3 8.4 5.1 4.5h9.8L17 8.4v6.6a1.5 1.5 0 0 1-1.5 1.5h-11A1.5 1.5 0 0 1 3 15z" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linejoin="round"/><path d="M3.2 9h4.1l.9 1.7h3.6l.9-1.7h4.1" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linejoin="round"/></svg>' },
      clips: { key: "studio.item.clips", svg: '<svg viewBox="0 0 20 20" width="14" height="14"><rect x="4.5" y="4" width="11" height="13" rx="2" fill="none" stroke="currentColor" stroke-width="1.6"/><path d="M7.5 4V3.2a1 1 0 0 1 1-1h3a1 1 0 0 1 1 1V4M7.3 9h5.4M7.3 12.2h3.6" stroke="currentColor" stroke-width="1.5" stroke-linecap="round"/></svg>' },
      agents: { key: "studio.item.agents", svg: '<svg viewBox="0 0 20 20" width="14" height="14"><rect x="2.8" y="4" width="14.4" height="12" rx="2.2" fill="none" stroke="currentColor" stroke-width="1.6"/><path d="M6.2 8.2 8.3 10l-2.1 1.8M10.2 12h3.4" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/></svg>' }
    };
    const TOOLS_META = {
      mirror: { key: "studio.item.mirror", svg: '<svg viewBox="0 0 20 20" width="13" height="13"><rect x="2.5" y="5" width="11" height="10" rx="2" fill="none" stroke="currentColor" stroke-width="1.6"/><path d="m13.5 8.6 4-2.2v7.2l-4-2.2z" fill="currentColor"/></svg>' },
      ocr: { key: "studio.item.ocr", svg: '<svg viewBox="0 0 20 20" width="13" height="13"><path d="M3.5 6.8V4.8A1.3 1.3 0 0 1 4.8 3.5h2M13.2 3.5h2a1.3 1.3 0 0 1 1.3 1.3v2M16.5 13.2v2a1.3 1.3 0 0 1-1.3 1.3h-2M6.8 16.5h-2a1.3 1.3 0 0 1-1.3-1.3v-2M6.8 10h6.4" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"/></svg>' },
      caffeine: { key: "studio.item.caffeine", svg: '<svg viewBox="0 0 20 20" width="13" height="13"><path d="M4 8h9.5v4.2a4.3 4.3 0 0 1-4.3 4.3H8.3A4.3 4.3 0 0 1 4 12.2z" fill="currentColor"/><path d="M13.5 9h1.3a2 2 0 0 1 0 4h-1.3" fill="none" stroke="currentColor" stroke-width="1.5"/></svg>' },
      timer: { key: "studio.item.timer", svg: '<svg viewBox="0 0 20 20" width="13" height="13"><circle cx="10" cy="11.2" r="5.8" fill="none" stroke="currentColor" stroke-width="1.6"/><path d="M10 11.2V8M8.3 2.8h3.4" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"/></svg>' },
      battery: { key: "studio.item.battery", svg: '<svg viewBox="0 0 22 11" width="16" height="8"><rect x="0.8" y="0.8" width="17.4" height="9.4" rx="2.4" fill="none" stroke="currentColor" stroke-width="1.4" opacity="0.72"/><rect x="2.5" y="2.5" width="13.5" height="6" rx="1.2" fill="#34d399"/><path d="M19.5 3.6v3.8a1.6 1.6 0 0 0 0-3.8z" fill="currentColor" opacity="0.65"/></svg>' }
    };
    const CTRL_META = {
      shuffle: { key: "studio.c.shuffle", svg: '<svg viewBox="0 0 24 24" width="14" height="14"><path d="M16 3h5v5M4 20 21 3M21 16v5h-5M15 15l6 6M4 4l5 5" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>' },
      prev: { key: "studio.c.prev", svg: '<svg viewBox="0 0 24 24" width="16" height="16"><path d="M6 6h2.2v12H6zm3.8 6 9.2 6V6z" fill="currentColor"/></svg>' },
      play: { key: "studio.c.play", svg: '<svg class="mc-pause" viewBox="0 0 24 24" width="19" height="19"><rect x="6.5" y="5" width="3.8" height="14" rx="1.1" fill="currentColor"/><rect x="13.7" y="5" width="3.8" height="14" rx="1.1" fill="currentColor"/></svg><svg class="mc-play" viewBox="0 0 24 24" width="19" height="19"><path d="M8 5.4v13.2a1 1 0 0 0 1.52.85l10.6-6.6a1 1 0 0 0 0-1.7L9.52 4.55A1 1 0 0 0 8 5.4z" fill="currentColor"/></svg>', palSvg: '<svg viewBox="0 0 24 24" width="16" height="16"><path d="M5 6.5v11l8.5-5.5zM16 6.5h2v11h-2zM20 6.5h2v11h-2z" fill="currentColor"/></svg>' },
      next: { key: "studio.c.next", svg: '<svg viewBox="0 0 24 24" width="16" height="16"><path d="M15.8 6H18v12h-2.2zM5 18l9.2-6L5 6z" fill="currentColor"/></svg>' },
      queue: { key: "studio.c.queue", svg: '<svg viewBox="0 0 24 24" width="15" height="15"><path d="M4 6h11M4 11h11M4 16h7M17 14v6l4.5-3z" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>' },
      repeat: { key: "studio.c.repeat", svg: '<svg viewBox="0 0 24 24" width="14" height="14"><path d="M17 2l4 4-4 4M3 11V9a4 4 0 0 1 4-4h14M7 22l-4-4 4-4M21 13v2a4 4 0 0 1-4 4H3" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>' },
      fav: { key: "studio.c.fav", svg: '<svg viewBox="0 0 24 24" width="15" height="15"><path d="M12 20.4S4 15.2 4 9.5a4.5 4.5 0 0 1 8-2.8A4.5 4.5 0 0 1 20 9.5c0 5.7-8 10.9-8 10.9z" fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round"/></svg>' },
      vol: { key: "studio.c.vol", svg: '<svg viewBox="0 0 24 24" width="15" height="15"><path d="M5 9.5h3.8L14 5.2v13.6L8.8 14.5H5z" fill="currentColor"/><path d="M17.2 9.2a4.2 4.2 0 0 1 0 5.6" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round"/></svg>' },
      audio: { key: "studio.c.audio", svg: '<svg viewBox="0 0 24 24" width="15" height="15"><path d="M12 4a8 8 0 0 1 8 8 7.9 7.9 0 0 1-2.3 5.6l-1.4-1.4A6 6 0 1 0 6 12c0 1.6.6 3.1 1.7 4.2l-1.4 1.4A7.9 7.9 0 0 1 4 12a8 8 0 0 1 8-8zm0 4a4 4 0 0 1 2.8 6.8l-1.4-1.4a2 2 0 1 0-2.8 0l-1.4 1.4A4 4 0 0 1 12 8zm0 3.2a1.2 1.2 0 0 1 1.2 1.2V20h-2.4v-7.6A1.2 1.2 0 0 1 12 11.2z" fill="currentColor"/></svg>' }
    };
    const DEF_TABS = ["home", "shelf", "clips", "agents"];
    const DEF_TOOLS = ["mirror", "ocr", "caffeine", "timer", "battery"];
    const DEF_SLOTS = ["shuffle", "prev", "play", "next", "audio", "queue"];
    let tabsOrder = [...DEF_TABS], hiddenTabs = new Set();
    let toolsOrder = [...DEF_TOOLS], hiddenTools = new Set(["battery"]);
    let musicSlots = [...DEF_SLOTS], repeatOn = false, favOn = false, palOpen = false;

    const renderHeaderStudio = () => {
      const tb = $("sim-tabs"), tl = $("sim-hdr-tools");
      if (tb) tb.innerHTML = tabsOrder.filter((id) => !hiddenTabs.has(id)).map((id) => `<button class="sim-tab${tab === id ? " is-active" : ""}" type="button" draggable="true" data-drag="tab:${id}" data-tab="${id}" aria-label="${id}">${TABS_META[id].svg}${id !== "home" ? `<span class="sim-x" data-hide-tab="${id}" role="button" aria-label="Hide">×</span>` : ""}</button>`).join("");
      if (tl) tl.innerHTML = toolsOrder.filter((id) => !hiddenTools.has(id)).map((id) => {
        if (id === "battery") return `<span class="sim-bat" draggable="true" data-drag="tool:battery"><span>94%</span>${TOOLS_META.battery.svg}<span class="sim-x" data-hide-tool="battery" role="button" aria-label="Hide">×</span></span>`;
        const extra = id === "timer" ? `<small id="sim-timer-chip"${tmrPhase === "idle" ? " hidden" : ""}>${fmt(tmrLeft)}</small>` : "";
        const cls = `sim-tool${id === "caffeine" && cafActive ? " is-amber" : ""}${(tab === id || side === id) ? " is-active" : ""}`;
        return `<button class="${cls}" type="button" draggable="true" data-drag="tool:${id}" data-tool="${id}" aria-label="${id}">${TOOLS_META[id].svg}${extra}<span class="sim-x" data-hide-tool="${id}" role="button" aria-label="Hide">×</span></button>`;
      }).join("");
      const hidden = [...tabsOrder.filter((id) => hiddenTabs.has(id)).map((id) => ({ kind: "tab", id, m: TABS_META[id] })), ...toolsOrder.filter((id) => hiddenTools.has(id)).map((id) => ({ kind: "tool", id, m: TOOLS_META[id] }))];
      if ($("sim-ed-hint")) $("sim-ed-hint").hidden = hidden.length > 0;
      if ($("sim-add-pills")) $("sim-add-pills").hidden = hidden.length === 0;
      if ($("sim-add-list")) $("sim-add-list").innerHTML = hidden.map((h) => `<button class="sdock-add-pill" type="button" data-add-${h.kind}="${h.id}">${h.m.svg}<span>${t(h.m.key)}</span></button>`).join("");
    };

    const renderMusicSlots = () => {
      const box = $("sim-m-ctrls"); if (!box) return;
      box.innerHTML = musicSlots.map((id, idx) => {
        if (!id) return `<button class="sim-mc is-empty" type="button" data-slot="${idx}" aria-label="Empty slot">+</button>`;
        const on = (id === "shuffle" && shuffleOn) || (id === "repeat" && repeatOn) || (id === "audio" && side === "audio") || (id === "queue" && (side === "queue" || side === "calendar"));
        const cls = `sim-mc${id === "play" ? " sim-mc-play" : ""}${on ? " is-on" : ""}${id === "fav" && favOn ? " is-fav" : ""}`;
        return `<button class="${cls}" type="button" draggable="true" data-drag="slot:${idx}" data-slot="${idx}" data-mctrl="${id}" aria-label="${t(CTRL_META[id].key)}">${CTRL_META[id].svg}<span class="sim-x" data-clear-slot="${idx}" role="button" aria-label="Remove">×</span></button>`;
      }).join("");
    };

    const renderControlsPalette = () => {
      const grid = $("sim-pal-grid"); if (!grid) return;
      grid.innerHTML = Object.entries(CTRL_META).map(([id, m]) => `<button class="sdock-pal-item" type="button" draggable="true" data-drag="control:${id}" data-pal-ctrl="${id}"><span class="sdock-pal-ico">${m.palSvg || m.svg}</span><span>${t(m.key)}</span></button>`).join("");
    };

    const showToast = (msg) => {
      const el = $("sim-toast"); if (!el) return;
      el.textContent = msg; el.hidden = false;
      clearTimeout(toastTimer); toastTimer = setTimeout(() => { el.hidden = true; }, 2000);
    };

    const renderLockLyrics = () => {
      const lines = TRACKS[trackIdx].lyrics;
      const box = $("sim-lock-lyrics");
      if (box) {
        box.innerHTML = lines.map((ln, idx) => {
          if (idx !== lyricIdx) return `<div class="sim-ll-line">${ln}</div>`;
          const words = ln.split(" ");
          const litCount = Math.max(1, Math.round(words.length * wordProg));
          return `<div class="sim-ll-line is-cur">${words.map((w, wi) => wi < litCount ? `<span class="w-lit">${w}</span>` : w).join(" ")}</div>`;
        }).join("");
      }
      const cardLyr = $("sim-lock-card-lyrics");
      if (cardLyr) {
        const prev = lines[(lyricIdx - 1 + lines.length) % lines.length];
        const cur = lines[lyricIdx % lines.length];
        const next = lines[(lyricIdx + 1) % lines.length];
        cardLyr.innerHTML = `<span>${prev}</span><b>${cur}</b><span>${next}</span>`;
      }
    };

    const syncProgressUI = () => {
      const tr = TRACKS[trackIdx], pct = `${Math.min(100, Math.max(0, (trackSec / tr.dur) * 100)).toFixed(1)}%`;
      if ($("sim-prog-fill")) $("sim-prog-fill").style.width = pct;
      if ($("sim-lock-fill")) $("sim-lock-fill").style.width = pct;
      if ($("sim-time-cur")) $("sim-time-cur").textContent = fmt(trackSec);
      if ($("sim-time-rem")) $("sim-time-rem").textContent = fmt(-(tr.dur - trackSec));
      if ($("sim-lock-cur")) $("sim-lock-cur").textContent = fmt(trackSec);
      if ($("sim-lock-rem")) $("sim-lock-rem").textContent = fmt(-(tr.dur - trackSec));
      if ($("sim-lyric")) $("sim-lyric").textContent = `♪ ${tr.lyrics[lyricIdx % tr.lyrics.length]}`;
      renderLockLyrics();
    };

    const renderQueue = () => {
      const list = $("sim-queue-list"); if (!list) return;
      const items = [1, 2].map((off) => ({ n: off, idx: (trackIdx + off) % TRACKS.length, tr: TRACKS[(trackIdx + off) % TRACKS.length] }));
      list.innerHTML = items.map(({ n, idx, tr }) => `<button class="sim-q-item" type="button" data-qidx="${idx}"><span class="sim-q-num">${n}</span><img class="sim-q-thumb" src="${tr.art}" alt="" width="24" height="24"><span class="sim-q-txt"><strong>${tr.title}</strong><small>${tr.shortArtist}</small></span><span class="sim-q-dur">${fmt(tr.dur)}</span></button>`).join("");
    };

    const renderTrack = () => {
      const tr = TRACKS[trackIdx];
      stage.style.setProperty("--song-rgb", tr.rgb);
      ["sim-art", "sim-cl-art", "sim-lock-art"].forEach((id) => { if ($(id)) $(id).src = tr.art; });
      if ($("sim-lock-bg-img")) $("sim-lock-bg-img").src = tr.lockBg || tr.art;
      ["sim-title", "sim-cl-title", "sim-lock-title"].forEach((id) => { if ($(id)) $(id).textContent = tr.title; });
      if ($("sim-artist")) $("sim-artist").textContent = tr.artist;
      if ($("sim-lock-artist")) $("sim-lock-artist").textContent = tr.artist;
      if ($("sim-cl-artist")) $("sim-cl-artist").textContent = tr.shortArtist;
      renderQueue();
      syncProgressUI();
    };

    const renderCalendar = () => {
      const isEn = i18n.lang === "en";
      if ($("sim-cal-days")) $("sim-cal-days").innerHTML = CAL_DAYS.map((c, i) => `<button class="sim-cal-d${i === calIdx ? " is-on" : ""}" type="button" data-cal="${i}"><span>${isEn ? c.dEn : c.dFr}</span><b>${c.n}</b></button>`).join("");
      if ($("sim-cal-evts")) $("sim-cal-evts").innerHTML = CAL_DAYS[calIdx].evts.map(([n, h]) => `<div class="sim-cal-e"><i></i><span>${n}</span><small>${h}</small></div>`).join("");
    };

    const renderAudioOuts = () => {
      const outs = [
        { id: "airpods", name: "AirPods Pro", meta: "Bluetooth · 94%" },
        { id: "mac", name: t("studio.out.mac"), meta: t("studio.out.int") },
        { id: "display", name: "Studio Display", meta: "USB-C Audio" }
      ];
      if ($("sim-out-list")) $("sim-out-list").innerHTML = outs.map((o) => `<button class="sim-out-item${o.id === audioId ? " is-on" : ""}" type="button" data-out="${o.id}"><span>${o.name}</span><small>${o.meta}</small></button>`).join("");
    };

    const renderClips = () => {
      const q = ($("sim-clips-input")?.value || "").trim().toLowerCase();
      const rows = [...CLIPS_DATA].sort((a, b) => Number(b.pinned) - Number(a.pinned)).filter((c) => !q || c.text.toLowerCase().includes(q) || c.kind.toLowerCase().includes(q));
      if ($("sim-clips-grid")) $("sim-clips-grid").innerHTML = rows.map((c) => `<div class="sim-clip" data-clip-id="${c.id}"><div class="sim-clip-h"><span>${c.kind}</span><button class="sim-clip-pin${c.pinned ? " is-on" : ""}" type="button" data-pin="${c.id}" aria-label="Pin">★</button></div><p>${c.color ? `<i class="sim-clip-sw" style="background:${c.color}"></i>` : ""}${c.text}</p></div>`).join("");
    };

    const renderAgents = () => {
      const ag = AGENTS_DATA[agentIdx];
      if ($("sim-ag-pills")) $("sim-ag-pills").innerHTML = AGENTS_DATA.map((a, i) => `<button class="sim-ag-pill${i === agentIdx ? " is-on" : ""}" type="button" data-ag="${i}" style="--ag-c:${a.color}"><i></i><span>${a.pill}</span></button>`).join("");
      if ($("sim-ag-logo")) { $("sim-ag-logo").textContent = ag.logo; $("sim-ag-logo").style.color = ag.color; $("sim-ag-logo").style.background = `${ag.color}2e`; }
      if ($("sim-ag-name")) $("sim-ag-name").textContent = ag.name;
      if ($("sim-ag-ws")) $("sim-ag-ws").textContent = ag.ws;
      if ($("sim-ag-state")) $("sim-ag-state").textContent = ag.state;
      if ($("sim-ag-ctx-txt")) $("sim-ag-ctx-txt").textContent = ag.ctx;
      if ($("sim-ag-ctx-fill")) { $("sim-ag-ctx-fill").style.width = `${ag.pct}%`; $("sim-ag-ctx-fill").style.background = ag.color; }
      if ($("sim-ag-edits")) $("sim-ag-edits").textContent = ag.edits;
      if ($("sim-ag-cache")) $("sim-ag-cache").textContent = ag.cache;
      if ($("sim-ag-out")) $("sim-ag-out").textContent = ag.out;
      if ($("sim-ag-step-hdr")) $("sim-ag-step-hdr").textContent = ag.hdr;
      if ($("sim-ag-fname")) $("sim-ag-fname").textContent = ag.file;
      if ($("sim-ag-add")) $("sim-ag-add").textContent = ag.add;
      if ($("sim-ag-del")) $("sim-ag-del").textContent = ag.del;
      if ($("sim-ag-steps")) $("sim-ag-steps").innerHTML = ag.steps.map(([txt, dur, live]) => `<div class="sim-ag-step${live ? " is-live" : ""}"><span>${live ? "●" : "✓"}</span><span>${txt}</span><b${live ? ' id="sim-ag-live-t"' : ""}>${live ? `${agentLiveSec}s` : dur}</b></div>`).join("");
    };
    const setSide = (next) => {
      side = next;
      studio.querySelectorAll("[data-side]").forEach((v) => v.classList.toggle("is-active", v.dataset.side === next));
      renderHeaderStudio();
      renderMusicSlots();
    };

    const setTab = (next) => {
      tab = next;
      studio.querySelectorAll(".sim-panel").forEach((p) => p.classList.toggle("is-active", p.dataset.panel === next));
      renderHeaderStudio();
    };

    const closedFallbackMode = () => tmrPhase !== "idle" ? "timer-closed" : "closed";
    let kickSpectrum = () => {};
    const setMode = (next) => {
      mode = next;
      stage.dataset.mode = next;
      simNotch.classList.remove("is-wing-hover");
      if ($("sim-view-open")) $("sim-view-open").hidden = next !== "open";
      if ($("sim-view-closed")) $("sim-view-closed").hidden = !(next === "closed" || next === "lock");
      if ($("sim-view-timer")) $("sim-view-timer").hidden = next !== "timer-closed";
      if ($("sim-view-hud")) $("sim-view-hud").hidden = next !== "hud";
      if ($("sim-view-notifs")) $("sim-view-notifs").hidden = next !== "notifs";
      if ($("sim-lock-scene")) $("sim-lock-scene").hidden = next !== "lock";
      if ($("sim-cl-peek")) $("sim-cl-peek").hidden = !(next === "closed" && sneakPeek);
      simNotch.classList.toggle("has-peek", next === "closed" && sneakPeek);
      if (next === "closed" || next === "lock") kickSpectrum();
    };

    const setHud = (kind, val) => {
      hudKind = kind;
      const meta = HUD_META[kind];
      if (typeof val === "number") hudVal = Math.max(0, Math.min(100, val));
      else if (kind !== "capslock") hudVal = meta.val;
      if ($("sim-hud-ico")) $("sim-hud-ico").innerHTML = meta.svg;
      if ($("sim-hud-lbl")) $("sim-hud-lbl").textContent = t(meta.key);
      if (kind === "capslock") {
        if ($("sim-hud-bar")) $("sim-hud-bar").hidden = true;
        if ($("sim-hud-val")) { $("sim-hud-val").hidden = false; $("sim-hud-val").textContent = t(capsOn ? "studio.hud.caps.on" : "studio.hud.caps.off"); }
      } else {
        if ($("sim-hud-bar")) $("sim-hud-bar").hidden = false;
        if ($("sim-hud-val")) $("sim-hud-val").hidden = true;
        if ($("sim-hud-fill")) $("sim-hud-fill").style.width = `${hudVal}%`;
      }
    };

    const setNotif = (kind) => {
      notifKind = kind;
      const m = NOTIF_META[kind];
      const ic = typeof m.icoColor === "function" ? m.icoColor() : m.icoColor;
      const sc = typeof m.subColor === "function" ? m.subColor() : m.subColor;
      const sk = typeof m.sKey === "function" ? m.sKey() : m.sKey;
      if ($("sim-ntf-ico")) { $("sim-ntf-ico").innerHTML = m.svg; $("sim-ntf-ico").style.color = ic; }
      if ($("sim-ntf-title")) $("sim-ntf-title").textContent = t(m.tKey);
      if ($("sim-ntf-sub")) { $("sim-ntf-sub").textContent = t(sk); $("sim-ntf-sub").style.color = sc; }
      if ($("sim-ntf-end")) $("sim-ntf-end").innerHTML = m.endHtml();
    };

    const setPlayingState = (on) => {
      isPlaying = on;
      simNotch.classList.toggle("is-paused", !on);
      stage.classList.toggle("is-paused", !on);
      if (on) kickSpectrum();
    };

    const stepTrack = (dir = 1) => {
      trackIdx = (trackIdx + dir + TRACKS.length) % TRACKS.length;
      trackSec = Math.min(36, Math.floor(TRACKS[trackIdx].dur * 0.18));
      lyricIdx = 0; wordProg = 0.25;
      renderTrack();
    };

    const triggerAutoMix = () => {
      autoMixOn = !autoMixOn;
      if ($("sim-mix-tag")) $("sim-mix-tag").hidden = !autoMixOn;
      if ($("sim-cl-rings")) $("sim-cl-rings").hidden = !autoMixOn;
      if ($("sim-spectrum")) $("sim-spectrum").style.display = autoMixOn ? "none" : "block";
      studio.querySelectorAll('[data-act="automix"]').forEach((b) => b.classList.toggle("is-on", autoMixOn));
      clearTimeout(mixTimer);
      if (autoMixOn) mixTimer = setTimeout(() => { stepTrack(1); triggerAutoMix(); }, 2200);
    };
    const scheduleTransientClose = (ms = 2600) => {
      clearTimeout(transientTimer);
      transientTimer = setTimeout(() => {
        if (mode === "hud" || mode === "notifs") setMode(closedFallbackMode());
      }, ms);
    };

    const showTransient = (nextMode, ms = 2400) => {
      hideHint();
      pinnedOpen = false;
      clearTimeout(leaveTimer);
      setMode(nextMode);
      scheduleTransientClose(ms);
    };

    const runOcrScan = () => {
      hideHint();
      const ov = $("sim-ocr-overlay");
      if (ov) { ov.hidden = false; setTimeout(() => { ov.hidden = true; showToast(t("studio.toast.ocr")); }, 760); }
    };

    studio.addEventListener("click", (e) => {
      if (justDropped) return;
      if (e.target === stage || e.target.classList.contains("studio-wp")) {
        if (mode === "open") { pinnedOpen = false; setMode(closedFallbackMode()); }
        return;
      }
      const btn = e.target.closest("button, .sim-x, .sim-closed, .sim-clip, .sim-wing-notif, .sim-prog-track, .sim-hud-bar");
      if (!btn) return;
      hideHint();

      if (btn.dataset.hideTab) { e.stopPropagation(); hiddenTabs.add(btn.dataset.hideTab); if (tab === btn.dataset.hideTab) setTab("home"); else renderHeaderStudio(); return; }
      if (btn.dataset.hideTool) { e.stopPropagation(); hiddenTools.add(btn.dataset.hideTool); if (tab === btn.dataset.hideTool) setTab("home"); else renderHeaderStudio(); return; }
      if (btn.dataset.clearSlot != null) { e.stopPropagation(); musicSlots[Number(btn.dataset.clearSlot)] = null; renderMusicSlots(); return; }
      if (btn.dataset.addTab) { hiddenTabs.delete(btn.dataset.addTab); pinnedOpen = true; setMode("open"); renderHeaderStudio(); return; }
      if (btn.dataset.addTool) { hiddenTools.delete(btn.dataset.addTool); pinnedOpen = true; setMode("open"); renderHeaderStudio(); return; }
      if (btn.id === "sim-pal-toggle") {
        palOpen = !palOpen;
        btn.classList.toggle("is-open", palOpen);
        btn.setAttribute("aria-expanded", String(palOpen));
        if ($("sim-ctrl-palette")) $("sim-ctrl-palette").hidden = !palOpen;
        if (palOpen) { pinnedOpen = true; setMode("open"); setTab("home"); }
        else { pinnedOpen = false; }
        return;
      }
      if (btn.id === "sim-layout-reset") {
        tabsOrder = [...DEF_TABS]; hiddenTabs.clear();
        toolsOrder = [...DEF_TOOLS]; hiddenTools = new Set(["battery"]);
        musicSlots = [...DEF_SLOTS];
        renderHeaderStudio(); renderMusicSlots();
        showToast(t("studio.toast.reset"));
        return;
      }
      if (btn.dataset.palCtrl) {
        const emptyIdx = musicSlots.indexOf(null);
        musicSlots[emptyIdx !== -1 ? emptyIdx : 0] = btn.dataset.palCtrl;
        pinnedOpen = true; setMode("open"); setTab("home"); renderMusicSlots();
        return;
      }

      if (btn.classList.contains("sim-closed")) {
        if (mode === "closed") { pinnedOpen = true; setMode("open"); }
        return;
      }
      if (btn.dataset.wt) {
        if (btn.dataset.wt === "toggle") { tmrPhase = tmrPhase === "running" ? "paused" : "running"; syncTimerUI(); }
        else { tmrPhase = "idle"; tmrLeft = tmrTotal; syncTimerUI(); setMode("closed"); }
        return;
      }
      if (btn.dataset.dock) {
        const d = btn.dataset.dock;
        if (d === "vol-down") { hudVal = hudKind === "volume" ? (hudVal >= 92 ? 24 : hudVal + 14) : 68; setHud("volume", hudVal); showTransient("hud", 2600); }
        else if (d === "bright") { hudVal = hudKind === "brightness" ? (hudVal >= 92 ? 30 : hudVal + 14) : 80; setHud("brightness", hudVal); showTransient("hud", 2600); }
        else if (d === "caps") { capsOn = !capsOn; setHud("capslock"); showTransient("hud", 2400); }
        else if (d === "airpods") { setNotif("airpods"); showTransient("notifs", 4400); }
        else if (d === "focus") { focusBadge = !focusBadge; if ($("sim-cl-focus")) $("sim-cl-focus").hidden = !focusBadge; btn.classList.toggle("is-on", focusBadge); setNotif("focus"); showTransient("notifs", 3800); }
        else if (d === "handoff") { setNotif("handoff"); showTransient("notifs", 4600); }
        else if (d === "charge") { setNotif("charging"); showTransient("notifs", 4200); }
        else if (d === "agents") { pinnedOpen = true; setMode("open"); setTab("agents"); }
        else if (d === "ocr") { runOcrScan(); }
        else if (d === "lock") { pinnedOpen = false; clearTimeout(transientTimer); setMode("lock"); }
        return;
      }
      if (btn.dataset.tab) return setTab(btn.dataset.tab);
      if (btn.dataset.sideGo) return setSide(btn.dataset.sideGo);
      if (btn.dataset.sidx != null) { const idx = Number(btn.dataset.sidx); SHELF_ITEMS.forEach((it, i) => { it.sel = i === idx; }); return renderShelf(); }
      if (btn.dataset.qidx != null) { trackIdx = Number(btn.dataset.qidx); trackSec = 18; lyricIdx = 0; return renderTrack(); }
      if (btn.dataset.cal != null) { calIdx = Number(btn.dataset.cal); return renderCalendar(); }
      if (btn.dataset.out) { audioId = btn.dataset.out; return renderAudioOuts(); }
      if (btn.dataset.ag != null) { agentIdx = Number(btn.dataset.ag); agentLiveSec = 9; return renderAgents(); }
      if (btn.dataset.lockMode) {
        lockLayout = btn.dataset.lockMode;
        if ($("sim-lock-scene")) $("sim-lock-scene").dataset.layout = lockLayout;
        studio.querySelectorAll("[data-lock-mode]").forEach((b) => b.classList.toggle("is-on", b.dataset.lockMode === lockLayout));
        return;
      }
      if (btn.dataset.lockAct) {
        if (btn.dataset.lockAct === "unlock") return setMode(closedFallbackMode());
        if (btn.dataset.lockAct === "play") setPlayingState(!isPlaying);
        else stepTrack(btn.dataset.lockAct === "next" ? 1 : -1);
        return;
      }
      if (btn.dataset.theme) {
        stage.dataset.theme = btn.dataset.theme;
        studio.querySelectorAll(".sdock-theme").forEach((b) => b.classList.toggle("is-on", b.dataset.theme === btn.dataset.theme));
        if (mode !== "open") { pinnedOpen = true; setMode("open"); }
        return;
      }
      if (btn.dataset.accent) {
        stage.style.setProperty("--n-accent", btn.dataset.accent);
        stage.style.setProperty("--n-rgb", btn.dataset.rgb);
        studio.querySelectorAll(".sdock-sw").forEach((b) => b.classList.toggle("is-on", b === btn));
        if (mode !== "open") { pinnedOpen = true; setMode("open"); }
        return;
      }
      if (btn.dataset.mctrl) {
        const c = btn.dataset.mctrl;
        if (c === "play") setPlayingState(!isPlaying);
        else if (c === "prev" || c === "next") stepTrack(c === "next" ? 1 : -1);
        else if (c === "shuffle") { shuffleOn = !shuffleOn; renderMusicSlots(); }
        else if (c === "repeat") { repeatOn = !repeatOn; renderMusicSlots(); }
        else if (c === "fav") { favOn = !favOn; renderMusicSlots(); }
        else if (c === "vol") { hudVal = hudKind === "volume" ? (hudVal >= 92 ? 24 : hudVal + 14) : 68; setHud("volume", hudVal); showTransient("hud", 2400); }
        else if (c === "audio") setSide(side === "audio" ? "queue" : "audio");
        else if (c === "queue") setSide(side === "queue" ? "calendar" : "queue");
        return;
      }
      if (btn.dataset.tool) {
        const tl = btn.dataset.tool;
        if (tl === "ocr") runOcrScan();
        else if (tl === "timer" || tl === "caffeine") setTab(tab === tl ? "home" : tl);
        else { setTab("home"); setSide(tl); }
        return;
      }
      if (btn.dataset.tmrPreset) {
        const m = Number(btn.dataset.tmrPreset);
        tmrTotal = m * 60; tmrLeft = tmrTotal; tmrPhase = "idle";
        if ($("sim-tmr-ruler")) $("sim-tmr-ruler").value = String(m);
        studio.querySelectorAll("[data-tmr-preset]").forEach((b) => b.classList.toggle("is-on", b === btn));
        return syncTimerUI();
      }
      if (btn.id === "sim-tmr-toggle") {
        tmrPhase = tmrPhase === "running" ? "paused" : "running";
        return syncTimerUI();
      }
      if (btn.id === "sim-tmr-plus") { tmrLeft += 60; tmrTotal = Math.max(tmrTotal, tmrLeft); return syncTimerUI(); }
      if (btn.id === "sim-tmr-reset") { tmrPhase = "idle"; tmrLeft = tmrTotal; return syncTimerUI(); }
      if (btn.id === "sim-caf-inf") { cafInf = !cafInf; if (cafInf) cafActive = true; syncCafUI(); return; }
      if (btn.id === "sim-caf-toggle") {
        cafActive = !cafActive;
        if (!cafActive) cafInf = false;
        syncCafUI();
        return showToast(t(cafActive ? "studio.toast.caf.on" : "studio.toast.caf.off"));
      }
      if (btn.id === "sim-airdrop-btn") return showToast(t("studio.toast.airdrop"));
      if (btn.dataset.fact) return showToast(`${btn.dataset.fact} · OK`);
      if (btn.dataset.pin) {
        e.stopPropagation();
        const item = CLIPS_DATA.find((c) => c.id === Number(btn.dataset.pin));
        if (item) { item.pinned = !item.pinned; renderClips(); }
        return;
      }
      if (btn.classList.contains("sim-clip")) return showToast(t("studio.toast.clip"));
      if (btn.id === "sim-ag-file") return showToast(`${t("studio.toast.ide")} · ${AGENTS_DATA[agentIdx].file}`);
      if (btn.classList.contains("sim-wing-notif")) {
        if (notifKind === "handoff") { pinnedOpen = true; setMode("open"); setTab("clips"); }
        else simNotch.classList.toggle("is-wing-hover");
        return;
      }
      if (btn.id === "sim-prog-track") {
        const r = btn.getBoundingClientRect();
        trackSec = Math.round(Math.max(0, Math.min(1, (e.clientX - r.left) / r.width)) * TRACKS[trackIdx].dur);
        return syncProgressUI();
      }
      if (btn.id === "sim-hud-bar" && hudKind !== "capslock") {
        const r = btn.getBoundingClientRect();
        return setHud(hudKind, Math.round(Math.max(0, Math.min(1, (e.clientX - r.left) / r.width)) * 100));
      }
    });
    $("sim-tmr-ruler")?.addEventListener("input", (e) => {
      tmrTotal = Number(e.target.value) * 60; tmrLeft = tmrTotal; tmrPhase = "idle";
      studio.querySelectorAll("[data-tmr-preset]").forEach((b) => b.classList.toggle("is-on", Number(b.dataset.tmrPreset) === Number(e.target.value)));
      syncTimerUI();
    });
    $("sim-caf-ruler")?.addEventListener("input", (e) => { cafMins = Number(e.target.value); cafInf = false; syncCafUI(); });
    $("sim-clips-input")?.addEventListener("input", renderClips);

    // Real macOS Notch Behavior: Hover closed -> Open, Hover wing notification -> Expand wings horizontally!
    const finePtr = window.matchMedia("(hover: hover) and (pointer: fine)");
    simNotch.addEventListener("pointerenter", (e) => {
      clearTimeout(leaveTimer);
      clearTimeout(transientTimer);
      if (mode === "notifs") { simNotch.classList.add("is-wing-hover"); return; }
      if (finePtr.matches && e.pointerType !== "touch" && (mode === "closed" || mode === "timer-closed")) {
        hideHint();
        setMode("open");
      }
    });
    simNotch.addEventListener("pointerleave", (e) => {
      if (!finePtr.matches || e.pointerType === "touch" || isDraggingFile || palOpen) return;
      if (mode === "notifs") {
        simNotch.classList.remove("is-wing-hover");
        scheduleTransientClose(1600);
        return;
      }
      if (mode === "open" && !pinnedOpen && document.activeElement !== $("sim-clips-input")) {
        clearTimeout(leaveTimer);
        leaveTimer = setTimeout(() => { setMode(closedFallbackMode()); }, 420);
      } else if (mode === "hud") {
        scheduleTransientClose(1400);
      }
    });

    // Exact NotchLiveStudioView HTML5 Drag-and-Drop (Tabs, Tools, 6 Music Slots & Palette)
    let dragPayload = "";
    studio.addEventListener("dragstart", (e) => {
      const el = e.target.closest("[data-drag]");
      if (!el) return;
      dragPayload = el.dataset.drag;
      e.dataTransfer?.setData("text/plain", dragPayload);
      if (dragPayload.startsWith("control:")) { pinnedOpen = true; setMode("open"); setTab("home"); }
    });
    studio.addEventListener("dragover", (e) => {
      if (!dragPayload) return;
      const target = e.target.closest(".sim-tab, .sim-tool, .sim-bat, .sim-mc");
      if (!target) return;
      const ok = (dragPayload.startsWith("tab:") && target.dataset.tab) ||
        (dragPayload.startsWith("tool:") && target.dataset.drag?.startsWith("tool:")) ||
        ((dragPayload.startsWith("slot:") || dragPayload.startsWith("control:")) && target.dataset.slot != null);
      if (!ok) return;
      e.preventDefault();
      target.classList.add("is-drag-over");
    });
    studio.addEventListener("dragleave", (e) => { e.target.closest(".is-drag-over")?.classList.remove("is-drag-over"); });
    studio.addEventListener("drop", (e) => {
      const target = e.target.closest(".sim-tab, .sim-tool, .sim-bat, .sim-mc");
      studio.querySelectorAll(".is-drag-over").forEach((n) => n.classList.remove("is-drag-over"));
      if (!target || !dragPayload) { dragPayload = ""; return; }
      e.preventDefault();
      const [kind, val] = dragPayload.split(":");
      dragPayload = "";
      if (kind === "tab" && target.dataset.tab && val !== target.dataset.tab) {
        const fi = tabsOrder.indexOf(val), ti = tabsOrder.indexOf(target.dataset.tab);
        if (fi > -1 && ti > -1) { tabsOrder.splice(ti, 0, tabsOrder.splice(fi, 1)[0]); renderHeaderStudio(); }
      } else if (kind === "tool" && target.dataset.drag?.startsWith("tool:")) {
        const tid = target.dataset.drag.slice(5);
        if (val !== tid) { const fi = toolsOrder.indexOf(val), ti = toolsOrder.indexOf(tid); if (fi > -1 && ti > -1) { toolsOrder.splice(ti, 0, toolsOrder.splice(fi, 1)[0]); renderHeaderStudio(); } }
      } else if (kind === "slot" && target.dataset.slot != null) {
        const fi = Number(val), ti = Number(target.dataset.slot);
        if (fi !== ti) { [musicSlots[fi], musicSlots[ti]] = [musicSlots[ti], musicSlots[fi]]; renderMusicSlots(); }
      } else if (kind === "control" && target.dataset.slot != null) {
        musicSlots[Number(target.dataset.slot)] = val; renderMusicSlots();
      }
    });
    studio.addEventListener("dragend", () => { dragPayload = ""; studio.querySelectorAll(".is-drag-over").forEach((n) => n.classList.remove("is-drag-over")); });

    // Real Pointer-Driven Drag & Drop of Desktop Files into the Notch Shelf
    const dragGhost = $("sim-drag-ghost");
    studio.querySelectorAll(".sim-dfile").forEach((fileEl) => {
      fileEl.addEventListener("pointerdown", (startEvt) => {
        if (startEvt.button !== 0 && startEvt.pointerType === "mouse") return;
        const sx = startEvt.clientX, sy = startEvt.clientY;
        const fname = fileEl.dataset.dfile, fext = fileEl.dataset.dext, fsize = fileEl.dataset.dsize;
        const fimg = fileEl.querySelector("img")?.src || "assets/studio-cover.jpg";
        let activeDrag = false;

        const onMove = (ev) => {
          if (!activeDrag && Math.hypot(ev.clientX - sx, ev.clientY - sy) > 6) {
            activeDrag = true; isDraggingFile = true; hideHint();
            fileEl.classList.add("is-dragging");
            if (dragGhost) { dragGhost.innerHTML = `<img src="${fimg}" alt=""><span>${fname}</span>`; dragGhost.hidden = false; }
            clearTimeout(leaveTimer); clearTimeout(transientTimer);
            setMode("open"); setTab("shelf");
          }
          if (!activeDrag || !dragGhost) return;
          const sr = stage.getBoundingClientRect();
          dragGhost.style.left = `${ev.clientX - sr.left}px`;
          dragGhost.style.top = `${ev.clientY - sr.top}px`;
          const nr = simNotch.getBoundingClientRect();
          const over = ev.clientX >= nr.left - 24 && ev.clientX <= nr.right + 24 && ev.clientY >= nr.top - 24 && ev.clientY <= nr.bottom + 36;
          simNotch.classList.toggle("is-drop-ready", over);
        };

        const onUp = (ev) => {
          window.removeEventListener("pointermove", onMove);
          window.removeEventListener("pointerup", onUp);
          window.removeEventListener("pointercancel", onUp);
          fileEl.classList.remove("is-dragging");
          if (dragGhost) dragGhost.hidden = true;
          const wasOver = simNotch.classList.contains("is-drop-ready");
          simNotch.classList.remove("is-drop-ready");
          isDraggingFile = false;
          if (!activeDrag) return;
          if (wasOver && $("sim-shelf-files")) {
            clearTimeout(leaveTimer);
            clearTimeout(transientTimer);
            SHELF_ITEMS.forEach((it) => { it.sel = false; });
            SHELF_ITEMS.unshift({ name: fname, img: fimg, sel: true });
            if (SHELF_ITEMS.length > 4) SHELF_ITEMS.pop();
            renderShelf();
            showToast(t("studio.toast.dropped", { name: fname }));
            pinnedOpen = true;
            justDropped = true;
            setTimeout(() => { justDropped = false; }, 160);
            setMode("open");
            setTab("shelf");
          } else {
            setMode(closedFallbackMode());
          }
        };
        window.addEventListener("pointermove", onMove);
        window.addEventListener("pointerup", onUp);
        window.addEventListener("pointercancel", onUp);
      });
    });

    stage.addEventListener("keydown", (e) => {
      if (e.target.tagName === "INPUT") return;
      if (e.key === "ArrowUp" || e.key === "ArrowDown") {
        e.preventDefault();
        hudVal = Math.max(0, Math.min(100, (hudKind === "volume" ? hudVal : 68) + (e.key === "ArrowUp" ? 8 : -8)));
        setHud("volume", hudVal); showTransient("hud", 2200);
      } else if (e.key === " ") {
        e.preventDefault(); setPlayingState(!isPlaying);
      } else if (e.key === "Escape" && (mode === "lock" || mode === "open")) {
        pinnedOpen = false; setMode("closed"); drawSpectrum(performance.now());
      }
    });

    // 6-bar Apple Canvas spectrogram + 1Hz live ticker (paused offscreen)
    const specCanvas = $("sim-spectrum");
    const specCtx = specCanvas?.getContext("2d");
    let specRaf = 0, secTimer = 0;

    const drawSpectrum = (now) => {
      specRaf = 0;
      if (!specCtx || !studioVisible || document.hidden) return;
      specCtx.clearRect(0, 0, 44, 28);
      const rgb = TRACKS[trackIdx].rgb.split(" ").join(",");
      for (let i = 0; i < 6; i++) {
        const h = isPlaying && !reduceMotion ? 5 + Math.abs(Math.sin(now * 0.0048 + i * 1.15) * Math.cos(now * 0.0029 - i * 0.7)) * 19 : 3.5;
        const x = 3 + i * 6.8, y = (28 - h) / 2;
        specCtx.fillStyle = i % 2 === 0 ? `rgba(${rgb},0.95)` : "rgba(255,255,255,0.88)";
        specCtx.beginPath();
        specCtx.roundRect(x, y, 4.2, h, 2.1);
        specCtx.fill();
      }
      if ((mode === "closed" || mode === "lock") && isPlaying && !reduceMotion) specRaf = requestAnimationFrame(drawSpectrum);
    };
    kickSpectrum = () => { if (!specRaf && studioVisible && !document.hidden) drawSpectrum(performance.now()); };

    const syncLoops = () => {
      clearInterval(secTimer);
      if (specRaf) { cancelAnimationFrame(specRaf); specRaf = 0; }
      if (!studioVisible || document.hidden) return;
      drawSpectrum(performance.now());
      secTimer = setInterval(() => {
        if (isPlaying) {
          trackSec = (trackSec + 1) % TRACKS[trackIdx].dur;
          wordProg += 0.22;
          if (wordProg > 1.05) { wordProg = 0.2; lyricIdx = (lyricIdx + 1) % TRACKS[trackIdx].lyrics.length; }
          syncProgressUI();
        }
        if (tmrPhase === "running" && tmrLeft > 0) {
          tmrLeft--;
          if (tmrLeft === 0) tmrPhase = "idle";
          syncTimerUI();
        }
        agentLiveSec++;
        if ($("sim-ag-live-t")) $("sim-ag-live-t").textContent = `${agentLiveSec}s`;
      }, 1000);
    };

    if ("IntersectionObserver" in window) {
      new IntersectionObserver(([entry]) => { studioVisible = entry.isIntersecting; syncLoops(); }, { threshold: 0.15 }).observe(studio);
    } else {
      studioVisible = true;
    }
    document.addEventListener("visibilitychange", syncLoops);
    i18n.onChange(() => {
      renderHeaderStudio(); renderMusicSlots(); renderControlsPalette(); renderCalendar(); renderAudioOuts(); setHud(hudKind); setNotif(notifKind); syncTimerUI(); syncCafUI();
    });

    renderHeaderStudio(); renderMusicSlots(); renderControlsPalette(); renderTrack(); renderCalendar(); renderAudioOuts(); renderShelf(); renderClips(); renderAgents(); syncTimerUI(); syncCafUI();
    setMode("closed"); setTab("home"); setSide("queue"); setHud("volume", 68); setNotif("airpods");
    syncLoops();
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
    const animateSafariReveal = (el, delayMs) => {
      const dur = 460;
      let start = 0;
      el.style.opacity = "0";
      el.style.transform = "translate3d(0, 16px, 0)";
      const step = (now) => {
        if (!start) start = now + delayMs;
        if (now < start) {
          requestAnimationFrame(step);
          return;
        }
        const p = Math.min(1, (now - start) / dur);
        const easeOut = 1 - Math.pow(1 - p, 3.2);
        el.style.opacity = easeOut.toFixed(3);
        el.style.transform = `translate3d(0, ${((1 - easeOut) * 16).toFixed(2)}px, 0)`;
        if (p < 1) {
          requestAnimationFrame(step);
        } else {
          el.classList.add("in");
          el.style.opacity = "";
          el.style.transform = "";
        }
      };
      requestAnimationFrame(step);
    };

    const io = new IntersectionObserver((entries) => {
      const visible = entries
        .filter((e) => e.isIntersecting)
        .sort((a, b) => a.boundingClientRect.top - b.boundingClientRect.top || a.boundingClientRect.left - b.boundingClientRect.left);
      if (!visible.length) return;
      visible.forEach((e) => io.unobserve(e.target));
      if (isSafariMac) {
        visible.forEach((e, i) => animateSafariReveal(e.target, Math.min(i, 4) * 45));
      } else {
        requestAnimationFrame(() => {
          visible.forEach((e, i) => {
            const delay = Math.min(i, 4) * 45;
            if (delay > 0) e.target.style.transitionDelay = `${delay}ms`;
            e.target.classList.add("in");
            if (delay > 0) {
              e.target.addEventListener("transitionend", () => { e.target.style.transitionDelay = ""; }, { once: true });
            }
          });
        });
      }
    }, { threshold: 0, rootMargin: "0px 0px -6% 0px" });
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
