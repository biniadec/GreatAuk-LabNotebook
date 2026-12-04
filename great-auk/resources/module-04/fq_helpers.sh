#!/usr/bin/env bash
# fq_helpers.sh — defensive FASTQ helpers for Great Auk Module 04 (v3).
#
# A course resource: students USE these and read their messages; they are not
# expected to write or modify them. Load with:   source fq_helpers.sh
#
#   fq_check     FILE         is FILE a complete, well-formed FASTQ(.gz)? prints "<N> complete records"
#   fq_first_n   IN N OUT     the first N records of IN, into a NEW gzip file OUT
#   fq_every_kth IN K OUT     records 1, 1+K, 1+2K, ... of IN, into a NEW gzip file OUT
#   fq_md5       FILE         the MD5 checksum of FILE
#
# Guarantees:
#   - Each function runs in its own subshell: no shell options or traps leak into your shell.
#   - Arguments are validated: N and K must be positive whole numbers; inputs must exist,
#     be readable, regular and non-empty; OUT must end in .gz, must not exist, must not be
#     the input, and its folder must exist and be writable.
#   - The whole input is read in one pass that also validates it, so damaged gzip data,
#     malformed or incomplete records anywhere in the file are reported, never hidden.
#   - Output goes to a temporary file next to OUT and is renamed to OUT only after it
#     validates. The temporary file is removed on failure and on Ctrl-C / TERM / HUP.
#   - Nothing is ever overwritten; inputs are only read.
# Exit status: 0 success; 1 invalid data or failed check; 2 usage error; 130 interrupted.
#
# Tested locally only (bash 3.2, BSD awk, Apple gzip, GNU md5sum) by
# tests/helpers/run_helper_tests.sh. Not tested on Mjolnir: run those tests there first.

_fq_err() { printf 'fq_helpers: %s\n' "$*" >&2; }

_fq_posint() {   # VALUE NAME: positive whole number, no sign, no leading zero
  case "$1" in
    ''|*[!0-9]*|0*) _fq_err "$2 must be a positive whole number (got '$1')"; return 2 ;;
  esac
}

_fq_input() {    # FILE: exists, regular, readable, non-empty
  [ -n "$1" ] || { _fq_err "missing input file"; return 2; }
  [ -e "$1" ] || { _fq_err "input not found: $1"; return 1; }
  [ -f "$1" ] || { _fq_err "input is not a regular file: $1"; return 1; }
  [ -r "$1" ] || { _fq_err "input is not readable: $1"; return 1; }
  [ -s "$1" ] || { _fq_err "input is empty: $1"; return 1; }
}

_fq_abs() { ( cd "$(dirname -- "$1")" 2>/dev/null && printf '%s/%s\n' "$(pwd -P)" "$(basename -- "$1")" ); }

_fq_output() {   # OUT IN: .gz, absent, not IN, folder exists and is writable
  local out=$1 in=$2 dir
  [ -n "$out" ] || { _fq_err "missing output file"; return 2; }
  case "$out" in *.gz) ;; *) _fq_err "output must end in .gz: $out"; return 2 ;; esac
  [ -e "$out" ] && { _fq_err "output already exists, not overwriting: $out"; return 1; }
  dir=$(dirname -- "$out")
  [ -d "$dir" ] || { _fq_err "output folder does not exist: $dir"; return 1; }
  [ -w "$dir" ] || { _fq_err "output folder is not writable: $dir"; return 1; }
  if [ -n "$in" ] && [ "$(_fq_abs "$out")" = "$(_fq_abs "$in")" ]; then
    _fq_err "output would be the input file: $out"; return 1
  fi
}

_fq_is_gz() {    # gzip by CONTENT (first bytes 1f 8b), not by file name
  [ "$(head -c 2 -- "$1" 2>/dev/null | od -An -tx1 | tr -d ' \n')" = "1f8b" ]
}

_fq_cat() {      # gzip input (by name or content) is decompressed; any error fails the pipeline
  case "$1" in *.gz) gzip -dc -- "$1"; return ;; esac
  if _fq_is_gz "$1"; then gzip -dc -- "$1"; else cat -- "$1"; fi
}

