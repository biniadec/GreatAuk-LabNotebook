/**
 * progress.js
 *
 * Wires up the interactive parts of a module page:
 *  - completion checkboxes (persisted via ProgressStore)
 *  - notes textareas (persisted via ProgressStore, debounced)
 *  - copy-to-clipboard buttons on command blocks
 *  - the module's own progress bar
 *
 * Expects each exercise to be a .exercise element with a
 * [data-exercise-id] attribute, containing:
 *   input[type=checkbox][data-role="complete-checkbox"]
 *   textarea[data-role="notes"]
 * and optionally .copy-btn buttons with a sibling .command-block.
 */

(function () {
  "use strict";

  // A page whose exercises are inserted after load (shared content, e.g.
  // Thylacine's Module 00) sets GreatAuk.DEFER_MODULE_INIT and calls
  // GreatAuk.initModulePage() itself once the content is in place and its
  // IDs validated. Every other page initialises on DOMContentLoaded exactly
  // as before.
  let initialised = false;
  async function initModulePage() {
    if (initialised) return;
    initialised = true;
    const GA = window.GreatAuk || {};
    if (GA.authReady) await GA.authReady;
    initExercises(Boolean(GA.PREVIEW_MODE), Boolean(GA.READ_ONLY_ARCHIVE));
    initCopyButtons();
  }

  window.GreatAuk = window.GreatAuk || {};
  window.GreatAuk.initModulePage = initModulePage;

  document.addEventListener("DOMContentLoaded", () => {
    if (!window.GreatAuk.DEFER_MODULE_INIT) initModulePage();
  });

  // An exercise is LOCKED while its module lists it as pending (awaiting dataset/HPC
  // verification) or needing supervisor approval, or while its section carries
  // data-availability="pending" (the page's own safe default). Locked exercises keep their
  // notes editable, show any saved completion as it is, but can't be marked complete and
  // don't count towards this page's progress. Pages without such lists are unaffected.
  function lockedSet() {
    const mods = (window.GreatAuk && window.GreatAuk.MODULES) || [];
    const ids = new Set();
    mods.forEach((m) => [...(m.pendingExerciseIds || []), ...(m.approvalExerciseIds || [])].forEach((id) => ids.add(id)));
    document.querySelectorAll('[data-exercise-id][data-availability="pending"]').forEach((el) => ids.add(el.getAttribute("data-exercise-id")));
    return ids;
  }

  function initExercises(preview, readOnly) {
    const exerciseEls = Array.from(document.querySelectorAll("[data-exercise-id]"));
    if (exerciseEls.length === 0) return;

    const store = window.GreatAuk.ProgressStore;
    const locked = lockedSet();

    exerciseEls.forEach(async (el) => {
      const id = el.getAttribute("data-exercise-id");
      const checkbox = el.querySelector('[data-role="complete-checkbox"]');
      if (locked.has(id) && checkbox) {
        checkbox.disabled = true;
        checkbox.setAttribute("aria-disabled", "true");
      }
      const textarea = el.querySelector('[data-role="notes"]');
      const saveStatus = el.querySelector('[data-role="notes-status"]');

      // Preview mode: exercises are inspectable but read-only, with nothing
      // read from or written to anyone's progress.
      if (preview) {
        if (checkbox) checkbox.disabled = true;
        if (textarea) {
          textarea.readOnly = true;
          textarea.setAttribute("aria-readonly", "true");
        }
        if (saveStatus) saveStatus.textContent = "Preview — not saved";
        return;
      }

      const [isComplete, notes] = await Promise.all([
        store.isExerciseComplete(id),
        store.getExerciseNotes(id),
      ]);

      // Archived original: show what was saved, exactly as saved, and
      // accept no changes (sync-adapter.js refuses every write as well).
      if (readOnly) {
        if (checkbox) { checkbox.checked = isComplete; checkbox.disabled = true; }
        setExerciseVisualState(el, isComplete);
        if (textarea) {
          textarea.value = notes;
          textarea.readOnly = true;
          textarea.setAttribute("aria-readonly", "true");
        }
        if (saveStatus) { saveStatus.textContent = "Archived — read-only"; saveStatus.classList.add("notes-status--archived"); }
        return;
      }

      if (checkbox && locked.has(id)) {
        // Show what is saved, change nothing (no listener, so no write).
        checkbox.checked = isComplete;
        setExerciseVisualState(el, false);
      } else if (checkbox) {
        checkbox.checked = isComplete;
        setExerciseVisualState(el, isComplete);
        checkbox.addEventListener("change", async () => {
          if (saveStatus) saveStatus.textContent = "Saving…";
          await store.setExerciseComplete(id, checkbox.checked);
          setExerciseVisualState(el, checkbox.checked);
          updateModuleProgressBar();
          // Status text is finished by the "greatauk:sync-status" listener
          // below once the background Supabase attempt actually resolves.
        });
      }

      if (textarea) {
        textarea.value = notes;
        let debounceTimer = null;
        textarea.addEventListener("input", () => {
          if (saveStatus) saveStatus.textContent = "Saving…";
          clearTimeout(debounceTimer);
          debounceTimer = setTimeout(async () => {
            await store.setExerciseNotes(id, textarea.value);
            // Status text is finished by the "greatauk:sync-status" listener
            // below once the background Supabase attempt actually resolves.
          }, 500);
        });
      }
    });

    updateModuleProgressBar();
  }

  // Fired by sync-adapter.js once a change has actually reached Supabase
  // (or definitively failed to and been queued) — keeps this file ignorant
  // of Supabase itself, same as everything else in ProgressStore's design.
  window.addEventListener("greatauk:sync-status", (event) => {
    const { exerciseId, status } = (event && event.detail) || {};
    if (!exerciseId) return;
    const saveStatus = document.querySelector(
      `[data-exercise-id="${exerciseId}"] [data-role="notes-status"]`
    );
    if (!saveStatus) return;
    saveStatus.textContent = status === "synced" ? "Saved & synced" : "Saved locally — waiting to sync";
  });

  function setExerciseVisualState(el, isComplete) {
    el.classList.toggle("is-complete", isComplete);
  }

  async function updateModuleProgressBar() {
    const bar = document.querySelector("[data-role='module-progress']");
    if (!bar) return;

    const exerciseEls = Array.from(document.querySelectorAll("[data-exercise-id]"));
    const locked = lockedSet();
    const allIds = exerciseEls.map((el) => el.getAttribute("data-exercise-id"));
    const ids = allIds.filter((id) => !locked.has(id));
    const pending = allIds.length - ids.length;
    const store = window.GreatAuk.ProgressStore;
    const completed = await store.countCompleted(ids);
    const total = ids.length;
    const pct = total === 0 ? 0 : Math.round((completed / total) * 100);

    const fill = bar.querySelector(".progress-fill");
    const label = bar.querySelector("[data-role='module-progress-label']");
    if (fill) fill.style.width = pct + "%";
    if (label) label.textContent = pending
      ? `${completed} of ${total} available exercises complete · ${pending} awaiting verification`
      : `${completed} of ${total} exercises complete`;
  }

  function initCopyButtons() {
    document.querySelectorAll(".copy-btn").forEach((btn) => {
      btn.addEventListener("click", async () => {
        const targetSelector = btn.getAttribute("data-copy-target");
        const block = targetSelector
          ? document.querySelector(targetSelector)
          : btn.closest(".command-block");
        if (!block) return;

        const text = block.getAttribute("data-command") || block.innerText;
        try {
          await navigator.clipboard.writeText(text.trim());
        } catch (err) {
          console.warn("[GreatAuk] clipboard copy failed", err);
          return;
        }
        const original = btn.textContent;
        btn.textContent = "Copied";
        btn.classList.add("copied");
        setTimeout(() => {
          btn.textContent = original;
          btn.classList.remove("copied");
        }, 1400);
      });
    });
  }
})();
