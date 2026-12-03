#!/usr/bin/env bash
# pp_lib.sh — provided preprocessing infrastructure for Great Auk Module 04 (v3).
#
# Students do not write or modify this file. They put their APPROVED settings in
# metadata/preprocessing_config.sh (from the template) and read the messages below.
#
#   pp_status  RUN LIB         -> prints DONE | ABSENT | STALE: why | INCONSISTENT: why
#                                 exit 0 = DONE, 10 = ABSENT, 20 = STALE, 30 = INCONSISTENT, 2 = usage/config
#   pp_process RUN LIB RAW_MD5 -> processes one run unless already DONE; never overwrites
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
#   ABSENT        nothing there yet (leftover *.partial.* files from a killed job are reported and ignored) -> process
#   STALE         output valid, but made with a different config or tool version -> STOP; supervisor decides
#   INCONSISTENT  marker without output, output without marker, checksum mismatch, invalid FASTQ -> STOP
# To redo a STALE or INCONSISTENT run after review, MOVE its folder aside (never delete), e.g.
#   mv processed_reads/great_auk/<RUN> processed_reads/_superseded/<RUN>.<date>
#
# Requires fq_helpers.sh. Raw FASTQs are only ever read.
# Tested locally only, with a stand-in tool (tests/pipeline/run_pipeline_tests.sh). Not tested on Mjolnir.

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
  [ "$partials" -gt 0 ] && _pp_err "note: $partials leftover temporary file(s) in $DIR from an interrupted job; they are never used"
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

pp_process() (
  set -euo pipefail
  [ $# -eq 3 ] || { _pp_err "usage: pp_process RUN LIB RAW_MD5"; exit 2; }
  RUN=$1 LIB=$2 RAW_MD5=$3
  case "$RAW_MD5" in [0-9a-f][0-9a-f][0-9a-f][0-9a-f]*) ;; *) _pp_err "RAW_MD5 does not look like an MD5: '$RAW_MD5'"; exit 2 ;; esac
  _pp_load_config || exit 2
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
  tmp=$(mktemp "$DIR/${RUN}_${LIB}.processed.partial.XXXXXX")
  trap 'rm -f -- "$tmp"' EXIT
  trap 'rm -f -- "$tmp"; _pp_err "interrupted; removed $tmp"; exit 130' INT TERM HUP

  echo "tool: $PP_TOOL_VERSION"
  run_tool "$IN" "$tmp" "$DIR/reports" || { _pp_err "run_tool failed for $RUN"; exit 1; }
  counts=$(fq_check "$tmp") || { _pp_err "tool output is not a complete, valid FASTQ"; exit 1; }
  [ -e "$FINAL" ] && { _pp_err "output appeared while working, not overwriting: $FINAL"; exit 1; }
  mv -- "$tmp" "$FINAL"; trap - EXIT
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
  } > "$DIR/provenance.tsv"
  touch "$DIR/.done"
  echo "DONE: $FINAL ($counts; md5 $out_md5)"
)
