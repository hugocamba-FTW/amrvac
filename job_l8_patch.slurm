#!/bin/bash -l
#SBATCH --job-name=cc_l8p
#SBATCH -t 2-00:00:00
#SBATCH --partition=batch_icelake_long
#SBATCH --cluster=wice
#SBATCH --nodes=4
#SBATCH --ntasks-per-node=72
#SBATCH --mail-type=FAIL,BEGIN,END
#SBATCH --mail-user=hugofcamba@gmail.com
#SBATCH -A lp_edu_amrvac

# Resolution-8 tracer-mass-flux-patched production job. Pass the par file:
#   sbatch job_l8_patch.slurm MHD3A_l8t4cc_linde_patch.par
# The default 4 x 72 layout gives 288 MPI ranks. That is chosen because batch
# nodes enforce about 3.4 GB memory per allocated CPU; fewer ranks can be
# killed as the level-8 AMR mesh grows. Command-line sbatch resource flags
# override the defaults. If the run hits walltime, restart it with -resume.

PAR="$1"
if [ -z "$PAR" ]; then
  echo "usage: sbatch job_l8_patch.slurm <par-file> [extra amrvac args]"
  exit 1
fi
shift
EXTRA_ARGS="$@"

module load foss/2025a
cd $VSC_DATA/coldclouds_mhd_patch

EXPECTED=ecd567316666a1b60b914e0c5e88ab051ad44f5b
ACTUAL=$(git -C "$HOME/amrvac_patch" rev-parse HEAD 2>/dev/null || echo unknown)
echo "amrvac patch-base commit: $ACTUAL"
if [ "$ACTUAL" != "$EXPECTED" ]; then
  echo "ERROR: expected pinned amrvac commit $EXPECTED"
  exit 1
fi

if ! grep -q mhd_tracer_massflux_fix "$HOME/amrvac_patch/src/mhd/mod_mhd_phys.t" 2>/dev/null; then
  echo "ERROR: tracer mass-flux patch missing from $HOME/amrvac_patch"
  exit 1
fi

if [ ! -x ./amrvac ]; then
  echo "ERROR: missing executable ./amrvac; run job_build_patch.slurm first"
  exit 1
fi

if ! grep -q 'mhd_tracer_massflux_fix' "$PAR"; then
  echo "ERROR: $PAR does not enable mhd_tracer_massflux_fix"
  exit 1
fi

BASE="$(sed 's/!.*//' "$PAR" | grep -i 'base_filename' | head -1 | sed -E "s/.*['\"]([^'\"]+)['\"'].*/\1/")"
mkdir -p "$(dirname "$BASE")"

echo "Running patched $PAR with $SLURM_NTASKS ranks on $SLURM_JOB_NUM_NODES nodes"
echo "Output prefix: $BASE"
mpirun -np $SLURM_NTASKS ./amrvac -i "$PAR" $EXTRA_ARGS
