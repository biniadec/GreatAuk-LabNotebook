#!/usr/bin/env bash
# pp_lib.sh — provided preprocessing infrastructure for Great Auk Module 04 (v3).
#
# Students do not write or modify this file. They put their APPROVED settings in
# metadata/preprocessing_config.sh (from the template) and read the messages below.
#
#   pp_status  RUN LIB         -> prints DONE | ABSENT | STALE: why | INCONSISTENT: why
#                                 exit 0 = DONE, 10 = ABSENT, 20 = STALE, 30 = INCONSISTENT, 2 = usage/config
#   pp_process RUN LIB RAW_MD5 -> processes one run unless already DONE; never overwrites
#   pp_require_approval RECORD -> exit 0 only if a SUPERVISOR-owned approval record names the
#                                 SHA-256 of the current config (13-library array job, Exercise 11)
#
# Output layout for each run (one folder per run, library identity in every name):
#   processed_reads/great_auk/<RUN>/<RUN>_<LIB>.processed.fastq.gz     the processed reads
#   processed_reads/great_auk/<RUN>/<RUN>_<LIB>.processed.fastq.gz.md5 its checksum
#   processed_reads/great_auk/<RUN>/provenance.tsv                    what made it (see pp_write_provenance)
#   processed_reads/great_auk/<RUN>/reports/                          the tool's own reports
#   processed_reads/great_auk/<RUN>/.done                             written LAST, only after all of the above
#
# Policy for existing outputs (never deleted or overwritten automatically):
#   DONE          output valid, checksum matches, made with the CURRENT approved config and tool version -> skip
#   ABSENT        nothing there yet (leftover *.partial.* files or folders from a killed job are reported and ignored) -> process
#   STALE         output valid, but made with a different config or tool version -> STOP; supervisor decides
#   INCONSISTENT  marker without output, output without marker, checksum mismatch, invalid FASTQ -> STOP
# To redo a STALE or INCONSISTENT run after review, MOVE its folder aside (never delete), e.g.
#   mv processed_reads/great_auk/<RUN> processed_reads/_superseded/<RUN>.<date>
#
# Requires fq_helpers.sh. Raw FASTQs are only ever read.
# Regression tests: tests/pipeline/run_pipeline_tests.sh (stand-in tools, simulated Slurm). The previous
# version ran on Mjolnir with a real trimming tool (December 2026); this version fixes the temporary-output name found there.

PP_HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
# shellcheck source=/dev/null
source "${FQ_HELPERS:-$PP_HERE/../fq_helpers.sh}" || { echo "pp_lib: cannot load fq_helpers.sh" >&2; return 2 2>/dev/null || exit 2; }

PP_CONFIG=${PP_CONFIG:-metadata/preprocessing_config.sh}
PP_ROOT=${PP_ROOT:-processed_reads/great_auk}
PP_RAW=${PP_RAW:-raw_reads/great_auk}

_pp_err() { printf 'pp_lib: %s\n' "$*" >&2; }

_pp_sha256() { if command -v sha256sum >/dev/null 2>&1; then sha256sum -- "$1" | awk '{print $1}'; else shasum -a 256 -- "$1" | awk '{print $1}'; fi; }

# Load and sanity-check the approved config (refuses unedited templates).
_pp_load_config() {
  [ -f "$PP_CONFIG" ] || { _pp_err "approved config not found: $PP_CONFIG"; return 2; }
  if grep -q -e '__[A-Z_]*__' -e 'EDIT ME' "$PP_CONFIG"; then
    _pp_err "$PP_CONFIG still contains placeholders (__…__ or EDIT ME); fill it in from your approved decision record"; return 2
  fi
  # shellcheck source=/dev/null
  source "$PP_CONFIG" || { _pp_err "cannot load $PP_CONFIG"; return 2; }
  declare -F run_tool >/dev/null && declare -F tool_version >/dev/null \
    || { _pp_err "$PP_CONFIG must define run_tool() and tool_version()"; return 2; }
  PP_CONFIG_SHA=$(_pp_sha256 "$PP_CONFIG")
  PP_TOOL_VERSION=$(tool_version 2>&1 | head -n 1)
  [ -n "$PP_TOOL_VERSION" ] || { _pp_err "tool_version() printed nothing"; return 2; }
}

_pp_paths() {  # RUN LIB -> sets DIR FINAL
  DIR="$PP_ROOT/$1"
  FINAL="$DIR/${1}_${2}.processed.fastq.gz"
}

_pp_prov() { awk -F'\t' -v k="$2" '$1 == k { print $2 }' "$1" 2>/dev/null; }

