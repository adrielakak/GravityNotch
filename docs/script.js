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

    const cinemaEl = document.getElementById("cinema");
    const syncNavSurface = () => {
      const overHero = window.scrollY < hero.offsetHeight - 60;
      let overDark = overHero;
      if (!overDark && cinemaEl) {
        const r = cinemaEl.getBoundingClientRect();
        if (r.top <= 48 && r.bottom > 48) overDark = true;
      }
      nav?.classList.toggle("light", !overDark);
      root.classList.toggle("at-hero", overHero);
      if (themeMeta) themeMeta.content = overDark ? "#070910" : "#f5f5f7";
    };
    syncNavSurface();
    let surfaceRaf = 0;
    const scheduleSurface = () => {
      if (!surfaceRaf) {
        surfaceRaf = requestAnimationFrame(() => { surfaceRaf = 0; syncNavSurface(); });
      }
    };
    window.addEventListener("scroll", scheduleSurface, { passive: true });
    window.addEventListener("resize", scheduleSurface, { passive: true });

    new IntersectionObserver(([entry]) => {
      syncNavSurface();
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
      { id: "features", index: "02" },
      { id: "install", index: "03" },
      { id: "faq", index: "04" }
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

  /* ---------- Zero-latency prefetch + rAF Notch Curtain inter-page transition ---------- */
  const prefetched = new Set();
  const curtain = document.getElementById("page-curtain");
  const curtainBrand = curtain?.querySelector(".page-curtain-brand");
  const curtainLabel = document.getElementById("page-curtain-label");
  const mainEl = document.querySelector("main");

  const isInternalPageLink = (a) => {
    if (!a || a.target || a.hasAttribute("download")) return false;
    const raw = a.getAttribute("href");
    if (!raw || raw.startsWith("#") || raw.startsWith("mailto:")) return false;
    try {
      const url = new URL(a.href, location.href);
      if (url.origin !== location.origin) return false;
      if (url.pathname === location.pathname && url.search === location.search) return false;
      return /\.html?$/i.test(url.pathname) || url.pathname.endsWith("/");
    } catch { return false; }
  };

  const prefetchHref = (a) => {
    if (!isInternalPageLink(a)) return;
    if (navigator.connection?.saveData) return;
    const url = new URL(a.href, location.href);
    const key = url.origin + url.pathname;
    if (prefetched.has(key)) return;
    prefetched.add(key);
    const link = document.createElement("link");
    link.rel = "prefetch";
    link.as = "document";
    link.href = key;
    document.head.appendChild(link);
  };

  document.addEventListener("pointerenter", (e) => {
    const a = e.target?.closest?.("a[href]");
    if (a) prefetchHref(a);
  }, true);
  document.addEventListener("focusin", (e) => {
    const a = e.target?.closest?.("a[href]");
    if (a) prefetchHref(a);
  });
  document.addEventListener("touchstart", (e) => {
    const a = e.target?.closest?.("a[href]");
    if (a) prefetchHref(a);
  }, { passive: true });

  const easeOutQuart = (t) => 1 - Math.pow(1 - t, 4);
  const easeInOutCubic = (t) => (t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2);

  let ptRaf = 0;
  let ptNavigating = false;

  const resetCurtain = () => {
    cancelAnimationFrame(ptRaf);
    ptNavigating = false;
    document.documentElement.classList.remove("pt-entering");
    if (curtain) {
      curtain.classList.remove("is-active");
      curtain.style.transform = "";
      curtain.style.borderRadius = "";
      curtain.style.pointerEvents = "";
    }
    if (curtainBrand) {
      curtainBrand.style.opacity = "";
      curtainBrand.style.transform = "";
    }
    if (mainEl) {
      mainEl.style.transform = "";
      mainEl.style.opacity = "";
    }
  };

  // Enter animation: seamlessly lift the obsidian curtain back up into the notch
  if (document.documentElement.classList.contains("pt-entering") && curtain && !reduceMotion) {
    try { sessionStorage.removeItem("gn-pt"); } catch {}
    const savedLabel = document.documentElement.dataset.ptLabel;
    if (savedLabel && curtainLabel) curtainLabel.textContent = savedLabel;

    curtain.classList.add("is-active");
    curtain.style.pointerEvents = "none";
    curtain.style.transform = "translate3d(0, 0, 0)";
    curtain.style.borderRadius = "0 0 0 0";
    if (curtainBrand) {
      curtainBrand.style.opacity = "1";
      curtainBrand.style.transform = "translate3d(0, 0, 0) scale(1)";
    }
    if (mainEl) {
      mainEl.style.opacity = "0.25";
      mainEl.style.transform = "translate3d(0, 16px, 0)";
    }

    const ENTER_DUR = 360;
    const HOLD_MS = 45;
    let t0 = 0;
    const stepEnter = (now) => {
      if (!t0) t0 = now;
      const elapsed = now - t0;
      if (elapsed < HOLD_MS) {
        ptRaf = requestAnimationFrame(stepEnter);
        return;
      }
      const p = Math.min(1, (elapsed - HOLD_MS) / ENTER_DUR);
      const e = easeInOutCubic(p);
      const yPct = -104 * e;
      const rad = Math.round(42 * Math.sin(Math.min(1, p * 1.15) * Math.PI * 0.5));
      curtain.style.transform = `translate3d(0, ${yPct.toFixed(2)}%, 0)`;
      curtain.style.borderRadius = `0 0 ${rad}px ${rad}px`;
      if (curtainBrand) {
        const bo = Math.max(0, 1 - p * 2.4);
        curtainBrand.style.opacity = bo.toFixed(3);
        curtainBrand.style.transform = `translate3d(0, ${(-14 * e).toFixed(1)}px, 0) scale(${(1 - 0.04 * e).toFixed(3)})`;
      }
      if (mainEl) {
        const me = easeOutQuart(p);
        mainEl.style.opacity = (0.25 + 0.75 * me).toFixed(3);
        mainEl.style.transform = `translate3d(0, ${(16 * (1 - me)).toFixed(2)}px, 0)`;
      }
      if (p < 1) {
        ptRaf = requestAnimationFrame(stepEnter);
      } else {
        resetCurtain();
      }
    };
    ptRaf = requestAnimationFrame(() => { ptRaf = requestAnimationFrame(stepEnter); });
  } else {
    try { sessionStorage.removeItem("gn-pt"); } catch {}
    document.documentElement.classList.remove("pt-entering");
  }

  // Exit animation: curtain drops cleanly from the notch (220ms) then navigates immediately
  document.addEventListener("click", (e) => {
    if (reduceMotion || !curtain || ptNavigating) return;
    if (e.defaultPrevented || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey || e.button !== 0) return;
    const a = e.target?.closest?.("a[href]");
    if (!isInternalPageLink(a)) return;

    e.preventDefault();
    cancelAnimationFrame(ptRaf);
    document.documentElement.classList.remove("pt-entering");
    ptNavigating = true;

    const targetUrl = new URL(a.href, location.href);
    const goingToDocs = /docs\.html$/i.test(targetUrl.pathname);
    const label = goingToDocs ? "Documentation" : "GravityNotch";
    if (curtainLabel) curtainLabel.textContent = label;

    try { sessionStorage.setItem("gn-pt", JSON.stringify({ ts: Date.now(), label })); } catch {}

    curtain.classList.add("is-active");
    curtain.style.pointerEvents = "auto";
    curtain.style.transform = "translate3d(0, -104%, 0)";
    curtain.style.borderRadius = "0 0 42px 42px";
    if (curtainBrand) {
      curtainBrand.style.opacity = "0";
      curtainBrand.style.transform = "translate3d(0, 10px, 0) scale(0.96)";
    }

    const EXIT_DUR = 220;
    let t0 = 0;
    const stepExit = (now) => {
      if (!t0) t0 = now;
      const p = Math.min(1, (now - t0) / EXIT_DUR);
      const e = easeOutQuart(p);
      const yPct = -104 * (1 - e);
      const rad = Math.round(42 * (1 - e));
      curtain.style.transform = `translate3d(0, ${yPct.toFixed(2)}%, 0)`;
      curtain.style.borderRadius = `0 0 ${rad}px ${rad}px`;
      if (curtainBrand) {
        const bp = Math.max(0, (p - 0.18) / 0.82);
        const be = easeOutQuart(bp);
        curtainBrand.style.opacity = be.toFixed(3);
        curtainBrand.style.transform = `translate3d(0, ${(10 * (1 - be)).toFixed(2)}px, 0) scale(${(0.96 + 0.04 * be).toFixed(3)})`;
      }
      if (mainEl) {
        mainEl.style.opacity = (1 - 0.22 * e).toFixed(3);
        mainEl.style.transform = `scale(${(1 - 0.014 * e).toFixed(4)})`;
      }
      if (p < 1) {
        ptRaf = requestAnimationFrame(stepExit);
      } else {
        location.href = targetUrl.href;
      }
    };
    ptRaf = requestAnimationFrame(stepExit);
  });

  window.addEventListener("pageshow", (e) => {
    if (e.persisted) resetCurtain();
  });

  /* ---------- Chapter #1: Dark Cinema 3-mode switcher ---------- */
  const cinemaSection = document.getElementById("cinema");
  if (cinemaSection) {
    const tabBtns = [...cinemaSection.querySelectorAll("[data-cinema-mode]")];
    const panels = [...cinemaSection.querySelectorAll("[data-cinema-panel]")];
    let cinemaMode = "fullscreen";
    let cinemaInView = false;
    let cinemaPlayTimer = 0;

    const syncCinemaVideos = () => {
      panels.forEach((panel) => {
        const video = panel.querySelector("video");
        if (!video) return;
        const active = panel.dataset.cinemaPanel === cinemaMode && cinemaInView && !document.hidden && !reduceMotion;
        if (active) {
          if (video.preload === "none") video.preload = "auto";
          video.play().catch(() => {});
        } else {
          video.pause();
        }
      });
    };

    const setCinemaMode = (mode) => {
      cinemaMode = mode;
      tabBtns.forEach((btn) => {
        const on = btn.dataset.cinemaMode === mode;
        btn.classList.toggle("is-active", on);
        btn.setAttribute("aria-selected", String(on));
      });
      panels.forEach((panel) => {
        panel.classList.toggle("is-active", panel.dataset.cinemaPanel === mode);
      });
      syncCinemaVideos();
    };

    tabBtns.forEach((btn) => {
      btn.addEventListener("click", () => setCinemaMode(btn.dataset.cinemaMode));
    });

    new IntersectionObserver(([entry]) => {
      clearTimeout(cinemaPlayTimer);
      cinemaInView = entry.isIntersecting;
      if (cinemaInView) {
        cinemaPlayTimer = setTimeout(syncCinemaVideos, 180);
      } else {
        syncCinemaVideos();
      }
    }, { threshold: 0 }).observe(cinemaSection);

    document.addEventListener("visibilitychange", syncCinemaVideos);
  }

  /* ---------- Chapter #2: Dedicated AI Agents stage video ---------- */
  const agentsVideo = document.getElementById("agents-video");
  if (agentsVideo && !reduceMotion) {
    let agentsInView = false;
    let agentsTimer = 0;
    const syncAgentsVideo = () => {
      if (agentsInView && !document.hidden) {
        if (agentsVideo.preload === "none") agentsVideo.preload = "auto";
        agentsVideo.play().catch(() => {});
      } else {
        agentsVideo.pause();
      }
    };
    new IntersectionObserver(([entry]) => {
      clearTimeout(agentsTimer);
      agentsInView = entry.isIntersecting;
      if (agentsInView) agentsTimer = setTimeout(syncAgentsVideo, 180);
      else syncAgentsVideo();
    }, { threshold: 0 }).observe(agentsVideo);
    document.addEventListener("visibilitychange", syncAgentsVideo);
  }

  /* ---------- Feature #3: Reactive Dynamic Island Demo ---------- */
  const liveStage = document.getElementById("island-live-stage");
  const tryBtns = [...document.querySelectorAll("[data-island-demo]")];
  if (nav && liveStage && tryBtns.length) {
    let demoTimer = 0;
    let stepTimers = [];

    const clearDemoTimers = () => {
      clearTimeout(demoTimer);
      stepTimers.forEach((id) => clearTimeout(id));
      stepTimers = [];
    };

    const stopLiveDemo = () => {
      clearDemoTimers();
      nav.classList.remove("island-live");
      liveStage.setAttribute("aria-hidden", "true");
      tryBtns.forEach((b) => b.classList.remove("is-active"));
    };

    const startLiveDemo = (kind) => {
      clearDemoTimers();
      tryBtns.forEach((b) => b.classList.toggle("is-active", b.dataset.islandDemo === kind));
      nav.classList.remove("island-open");
      nav.classList.add("island-live");
      liveStage.setAttribute("aria-hidden", "false");

      if (kind === "volume") {
        liveStage.innerHTML =
          '<div class="island-live-row">' +
            '<span class="island-live-icon"><svg viewBox="0 0 24 24" width="16" height="16"><path d="M4 9.5h4l5-4v13l-5-4H4z" fill="currentColor"/><path d="M16 9a4.5 4.5 0 0 1 0 6M18.5 6.5a8 8 0 0 1 0 11" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/></svg></span>' +
            '<div class="island-vol-track"><div class="island-vol-fill" id="ivf"></div></div>' +
            '<span class="island-live-pct" id="ivp">18%</span>' +
          '</div>';
        const fill = document.getElementById("ivf");
        const pct = document.getElementById("ivp");
        const applyTarget = () => {
          if (fill) fill.style.transform = "scaleX(0.72)";
          if (pct) pct.textContent = "72%";
        };
        if (reduceMotion) applyTarget();
        else requestAnimationFrame(() => requestAnimationFrame(applyTarget));
      } else if (kind === "lyrics") {
        const words = ["Even", "though", "we're", "goin'", "through", "it"];
        liveStage.innerHTML =
          '<div class="island-live-row">' +
            '<img class="island-live-cover" src="assets/docs/starboy-thumb.jpg" alt="" width="24" height="24">' +
            '<div class="island-live-lyric">' +
              words.map((w, i) => `<span class="w${i === 0 ? " on" : ""}">${w}</span>`).join(" ") +
            '</div>' +
            '<span class="island-live-bars" aria-hidden="true"><i></i><i></i><i></i><i></i></span>' +
          '</div>';
        const spans = [...liveStage.querySelectorAll(".island-live-lyric .w")];
        if (reduceMotion) {
          spans.forEach((s) => s.classList.add("on"));
        } else {
          spans.forEach((s, i) => {
            if (i === 0) return;
            stepTimers.push(setTimeout(() => s.classList.add("on"), i * 380));
          });
        }
      } else if (kind === "agent") {
        liveStage.innerHTML =
          '<div class="island-live-row">' +
            '<span class="island-agent-dot" id="iad"></span>' +
            `<span class="island-agent-label">${t("island.agentWorking")}</span>` +
            '<span class="island-agent-status" id="ias">...</span>' +
          '</div>';
        const setDone = () => {
          const dot = document.getElementById("iad");
          const status = document.getElementById("ias");
          if (dot) dot.style.background = "#34d399";
          if (status) {
            status.classList.add("is-done");
            status.innerHTML = `<svg viewBox="0 0 24 24" width="15" height="15" aria-hidden="true"><circle cx="12" cy="12" r="10" fill="#34d399"/><path d="M8 12.2l2.6 2.6L16.2 9.2" fill="none" stroke="#042f1f" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/></svg><span>${t("island.agentDone")}</span>`;
          }
        };
        if (reduceMotion) setDone();
        else stepTimers.push(setTimeout(setDone, 1250));
      }

      demoTimer = setTimeout(stopLiveDemo, 3400);
    };

    tryBtns.forEach((btn) => {
      btn.addEventListener("click", () => startLiveDemo(btn.dataset.islandDemo));
    });
    liveStage.addEventListener("click", stopLiveDemo);
    nav.addEventListener("pointerenter", () => {
      if (nav.classList.contains("island-live")) stopLiveDemo();
    });
  }
})();
