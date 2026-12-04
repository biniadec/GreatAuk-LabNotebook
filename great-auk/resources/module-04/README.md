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
| `tests/pipeline/run_pipeline_tests.sh` | 60 regression checks for `pp_lib.sh` and both templates, with a stand-in tool and simulated Slurm. |

## Status: read before use

- **[TESTED LOCALLY]** The helpers, `pp_lib.sh` and both templates pass all checks on a laptop
  (macOS: bash 3.2, BSD awk, Apple gzip, GNU md5sum), on synthetic data only.
- **Not tested on Mjolnir.** Before students rely on them, run both test scripts on Mjolnir
  (GNU bash, awk and gzip):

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
helpers relative to itself. The batch templates point to this folder through `__COURSE_FILES__`.
