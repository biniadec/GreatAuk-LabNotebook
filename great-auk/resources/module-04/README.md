# Module 04 course resources (Great Auk, draft v3)

These files are **provided infrastructure** for Module 04 (Pre-processing). Students **use** them and
read their messages; writing or changing them is not part of the course.

| File | What it does |
|---|---|
| `fq_helpers.sh` | `fq_check FILE`, `fq_first_n IN N OUT`, `fq_every_kth IN K OUT`, `fq_md5 FILE`. Validate arguments, read the whole input in one validating pass, write to a temporary file and rename it only after validation, never overwrite. |
| `lib/pp_lib.sh` | `pp_status RUN LIB` (DONE / ABSENT / STALE / INCONSISTENT), `pp_process RUN LIB RAW_MD5` and `pp_require_approval RECORD` (supervisor approval, below). Checks the raw MD5, validates the output, writes `.md5`, `provenance.tsv` and finally `.done`. Refuses a config that still contains placeholders. |
| `templates/preprocessing_config.sh` | The one file students fill in (tool module, version line, approved command), copied to `metadata/preprocessing_config.sh`. |
| `templates/preprocess_GH4.sbatch` | Batch job for GH4 (SRR32500061) only (Exercise 08). |
| `templates/preprocess_array.sbatch` | Array job for all 13 libraries (Exercise 11). Every task stops unless the supervisor's approval record names the exact config in use. |
| `tests/helpers/run_helper_tests.sh` | 82 regression checks for `fq_helpers.sh`. |
| `tests/pipeline/run_pipeline_tests.sh` | 67 regression checks for `pp_lib.sh` and both templates, with a stand-in tool and simulated Slurm, run from a read-only copy of this folder. |

## Status: read before use

- **[TESTED LOCALLY]** The helpers, `pp_lib.sh` and both templates pass all checks on a laptop
  (macOS: bash 3.2, BSD awk, Apple gzip, GNU md5sum), on synthetic data only.
- **[TESTED ON MJOLNIR, previous version]** The course team ran the previous version of these files on
  Mjolnir, with a real adapter-trimming tool. That run found two problems, fixed in this version:
  1. The tool wrote to a temporary name without `.gz`, so tools that choose compression from the output
     name (cutadapt, fastp) wrote plain text. `pp_process` now gives the tool a temporary name ending in
     `.fastq.gz` (inside a `*.partial.*` folder) and refuses output that is not gzip.
  2. Templates copied from a read-only install stayed read-only, so students could not edit them. The
     course commands now run `chmod u+w` on their own copies; the installed files stay read-only.
- **Re-run both test scripts on Mjolnir** (GNU bash, awk and gzip) after installing this version:

  ```bash
  bash tests/helpers/run_helper_tests.sh
  bash tests/pipeline/run_pipeline_tests.sh
  ```

  Both must end with `0 failed`. They create and delete their own temporary folder and touch nothing
  else.
- **[MJOLNIR TEMPLATE]** The templates contain placeholders such as `__PARTITION__`, `__QOS__`,
  `__CPUS__`, `__MEM__`, `__TIME__`, `__COURSE_FILES__`, `__APPROVAL_RECORD__`, `__TOOL_MODULE__`,
  `__VERSION__` and an `EDIT ME` line. None of these values is known yet: they must come from
  Mjolnir (`module avail`, partition and QoS names, resource limits), from the student's decision
  record, and (`__APPROVAL_RECORD__`) from the supervisor. Nothing
  here prescribes a tool, adapter, threshold or resource request.
- An unedited config is refused by `pp_lib.sh` before anything is written.

## For supervisors: recording an approval (Exercise 10 → Exercise 11)

The approval is not something the student writes, and it is not stored in their config (editing the
config would change its checksum and make GH4 STALE). After the checkpoint, if you approve the
student's settings, record the SHA-256 of their **exact** `metadata/preprocessing_config.sh` in a
small file that **you own** and that the student can read but not write, then give them its path.
For example (the folder and file names are yours to choose; on Mjolnir, use a folder whose
permissions you have checked):

```bash
( set -euo pipefail
  CFG="<student's project>/metadata/preprocessing_config.sh"
  REC="<your approvals folder>/<student>_module04_approval.tsv"
  [ ! -e "$REC" ] || { echo "STOP: $REC exists" >&2; exit 1; }
  printf 'config_sha256\t%s\napproved_by\t%s\napproved_on\t%s\n' \
    "$(sha256sum "$CFG" | cut -d' ' -f1)" "<your name>" "$(date +%Y-%m-%d)" > "$REC"
  chmod 644 "$REC"        # readable by the student, writable only by you
)
```

The array job (`pp_require_approval`) refuses to start if the record is missing, if the person running
the job owns it or can write it or its folder, if a field is missing, or if the config has changed
since (even one character). Each processed library's `provenance.tsv` then records `approval_record`,
`approved_by` and `approved_on`, and the handover manifest shows them.

**Limits.** This prevents accidental and self-declared approval. A student who deliberately edits
their own copy of the job script can bypass it; the missing approval rows in `provenance.tsv` and the
manifest then show that. The site also keeps Exercise 11 locked (it is listed in
`approvalExerciseIds` in `js/modules-data.js`) until it is unlocked by a reviewed change.

## Layout expected on Mjolnir

Keep the folder structure as it is (`fq_helpers.sh` next to `lib/`), because `pp_lib.sh` finds the
helpers relative to itself. The batch templates point to this folder through `__COURSE_FILES__`, which the course commands fill in
(with the installed folder's absolute path) when they copy a template into the student's project.

## Installing on Mjolnir

### Interim: one copy per student (current)

Until a shared course folder exists, each student installs these files once into their own project
with the Module 04 **Setup** step, at `course_resources/module-04/`. The Setup command:

- downloads only `fq_helpers.sh`, `lib/pp_lib.sh` and the three templates (about 25 kB; not the
  tests or this README), from `raw.githubusercontent.com` at a **pinned commit**, never from a branch;
- downloads into `course_resources/module-04.partial/` and checks every file against the SHA-256
  values published in the command and in `SHA256SUMS-<commit>.txt` next to this README;
- only then renames the folder to `course_resources/module-04/`, adds `COURSE_COMMIT` (the pinned
  commit) and `SHA256SUMS`, and makes everything read-only;
- does nothing if the same release is already installed, and stops without changing anything if a
  different installation is there.

Every exercise command that uses the files first checks `COURSE_COMMIT`, the `SHA256SUMS` file and
every checksum, and stops if anything is missing or changed.

### Later: one shared folder

A shared folder would replace the per-student copies. It must be:

- readable by every student account on the course (read and execute on every directory);
- writable only by the course team, and set read-only after installing (`chmod -R a-w`);
- the same files as the Setup installs, including `COURSE_COMMIT` and `SHA256SUMS`, with the layout
  unchanged.

To switch, the course team sets that absolute path in the one place in the page source where the
course-files location is defined, removes the Setup step, re-runs both test scripts from the shared
folder, and rebuilds the page. The exercises themselves don't change.

Students never edit the installed files. The course commands copy the templates into the student's
own project, fill in the course-files path in the batch scripts, and make those copies writable
(`chmod u+w`).
