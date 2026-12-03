# metadata/preprocessing_config.sh — the APPROVED preprocessing settings (template, v3).
#
# Copy to metadata/preprocessing_config.sh and fill it in from your decision record:
#   - for the GH4 run (Exercise 08) with your provisional settings, APPROVED_BY="provisional, before Exercise 10";
#   - after the Exercise 10 checkpoint, with the approved settings and the supervisor's name and date.
# This file IS the workflow: its checksum is recorded with every processed library, and
# pp_lib.sh reports outputs made with a different version of it as STALE instead of reusing
# them. Every placeholder (a NAME between double underscores, below) and the edit-me line in
# run_tool() must be replaced; pp_lib.sh refuses to run while any remain. (This header is
# worded so that it never trips that check itself: keep the comments as they are.)

APPROVED_BY="__SUPERVISOR_NAME__"
APPROVED_ON="__APPROVAL_DATE__"          # YYYY-MM-DD
DECISION_RECORD="metadata/preprocessing_decisions.md"

# Environment modules to load (check names and versions with `module avail` on Mjolnir).
TOOL_MODULES=( "__TOOL_MODULE__/__VERSION__" )

# One line identifying the exact tool version (recorded in provenance.tsv).
tool_version() {
  __TOOL__ --version 2>&1 | head -n 1
}

# The approved command. Arguments:
#   $1  raw input FASTQ.gz (read it, never write to it)
#   $2  output FASTQ.gz to write (a temporary name; pp_lib validates and renames it)
#   $3  folder for the tool's own reports (log, JSON/HTML, settings)
# Must exit non-zero on any failure. Use the settings from your decision record.
run_tool() {
  echo "EDIT ME: replace this line with the approved tool command, writing gzip FASTQ to \"\$2\"" >&2
  return 1
}
