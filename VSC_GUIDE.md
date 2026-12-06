# Running the coldclouds 3D MHD suite on the VSC (KU Leuven)

Step-by-step guide for the wice cluster, updated after the first VSC campaign
and the local 2.5D solver audit. Commands are meant to be copy-pasted in order.
For the detailed operational replication checklist, use
`VSC_REPLICATION_GUIDE.md` in this directory.

Conventions:

- cluster: **wice** — never compile or run on the login node
- account: **lp_edu_amrvac**
- AMRVAC: **amrvac3.3**, pinned to commit
  `ecd567316666a1b60b914e0c5e88ab051ad44f5b`
- run directory: `$VSC_DATA/coldclouds_mhd`

The pin matters because amrvac3.3 is a moving development branch. The
`usr_special_bc` interface changed during 3.3; this repo uses the newer
`qdt` interface and will not compile against older 3.3 checkouts.

---

## 0. One-time setup

On the login node (ondemand → "login server shell"):

```bash
cat >> ~/.bashrc << 'EOF'

export AMRVAC_DIR="$HOME/amrvac"
export PATH=".:$AMRVAC_DIR:$AMRVAC_DIR/tools:$PATH"
case ${VSC_INSTITUTE_CLUSTER} in
  wice)
    module load foss/2025a
    ;;
esac
alias myjobs="squeue -M wice"
EOF
source ~/.bashrc

cd $HOME
if [ ! -d amrvac/.git ]; then
  git clone https://github.com/amrvac/amrvac.git
fi
cd amrvac
git fetch origin
git checkout ecd567316666a1b60b914e0c5e88ab051ad44f5b
```

If `$HOME/amrvac` already exists and is not a git checkout, move it aside or
use a fresh directory and update `AMRVAC_DIR` consistently.

## 1. Get the coldclouds files onto the cluster

```bash
mkdir -p $VSC_DATA/coldclouds_mhd
cd $VSC_DATA/coldclouds_mhd
```

The coldclouds repo is private, so the supported no-credentials transport is
the public orphan branch `coldclouds-vsc-files` in the public
`hugocamba-FTW/amrvac` fork:

```bash
TMPD=$(mktemp -d)
git clone --depth 1 -b coldclouds-vsc-files \
  https://github.com/hugocamba-FTW/amrvac.git "$TMPD/vscfiles"
cp "$TMPD"/vscfiles/* $VSC_DATA/coldclouds_mhd/
rm -rf "$TMPD"
```

Alternatively, with GitHub credentials for the private repo, copy
`mhd/Fl10/{mod_usr.t,makefile,MHD*.par}`, `run_series.sh`, and all of `vsc/`
from the integration branch into `$VSC_DATA/coldclouds_mhd`.

Do not paste large files into the browser shell: the ondemand shell corrupts
long pasted payloads. Use git or the Files app editor/upload instead.

## 2. Compile on wice

Compilation must happen on wice. The batch route is simplest:

```bash
cd $VSC_DATA/coldclouds_mhd
sbatch job_build.slurm
```

Check completion:

```bash
myjobs
tail -20 build.log     # after the job finishes; success ends in BUILD OK
ls -lh amrvac
```

Interactive equivalent:

```bash
srun --nodes=1 --ntasks-per-node=8 -t 1:00:00 \
  -A lp_edu_amrvac --cluster=wice --pty bash -l
module load cluster/wice/batch
module load foss/2025a
cd $VSC_DATA/coldclouds_mhd
export AMRVAC_DIR=$HOME/amrvac
touch amrvac.h
make -j8
```

The first build compiles `lib/3d3_default` and can take 15-30 minutes. Later
builds reuse the library.

## 3. Smoke tests

`job_test.slurm` takes the par file as an argument:

```bash
cd $VSC_DATA/coldclouds_mhd
sbatch job_test.slurm MHD3A_test.par         # CT smoke test
sbatch job_test.slurm MHD3A_test_linde.par   # Linde smoke test
```

Both are level 4 and run to `t=0.5` (about `0.17 t_cc`). Success means
`Finished AMRVAC` in the Slurm output and `.dat` + `.vtu` snapshots in the
corresponding `output/` directory. The script requests 8 cores so it can
backfill into small gaps; if batch is full, `-p interactive` is also suitable
for these short tests, but concurrent interactive jobs are serialized by the
per-user CPU QoS.

The CT smoke test only proves that the code starts and writes output. It is
not evidence that CT is stable at production-relevant resolution or time.

## 4. Solver-method gate before production

