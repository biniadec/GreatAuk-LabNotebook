#!/usr/bin/env bash
# Regression tests for fq_helpers.sh. Usage:  bash tests/helpers/run_helper_tests.sh
# Creates its own fixtures in a temporary folder and deletes it afterwards.
# Exit status 0 only if every test passes.
set -u
HERE=$(cd "$(dirname "$0")" && pwd -P)
HELPERS=${HELPERS:-$HERE/../../fq_helpers.sh}
# shellcheck source=/dev/null
source "$HELPERS" || { echo "cannot load $HELPERS"; exit 1; }

W=$(mktemp -d "${TMPDIR:-/tmp}/fqtests.XXXXXX")
trap 'chmod -R u+rw "$W" 2>/dev/null; rm -rf "$W"' EXIT
cd "$W" || exit 1
PASS=0; FAIL=0

# expect STATUS "pattern in stderr+stdout" -- command...
expect() {
  local want=$1 pat=$2; shift 3
  local out st
  out=$("$@" 2>&1); st=$?
  if [ "$st" = "$want" ] && { [ -z "$pat" ] || printf '%s' "$out" | grep -q -- "$pat"; }; then
    PASS=$((PASS + 1)); printf 'PASS  %s\n' "$NAME"
  else
    FAIL=$((FAIL + 1)); printf 'FAIL  %s  (exit %s, wanted %s; output: %s)\n' "$NAME" "$st" "$want" "$(printf '%s' "$out" | tr '\n' ' ' | cut -c1-160)"
  fi
}
check() {  # check "name" CONDITION...
  local name=$1; shift
  if "$@"; then PASS=$((PASS + 1)); printf 'PASS  %s\n' "$name"; else FAIL=$((FAIL + 1)); printf 'FAIL  %s\n' "$name"; fi
}
no_partials() { [ -z "$(find . -name '*.partial.*' -print -quit)" ]; }

# ---- fixtures -------------------------------------------------------------------
make_fq() {  # make_fq N > file : N valid 20-base records
  awk -v n="$1" 'BEGIN { for (i = 1; i <= n; i++) printf "@read%d\nACGTACGTACGTACGTACGT\n+\nIIIIIIIIIIIIIIIIIIII\n", i }'
}
make_fq 1000 | gzip -c > good.fq.gz
make_fq 1000 > good.fq
make_fq 10 | sed '5s/^@/X/' | gzip -c > bad_header.fq.gz
make_fq 10 | sed '7s/^+/-/' | gzip -c > bad_plus.fq.gz
make_fq 10 | sed '8s/^IIII//' | gzip -c > qual_short.fq.gz
make_fq 10 | sed '$d' | gzip -c > incomplete.fq.gz                     # last quality line missing
{ make_fq 10; printf '@extra\nACGT\n+\n'; } | gzip -c > incomplete2.fq.gz # last record cut mid-way
make_fq 10 | sed '6s/.*/ACGT1234ACGTACGTACGT/' | gzip -c > bad_seq.fq.gz
make_fq 200000 | gzip -c > big.fq.gz
sz=$(wc -c < big.fq.gz | tr -d ' ')
head -c $((sz / 2)) big.fq.gz > truncated.fq.gz                          # gzip stream cut in half
cp big.fq.gz corrupt.fq.gz
printf 'XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX' | dd of=corrupt.fq.gz bs=1 seek=$((sz / 2)) conv=notrunc 2>/dev/null
cp good.fq.gz gz_no_ext                                                   # gzip detected by content, not name
cp corrupt.fq.gz corrupt_no_ext
: > empty.fq.gz
printf 'not gzip at all\n' > fake.fq.gz
make_fq 5 | gzip -c > unreadable.fq.gz; chmod 000 unreadable.fq.gz
mkdir out

