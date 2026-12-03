#!/bin/bash -l
# preprocess_GH4.sbatch — process GH4 (SRR32500061) with the approved settings (template, v3).
# [MJOLNIR TEMPLATE] Check partition, QoS, resources and paths before use. Never tested on Mjolnir.
# Submit from your project root, after creating the log folder:   mkdir -p jobs && sbatch jobs/preprocess_GH4.sbatch
#SBATCH --job-name=preprocess_GH4
#SBATCH --partition=__PARTITION__
#SBATCH --qos=__QOS__
#SBATCH --nodes=1
#SBATCH --cpus-per-task=__CPUS__
#SBATCH --mem-per-cpu=__MEM__
#SBATCH --time=__TIME__
#SBATCH --output=jobs/preprocess_GH4-%j.out
#SBATCH --error=jobs/preprocess_GH4-%j.err
set -euo pipefail
cd "${SLURM_SUBMIT_DIR:?submit this job from your project root}"

COURSE_FILES=__COURSE_FILES__                     # folder holding fq_helpers.sh and lib/pp_lib.sh
source metadata/preprocessing_config.sh            # approved settings (Exercise 10)
module purge
module load "${TOOL_MODULES[@]}"
source "$COURSE_FILES/lib/pp_lib.sh"

# GH4 = SRR32500061; the MD5 is ENA's published checksum for the raw file.
pp_process SRR32500061 GH4 1172900a7bc06532a413ab4df56ee794