# Validating awk program. FILTER (an awk condition on line numbers) decides which lines
# are printed; with FILTER "0" nothing is printed and only the count is reported.
# The record count goes to the file named in COUNTFILE; problems go to stderr, exit 1.
_fq_awk() {
  cat <<EOF
NR % 4 == 1 { if (substr(\$0, 1, 1) != "@") { printf "line %d should start with @\n", NR > "/dev/stderr"; bad = 1; exit 1 }
              keep = ($1) }
NR % 4 == 2 { if (\$0 !~ /^[A-Za-z.*-]*\$/) { printf "line %d is not a sequence line\n", NR > "/dev/stderr"; bad = 1; exit 1 }
              slen = length(\$0) }
NR % 4 == 3 { if (substr(\$0, 1, 1) != "+") { printf "line %d should start with +\n", NR > "/dev/stderr"; bad = 1; exit 1 } }
NR % 4 == 0 { if (length(\$0) != slen) { printf "record %d: sequence and quality lengths differ (%d vs %d)\n", NR / 4, slen, length(\$0) > "/dev/stderr"; bad = 1; exit 1 }
              if (keep) kept++ }
keep { print }
END { if (bad) exit 1
      if (NR == 0) { print "no records found" > "/dev/stderr"; exit 1 }
      if (NR % 4 != 0) { printf "%d lines is not a multiple of 4 (truncated or incomplete record)\n", NR > "/dev/stderr"; exit 1 }
      print NR / 4, kept + 0 > COUNTFILE }
EOF
}

fq_check() (
  set -u -o pipefail
  [ $# -eq 1 ] || { _fq_err "usage: fq_check FILE"; exit 2; }
  _fq_input "$1" || exit $?
  counts=$(mktemp "${TMPDIR:-/tmp}/fqcount.XXXXXX") || exit 1
  trap 'rm -f -- "$counts"' EXIT
  case "$1" in *.gz) gz=1 ;; *) gz=0; _fq_is_gz "$1" && gz=1 ;; esac
  if [ "$gz" = 1 ] && ! gzip -t -- "$1" 2>/dev/null; then _fq_err "damaged or invalid gzip file: $1"; exit 1; fi
  if ! _fq_cat "$1" | awk -v COUNTFILE="$counts" "$(_fq_awk 0)"; then
    _fq_err "invalid FASTQ or damaged file: $1"; exit 1
  fi
  echo "$(awk '{print $1}' "$counts") complete records"
)

# _fq_write IN OUT EXPECT FILTER: one validating pass IN -> temp -> OUT.
_fq_write() (
  set -u -o pipefail
  in=$1 out=$2 expect=$3 filter=$4
  tmp=$(mktemp "${out%.gz}.partial.XXXXXX") || { _fq_err "cannot create a temporary file next to $out"; exit 1; }
  counts=$(mktemp "${TMPDIR:-/tmp}/fqcount.XXXXXX") || { rm -f -- "$tmp"; exit 1; }
  trap 'rm -f -- "$tmp" "$counts"' EXIT
  trap 'rm -f -- "$tmp" "$counts"; _fq_err "interrupted; removed the temporary file"; exit 130' INT TERM HUP
  if ! _fq_cat "$in" | awk -v COUNTFILE="$counts" "$(_fq_awk "$filter")" | gzip -c > "$tmp"; then
    _fq_err "failed while reading $in (damaged input, invalid FASTQ or write error); nothing written"; exit 1
  fi
  read -r total kept < "$counts"
  if [ -n "$expect" ] && [ "$kept" != "$expect" ]; then
    _fq_err "input has $total records, so only $kept could be taken; $expect were requested; nothing written"; exit 1
  fi
  [ "$kept" -gt 0 ] || { _fq_err "no records selected; nothing written"; exit 1; }
  gzip -t -- "$tmp" || { _fq_err "temporary output failed its gzip check; nothing written"; exit 1; }
  [ -e "$out" ] && { _fq_err "output appeared while working, not overwriting: $out"; exit 1; }
  mv -- "$tmp" "$out" || { _fq_err "could not rename the temporary file to $out"; exit 1; }
  echo "OK: $out has $kept complete records (from $total in the input)"
)

fq_first_n() (
  set -u -o pipefail
  [ $# -eq 3 ] || { _fq_err "usage: fq_first_n IN N OUT"; exit 2; }
  _fq_posint "$2" N || exit $?
  _fq_input "$1" || exit $?
  _fq_output "$3" "$1" || exit $?
  _fq_write "$1" "$3" "$2" "NR <= $2 * 4"
)

fq_every_kth() (
  set -u -o pipefail
  [ $# -eq 3 ] || { _fq_err "usage: fq_every_kth IN K OUT"; exit 2; }
  _fq_posint "$2" K || exit $?
  _fq_input "$1" || exit $?
  _fq_output "$3" "$1" || exit $?
  _fq_write "$1" "$3" "" "((NR - 1) / 4) % $2 == 0"
)

fq_md5() (
  set -u -o pipefail
  [ $# -eq 1 ] || { _fq_err "usage: fq_md5 FILE"; exit 2; }
  _fq_input "$1" || exit $?
  if command -v md5sum > /dev/null 2>&1; then md5sum -- "$1" | awk '{print $1}'
  else md5 -q -- "$1"; fi
)
