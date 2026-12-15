/**
 * modules-data.js
 *
 * Single source of truth for the course structure: the nine modules, their
 * status, and (for active modules) the list of exercise IDs they contain.
 * The home dashboard and the sidebar progress indicators both read from
 * this file so that totals stay consistent across pages.
 *
 * When a new module is fully developed, update its `status` to "active"
 * and fill in `exerciseIds` with the exercise IDs used in that module's
 * HTML (the values of each exercise's data-exercise-id attribute).
 */

(function (global) {
  "use strict";

  const MODULES = [
    {
      id: 0,
      slug: "00-getting-started",
      number: "00",
      title: "Getting Started on Mjolnir",
      status: "active",
      // The original Great Auk Module 00, replaced for new students by the
      // shared HoloBase Module 00 (module-00/). Kept, read-only, so existing
      // answers stay available and the dashboard can still show them; left
      // out of progress totals and "continue learning", because nobody can
      // complete it any more.
      archived: true,
      // Shown separately from active progress for anyone with saved work in it.
      historyLabel: "Previous Mjolnir training",
      summary:
        "Prepare to work independently on the UCPH Mjolnir HPC cluster before starting the Great Auk genomics analysis.",
      exerciseIds: [
        "m0-ex01", "m0-ex02", "m0-ex03", "m0-ex04", "m0-ex05",
        "m0-ex06", "m0-ex07", "m0-ex08", "m0-ex09", "m0-ex10",
        "m0-ex11", "m0-ex12", "m0-ex13", "m0-ex14", "m0-ex15",
        "m0-ex16", "m0-ex17", "m0-ex18", "m0-ex19", "m0-ex20",
        "m0-ex21",
      ],
    },
    {
      id: 1,
      slug: "01-reference-genome",
      number: "01",
      title: "Reference Genome",
      status: "active",
      summary:
        "Investigate Alcidae taxonomy, evaluate candidate genome assemblies, and reproducibly obtain the Great Auk's mapping reference.",
      exerciseIds: [
        "m1-ex01", "m1-ex02", "m1-ex03", "m1-ex04",
        "m1-ex05", "m1-ex06", "m1-ex07", "m1-ex08",
      ],
    },
    {
      id: 2,
      slug: "02-raw-sequencing-data",
      number: "02",
      title: "Raw Sequencing Data",
      status: "active",
      summary:
        "Understand what the Great Auk's raw sequencing data actually represent, then find, download, and document them from ENA.",
      exerciseIds: [
        "m2-ex01", "m2-ex02", "m2-ex03", "m2-ex04", "m2-ex05",
        "m2-ex06", "m2-ex07", "m2-ex08", "m2-ex09", "m2-ex10",
        "m2-ex11",
      ],
    },
    {
      id: 3,
      slug: "03-raw-read-qc",
      number: "03",
      title: "Raw Read QC",
      status: "active",
      summary:
        "Inspect the real Great Auk FASTQ files with FastQC and MultiQC, and diagnose what the raw data look like before anything is changed.",
      exerciseIds: [
        "m3-ex01", "m3-ex02", "m3-ex03", "m3-ex04", "m3-ex05",
        "m3-ex06", "m3-ex07", "m3-ex08", "m3-ex09", "m3-ex10",
      ],
    },
    {
      id: 4,
      slug: "04-preprocessing",
      number: "04",
      title: "Pre-processing",
      status: "active",
      summary:
        "Turn the raw-read QC into justified preprocessing decisions, test them on GH4, and scale up reproducibly to all 13 libraries after a supervisor checkpoint.",
      // The Preflight comes first: it verifies the GH4 FASTQ against ENA before preprocessing.
      // The Setup installs the Module 04 course resources into the student's project (interim,
      // until a shared course folder exists on Mjolnir).
      // m4-ex01..m4-ex11 keep their IDs (saved progress is keyed on them).
      exerciseIds: [
        "m4-preflight-ena", "m4-setup-resources",
        "m4-ex01", "m4-ex02", "m4-ex03", "m4-ex04", "m4-ex05", "m4-ex06",
        "m4-ex07", "m4-ex08", "m4-ex09", "m4-ex10", "m4-ex11",
      ],
      // Display names for IDs without an exercise number (home.js "continue" card).
      exerciseLabels: { "m4-preflight-ena": "the Preflight", "m4-setup-resources": "the Setup" },
      // Student preview: practical exercises that depend on unverified GH4 QC observations,
      // Mjolnir tools/settings or cluster resources. They are readable but can't be marked
      // complete (progress.js), don't count towards progress (home.js, supervisor.js), and
      // their commands are shown as non-copyable previews. Remove an ID here (reviewed commit,
      // then rebuild the page) only once that exercise has been verified.
      pendingExerciseIds: [
        "m4-ex10", "m4-ex11",
      ],
      // Also needs the supervisor's approval of the student's exact config (Exercise 10); the
      // 13-library job enforces it on the cluster with a supervisor-owned approval record.
      approvalExerciseIds: ["m4-ex11"],
    },
    {
      id: 5,
      slug: "05-prepare-reference",
      number: "05",
      title: "Prepare Reference",
      status: "placeholder",
      summary:
        "Index and prepare the reference genome for read mapping.",
      exerciseIds: [],
    },
    {
      id: 6,
      slug: "06-mapping",
      number: "06",
      title: "Mapping",
      status: "placeholder",
      summary:
        "Align processed reads against the reference genome.",
      exerciseIds: [],
    },
    {
      id: 7,
      slug: "07-mapping-qc",
      number: "07",
      title: "Mapping QC",
      status: "placeholder",
      summary:
        "Evaluate alignment quality, coverage, and potential mapping artefacts.",
      exerciseIds: [],
    },
    {
      id: 8,
      slug: "08-genomic-diversity",
      number: "08",
      title: "Genomic Diversity",
      status: "placeholder",
      summary:
        "Estimate genetic diversity and related population genomic statistics.",
      exerciseIds: [],
    },
    {
      id: 9,
      slug: "09-mitochondrial-genetics",
      number: "09",
      title: "Mitochondrial Genetics",
      status: "placeholder",
      summary:
        "Extract and analyse mitochondrial genome data separately from the nuclear genome.",
      exerciseIds: [],
    },
  ];

  global.GreatAuk = global.GreatAuk || {};
  global.GreatAuk.MODULES = MODULES;
  // Per-project registry, so pages that need more than one project's module
  // list at once (supervisor.html; Thylacine's shared Module 00) can read
  // Great Auk's without relying on GreatAuk.MODULES, which each project page
  // points at its own list.
  global.GreatAuk.MODULES_BY_PROJECT = Object.assign(global.GreatAuk.MODULES_BY_PROJECT || {}, { "great-auk": MODULES });
})(window);