The 2.5D audit showed a real numerical instability: both CT flux weightings
(`uct_contact` and `uct_hll`) crashed through magnetic-field runaway and
timestep collapse, while the otherwise identical `typedivbfix='linde'` run
completed `1 t_cc`. CT in a genuine 3D build is not identical to CT in 2.5D,
so the correct conclusion is **not** “never use CT in 3D”; it is that the
solver choice must be validated in 3D before committing production core-hours.

The branch therefore contains controlled MHD3A comparisons. They differ only
in divergence control and output name:

- `MHD3A_l5t3_ct.par` vs `MHD3A_l5t3_linde.par`
- `MHD3A_l6t3_ct.par` vs `MHD3A_l6t3_linde.par`

All run to `t=2.9`, approximately `1 t_cc`, with snapshots every `0.2` code
units and `max_blocks=2000`.

Recommended sequence:

```bash
# level-5 gate: cheap. Small allocations backfill much more reliably on wice.
sbatch --ntasks-per-node=8 --time=4:00:00 \
  job_run.slurm MHD3A_l5t3_ct.par
sbatch --ntasks-per-node=8 --time=4:00:00 \
  job_run.slurm MHD3A_l5t3_linde.par
```

Increase `--ntasks-per-node` and reduce `--time` only when the batch queue has
suitable free nodes. A full-node 72-core allocation is efficient once running
but can wait for days on a fragmented or reservation-heavy queue. If batch is
full, one 8-core gate job at a time can instead use `-p interactive`.

If level 5 completes and the comparison looks sane, run the level-6 gate:

```bash
sbatch --ntasks-per-node=36 --time=8:00:00 \
  job_run.slurm MHD3A_l6t3_ct.par
sbatch --ntasks-per-node=36 --time=8:00:00 \
  job_run.slurm MHD3A_l6t3_linde.par
```

These core counts and walltimes are starting points, not validated performance
requirements. Measure the level-5 runtime first and rescale the level-6 request
before submitting it.

Numerical-health probe for the final or crash-time snapshot:

```bash
source $VSC_DATA/venv-viz/bin/activate
python3 check_dat.py output/MHD3A_l5t3_ct/MHD3A_l5t3_ct0014.dat
```

The important warning signs are `|B| max` growing far beyond what compression
can plausibly explain (especially in floor-density cells), velocities or
Alfven speeds exploding, the timestep collapsing, and `trc/rho` far outside
the physical `0..1` range. Moderate magnetic amplification and small tracer
overshoots are expected in a compressive, high-order scheme; compare the CT
and Linde pair rather than applying a single hard threshold.

Decision rules:

1. If CT crashes or shows runaway magnetic amplification while Linde
   completes, use Linde for production and record the evidence.
2. If both complete, compare physical morphology and numerical diagnostics;
   CT is closer to the paper's constrained-transport method, while Linde is
   more diffusive but often more robust in AMRVAC.
3. Do not standardize the temporary brute-force knobs from the debugging
   session (`courantpar=0.2`, raised density/pressure floors, or
   `small_values_method='average'`) unless a controlled test shows they are
   needed. The audited baseline is CFL 0.4, `small_values_method='replace'`,
   `small_pressure=1e-8`, and `small_density=5e-5`.

## 5. Production runs

The level-5 3D solver gate was evaluated on wice on 2026-12-01. CT crashed at
`t=1.63` through the same small-value/timestep-collapse mechanism seen in 2.5D;
the otherwise identical Linde run completed `t=2.9`. The validated production
choice for this AMRVAC/setup combination is therefore `typedivbfix='linde'`,
while preserving CFL 0.4 and the original small-value floors.

The ready-to-run level-8, `4 t_cc` (`time_max=11.6`) production copies are:

- `MHD3A_l8t4cc_linde.par` — no thermal conduction;
- `MHD3Ai_l8t4cc_linde.par` — isotropic thermal conduction (`tc_k_perp=tc_k_para`);
- `MHD3Aa_l8t4cc_linde.par` — anisotropic thermal conduction (`tc_k_perp` small).

They write directly to `$VSC_SCRATCH` and should be run with `job_l8.slurm`.
Capacity on wice is usually fragmented, so check it before choosing resources:

```bash
# nodes with at least 8 currently idle cores in batch_icelake_long
sinfo -M wice -p batch_icelake_long -h -o '%n %T %C' | \
  awk '$2~/mixed|idle/{split($3,c,"/"); if(c[2]>=8)n++} END{print n+0}'

# hugemem node state; it has 72 cores and about 8 TB memory
sinfo -M wice -p hugemem -o '%N %T %C'
```

If `hugemem` is idle, three concurrent 24-rank jobs exactly use its 72 cores:

