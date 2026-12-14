#!/usr/bin/env bash
# Regression tests for lib/pp_lib.sh and the two Slurm templates, run LOCALLY on a tiny
# synthetic project with a stand-in "tool". Slurm and `module` are simulated; nothing
# touches a cluster.   Usage:  bash tests/pipeline/run_pipeline_tests.sh
set -u
HERE=$(cd "$(dirname "$0")" && pwd -P)
KIT=$(cd "$HERE/../.." && pwd -P)
W=$(mktemp -d "${TMPDIR:-/tmp}/pptests.XXXXXX")
trap '[ -n "${KEEP:-}" ] || { chmod -R u+w "$W" 2>/dev/null; rm -rf "$W"; }' EXIT; echo "workdir: $W"
# On Mjolnir the course files are installed read-only, so test against a read-only copy of this kit.
cp -R "$KIT" "$W/kit" && chmod -R a-w "$W/kit" && KIT=$W/kit || { echo "cannot make a read-only copy of the kit"; exit 1; }
PASS=0; FAIL=0
ok()  { if "${@:2}"; then PASS=$((PASS + 1)); printf 'PASS  %s\n' "$1"; else FAIL=$((FAIL + 1)); printf 'FAIL  %s\n' "$1"; fi; }
has() { grep -q -- "$2" "$1"; }

md5of() { if command -v md5sum >/dev/null; then md5sum "$1" | awk '{print $1}'; else md5 -q "$1"; fi; }

