#!/bin/bash -l
#SBATCH --job-name=MHD3A_test
#SBATCH -t 00:30:00
#SBATCH --cluster=wice
#SBATCH --nodes=1
#SBATCH --ntasks-per-node=36
#SBATCH --mail-type=FAIL,BEGIN,END
#SBATCH --mail-user=youremailadres@student.kuleuven.be
#SBATCH -A lp_edu_amrvac

# Smoke test. Pass a par file as argument, e.g.:
#   sbatch job_test.slurm MHD3A_test.par
#   sbatch job_test.slurm MHD3A_test_linde.par

PAR="${1:-MHD3A_test.par}"

module load foss/2025a
cd $VSC_DATA/coldclouds_mhd

BASE="$(sed 's/!.*//' "$PAR" | grep -i 'base_filename' | head -1 | sed -E "s/.*['\"]([^'\"]+)['\"].*/\1/")"
mkdir -p "$(dirname "$BASE")"

mpirun -np $SLURM_NTASKS ./amrvac -i "$PAR"