# ---- fq_check -----------------------------------------------------------------------
NAME="check: valid gzip FASTQ";                 expect 0 "1000 complete records" -- fq_check good.fq.gz
NAME="check: valid plain FASTQ";                expect 0 "1000 complete records" -- fq_check good.fq
NAME="check: header line without @";           expect 1 "should start with @" -- fq_check bad_header.fq.gz
NAME="check: separator line without +";         expect 1 "should start with +" -- fq_check bad_plus.fq.gz
NAME="check: quality shorter than sequence";     expect 1 "lengths differ" -- fq_check qual_short.fq.gz
NAME="check: incomplete last record (3 lines)";  expect 1 "not a multiple of 4" -- fq_check incomplete.fq.gz
NAME="check: record cut mid-way";               expect 1 "not a multiple of 4" -- fq_check incomplete2.fq.gz
NAME="check: non-sequence characters";          expect 1 "not a sequence line" -- fq_check bad_seq.fq.gz
NAME="check: gzip stream truncated";            expect 1 "damaged" -- fq_check truncated.fq.gz
NAME="check: gzip stream corrupted inside";     expect 1 "damaged" -- fq_check corrupt.fq.gz
NAME="check: not gzip at all";                  expect 1 "damaged" -- fq_check fake.fq.gz
NAME="check: empty file";                       expect 1 "input is empty" -- fq_check empty.fq.gz
NAME="check: missing file";                     expect 1 "not found" -- fq_check nope.fq.gz
NAME="check: folder instead of file";           expect 1 "not a regular file" -- fq_check out
NAME="check: gzip content without .gz name";    expect 0 "1000 complete records" -- fq_check gz_no_ext
NAME="check: damaged gzip content without .gz name"; expect 1 "damaged" -- fq_check corrupt_no_ext
NAME="check: no argument";                      expect 2 "usage" -- fq_check
if [ "$(id -u)" != 0 ]; then
NAME="check: unreadable file";                  expect 1 "not readable" -- fq_check unreadable.fq.gz
fi

# ---- argument validation (both writers) ---------------------------------------------
for k in 0 -1 abc 1.5 "" 07; do
NAME="every_kth: K='$k' rejected";              expect 2 "positive whole number" -- fq_every_kth good.fq.gz "$k" out/k.fq.gz
NAME="first_n: N='$k' rejected";                expect 2 "positive whole number" -- fq_first_n good.fq.gz "$k" out/n.fq.gz
done
check "nothing written by rejected arguments" [ -z "$(ls out)" ]
NAME="first_n: output must end in .gz";         expect 2 "must end in .gz" -- fq_first_n good.fq.gz 10 out/x.fq
NAME="first_n: output folder missing";          expect 1 "folder does not exist" -- fq_first_n good.fq.gz 10 nofolder/x.fq.gz
NAME="first_n: output is the input";            expect 1 "already exists" -- fq_first_n good.fq.gz 10 good.fq.gz
NAME="first_n: wrong number of arguments";      expect 2 "usage" -- fq_first_n good.fq.gz 10
NAME="every_kth: missing input";                expect 1 "not found" -- fq_every_kth nope.fq.gz 2 out/x.fq.gz
NAME="every_kth: empty input";                  expect 1 "input is empty" -- fq_every_kth empty.fq.gz 2 out/x.fq.gz

