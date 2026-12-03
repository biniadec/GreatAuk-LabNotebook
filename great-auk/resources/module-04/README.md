# Module 04 course resources (Great Auk, draft v3)

These files are **provided infrastructure** for Module 04 (Pre-processing). Students **use** them and
read their messages; writing or changing them is not part of the course.

| File | What it does |
|---|---|
| `fq_helpers.sh` | `fq_check FILE`, `fq_first_n IN N OUT`, `fq_every_kth IN K OUT`, `fq_md5 FILE`. Validate arguments, read the whole input in one validating pass, write to a temporary file and rename it only after validation, never overwrite. |
| `lib/pp_lib.sh` | `pp_status RUN LIB` (DONE / ABSENT / STALE / INCONSISTENT) and `pp_process RUN LIB RAW_MD5`. Checks the raw MD5, validates the output, writes `.md5`, `provenance.tsv` and finally `.done`. Refuses a config that still contains placeholders. |
| `templates/preprocessing_config.sh` | The one file students fill in (tool module, version line, approved command), copied to `metadata/preprocessing_config.sh`. |
| `templates/preprocess_GH4.sbatch` | Batch job for GH4 (SRR32500061) only (Exercise 08). |
| `templates/preprocess_array.sbatch` | Array job for all 13 libraries (Exercise 11, only after the Exercise 10 checkpoint). |
| `tests/helpers/run_helper_tests.sh` | 82 regression checks for `fq_helpers.sh`. |
| `tests/pipeline/run_pipeline_tests.sh` | 49 regression checks for `pp_lib.sh` and both templates, with a stand-in tool and simulated Slurm. |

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
  `__CPUS__`, `__MEM__`, `__TIME__`, `__COURSE_FILES__`, `__TOOL_MODULE__`, `__VERSION__` and an
  `EDIT ME` line. None of these values is known yet: they must come from Mjolnir (`module avail`,
  partition and QoS names, resource limits) and from the student's approved decision record. Nothing
  here prescribes a tool, adapter, threshold or resource request.
- An unedited config is refused by `pp_lib.sh` before anything is written.

## Layout expected on Mjolnir

Keep the folder structure as it is (`fq_helpers.sh` next to `lib/`), because `pp_lib.sh` finds the
helpers relative to itself. The batch templates point to this folder through `__COURSE_FILES__`.
