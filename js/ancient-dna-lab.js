/**
 * Ancient DNA Lab — one reusable teaching component for Great Auk Module 04
 * (v3; source of truth for the course site, copied from the reviewed prototype).
 *
 * The core (a library molecule diagram and the sequencing read) is always shown.
 * Everything else is a FEATURE that an exercise switches on by name, so students
 * meet only the controls relevant to that exercise:
 *
 *   AncientDNALab.mount(element, {
 *     features: ["insert", "animate", "trim", "minLength"],   // Exercise 02
 *     insertLength: 60, minLength: 25, title: "...", intro: "..."
 *   });
 *   or declaratively: <div data-adna-lab data-features="insert,animate"></div>
 *
 * Later exercises add features without touching the core:
 *   AncientDNALab.registerFeature("filterCompare", { mount(lab) {...}, update(lab) {...} });
 *
 * Everything shown is SIMULATED: synthetic sequences, labelled as such, never
 * Great Auk data. The true adapter boundary is known only because the example
 * is synthetic; real tools must find it with tolerant matching (Exercise 03).
 */
(function (global) {
  "use strict";

  const READ_LENGTH = 101;
  const PRIMER_SITE = 22;     // bases of adapter/primer site drawn before the insert (schematic)
  const DISTAL_SHOWN = 110;   // distal adapter bases available (> read length, so any insert works)
  const MAX_INSERT = 160;

  // ---- deterministic synthetic sequences ---------------------------------
  function prng(seed) {
    return function () {
      seed |= 0; seed = (seed + 0x6d2b79f5) | 0;
      let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
      t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
      return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
  }
  function randomSeq(n, seed) {
    const r = prng(seed); let s = "";
    for (let i = 0; i < n; i++) s += "ACGT"[Math.floor(r() * 4)];
    return s;
  }
  const GENOMIC = randomSeq(MAX_INSERT, 1844);            // synthetic "insert" sequence
  let adapterSeed = 7;
  let ADAPTER = randomSeq(DISTAL_SHOWN, adapterSeed);      // synthetic adapter, NOT a real kit adapter
  while (GENOMIC.includes(ADAPTER.slice(0, 10))) ADAPTER = randomSeq(DISTAL_SHOWN, ++adapterSeed);

  const narrow = () => global.matchMedia && global.matchMedia("(max-width: 560px)").matches;
  const reducedMotion = () => global.matchMedia && global.matchMedia("(prefers-reduced-motion: reduce)").matches;
  let uid = 0;

  function el(tag, attrs, children) {
    const n = document.createElement(tag);
    for (const [k, v] of Object.entries(attrs || {})) {
      if (k === "class") n.className = v;
      else if (k === "text") n.textContent = v;
      else if (v !== false && v != null) n.setAttribute(k, v === true ? "" : v);
    }
    (children || []).forEach((c) => c && n.appendChild(typeof c === "string" ? document.createTextNode(c) : c));
    return n;
  }

  // ---- features --------------------------------------------------------------
  const FEATURES = {};
  function registerFeature(name, def) { FEATURES[name] = def; }

  // Insert length (with presets)
  registerFeature("insert", {
    mount(lab) {
      const id = lab.id + "-insert";
      const out = el("output", { class: "adna-lab__value", for: id, id: id + "-out" });
      const input = el("input", { type: "range", id, min: 0, max: MAX_INSERT, step: 1, value: lab.state.insert, "aria-describedby": id + "-hint" });
      input.addEventListener("input", () => lab.setInsert(Number(input.value)));
      const presets = el("div", { class: "adna-lab__row", role: "group", "aria-label": "Example insert lengths" },
        [35, 60, 101, 140].map((v) => {
          const b = el("button", { type: "button", text: v + " bp" });
          b.addEventListener("click", () => { input.value = v; lab.setInsert(v); });
          return b;
        }));
      lab.addSection("insert", [
        el("label", { class: "adna-lab__label", for: id, text: "Length of the DNA insert (simulated)" }),
        el("div", { class: "adna-lab__row" }, [input, out]),
        presets,
        el("p", { class: "adna-lab__hint", id: id + "-hint", text: "The read length stays fixed at 101 cycles. 0 bp is an adapter dimer: two adapters with nothing between them." }),
      ]);
      this.input = input; this.out = out;
    },
    update(lab) { this.input.value = lab.state.insert; this.out.textContent = lab.state.insert + " bp"; },
  });

  // Sequencing animation (play / pause / replay; respects reduced motion)
  registerFeature("animate", {
    mount(lab) {
      const play = el("button", { type: "button", class: "is-primary" });
      const replay = el("button", { type: "button", text: "Replay" });
      play.addEventListener("click", () => (lab.state.playing ? lab.pause() : lab.play()));
      replay.addEventListener("click", () => lab.replay());
      lab.addSection("animate", [
        el("span", { class: "adna-lab__label", text: "Sequencing" }),
        el("div", { class: "adna-lab__row" }, [play, replay]),
        el("p", { class: "adna-lab__hint", text: reducedMotion()
          ? "Reduced motion is on: the read appears complete without animation."
          : "Each cycle reads one more base. Pause at any time." }),
      ]);
      this.play = play;
    },
    update(lab) {
      const done = lab.state.cycle >= READ_LENGTH;
      this.play.textContent = lab.state.playing ? "Pause" : done ? "Read complete" : lab.state.cycle > 0 ? "Resume" : "Start sequencing";
      this.play.disabled = done && !lab.state.playing;
    },
  });

  // Trim marker + check
  registerFeature("trim", {
    mount(lab) {
      const id = lab.id + "-cut";
      const out = el("output", { class: "adna-lab__value", for: id });
      const input = el("input", { type: "range", id, min: 0, max: READ_LENGTH, step: 1, value: READ_LENGTH, "aria-describedby": id + "-hint" });
      input.addEventListener("input", () => lab.setCut(Number(input.value)));
      const check = el("button", { type: "button", class: "is-primary", text: "Check my cut" });
      const none = el("button", { type: "button", text: "This read has no adapter" });
      check.addEventListener("click", () => lab.checkCut(Number(input.value)));
      none.addEventListener("click", () => { input.value = READ_LENGTH; lab.setCut(READ_LENGTH); lab.checkCut(READ_LENGTH); });
      const fb = el("div", { class: "adna-lab__feedback", role: "status", "aria-live": "polite" });
      lab.addSection("trim", [
        el("label", { class: "adna-lab__label", for: id, text: "Where does the adapter begin? Place the cut after base…" }),
        el("div", { class: "adna-lab__row" }, [input, out]),
        el("p", { class: "adna-lab__hint", id: id + "-hint" }, ["In this example the adapter starts with ",
          el("span", { class: "adna-lab__ref", text: ADAPTER.slice(0, 12) }), ". Find it in the read, then put the cut just before it. Use the arrow keys for single-base steps."]),
        el("div", { class: "adna-lab__row" }, [check, none]),
        fb,
      ]);
      Object.assign(this, { input, out, check, none, fb });
    },
    update(lab) {
      const s = lab.state, complete = s.cycle >= READ_LENGTH;
      this.input.value = s.cut;
      this.out.textContent = s.cut === 0 ? "before base 1" : "after base " + s.cut;
      [this.input, this.check, this.none].forEach((n) => (n.disabled = !complete));
      if (!complete) { this.fb.className = "adna-lab__feedback"; this.fb.textContent = ""; return; }
      if (!s.checked) { this.fb.className = "adna-lab__feedback"; this.fb.textContent = ""; return; }
      const b = lab.boundary(), noAdapter = s.insert >= READ_LENGTH, diff = s.checkedCut - b;
      let title, body;
      if (diff === 0) {
        title = noAdapter ? "Right: there is no adapter in this read." : "Right: the cut is exactly at the adapter boundary.";
        body = noAdapter
          ? "The insert (" + s.insert + " bp) is at least as long as the 101-cycle read, so sequencing never reached the distal adapter. Nothing is trimmed, and all you know is that the insert was at least about 101 bp long."
          : "Kept: " + b + " insert-derived bases. Removed: " + (READ_LENGTH - b) + " adapter-derived bases." + (b === 0 ? " Nothing is left: this was an adapter dimer." : "");
      } else if (diff < 0) {
        title = "Too early by " + -diff + " base" + (diff === -1 ? "" : "s") + ".";
        body = "This cut would also remove " + -diff + " genuine insert base" + (diff === -1 ? "" : "s") + " (shown struck through). The correct cut is " + (b === 0 ? "before base 1" : "after base " + b) + ".";
      } else {
        title = "Too late by " + diff + " base" + (diff === 1 ? "" : "s") + ".";
        body = diff + " adapter-derived base" + (diff === 1 ? " stays" : "s stay") + " in the read, and would count as mismatches when mapping. The correct cut is " + (b === 0 ? "before base 1" : "after base " + b) + ".";
      }
      this.fb.className = "adna-lab__feedback " + (diff === 0 ? "is-ok" : "is-off");
      this.fb.replaceChildren(el("strong", { text: title }), document.createTextNode(body));
    },
  });

  // Hypothetical minimum-length filter (separate from trimming)
  registerFeature("minLength", {
    mount(lab) {
      const id = lab.id + "-minlen";
      const out = el("output", { class: "adna-lab__value", for: id });
      const input = el("input", { type: "range", id, min: 0, max: 60, step: 1, value: lab.state.minLength, "aria-describedby": id + "-hint" });
      input.addEventListener("input", () => lab.setMinLength(Number(input.value)));
      const verdict = el("p", { class: "adna-lab__status", role: "status", "aria-live": "polite" });
      lab.addSection("minLength", [
        el("label", { class: "adna-lab__label", for: id, text: "Hypothetical minimum-length filter" }),
        el("div", { class: "adna-lab__row" }, [input, out]),
        verdict,
        el("p", { class: "adna-lab__hint", id: id + "-hint", text: "Trimming removes adapter bases from a read. Filtering then keeps or discards the whole read by its remaining length. The threshold here is illustrative, not a recommendation." }),
      ]);
      Object.assign(this, { input, out, verdict });
    },
    update(lab) {
      const s = lab.state;
      this.out.textContent = s.minLength + " bp";
      const ready = s.cycle >= READ_LENGTH && (!lab.has("trim") || s.checked);
      this.input.disabled = !ready;
      if (!ready) { this.verdict.textContent = lab.has("trim") ? "Check your cut first." : "Finish sequencing first."; return; }
      const kept = lab.boundary(), pass = kept >= s.minLength;
      this.verdict.replaceChildren(
        document.createTextNode("After correct trimming the read is " + kept + " bp. With a minimum of " + s.minLength + " bp it is "),
        el("span", { class: "adna-lab__verdict " + (pass ? "is-kept" : "is-discarded"), text: pass ? "kept." : "discarded." }),
        document.createTextNode(pass ? "" : " Note: a genuine short molecule is lost along with any artefacts of the same length."));
    },
  });

  // ---- the lab instance --------------------------------------------------------
  function mount(root, opts) {
    opts = opts || {};
    // Progressive use: opts.stages = [{ title, features: [...] }, ...]; each stage ADDS features.
    const stages = opts.stages || [{ title: "", features: opts.features || ["insert", "animate"] }];
    const features = stages.flatMap((st) => st.features).filter((f, i, a) => FEATURES[f] && a.indexOf(f) === i);
    const useCore = opts.core !== false;
    const lab = {
      id: "adna" + ++uid,
      root,
      state: {
        insert: clamp(opts.insertLength ?? 60, 0, MAX_INSERT),
        cycle: features.includes("animate") && !reducedMotion() ? 0 : READ_LENGTH,
        playing: false, cut: READ_LENGTH, checked: false, checkedCut: null,
        minLength: opts.minLength ?? 25,
      },
      features, sections: {}, timer: null,
      has: (f) => features.includes(f),
      boundary() { return Math.min(this.state.insert, READ_LENGTH); },
      addSection(name, children) {
        const s = el("div", { class: "adna-lab__section", "data-section": name }, children);
        this.body.appendChild(s); this.sections[name] = s; return s;
      },
      setInsert(v) { this.state.insert = clamp(v, 0, MAX_INSERT); this.resetRun(); },
      setCut(v) { this.state.cut = clamp(v, 0, READ_LENGTH); this.state.checked = false; this.render(); },
      checkCut(v) { this.state.checked = true; this.state.checkedCut = v; this.render(); },
      setMinLength(v) { this.state.minLength = v; this.render(); },
      resetRun() {
        this.pause();
        this.state.cycle = this.has("animate") && !reducedMotion() ? 0 : READ_LENGTH;
        this.state.cut = READ_LENGTH; this.state.checked = false; this.state.checkedCut = null;
        this.render();
      },
      play() {
        if (reducedMotion()) { this.state.cycle = READ_LENGTH; this.render(); return; }
        if (this.state.cycle >= READ_LENGTH) this.state.cycle = 0;
        this.state.playing = true;
        const step = () => {
          if (!this.state.playing) return;
          this.state.cycle = Math.min(READ_LENGTH, this.state.cycle + 1);
          this.render();
          if (this.state.cycle >= READ_LENGTH) { this.state.playing = false; this.render(); return; }
          this.timer = setTimeout(step, 38);
        };
        this.render(); step();
      },
      pause() { this.state.playing = false; clearTimeout(this.timer); this.render(); },
      replay() { this.resetRun(); this.play(); },
      render() { if (useCore) { drawMolecule(this); drawRead(this); } features.forEach((f) => FEATURES[f].update && FEATURES[f].update.call(this.featureState[f], this)); },
      featureState: {},
    };

    root.classList.add("adna-lab");
    root.replaceChildren(
      el("div", { class: "adna-lab__head" }, [
        el("h3", { class: "adna-lab__title", text: opts.title || "Ancient DNA Lab" }),
        el("span", { class: "adna-lab__badge", text: opts.badge || "Simulated example · synthetic sequences, not Great Auk data" }),
      ])
    );
    if (opts.intro) root.appendChild(el("p", { class: "adna-lab__intro", text: opts.intro }));
    lab.body = el("div");
    root.appendChild(lab.body);

    // core: molecule + read (present unless opts.core === false)
    if (useCore) {
    const core = lab.addSection("core", []);
    lab.svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
    lab.svg.setAttribute("class", "adna-lab__svg");
    lab.svg.setAttribute("viewBox", "0 0 1000 120");
    lab.svg.setAttribute("role", "img");
    lab.svgTitle = document.createElementNS("http://www.w3.org/2000/svg", "title");
    lab.svg.appendChild(lab.svgTitle);
    core.append(
      lab.svg,
      el("ul", { class: "adna-lab__legend" }, [
        el("li", {}, [el("span", { class: "adna-lab__swatch adna-lab__swatch--primer" }), "adapter with sequencing-primer site"]),
        el("li", {}, [el("span", { class: "adna-lab__swatch adna-lab__swatch--insert" }), "DNA insert (from the specimen)"]),
        el("li", {}, [el("span", { class: "adna-lab__swatch adna-lab__swatch--adapter" }), "distal adapter"]),
        el("li", {}, [el("span", { class: "adna-lab__swatch adna-lab__swatch--read" }), "read 1 (101 cycles, 5′→3′)"]),
      ]),
      lab.status = el("p", { class: "adna-lab__status", "aria-live": "off" }),
      lab.seqView = el("details", { class: "adna-lab__seqview", open: !narrow() }, [
        el("summary", { text: "Nucleotide view: the 101 bases of the read" }),
        lab.strip = el("div", { class: "adna-lab__strip has-ticks", "aria-hidden": "true" }),
      ]),
      lab.srRead = el("p", { class: "visually-hidden" })
    );
    for (let i = 0; i < READ_LENGTH; i++) {
      const c = el("span", { class: "adna-lab__cell", "data-pos": i + 1 });
      if (i === 0 || (i + 1) % 10 === 0) c.classList.add("is-tick");
      lab.strip.appendChild(c);
    }
    }

    features.forEach((f) => { lab.featureState[f] = {}; FEATURES[f].mount.call(lab.featureState[f], lab); });
    if (useCore && "ResizeObserver" in global) new ResizeObserver(() => drawMolecule(lab)).observe(lab.svg);

    // stage navigation: later stages' sections stay hidden until the student continues
    lab.stage = 0;
    lab.showStage = function (n) {
      this.stage = n;
      const visible = new Set(stages.slice(0, n + 1).flatMap((st) => st.features));
      features.forEach((f) => { if (this.sections[f]) this.sections[f].hidden = !visible.has(f); });
      if (this.nav) {
        this.navLabel.textContent = "Step " + (n + 1) + " of " + stages.length + (stages[n].title ? ": " + stages[n].title : "");
        this.navBack.hidden = n === 0;
        this.navNext.hidden = n === stages.length - 1;
        if (n < stages.length - 1) this.navNext.textContent = "Continue: " + (stages[n + 1].title || "next step") + " →";
      }
      if (this.seqView && visible.has("trim")) this.seqView.open = true;   // trimming needs the bases
      this.render();
    };
    if (stages.length > 1) {
      lab.navLabel = el("p", { class: "adna-lab__stage", "aria-live": "polite" });
      lab.navBack = el("button", { type: "button", text: "← Back" });
      lab.navNext = el("button", { type: "button", class: "is-primary" });
      lab.navBack.addEventListener("click", () => lab.showStage(lab.stage - 1));
      lab.navNext.addEventListener("click", () => { lab.showStage(lab.stage + 1); const f = stages[lab.stage].features[0]; if (lab.sections[f]) lab.sections[f].querySelector("input,button")?.focus(); });
      lab.nav = el("div", { class: "adna-lab__section adna-lab__nav" }, [lab.navLabel, el("div", { class: "adna-lab__row" }, [lab.navBack, lab.navNext])]);
      lab.body.appendChild(lab.nav);
    }
    if (opts.note !== false) root.appendChild(el("p", { class: "adna-lab__note", text: opts.note ||
      "Trimming removes adapter-derived bases only; it does not remove damaged bases at the ends of the genomic insert. " +
      "Here the boundary is known because the sequences are synthetic — real tools must find it by tolerant matching (Exercise 03)." }));
    lab.showStage(0);
    root.adnaLab = lab;
    return lab;
  }

  function clamp(v, a, b) { return Math.max(a, Math.min(b, v)); }

  function readBases(lab) {
    const L = lab.state.insert;
    return (GENOMIC.slice(0, L) + ADAPTER).slice(0, READ_LENGTH);
  }

  function drawRead(lab) {
    const s = lab.state, seq = readBases(lab), b = lab.boundary();
    const trimOn = lab.has("trim") && lab.sections.trim && !lab.sections.trim.hidden;   // trimming visible in this step?
    const reveal = !trimOn || s.checked;
    const cutAfter = trimOn ? (s.checked ? s.checkedCut : s.cut) : null;
    const cells = lab.strip.children;
    for (let i = 0; i < READ_LENGTH; i++) {
      const c = cells[i];
      c.className = "adna-lab__cell" + ((i === 0 || (i + 1) % 10 === 0) ? " is-tick" : "");
      if (i >= s.cycle) { c.textContent = "·"; c.classList.add("is-pending"); continue; }
      c.textContent = seq[i];
      if (!reveal) c.classList.add("is-neutral");
      else c.classList.add(i < b ? "is-genomic" : "is-adapter");
      if (s.checked && cutAfter != null && i >= cutAfter && i < b) c.classList.add("is-removed");
      if (cutAfter != null && cutAfter > 0 && i === cutAfter - 1 && cutAfter < READ_LENGTH) c.classList.add("cut-after");
    }
    lab.strip.classList.toggle("cut-at-start", cutAfter === 0 && s.cycle > 0);
    const L = s.insert;
    const where = s.cycle < READ_LENGTH ? "Cycle " + s.cycle + " of 101." : "Read complete: 101 cycles.";
    const what = s.cycle === 0 ? "" : s.cycle <= b
      ? " So far the read is all insert."
      : " The read has passed the end of the " + L + " bp insert and is now reading the distal adapter (from cycle " + (b + 1) + ").";
    lab.status.textContent = where + (reveal || s.cycle < READ_LENGTH ? what : " Now find where the adapter begins.");
    lab.srRead.textContent = s.cycle > 0
      ? "Read sequence so far, in groups of ten: " + seq.slice(0, s.cycle).match(/.{1,10}/g).join(" ")
      : "";
  }

  function drawMolecule(lab) {
    const s = lab.state, L = s.insert, svg = lab.svg;
    const total = PRIMER_SITE + L + Math.max(40, READ_LENGTH - L + 20);
    const x0 = 20, w = 960, k = w / total;
    const X = (bases) => x0 + bases * k;
    const ns = "http://www.w3.org/2000/svg";
    while (svg.lastChild && svg.lastChild !== lab.svgTitle) svg.removeChild(svg.lastChild);
    const add = (tag, a) => { const n = document.createElementNS(ns, tag); for (const [kk, v] of Object.entries(a)) n.setAttribute(kk, v); svg.appendChild(n); return n; };
    // defs for hatching
    const defs = add("defs", {});
    const pat = document.createElementNS(ns, "pattern");
    Object.entries({ id: lab.id + "-hatch", width: 8, height: 8, patternUnits: "userSpaceOnUse", patternTransform: "rotate(45)" }).forEach(([a, v]) => pat.setAttribute(a, v));
    const pr = document.createElementNS(ns, "rect"); pr.setAttribute("width", 8); pr.setAttribute("height", 8); pr.setAttribute("fill", "#a9682c");
    const pl = document.createElementNS(ns, "rect"); pl.setAttribute("width", 3); pl.setAttribute("height", 8); pl.setAttribute("fill", "#f8ecdf");
    pat.append(pr, pl); defs.appendChild(pat);
    // Keep labels readable when the SVG is scaled down on narrow screens.
    const shown = svg.getBoundingClientRect().width || 1000;
    const fs = Math.min(44, Math.max(15, 15 * (1000 / shown) * 0.85));
    svg.setAttribute("viewBox", "0 0 1000 " + Math.round(92 + fs * 2.2));
    const y = Math.round(28 + fs * 1.6), h = 22;
    add("rect", { x: X(0), y, width: PRIMER_SITE * k, height: h, rx: 4, fill: "#9fb3c4" });
    if (L > 0) add("rect", { x: X(PRIMER_SITE), y, width: L * k, height: h, fill: "#2f6690" });
    const distal = total - PRIMER_SITE - L;
    add("rect", { x: X(PRIMER_SITE + L), y, width: distal * k, height: h, rx: 4, fill: "url(#" + lab.id + "-hatch)" });
    const lbl = (x, t, anchor) => { const n = add("text", { x, y: y + h + fs + 4, "font-size": fs, fill: "#51677d", "text-anchor": anchor || "middle" }); n.textContent = t; };
    if (L * k >= fs * 4.5) lbl(X(PRIMER_SITE + L / 2), "insert " + L + " bp");
    // read arrow (5'→3') from the end of the primer site
    const len = Math.min(s.cycle, READ_LENGTH);
    const ay = y - 22;
    add("line", { x1: X(PRIMER_SITE), y1: ay, x2: X(PRIMER_SITE + READ_LENGTH), y2: ay, stroke: "#c9d9e3", "stroke-width": 4, "stroke-dasharray": "6 6" });
    if (len > 0) {
      add("line", { x1: X(PRIMER_SITE), y1: ay, x2: X(PRIMER_SITE + len), y2: ay, stroke: "#0b2942", "stroke-width": 6, "stroke-linecap": "round" });
      add("polygon", { points: [X(PRIMER_SITE + len) + 2, ay, X(PRIMER_SITE + len) - 9, ay - 8, X(PRIMER_SITE + len) - 9, ay + 8].join(" "), fill: "#0b2942" });
    }
    add("line", { x1: X(PRIMER_SITE + READ_LENGTH), y1: ay - 14, x2: X(PRIMER_SITE + READ_LENGTH), y2: y + h + 4, stroke: "#0b2942", "stroke-width": 1.5, "stroke-dasharray": "3 4" });
    const t = add("text", { x: Math.min(X(PRIMER_SITE + READ_LENGTH), 1000 - fs * 2.4), y: ay - 18, "font-size": fs, fill: "#0b2942", "text-anchor": "middle" }); t.textContent = "cycle 101";
    lab.svgTitle.textContent = "Library molecule: adapter with primer site, a " + L + " base insert, then the distal adapter. Read 1 runs 101 cycles from the primer site" +
      (L < READ_LENGTH ? ", through the whole insert and " + (READ_LENGTH - L) + " bases into the distal adapter." : " and ends inside the insert, before the distal adapter.");
  }

  function autoMount() {
    document.querySelectorAll("[data-adna-lab]").forEach((n) => {
      if (n.adnaLab) return;
      mount(n, {
        features: (n.getAttribute("data-features") || "insert,animate").split(",").map((x) => x.trim()),
        insertLength: Number(n.getAttribute("data-insert") || 60),
        minLength: Number(n.getAttribute("data-min-length") || 25),
        title: n.getAttribute("data-title") || undefined,
        intro: n.getAttribute("data-intro") || undefined,
      });
    });
  }

  // ---- Exercise 06: compare filtering strategies on a SIMULATED set of inserts -------------
  const SIM_POPULATION = (function () {
    const r = prng(184406), pop = [];
    for (let i = 0; i < 400; i++) {
      if (r() < 0.06) { pop.push(0); continue; }                       // adapter dimers (no insert)
      const z = Math.sqrt(-2 * Math.log(r() || 1e-9)) * Math.cos(2 * Math.PI * r());
      pop.push(Math.max(8, Math.min(180, Math.round(Math.exp(Math.log(48) + 0.5 * z)))));   // synthetic, skewed to short
    }
    return pop;
  })();
  const STRATEGIES = [
    { id: "none", label: "No adapter trimming, no length filter", trim: false, min: 0 },
    { id: "moderate", label: "Trim adapters, then keep reads ≥ 25 bp", trim: true, min: 25 },
    { id: "strict", label: "Trim adapters, then keep reads ≥ 70 bp", trim: true, min: 70 },
  ];
  const BINS = [[0, 0, "0 (dimer)"], [1, 19, "1–19"], [20, 29, "20–29"], [30, 39, "30–39"], [40, 49, "40–49"], [50, 59, "50–59"],
    [60, 69, "60–69"], [70, 79, "70–79"], [80, 89, "80–89"], [90, 100, "90–100"], [101, 1e9, "≥101 (no adapter)"]];
  function fate(L, st) {        // what happens to the read from an insert of length L under strategy st
    if (!st.trim) return L < 101 ? "adapter" : "kept";                   // read stays 101 bases; adapter left in it if L < 101
    const len = Math.min(L, 101);
    return len >= Math.max(1, st.min) ? "kept" : "discarded";
  }
  function summary(st) {
    const out = { kept: 0, adapter: 0, discarded: 0, dimersKept: 0, shortLost: 0, shortTotal: 0 };
    SIM_POPULATION.forEach((L) => {
      const f = fate(L, st);
      out[f]++;
      if (L === 0 && f !== "discarded") out.dimersKept++;
      if (L >= 1 && L < 50) { out.shortTotal++; if (f === "discarded") out.shortLost++; }
    });
    return out;
  }
  registerFeature("filterCompare", {
    mount(lab) {
      const name = lab.id + "-strategy";
      const fs = el("fieldset", { class: "adna-lab__fieldset" }, [el("legend", { class: "adna-lab__label", text: "Preprocessing strategy (thresholds are illustrative, not recommendations)" })]);
      STRATEGIES.forEach((st, i) => {
        const id = name + "-" + st.id;
        const input = el("input", { type: "radio", name, id, value: st.id, checked: i === 1 });
        input.addEventListener("change", () => { lab.state.strategy = st.id; lab.render(); });
        fs.appendChild(el("div", { class: "adna-lab__radio" }, [input, el("label", { for: id, text: st.label })]));
      });
      lab.state.strategy = "moderate";
      const chart = el("div", { class: "adna-lab__hist", role: "img" });
      const legend = el("ul", { class: "adna-lab__legend" }, [
        el("li", {}, [el("span", { class: "adna-lab__swatch adna-lab__swatch--insert" }), "kept"]),
        el("li", {}, [el("span", { class: "adna-lab__swatch adna-lab__swatch--adapter" }), "kept, adapter still in the read"]),
        el("li", {}, [el("span", { class: "adna-lab__swatch adna-lab__swatch--gone" }), "discarded"]),
      ]);
      const table = el("table", { class: "adna-lab__table" });
      lab.addSection("filterCompare", [
        el("p", { class: "adna-lab__hint", text: "400 simulated molecules: each bar counts inserts of that length. With single-end 101-cycle reads, inserts of 101 bp or more never reach the adapter, so they share one bar." }),
        fs, chart, legend,
        el("div", { class: "adna-lab__tablewrap", tabindex: "0", role: "region", "aria-label": "Comparison of the three strategies" }, [table]),
        el("p", { class: "adna-lab__hint", text: "Here we know which molecules are adapter dimers and which are genuine inserts only because the data are simulated; real reads carry no such labels. Whether very short reads map specifically depends on the reference and the mapping settings (Modules 05–06). Fewer, longer reads and tidier QC plots are not automatically better ancient-DNA data." }),
      ]);
      Object.assign(this, { chart, table });
    },
    update(lab) {
      const st = STRATEGIES.find((x) => x.id === lab.state.strategy);
      const bins = BINS.map(([a, b, label]) => {
        const c = { label, kept: 0, adapter: 0, discarded: 0 };
        SIM_POPULATION.forEach((L) => { if (L >= a && L <= b) c[fate(L, st)]++; });
        c.total = c.kept + c.adapter + c.discarded; return c;
      });
      const max = Math.max(...bins.map((b) => b.total));
      this.chart.replaceChildren(...bins.map((b) => el("div", { class: "adna-lab__bar", title: b.label + ": " + b.total }, [
        el("div", { class: "adna-lab__barstack", style: "height:" + (100 * b.total / max).toFixed(1) + "%" }, [
          b.discarded ? el("span", { class: "is-gone", style: "flex:" + b.discarded }) : null,
          b.adapter ? el("span", { class: "is-adapter", style: "flex:" + b.adapter }) : null,
          b.kept ? el("span", { class: "is-kept", style: "flex:" + b.kept }) : null,
        ]),
        el("span", { class: "adna-lab__barlabel", text: b.label }),
      ])));
      const sm = summary(st);
      this.chart.setAttribute("aria-label", "Histogram of simulated insert lengths under '" + st.label + "': " + sm.kept + " reads kept, " + sm.adapter + " kept with adapter, " + sm.discarded + " discarded.");
      const rows = STRATEGIES.map((x) => ({ x, s: summary(x) }));
      const N = SIM_POPULATION.length, pct = (n) => Math.round(100 * n / N) + "%";
      this.table.replaceChildren(
        el("thead", {}, [el("tr", {}, [el("th", { scope: "col", text: "Measure" }), ...rows.map(({ x }) => el("th", { scope: "col", class: x.id === st.id ? "is-current" : "", text: x.label }))])]),
        el("tbody", {}, [
          ["Reads kept", (s) => (s.kept + s.adapter) + " (" + pct(s.kept + s.adapter) + ")"],
          ["…of which still contain adapter", (s) => String(s.adapter)],
          ["Adapter dimers kept", (s) => String(s.dimersKept)],
          ["Short inserts (1–49 bp) discarded", (s) => s.shortLost + " of " + s.shortTotal],
        ].map(([h, f]) => el("tr", {}, [el("th", { scope: "row", text: h }), ...rows.map(({ x, s }) => el("td", { class: x.id === st.id ? "is-current" : "", text: f(s) }))])))
      );
    },
  });

  // ---- Exercise 07: static diagram, molecule termini vs read ends (no animation) ------------------
  registerFeature("termini", {
    mount(lab) {
      const seg = (cls, text, extra) => el("span", Object.assign({ class: "adna-term__seg " + cls }, extra || {}), text ? [text] : []);
      const dmg = (text) => el("span", { class: "adna-term__mark", text });
      const row = (title, note, strip) => el("li", { class: "adna-term__row" }, [
        el("p", { class: "adna-term__title", text: title }), strip, el("p", { class: "adna-lab__hint", text: note })]);
      const list = el("ol", { class: "adna-term" }, [
        row("1 · In the specimen (schematic)",
          "Post-mortem deamination turns cytosine (C) into uracil (U). It is most common near the ends of molecules, often in single-stranded overhangs.",
          el("div", { class: "adna-term__strip" }, [
            el("div", { class: "adna-term__strand" }, [el("span", { class: "adna-term__end", text: "5′" }), dmg("U"), seg("is-dna", "top strand"), el("span", { class: "adna-term__end", text: "3′" })]),
            el("div", { class: "adna-term__strand is-offset" }, [el("span", { class: "adna-term__end", text: "3′" }), seg("is-dna", "bottom strand"), dmg("U"), el("span", { class: "adna-term__end", text: "5′" })]),
          ])),
        row("2 · After library preparation",
          "End repair can fill in or remove overhangs before adapters are added, so the ends that get sequenced may differ by a few bases from the molecule's original ends.",
          el("div", { class: "adna-term__strip" }, [
            el("div", { class: "adna-term__strand" }, [seg("is-adapter", "adapter"), dmg("U"), seg("is-dna", "insert"), dmg("A*"), seg("is-adapter", "adapter")]),
          ])),
        row("3 · Read 1, single-end, 101 cycles",
          "The read starts at the insert's 5′ end, so a U shows up as T where the reference has C (C→T), most often in the first bases. The read's 3′ end is reliably the insert's 3′ end when the read reached that end: usually because the insert was shorter than the read and its adapter was found and trimmed (an insert exactly as long as the read also ends there, but no adapter shows it). Then, in conventional double-stranded libraries, damage on the other strand appears as G→A near the 3′ end. If the insert is longer than the read, the read stops before the molecule's end; if the adapter was missed, the end is inside the read rather than at its 3′ end. Either way the 3′ signal is diluted or misplaced, not necessarily absent.",
          el("div", { class: "adna-term__strip" }, [
            el("div", { class: "adna-term__strand" }, [el("span", { class: "adna-term__end", text: "5′" }), dmg("C→T"), seg("is-read", "read"), dmg("G→A"), el("span", { class: "adna-term__end", text: "3′" })]),
            el("p", { class: "adna-term__case", text: "↳ G→A shows clearly at the read's 3′ end mainly in reads that reached the molecule's end, usually those whose adapter was correctly trimmed." }),
          ])),
      ]);
      lab.addSection("termini", [
        list,
        el("p", { class: "adna-lab__hint", text: "* In double-stranded library preparation, the U on the bottom strand is copied as A opposite it, read as G→A. Single-stranded libraries show C→T at both ends instead. UDG treatment removes most uracils (partial UDG treatment leaves some at the very ends). Formal damage profiles are measured on mapped reads in Module 07, and are consistent with authenticity, not proof of it." }),
      ]);
    },
  });

  global.AncientDNALab = { mount, registerFeature, READ_LENGTH, _sequences: { GENOMIC, ADAPTER } };
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", autoMount); else autoMount();
})(window);
