#!/bin/bash -l
#SBATCH --job-name=cc_l8s
#SBATCH -t 12:00:00
#SBATCH --partition=batch_icelake_long
#SBATCH --cluster=wice
#SBATCH --mail-type=FAIL,BEGIN,END
#SBATCH --mail-user=hugofcamba@gmail.com
#SBATCH -A lp_edu_amrvac

# Flexible resolution-8 production/restart job. Specify resources on the
# sbatch command line, for example:
#   sbatch --spread-job --partition=bigmem --ntasks=56 \
#     job_l8_spread.slurm MHD3Ai_l8t4cc_linde.par -resume
# This script deliberately omits --nodes and --ntasks-per-node so Slurm can
# spread the requested ranks over fragmented idle cores.

PAR="$1"
if [ -z "$PAR" ]; then
  echo "usage: sbatch [resources] job_l8_spread.slurm <par-file> [extra amrvac args]"
  exit 1
fi
shift
EXTRA_ARGS="$@"

module load foss/2025a
cd $VSC_DATA/coldclouds_mhd

EXPECTED=ecd567316666a1b60b914e0c5e88ab051ad44f5b
ACTUAL=$(git -C "$HOME/amrvac" rev-parse HEAD 2>/dev/null || echo unknown)
echo "amrvac commit: $ACTUAL"
if [ "$ACTUAL" != "$EXPECTED" ]; then
  echo "ERROR: expected pinned amrvac commit $EXPECTED"
  exit 1
fi

if [ ! -x ./amrvac ]; then
  echo "ERROR: missing executable ./amrvac; run job_build.slurm first"
  exit 1
fi

BASE="$(sed 's/!.*//' "$PAR" | grep -i 'base_filename' | head -1 | sed -E "s/.*['\"]([^'\"]+)['\"'].*/\1/")"
mkdir -p "$(dirname "$BASE")"

echo "Running $PAR with $SLURM_NTASKS ranks on $SLURM_JOB_NUM_NODES nodes"
echo "Output prefix: $BASE"
mpirun -np $SLURM_NTASKS ./amrvac -i "$PAR" $EXTRA_ARGS