```bash
sbatch -p hugemem --nodes=1 --ntasks-per-node=24 \
  job_l8.slurm MHD3A_l8t4cc_linde.par
sbatch -p hugemem --nodes=1 --ntasks-per-node=24 \
  job_l8.slurm MHD3Ai_l8t4cc_linde.par
sbatch -p hugemem --nodes=1 --ntasks-per-node=24 \
  job_l8.slurm MHD3Aa_l8t4cc_linde.par
```

If using `batch_icelake_long` instead, the script default is 10 nodes × 8 cores
(80 ranks) per run with a two-day limit. Do not request full 72-core nodes unless
the queue actually has idle full nodes; such requests can wait for days.

The jobs may hit the two-day walltime. Restart each from its latest `.dat`
snapshot by adding `-resume`:

```bash
sbatch -p hugemem --nodes=1 --ntasks-per-node=24 \
  job_l8.slurm MHD3A_l8t4cc_linde.par -resume
```

Use the matching par file for each run. `-resume` makes AMRVAC find the latest
snapshot under that par file's `base_filename` prefix and continue from it.

Important production caveats:

- Do not launch the original `MHD3A.par`, `MHD3Ai.par`, or `MHD3Aa.par`
  unchanged: they target `t=18` and still use CT.
- `max_blocks=2000` is deliberate. In this AMRVAC version several startup
  arrays scale as `max_blocks × n_ranks`; `100000` with hundreds of ranks
  OOM-kills a 243 GB wice node before the first timestep.
- wice has at most **72 tasks per node** on standard nodes.
- Scratch is wiped after 21 days, so copy back anything you want to keep.
- Check quota with `myquota` (`$VSC_DATA` is 75 GB; scratch was 500 GB when
  validated).
- Slurm command-line resource flags override `#SBATCH` lines in the script.
  Verify important jobs after submission, especially if pasted through the
  browser shell:

```bash
scontrol -M wice show job <jobid> | grep -E 'TimeLimit|NumNodes|NumTasks'
```

## 6. Running several pars in one job

`run_series.sh` runs pars sequentially inside one allocation — useful for
small runs, not for independent production jobs:

```bash
./run_series.sh -n $SLURM_NTASKS -e ./amrvac MHD1N.par MHD1A.par MHD1Na.par
```

For production, prefer one job per par so the runs progress concurrently.

## 7. Visualization

Preferred pipeline: read `.dat` snapshots directly with yt's AMRVAC frontend.
This preserves the native AMR resolution and physical units. The older `.vtu`
pipeline remains in `viz_yt.py`/`viz_series.py` as a fallback, but it probes
onto a uniform grid and can under-resolve the cloud.

First build or update the venv:

```bash
sbatch job_viz.slurm
```

The first run creates `$VSC_DATA/venv-viz` with `yt`, `vtk`, `matplotlib`,
`imageio`, and `f90nml`. Login-node Python is too old for this stack, so
visualization should run as a batch job.

Render one snapshot:

```bash
# edit DAT/FIELD/WIDTH/AXIS in job_viz.slurm first
sbatch job_viz.slurm
```

Render a full series:

```bash
# edit SNAPSHOTS/TAG/FIELD/WIDTH/AXIS in job_viz_all.slurm first
sbatch job_viz_all.slurm
```

Manual equivalent inside an interactive allocation:

```bash
source $VSC_DATA/venv-viz/bin/activate
cd $VSC_DATA/coldclouds_mhd
python3 viz_series_dat.py "output/MHD3A_test/MHD3A_test????.dat" \
  --field nH --width 4 --axis z --out viz/MHD3A_test_nH
```

Useful options:

- omit `--width` for the full 65 kpc domain; `--width 4` zooms on the cloud
- `--kind slice` or `--kind proj`
- `--field nH`, `vmag`, or a raw `.dat` field such as `rho`, `e`, `m1`,
  `b1`, or `trc1`
- `--fps` and `--montage` control the GIF speed and panel count

## Troubleshooting

| symptom | fix |
|---------|-----|
| `Can't write to output directory` | `mkdir -p` the directory part of `base_filename` |
| `ERROR for processor` in stdout | the line itself is the real error; MPI_ABORT noise after it is cleanup |
| build fails with 0-byte `*.f` files | delete stale `*.f` in the lib dir and rebuild |
| `Interface mismatch in procedure pointer assignment` | wrong amrvac3.3 vintage; check out the pinned commit and delete stale `lib/*d*_default` directories |
| startup OOM before timestep 0 | check `max_blocks`; do not use 100000 for multi-node jobs |
| job pending with `Reservation` | course reservations attract the account; use fewer nodes, shorter walltime, or wait for the window |
| browser shell mangles pasted commands | use git, the Files editor, or paste line-by-line; verify Slurm time limits afterward |
| module conflicts | `module purge`, then load only the needed modules |