pp_status() (
  set -u -o pipefail
  [ $# -eq 2 ] || { _pp_err "usage: pp_status RUN LIB"; exit 2; }
  _pp_load_config || exit 2
  _pp_paths "$1" "$2"
  partials=$(find "$DIR" -maxdepth 1 -name '*.partial.*' 2>/dev/null | wc -l | tr -d ' ')
  [ "$partials" -gt 0 ] && _pp_err "note: $partials leftover temporary file(s) or folder(s) in $DIR from an interrupted job; they are never used"
  have_done=0; have_final=0
  [ -e "$DIR/.done" ] && have_done=1
  [ -e "$FINAL" ] && have_final=1
  if [ $have_done -eq 0 ] && [ $have_final -eq 0 ]; then
    [ -e "$DIR/provenance.tsv" ] && { echo "INCONSISTENT: provenance.tsv without output"; exit 30; }
    echo "ABSENT"; exit 10
  fi
  [ $have_done -eq 1 ] && [ $have_final -eq 0 ] && { echo "INCONSISTENT: .done marker but no output file"; exit 30; }
  [ $have_done -eq 0 ] && [ $have_final -eq 1 ] && { echo "INCONSISTENT: output exists but the run never finished (.done missing)"; exit 30; }
  [ -f "$DIR/provenance.tsv" ] || { echo "INCONSISTENT: provenance.tsv missing"; exit 30; }
  [ -f "$FINAL.md5" ] || { echo "INCONSISTENT: checksum file missing"; exit 30; }
  rec_md5=$(awk '{print $1}' "$FINAL.md5")
  [ "$rec_md5" = "$(_pp_prov "$DIR/provenance.tsv" output_md5)" ] || { echo "INCONSISTENT: checksum file and provenance disagree"; exit 30; }
  [ "$(fq_md5 "$FINAL")" = "$rec_md5" ] || { echo "INCONSISTENT: output checksum does not match the recorded one (file changed or damaged)"; exit 30; }
  fq_check "$FINAL" >/dev/null 2>&1 || { echo "INCONSISTENT: output is not a complete, valid FASTQ"; exit 30; }
  [ "$(_pp_prov "$DIR/provenance.tsv" run_accession)" = "$1" ] && [ "$(_pp_prov "$DIR/provenance.tsv" library_name)" = "$2" ] \
    || { echo "INCONSISTENT: provenance belongs to a different run or library"; exit 30; }
  [ "$(_pp_prov "$DIR/provenance.tsv" config_sha256)" = "$PP_CONFIG_SHA" ] || { echo "STALE: made with a different approved config"; exit 20; }
  [ "$(_pp_prov "$DIR/provenance.tsv" tool_version)" = "$PP_TOOL_VERSION" ] || { echo "STALE: made with a different tool version"; exit 20; }
  echo "DONE"; exit 0
)

# ---- supervisor approval (Exercise 10 -> Exercise 11) -----------------------------------------
# The approval is NOT something the student writes. The supervisor creates a small record, in a
# folder the supervisor owns and the student can only read:
#   config_sha256 <TAB> sha256 of the approved metadata/preprocessing_config.sh
#   approved_by   <TAB> supervisor's name
#   approved_on   <TAB> YYYY-MM-DD
# The array job refuses to start unless that record exists, is not owned by or writable by the
# person running the job, and names exactly the config in use. Changing the config afterwards
# (even a comment) breaks the match: a new approval is needed. This prevents accidental or
# self-declared approval; it cannot stop someone who deliberately edits their own job script,
# but provenance.tsv then lacks the approval rows, which the handover manifest shows.
# PP_TEST_AS_UID exists only so the local test suite can simulate "someone else owns this".
pp_require_approval() (
  set -u -o pipefail
  [ $# -eq 1 ] || { _pp_err "usage: pp_require_approval APPROVAL_RECORD"; exit 2; }
  rec=$1
  case "$rec" in ''|*__[A-Z]*__*) _pp_err "STOP: no supervisor approval record given (your supervisor tells you its path after Exercise 10)"; exit 2 ;; esac
  { [ -f "$rec" ] && [ -r "$rec" ]; } || { _pp_err "STOP: supervisor approval record not found or not readable: $rec"; exit 1; }
  me=${PP_TEST_AS_UID:-$(id -u)}
  dir=$(dirname -- "$rec")
  if [ -n "$(find "$rec" "$dir" -prune -user "$me" 2>/dev/null)" ]; then
    _pp_err "STOP: the approval record $rec (or its folder) belongs to you; only your supervisor can create it"; exit 1
  fi
  if [ -w "$rec" ] || [ -w "$dir" ]; then
    _pp_err "STOP: you can write to the approval record $rec or its folder; it must be read-only for you"; exit 1
  fi
  _pp_load_config || exit 2
  want=$(_pp_prov "$rec" config_sha256); by=$(_pp_prov "$rec" approved_by); on=$(_pp_prov "$rec" approved_on)
  [ -n "$want" ] && [ -n "$by" ] && [ -n "$on" ] \
    || { _pp_err "STOP: approval record $rec must contain config_sha256, approved_by and approved_on"; exit 1; }
  [ "$want" = "$PP_CONFIG_SHA" ] || {
    _pp_err "STOP: $PP_CONFIG is not the approved version (its SHA-256 is $PP_CONFIG_SHA; the supervisor approved $want). Nothing was processed."; exit 1; }
  echo "APPROVED: config $PP_CONFIG_SHA, approved by $by on $on ($rec)"
)

pp_process() (
  set -euo pipefail
  [ $# -eq 3 ] || { _pp_err "usage: pp_process RUN LIB RAW_MD5"; exit 2; }
  RUN=$1 LIB=$2 RAW_MD5=$3
  case "$RAW_MD5" in [0-9a-f][0-9a-f][0-9a-f][0-9a-f]*) ;; *) _pp_err "RAW_MD5 does not look like an MD5: '$RAW_MD5'"; exit 2 ;; esac
  _pp_load_config || exit 2
  if [ -n "${PP_APPROVAL_RECORD:-}" ]; then
    approval=$(pp_require_approval "$PP_APPROVAL_RECORD") || exit 1
    echo "$approval"
  fi
  _pp_paths "$RUN" "$LIB"
  IN="$PP_RAW/$RUN/$RUN.fastq.gz"

  set +e; status=$(pp_status "$RUN" "$LIB"); code=$?; set -e
  case $code in
    0)  echo "SKIP: $RUN ($LIB) is already DONE with the current approved config"; exit 0 ;;
    10) echo "PROCESS: $RUN ($LIB)" ;;
    20|30) _pp_err "STOP: $RUN ($LIB) is $status. Nothing changed. Review with your supervisor; to redo it, MOVE $DIR aside (never delete)."; exit 1 ;;
    *)  _pp_err "STOP: could not determine the status of $RUN ($LIB)"; exit 1 ;;
  esac

  fq_check "$IN" >/dev/null || { _pp_err "raw input failed its FASTQ check: $IN"; exit 1; }
  got=$(fq_md5 "$IN")
  [ "$got" = "$RAW_MD5" ] || { _pp_err "raw input MD5 $got does not match the expected $RAW_MD5 (ENA); stopping"; exit 1; }
  echo "raw input verified: $IN ($got)"

  mkdir -p "$DIR/reports"
  # The tool writes into a private temporary folder, to a name that ENDS IN .fastq.gz: tools that
  # choose compression from the output name (cutadapt, fastp) then write gzip, as they would for the
  # final name. Folder and file both carry ".partial." so they can never be mistaken for a result.
  tmpd=$(mktemp -d "$DIR/${RUN}_${LIB}.processed.partial.XXXXXX")
  tmp="$tmpd/${RUN}_${LIB}.processed.partial.fastq.gz"
  trap 'rm -rf -- "$tmpd"' EXIT
  trap 'rm -rf -- "$tmpd"; _pp_err "interrupted; removed $tmpd"; exit 130' INT TERM HUP

  echo "tool: $PP_TOOL_VERSION"
  run_tool "$IN" "$tmp" "$DIR/reports" || { _pp_err "run_tool failed for $RUN"; exit 1; }
  [ -s "$tmp" ] || { _pp_err "run_tool wrote nothing to its output file (\$2)"; exit 1; }
  _fq_is_gz "$tmp" || { _pp_err "tool output is not gzip-compressed: run_tool must write gzip FASTQ to \$2 (its name ends in .fastq.gz); nothing kept"; exit 1; }
  counts=$(fq_check "$tmp") || { _pp_err "tool output is not a complete, valid FASTQ"; exit 1; }
  [ -e "$FINAL" ] && { _pp_err "output appeared while working, not overwriting: $FINAL"; exit 1; }
  mv -- "$tmp" "$FINAL"; rm -rf -- "$tmpd"; trap - EXIT
  out_md5=$(fq_md5 "$FINAL")
  printf '%s  %s\n' "$out_md5" "$(basename -- "$FINAL")" > "$FINAL.md5"
  {
    printf 'run_accession\t%s\n' "$RUN"
    printf 'library_name\t%s\n' "$LIB"
    printf 'raw_file\t%s\n' "$IN"
    printf 'raw_md5\t%s\n' "$RAW_MD5"
    printf 'processed_file\t%s\n' "$FINAL"
    printf 'output_md5\t%s\n' "$out_md5"
    printf 'records_out\t%s\n' "${counts%% *}"
    printf 'tool_version\t%s\n' "$PP_TOOL_VERSION"
    printf 'config_file\t%s\n' "$PP_CONFIG"
    printf 'config_sha256\t%s\n' "$PP_CONFIG_SHA"
    printf 'job_id\t%s\n' "${SLURM_JOB_ID:-interactive}${SLURM_ARRAY_TASK_ID:+_$SLURM_ARRAY_TASK_ID}"
    printf 'finished\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    if [ -n "${PP_APPROVAL_RECORD:-}" ]; then
      printf 'approval_record\t%s\n' "$PP_APPROVAL_RECORD"
      printf 'approved_by\t%s\n' "$(_pp_prov "$PP_APPROVAL_RECORD" approved_by)"
      printf 'approved_on\t%s\n' "$(_pp_prov "$PP_APPROVAL_RECORD" approved_on)"
    fi
  } > "$DIR/provenance.tsv"
  touch "$DIR/.done"
  echo "DONE: $FINAL ($counts; md5 $out_md5)"
)