# ---- writers on good input --------------------------------------------------------
NAME="first_n: 10 records";                     expect 0 "has 10 complete records" -- fq_first_n good.fq.gz 10 out/first10.fq.gz
NAME="first_n: result validates";               expect 0 "10 complete records" -- fq_check out/first10.fq.gz
check "first_n: they are reads 1..10" [ "$(gzip -dc out/first10.fq.gz | awk 'NR%4==1' | tr '\n' ' ')" = "@read1 @read2 @read3 @read4 @read5 @read6 @read7 @read8 @read9 @read10 " ]
NAME="first_n: all records (N = total)";        expect 0 "has 1000 complete records" -- fq_first_n good.fq.gz 1000 out/all.fq.gz
NAME="first_n: more than exist";                expect 1 "1000 records, so only 1000 could be taken; 1001 were requested" -- fq_first_n good.fq.gz 1001 out/toomany.fq.gz
check "first_n: nothing kept after 'more than exist'" [ ! -e out/toomany.fq.gz ]
NAME="first_n: plain FASTQ input";              expect 0 "has 5 complete records" -- fq_first_n good.fq 5 out/plain5.fq.gz
NAME="every_kth: K=100";                        expect 0 "has 10 complete records" -- fq_every_kth good.fq.gz 100 out/k100.fq.gz
check "every_kth: reads 1, 101, ..., 901" [ "$(gzip -dc out/k100.fq.gz | awk 'NR%4==1' | tr '\n' ' ')" = "@read1 @read101 @read201 @read301 @read401 @read501 @read601 @read701 @read801 @read901 " ]
NAME="every_kth: K=1 keeps everything";         expect 0 "has 1000 complete records" -- fq_every_kth good.fq.gz 1 out/k1.fq.gz
NAME="every_kth: K larger than file keeps read 1"; expect 0 "has 1 complete records" -- fq_every_kth good.fq.gz 5000 out/k5000.fq.gz

# ---- overwrite protection and repeat runs --------------------------------------------
before=$(fq_md5 out/k100.fq.gz)
NAME="every_kth: refuses to overwrite";         expect 1 "already exists" -- fq_every_kth good.fq.gz 100 out/k100.fq.gz
check "every_kth: existing output unchanged" [ "$(fq_md5 out/k100.fq.gz)" = "$before" ]
NAME="first_n: refuses to overwrite";           expect 1 "already exists" -- fq_first_n good.fq.gz 10 out/first10.fq.gz
NAME="every_kth: repeat run (new name)";        expect 0 "has 10 complete records" -- fq_every_kth good.fq.gz 100 out/k100_again.fq.gz
check "repeat run gives identical records" [ "$(gzip -dc out/k100.fq.gz | cksum)" = "$(gzip -dc out/k100_again.fq.gz | cksum)" ]

# ---- damaged inputs never produce output or leftovers ----------------------------------
for f in truncated corrupt bad_header qual_short incomplete fake; do
NAME="first_n: damaged input '$f' fails";       expect 1 "" -- fq_first_n $f.fq.gz 3 out/from_$f.fq.gz
check "first_n: no output from '$f'" [ ! -e out/from_$f.fq.gz ]
NAME="every_kth: damaged input '$f' fails";     expect 1 "" -- fq_every_kth $f.fq.gz 3 out/k_from_$f.fq.gz
check "every_kth: no output from '$f'" [ ! -e out/k_from_$f.fq.gz ]
done
NAME="first_n: damage AFTER the first N records is still caught"; expect 1 "failed while reading" -- fq_first_n truncated.fq.gz 1 out/early.fq.gz
check "no temporary files left after failures" no_partials

# ---- interruption ----------------------------------------------------------------
# Ctrl-C and Slurm's scancel signal the whole process group, so the test does the same:
# job control (set -m) gives the background job its own group; kill -- -PID signals it.
make_fq 600000 | gzip -c > huge.fq.gz
set -m
fq_every_kth huge.fq.gz 3 out/interrupted.fq.gz > /dev/null 2>&1 &
pid=$!
set +m
sleep 0.4
kill -TERM -- "-$pid" 2>/dev/null
wait "$pid" 2>/dev/null; st=$?
sleep 0.5
check "interrupt: no temporary file left" no_partials
check "interrupt: output absent or complete (never partial)" bash -c "[ ! -e out/interrupted.fq.gz ] || ( source '$HELPERS'; fq_check out/interrupted.fq.gz >/dev/null )"
printf 'info  interrupt test: job exit status %s (130 or 143 = interrupted before finishing, 0 = finished first)\n' "$st"

# ---- shell state not leaked ---------------------------------------------------------
check "helpers do not change the caller's shell options" bash -c "source '$HELPERS'; set +o pipefail; fq_check '$W/good.fq.gz' >/dev/null; [[ \$- != *u* ]] && ! shopt -qo pipefail"

echo
echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
