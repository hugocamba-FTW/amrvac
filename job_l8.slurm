#!/bin/bash -l
#SBATCH --job-name=cc_l8
#SBATCH -t 2-00:00:00
#SBATCH --partition=batch_icelake_long
#SBATCH --cluster=wice
#SBATCH --nodes=10
#SBATCH --ntasks-per-node=8
#SBATCH --mail-type=FAIL,BEGIN,END
#SBATCH --mail-user=hugofcamba@gmail.com
#SBATCH -A lp_edu_amrvac

# Resolution-8 cloud-crushing production job. Pass the par file as argument:
#   sbatch job_l8.slurm MHD3A_l8t4cc_linde.par
# Uses 80 MPI ranks spread as 8 cores over 10 nodes. This fits the fragmented
# wice batch_icelake_long queue much better than requiring full 72-core nodes, while keeping
# memory per rank moderate. The two-day limit is deliberate: longer jobs are blocked by
# future reservations. If a run hits the limit, restart it from the latest .dat snapshot.

PAR="$1"
if [ -z "$PAR" ]; then
  echo "usage: sbatch job_l8.slurm <par-file> [extra amrvac args]"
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