# ---- a tiny project --------------------------------------------------------------
P=$W/project; mkdir -p "$P/metadata" "$P/jobs"
make_fq() { awk -v n="$1" -v p="$2" 'BEGIN { for (i = 1; i <= n; i++) printf "@%s.%d\nACGTACGTACGTACGTACGTAGATCGGAAG\n+\nIIIIIIIIIIIIIIIIIIIIIIIIIIIIII\n", p, i }'; }
printf 'run_accession\texperiment_accession\tlibrary_name\tlibrary_layout\tinstrument_platform\tread_count\tbase_count\tfastq_ftp\tfastq_md5\tfastq_bytes\n' > "$P/metadata/ena_filereport.tsv"
i=0
for r in SRR32500061:GH4 TESTRUN0002:LIB_B TESTRUN0003:LIB_C; do
  run=${r%%:*}; lib=${r#*:}; i=$((i + 1))
  mkdir -p "$P/raw_reads/great_auk/$run"
  make_fq $((100 * i)) "$run" | gzip -c > "$P/raw_reads/great_auk/$run/$run.fastq.gz"
  m=$(md5of "$P/raw_reads/great_auk/$run/$run.fastq.gz")
  printf '%s\tSRX%d\t%s\tSINGLE\tILLUMINA\t%d\t0\tx/%s.fastq.gz\t%s\t0\n' "$run" $i "$lib" $((100 * i)) "$run" "$m" >> "$P/metadata/ena_filereport.tsv"
done
RAW_BEFORE=$(cd "$P/raw_reads" && find . -type f -exec sh -c 'printf "%s %s\n" "$1" "$(ls -l "$1" | awk "{print \$5}")"' _ {} \; | sort; cd "$P/raw_reads" && cat */*/*.fastq.gz | cksum)
GH4_MD5=$(md5of "$P/raw_reads/great_auk/SRR32500061/SRR32500061.fastq.gz")

# stand-in tool: removes the last 10 bases of every read (a fake "trim"), writes a report
cat > "$P/metadata/config_filled.sh" <<'EOF'
APPROVED_BY="Test Supervisor"
APPROVED_ON="2026-12-03"
DECISION_RECORD="metadata/preprocessing_decisions.md"
TOOL_MODULES=( "standin/1.0" )
tool_version() { echo "standin-trimmer 1.0"; }
run_tool() {
  # like cutadapt and fastp: gzip only when the output NAME ends in .gz, plain text otherwise
  gzip -dc "$1" | awk 'NR % 2 == 0 { $0 = substr($0, 1, length($0) - 10) } 1' | { case "$2" in *.gz) gzip -c ;; *) cat ;; esac; } > "$2" || return 1
  echo "stand-in report for $1" > "$3/report.txt"
}
EOF

# make runnable copies of the templates: fill placeholders, simulate `module`
for t in preprocess_GH4 preprocess_array; do
  sed -e "s|__COURSE_FILES__|$KIT|" -e "s|__APPROVAL_RECORD__|$W/supervisor/approval.tsv|" -e 's|__[A-Z_]*__|x|g' "$KIT/templates/$t.sbatch" > "$P/jobs/$t.sbatch"
done
# The GH4 template carries ENA's real MD5 for SRR32500061; the synthetic stand-in file has its own.
sed -i.bak "s|1172900a7bc06532a413ab4df56ee794|$GH4_MD5|" "$P/jobs/preprocess_GH4.sbatch" && rm -f "$P/jobs/preprocess_GH4.sbatch.bak"
cd "$P" || exit 1
module() { :; }; export -f module
run_gh4()   { SLURM_SUBMIT_DIR=$P SLURM_JOB_ID=$1 bash jobs/preprocess_GH4.sbatch > "$W/out.$1" 2>&1; echo $?; }
run_task()  { SLURM_SUBMIT_DIR=$P SLURM_JOB_ID=$1 SLURM_ARRAY_TASK_ID=$2 bash jobs/preprocess_array.sbatch > "$W/out.$1.$2" 2>&1; echo $?; }
status()    ( PP_CONFIG=metadata/preprocessing_config.sh; source "$KIT/lib/pp_lib.sh"; pp_status "$1" "$2" 2>/dev/null )
D=processed_reads/great_auk

# simulated supervisor: an approval record in a folder the "student" can only read. Locally we
# own every file, so PP_TEST_AS_UID makes pp_lib treat the test user as someone else.
SUP=$W/supervisor; mkdir -p "$SUP"
sha256of() { if command -v sha256sum >/dev/null; then sha256sum "$1" | awk '{print $1}'; else shasum -a 256 "$1" | awk '{print $1}'; fi; }
approve() {  # the supervisor approves the CURRENT metadata/preprocessing_config.sh
  chmod u+w "$SUP"; rm -f "$SUP/approval.tsv"
  printf 'config_sha256\t%s\napproved_by\tTest Supervisor\napproved_on\t2026-12-04\n' "$(sha256of metadata/preprocessing_config.sh)" > "$SUP/approval.tsv"
  chmod 444 "$SUP/approval.tsv"; chmod 555 "$SUP"
}
export PP_TEST_AS_UID=424242

# ---- 1. unedited template config is refused ------------------------------------------
cp "$KIT/templates/preprocessing_config.sh" metadata/preprocessing_config.sh
ok "copy from read-only course files: plain cp gives a read-only copy (why Exercise 08 Step 1 adds chmod u+w)" [ ! -w metadata/preprocessing_config.sh ]
chmod u+w metadata/preprocessing_config.sh                                   # as Exercise 08 Step 1 does
ok "copy from read-only course files: after chmod u+w the student's copy is writable" [ -w metadata/preprocessing_config.sh ]
st=$(run_gh4 101)
ok "unedited config: job stops (non-zero)" [ "$st" != 0 ]
ok "unedited config: says placeholders remain" has "$W/out.101" "placeholders"
ok "unedited config: nothing written" [ ! -e "$D" ]

# ---- 1b. the template filled in place (header comments kept) is accepted -----------------------
# Regression: the v3 header comment itself contained the placeholder pattern, so a correctly
# filled-in template was refused forever. Fill only the placeholders and the edit-me line.
sed -e 's|__TOOL_MODULE__/__VERSION__|standin/1.0|' -e 's/__TOOL__ --version 2>&1 | head -n 1/echo standin-trimmer 1.0/' \
    -e 's|^  echo "EDIT ME.*|  gzip -dc "$1" \| gzip -c > "$2"|' -e 's|^  return 1$|  :|' \
    "$KIT/templates/preprocessing_config.sh" > metadata/preprocessing_config.sh
ok "filled-in template: no placeholder left" bash -c "! grep -q -e '__[A-Z_]*__' -e 'EDIT ME' metadata/preprocessing_config.sh"
ok "filled-in template: accepted (GH4 status ABSENT, not refused)" [ "$(status SRR32500061 GH4)" = ABSENT ]
ok "filled-in template: still nothing written" [ ! -e "$D" ]

# ---- 2. GH4 alone ---------------------------------------------------------------
cp metadata/config_filled.sh metadata/preprocessing_config.sh
st=$(run_gh4 102)
ok "GH4: job succeeds" [ "$st" = 0 ]
ok "GH4: raw MD5 verified first" has "$W/out.102" "raw input verified"
F=$D/SRR32500061/SRR32500061_GH4.processed.fastq.gz
ok "GH4: output, checksum, provenance, report and marker exist" [ -s "$F" -a -s "$F.md5" -a -s $D/SRR32500061/provenance.tsv -a -s $D/SRR32500061/reports/report.txt -a -e $D/SRR32500061/.done ]
ok "GH4: output is valid and has 100 reads" bash -c "source '$KIT/fq_helpers.sh'; fq_check '$F' | grep -q '^100 complete'"
ok "GH4: reads were trimmed by the tool (20 bases)" [ "$(gzip -dc "$F" | awk 'NR==2{print length($0)}')" = 20 ]
ok "GH4: status is DONE" [ "$(status SRR32500061 GH4)" = DONE ]
ok "GH4: a tool that picks compression from the output name wrote real gzip (gzip -t)" gzip -t "$F"
ok "GH4: provenance names run, library and config" bash -c "grep -q $'^run_accession\tSRR32500061' $D/SRR32500061/provenance.tsv && grep -q $'^library_name\tGH4' $D/SRR32500061/provenance.tsv && grep -q '^config_sha256' $D/SRR32500061/provenance.tsv"
ok "GH4: no temporary files left" [ -z "$(find $D -name '*.partial.*')" ]

ok "GH4 (Exercise 08 job): no approval needed, none recorded" bash -c "! grep -q '^approved_by' $D/SRR32500061/provenance.tsv"
approve   # Exercise 10: the supervisor approves the config exactly as used for GH4

# ---- 3. re-running GH4 skips -----------------------------------------------------------
m1=$(md5of "$F"); st=$(run_gh4 103)
ok "GH4 re-run: succeeds and says SKIP" [ "$st" = 0 ]
ok "GH4 re-run: SKIP message" has "$W/out.103" "SKIP: SRR32500061 (GH4) is already DONE"
ok "GH4 re-run: output untouched" [ "$(md5of "$F")" = "$m1" ]

# ---- 3b. a plain-text file named .gz, with matching checksum and provenance, is never DONE ----------
FD=$D/FAKERUN; cp -R $D/SRR32500061 "$FD"; chmod -R u+w "$FD"
for f in "$FD"/SRR32500061_GH4*; do mv "$f" "${f/SRR32500061_GH4/FAKERUN_FAKE}"; done
FF=$FD/FAKERUN_FAKE.processed.fastq.gz; gzip -dc "$FF" > "$W/plain" && cat "$W/plain" > "$FF"
fm=$(md5of "$FF"); printf '%s  %s\n' "$fm" "$(basename "$FF")" > "$FF.md5"
awk -F'\t' -v OFS='\t' -v m="$fm" '$1 == "output_md5" { $2 = m } $1 == "run_accession" { $2 = "FAKERUN" } $1 == "library_name" { $2 = "FAKE" } 1' $FD/provenance.tsv > "$W/prov" && cat "$W/prov" > $FD/provenance.tsv
ok "plain text named .gz (checksums consistent): status INCONSISTENT, not DONE" bash -c "[[ '$(status FAKERUN FAKE)' == INCONSISTENT:*valid\ FASTQ* ]]"
rm -rf "$FD"

# ---- 4. array over all runs: GH4 skipped, others processed ------------------------------
s1=$(run_task 200 1); s2=$(run_task 200 2); s3=$(run_task 200 3)
ok "array: all three tasks succeed" [ "$s1$s2$s3" = 000 ]
ok "array: task 1 skipped GH4 (not reprocessed)" has "$W/out.200.1" "SKIP: SRR32500061"
ok "array: task 2 processed LIB_B" has "$W/out.200.2" "DONE: $D/TESTRUN0002/TESTRUN0002_LIB_B.processed.fastq.gz"
ok "array: task 3 processed LIB_C" [ "$(status TESTRUN0003 LIB_C)" = DONE ]
ok "array: approval checked and recorded in provenance" bash -c "grep -q 'APPROVED: config' '$W/out.200.2' && grep -q $'^approved_by\tTest Supervisor' $D/TESTRUN0002/provenance.tsv"
ok "array: GH4 output still untouched" [ "$(md5of "$F")" = "$m1" ]
ok "array: one folder per run, library in every file name" [ -e $D/TESTRUN0002/TESTRUN0002_LIB_B.processed.fastq.gz -a -e $D/TESTRUN0003/TESTRUN0003_LIB_C.processed.fastq.gz ]
st=$(run_task 201 4)
ok "array: task beyond the table stops loudly" [ "$st" != 0 ]
ok "array: says there is no row" has "$W/out.201.4" "no row for array task 4"

# ---- 5. raw files never change -------------------------------------------------------
RAW_AFTER=$(cd "$P/raw_reads" && find . -type f -exec sh -c 'printf "%s %s\n" "$1" "$(ls -l "$1" | awk "{print \$5}")"' _ {} \; | sort; cd "$P/raw_reads" && cat */*/*.fastq.gz | cksum)
ok "raw FASTQs unchanged (names, sizes, content)" [ "$RAW_BEFORE" = "$RAW_AFTER" ]

# ---- 6. tampered output -> INCONSISTENT, job stops, nothing changed ----------------------
B=$D/TESTRUN0002/TESTRUN0002_LIB_B.processed.fastq.gz
printf 'x' >> "$B"; mb=$(md5of "$B")
ok "tampered output: status INCONSISTENT (checksum)" bash -c "[[ '$(status TESTRUN0002 LIB_B)' == INCONSISTENT:*checksum* ]]"
st=$(run_task 300 2)
ok "tampered output: task stops (non-zero)" [ "$st" != 0 ]
ok "tampered output: explains and advises moving aside" has "$W/out.300.2" "MOVE"
ok "tampered output: file left exactly as found" [ "$(md5of "$B")" = "$mb" ]

# ---- 7. marker without output / output without marker ----------------------------------
mv $D/TESTRUN0003/TESTRUN0003_LIB_C.processed.fastq.gz "$W/c.bak"
ok "marker but no output: INCONSISTENT" bash -c "[[ '$(status TESTRUN0003 LIB_C)' == INCONSISTENT:*no\ output* ]]"
mv "$W/c.bak" $D/TESTRUN0003/TESTRUN0003_LIB_C.processed.fastq.gz; rm $D/TESTRUN0003/.done
ok "output but no marker: INCONSISTENT" bash -c "[[ '$(status TESTRUN0003 LIB_C)' == INCONSISTENT:*never\ finished* ]]"
st=$(run_task 301 3)
ok "output but no marker: task stops" [ "$st" != 0 ]
touch $D/TESTRUN0003/.done

# ---- 8. changed approved config -> STALE -------------------------------------------------
cp metadata/preprocessing_config.sh "$W/config.bak"
echo "# changed after approval" >> metadata/preprocessing_config.sh
ok "changed config: GH4 is STALE" bash -c "[[ '$(status SRR32500061 GH4)' == STALE:*config* ]]"
st=$(run_task 400 1)
ok "changed config: task stops, GH4 not reprocessed" [ "$st" != 0 ] && [ "$(md5of "$F")" = "$m1" ]
cp "$W/config.bak" metadata/preprocessing_config.sh

# ---- 9. changed tool version -> STALE ---------------------------------------------------
sed -i.bak 's/standin-trimmer 1.0/standin-trimmer 1.1/' metadata/preprocessing_config.sh
ok "changed tool version: STALE" bash -c "[[ '$(status SRR32500061 GH4)' == STALE:* ]]"
cp "$W/config.bak" metadata/preprocessing_config.sh; rm -f metadata/preprocessing_config.sh.bak
ok "config restored: GH4 DONE again" [ "$(status SRR32500061 GH4)" = DONE ]

# ---- 10. leftover partial from a killed job is ignored -------------------------------------
mv $D/TESTRUN0003 "$W/run3.moved"                          # the documented way to redo a run
mkdir -p $D/TESTRUN0003 && echo junk > $D/TESTRUN0003/TESTRUN0003_LIB_C.processed.partial.OLD
st=$(run_task 500 3)
ok "leftover partial: run processes normally" [ "$st" = 0 ] && [ "$(status TESTRUN0003 LIB_C)" = DONE ]
ok "leftover partial: reported, never used" has "$W/out.500.3" "leftover temporary"

# ---- 11. wrong raw MD5 -> stop before processing ---------------------------------------------
mv $D/TESTRUN0003 "$W/run3.moved2"
awk -F'\t' -v OFS='\t' '$1 == "TESTRUN0003" { $9 = "00000000000000000000000000000000" } 1' metadata/ena_filereport.tsv > "$W/fr" && cp metadata/ena_filereport.tsv "$W/fr.bak" && cp "$W/fr" metadata/ena_filereport.tsv
st=$(run_task 600 3)
ok "wrong raw MD5: task stops" [ "$st" != 0 ]
ok "wrong raw MD5: says it does not match" has "$W/out.600.3" "does not match the expected"
ok "wrong raw MD5: no output, no marker" [ ! -e $D/TESTRUN0003/TESTRUN0003_LIB_C.processed.fastq.gz -a ! -e $D/TESTRUN0003/.done ]
cp "$W/fr.bak" metadata/ena_filereport.tsv

# ---- 12. tool crashes / tool writes invalid FASTQ ---------------------------------------------
cp metadata/preprocessing_config.sh "$W/config.bak"
printf 'run_tool() { gzip -dc "$1" | head -n 5 | gzip -c > "$2"; }\n' >> metadata/preprocessing_config.sh; approve
st=$(run_task 700 3)
ok "invalid tool output: task stops" [ "$st" != 0 ]
ok "invalid tool output: rejected as not a valid FASTQ" has "$W/out.700.3" "not a complete, valid FASTQ"
ok "invalid tool output: nothing kept, no temp files" [ ! -e $D/TESTRUN0003/TESTRUN0003_LIB_C.processed.fastq.gz -a ! -e $D/TESTRUN0003/.done -a -z "$(find $D/TESTRUN0003 -name '*.partial.*')" ]
cp "$W/config.bak" metadata/preprocessing_config.sh
printf 'run_tool() { return 7; }\n' >> metadata/preprocessing_config.sh; approve
st=$(run_task 701 3)
ok "tool crash: task stops, reports run_tool failure" [ "$st" != 0 ] && has "$W/out.701.3" "run_tool failed"
cp "$W/config.bak" metadata/preprocessing_config.sh
printf 'run_tool() { gzip -dc "$1" > "$2"; }\n' >> metadata/preprocessing_config.sh; approve   # ignores the .gz name
st=$(run_task 702 3)
ok "plain-text tool output: task stops" [ "$st" != 0 ]
ok "plain-text tool output: rejected as not gzip-compressed" has "$W/out.702.3" "not gzip-compressed"
ok "plain-text tool output: nothing kept, no temp files" [ ! -e $D/TESTRUN0003/TESTRUN0003_LIB_C.processed.fastq.gz -a ! -e $D/TESTRUN0003/.done -a -z "$(find $D/TESTRUN0003 -name '*.partial.*')" ]
cp "$W/config.bak" metadata/preprocessing_config.sh

# ---- 13. interrupted processing leaves no partial output --------------------------------------
printf 'run_tool() { gzip -dc "$1" | gzip -c > "$2"; sleep 5; }\n' >> metadata/preprocessing_config.sh; approve
set -m
( cd "$P" && SLURM_SUBMIT_DIR=$P SLURM_JOB_ID=800 SLURM_ARRAY_TASK_ID=3 bash jobs/preprocess_array.sbatch > "$W/out.800" 2>&1 ) &
pid=$!
set +m
sleep 1.5; kill -TERM -- "-$pid" 2>/dev/null; wait "$pid" 2>/dev/null; sleep 0.5
ok "interrupt: no temporary file, no output, no marker" [ -z "$(find $D/TESTRUN0003 -name '*.partial.*')" -a ! -e $D/TESTRUN0003/TESTRUN0003_LIB_C.processed.fastq.gz -a ! -e $D/TESTRUN0003/.done ]
cp "$W/config.bak" metadata/preprocessing_config.sh; approve
ok "interrupt: status afterwards is ABSENT (safe to resubmit)" [ "$(status TESTRUN0003 LIB_C)" = ABSENT ]

# ---- 14. a folder copied from another run is caught ------------------------------------------
rm -rf $D/TESTRUN0003 && cp -R $D/TESTRUN0002 $D/TESTRUN0003
for f in $D/TESTRUN0003/TESTRUN0002_LIB_B*; do mv "$f" "${f/TESTRUN0002_LIB_B/TESTRUN0003_LIB_C}"; done
ok "copied folder: INCONSISTENT (checksum or provenance)" bash -c "[[ '$(status TESTRUN0003 LIB_C)' == INCONSISTENT:* ]]"

# ---- 15. supervisor approval is required for the 13-library array job ------------------------
rm -rf $D/TESTRUN0003; approve
no_output3() { [ ! -e $D/TESTRUN0003/TESTRUN0003_LIB_C.processed.fastq.gz -a ! -e $D/TESTRUN0003/.done ]; }
cp jobs/preprocess_array.sbatch "$W/array.bak"
sed -i.bak "s|^APPROVAL_RECORD=.*|APPROVAL_RECORD=__APPROVAL_RECORD__|" jobs/preprocess_array.sbatch
st=$(run_task 900 3)
ok "approval: placeholder record path -> stops, nothing processed" [ "$st" != 0 ] && has "$W/out.900.3" "no supervisor approval record" && no_output3
sed -i.bak "s|^APPROVAL_RECORD=.*|APPROVAL_RECORD=$W/nowhere/approval.tsv|" jobs/preprocess_array.sbatch
st=$(run_task 901 3)
ok "approval: missing record -> stops, nothing processed" [ "$st" != 0 ] && has "$W/out.901.3" "not found" && no_output3
cp "$W/array.bak" jobs/preprocess_array.sbatch; rm -f jobs/preprocess_array.sbatch.bak
st=$( (unset PP_TEST_AS_UID; run_task 902 3) )
ok "approval: record owned by the student -> stops (self-approval refused)" [ "$st" != 0 ] && has "$W/out.902.3" "belongs to you" && no_output3
chmod u+w "$SUP"; st=$(run_task 903 3); chmod 555 "$SUP"
ok "approval: record folder writable by the student -> stops" [ "$st" != 0 ] && has "$W/out.903.3" "read-only for you" && no_output3
cp metadata/preprocessing_config.sh "$W/config.bak"
echo "# edited after approval" >> metadata/preprocessing_config.sh
st=$(run_task 904 3)
ok "approval: config edited after approval -> stops, names both checksums" [ "$st" != 0 ] && has "$W/out.904.3" "is not the approved version" && no_output3
st=$(run_task 905 1)
ok "approval: GH4 task also stops (no silent SKIP with an unapproved config)" [ "$st" != 0 ] && has "$W/out.905.1" "is not the approved version"
cp "$W/config.bak" metadata/preprocessing_config.sh
chmod u+w "$SUP" "$SUP/approval.tsv"; printf 'config_sha256\t%s\n' "$(sha256of metadata/preprocessing_config.sh)" > "$SUP/approval.tsv"; chmod 444 "$SUP/approval.tsv"; chmod 555 "$SUP"
st=$(run_task 906 3)
ok "approval: record without approved_by/approved_on -> stops" [ "$st" != 0 ] && has "$W/out.906.3" "must contain" && no_output3
approve
st=$(run_task 907 3)
ok "approval: valid supervisor record -> processes and records the approval" [ "$st" = 0 ] && [ "$(status TESTRUN0003 LIB_C)" = DONE ] && grep -q $'^approved_on\t2026-12-04' $D/TESTRUN0003/provenance.tsv
st=$(run_task 908 1)
ok "approval: GH4 approved unchanged -> SKIP (not reprocessed)" [ "$st" = 0 ] && has "$W/out.908.1" "SKIP: SRR32500061" && [ "$(md5of "$F")" = "$m1" ]

echo
echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
