#!/bin/bash -l
#SBATCH --job-name=cc_patch_build
#SBATCH -t 1:00:00
#SBATCH --partition=batch_icelake_long
#SBATCH --cluster=wice
#SBATCH --nodes=1
#SBATCH --ntasks-per-node=8
#SBATCH --mail-type=FAIL,BEGIN,END
#SBATCH --mail-user=hugofcamba@gmail.com
#SBATCH -A lp_edu_amrvac

# Build the tracer-mass-flux-patched AMRVAC binary in the separate patched run
# directory. Submit from $VSC_DATA/coldclouds_mhd_patch.

module load foss/2025a

PATCH_COMMIT=ecd567316666a1b60b914e0c5e88ab051ad44f5b
SRC="$HOME/amrvac_patch"
RUNDIR="$VSC_DATA/coldclouds_mhd_patch"
PATCH="$RUNDIR/amrvac_hlld_tracer_massflux_ecd5673.patch"

cd "$RUNDIR"

if [ ! -d "$SRC/.git" ]; then
  git clone https://github.com/amrvac/amrvac.git "$SRC" || exit 1
fi

cd "$SRC"
git fetch origin || exit 1
git checkout "$PATCH_COMMIT" || exit 1
ACTUAL=$(git rev-parse HEAD)
echo "amrvac patch-base commit: $ACTUAL"
if [ "$ACTUAL" != "$PATCH_COMMIT" ]; then
  echo "ERROR: expected pinned amrvac commit $PATCH_COMMIT"
  exit 1
fi

if grep -q mhd_tracer_massflux_fix src/mhd/mod_mhd_phys.t 2>/dev/null; then
  echo "tracer mass-flux patch already present"
else
  git apply --check "$PATCH" || exit 1
  git apply "$PATCH" || exit 1
  echo "tracer mass-flux patch applied"
fi

grep -q mhd_tracer_massflux_fix src/mhd/mod_mhd_phys.t || {
  echo "ERROR: patched namelist option missing after apply"
  exit 1
}

cd "$RUNDIR"
export AMRVAC_DIR="$SRC"
touch amrvac.h
make -j8 > build_patch.log 2>&1
STATUS=$?
tail -30 build_patch.log
if [ $STATUS -ne 0 ] || [ ! -x ./amrvac ]; then
  echo "ERROR: patched build failed"
  exit 1
fi

echo "BUILD PATCH OK"
ls -lh ./amrvac
