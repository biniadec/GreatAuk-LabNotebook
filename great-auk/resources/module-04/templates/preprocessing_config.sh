# metadata/preprocessing_config.sh — your preprocessing settings as code (template, v3.1).
#
# Copy to metadata/preprocessing_config.sh and fill it in from your decision record (Exercise 08).
# This file IS the workflow: its checksum is recorded with every processed library, and
# pp_lib.sh reports outputs made with a different version of it as STALE instead of reusing
# them. Every placeholder (a NAME between double underscores, below) and the edit-me line in
# run_tool() must be replaced; pp_lib.sh refuses to run while any remain. (This header is
# worded so that it never trips that check itself: keep the comments as they are.)
#
# Approval is NOT written in this file. After the Exercise 10 checkpoint your supervisor records
# the SHA-256 of this exact file in an approval record they own; the 13-library job checks it.
# If the settings are approved unchanged, leave this file exactly as it is (GH4 then stays DONE).
# Any edit, even to a comment, changes the checksum and needs a new approval.

DECISION_RECORD="metadata/preprocessing_decisions.md"

# Environment modules to load (check names and versions with `module avail` on Mjolnir).
TOOL_MODULES=( "__TOOL_MODULE__/__VERSION__" )

# One line identifying the exact tool version (recorded in provenance.tsv).
tool_version() {
  __TOOL__ --version 2>&1 | head -n 1
}

# The approved command. Arguments:
#   $1  raw input FASTQ.gz (read it, never write to it)
#   $2  output FASTQ.gz to write (a temporary name ending in .fastq.gz, so tools that choose
#       compression from the file name write gzip; pp_lib checks it is gzip FASTQ, then renames it)
#   $3  folder for the tool's own reports (log, JSON/HTML, settings)
# Must exit non-zero on any failure. Use the settings from your decision record.
run_tool() {
  echo "EDIT ME: replace this line with the approved tool command, writing gzip FASTQ to \"\$2\"" >&2
  return 1
}
