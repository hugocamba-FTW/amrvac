#!/bin/bash -l
#SBATCH --job-name=build3d
#SBATCH -t 01:00:00
#SBATCH --cluster=wice
#SBATCH --nodes=1
#SBATCH --ntasks-per-node=8
#SBATCH --mail-type=FAIL,BEGIN,END
#SBATCH --mail-user=hugofcamba@gmail.com
#SBATCH -A lp_edu_amrvac

# Batch build of the 3D coldclouds binary. Submit from the login node:
#   sbatch job_build.slurm
# Requires $HOME/amrvac to be the amrvac3.3 checkout. Validated pin:
# ecd567316666a1b60b914e0c5e88ab051ad44f5b

module load cluster/wice/batch 2>/dev/null
module load foss/2025a
export AMRVAC_DIR=$HOME/amrvac

cd $VSC_DATA/coldclouds_mhd
printf 'AMRVAC_DIR=%s\n' "$AMRVAC_DIR"
EXPECTED=ecd567316666a1b60b914e0c5e88ab051ad44f5b
ACTUAL=$(git -C "$AMRVAC_DIR" rev-parse HEAD 2>/dev/null || echo unknown)
echo "amrvac commit: $ACTUAL"
if [ "$ACTUAL" != "$EXPECTED" ]; then
  echo "ERROR: expected pinned amrvac commit $EXPECTED"
  echo "Fix on the login node: cd \$HOME/amrvac && git fetch origin && git checkout $EXPECTED"
  exit 1
fi

touch amrvac.h
make -j 8 > build.log 2>&1 && echo "BUILD OK" || { echo "BUILD FAILED — see build.log"; tail -40 build.log; exit 1; }
ls -lh amrvac
