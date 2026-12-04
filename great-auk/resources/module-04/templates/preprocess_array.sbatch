#!/bin/bash -l
# preprocess_array.sbatch — all 13 libraries, one array task per run (template, v3).
# Only after the Exercise 10 checkpoint: every task first checks your supervisor's approval
# record (pp_require_approval) and stops unless it names this exact config. GH4 is skipped
# automatically if it is DONE with the same config and tool version; any STALE or INCONSISTENT
# run stops its task loudly.
# [MJOLNIR TEMPLATE] Check partition, QoS, resources and paths before use. Never tested on Mjolnir.
# Submit from your project root:   mkdir -p jobs && sbatch jobs/preprocess_array.sbatch
#SBATCH --job-name=preprocess_all
#SBATCH --array=1-13
#SBATCH --partition=__PARTITION__
#SBATCH --qos=__QOS__
#SBATCH --nodes=1
#SBATCH --cpus-per-task=__CPUS__
#SBATCH --mem-per-cpu=__MEM__
#SBATCH --time=__TIME__
#SBATCH --output=jobs/preprocess_all-%A_%a.out
#SBATCH --error=jobs/preprocess_all-%A_%a.err
set -euo pipefail
cd "${SLURM_SUBMIT_DIR:?submit this job from your project root}"

COURSE_FILES=__COURSE_FILES__
APPROVAL_RECORD=__APPROVAL_RECORD__                # given by your supervisor after Exercise 10 (a file they own)
FILEREPORT=metadata/ena_filereport.tsv             # saved in Module 02, Exercise 7
source metadata/preprocessing_config.sh
module purge
module load "${TOOL_MODULES[@]}"
source "$COURSE_FILES/lib/pp_lib.sh"
export PP_APPROVAL_RECORD="$APPROVAL_RECORD"
pp_require_approval "$PP_APPROVAL_RECORD" || exit 1    # supervisor approval of this exact config

# Pick this task's row by COLUMN NAME (not position), skipping the header line.
read -r RUN LIB MD5 < <(awk -F'\t' -v row=$((SLURM_ARRAY_TASK_ID + 1)) '
  NR == 1 { for (i = 1; i <= NF; i++) col[$i] = i
            if (!col["run_accession"] || !col["library_name"] || !col["fastq_md5"]) { print "MISSING_COLUMNS"; exit } }
  NR == row { print $col["run_accession"], $col["library_name"], $col["fastq_md5"] }' "$FILEREPORT") || true   # a missing row is reported just below, not silently
[ "${RUN:-}" != "MISSING_COLUMNS" ] || { echo "STOP: $FILEREPORT lacks run_accession, library_name or fastq_md5" >&2; exit 1; }
[ -n "${RUN:-}" ] && [ -n "${LIB:-}" ] && [ -n "${MD5:-}" ] || { echo "STOP: no row for array task $SLURM_ARRAY_TASK_ID in $FILEREPORT" >&2; exit 1; }
echo "task $SLURM_ARRAY_TASK_ID: $RUN ($LIB)"

pp_process "$RUN" "$LIB" "$MD5"
