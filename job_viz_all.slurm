#!/bin/bash -l
#SBATCH --job-name=vizall
#SBATCH -t 01:00:00
#SBATCH --cluster=wice
#SBATCH --nodes=1
#SBATCH --ntasks-per-node=4
#SBATCH --mail-type=FAIL,BEGIN,END
#SBATCH --mail-user=hugofcamba@gmail.com
#SBATCH -A lp_edu_amrvac

# Renders native-AMR yt plots for every .dat snapshot of a run, plus a
# fixed-scale animated gif and side-by-side montage. Edit the SNAPSHOTS/TAG/
# WIDTH lines below, then: sbatch job_viz_all.slurm
# Requires the venv built once by job_viz.slurm ($VSC_DATA/venv-viz).

module load cluster/wice/batch 2>/dev/null
source $VSC_DATA/venv-viz/bin/activate
pip install -q f90nml imageio matplotlib
cd $VSC_DATA/coldclouds_mhd

# --- edit these per run ---
SNAPSHOTS="output/MHD3A_test/MHD3A_test????.dat"
TAG=MHD3A_test
FIELD=nH
WIDTH=4
AXIS=z
# ---

mkdir -p viz
rc=0
for DAT in $SNAPSHOTS; do
  python3 viz_dat.py "$DAT" --field "$FIELD" --width $WIDTH --axis $AXIS \
    --out "viz/$(basename $DAT .dat)_$FIELD" || { echo "FAILED $DAT"; rc=1; }
done

# series products: animated gif + side-by-side montage, fixed color scale
python3 viz_series_dat.py "$SNAPSHOTS" --width $WIDTH --field "$FIELD" \
  --axis $AXIS --out "viz/${TAG}_${FIELD}" || { echo "SERIES FAILED"; rc=1; }
ls viz/
[ $rc -eq 0 ] || { echo "VIZALL INCOMPLETE"; exit 1; }
