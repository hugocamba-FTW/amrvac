# VSC replication guide: coldclouds 3D MHD runs

This is the detailed, copy-paste workflow for reproducing the current wice
setup and the resolution-8 `4 t_cc` runs. It assumes no prior knowledge of the
cluster layout. Read it together with `VSC_GUIDE.md`; this file is the
operational checklist, while `VSC_GUIDE.md` records the validation history and
method choice.

## 0. What you are reproducing

Target simulations:

| run | par file | physics | final time |
|---|---|---|---:|
| no conduction | `MHD3A_l8t4cc_linde.par` | ideal MHD + cooling | `11.6` |
| isotropic conduction | `MHD3Ai_l8t4cc_linde.par` | `tc_k_perp = tc_k_para` | `11.6` |
| anisotropic conduction | `MHD3Aa_l8t4cc_linde.par` | `tc_k_perp` small | `11.6` |

Common numerical choices:

- 3D Cartesian domain, base mesh `64^3`
- block size `8^3`
- maximum refinement level 8
- `max_blocks = 2000`
- HLLD fluxes with `typeboundspeed = 'cmaxleftright'`
- `typedivbfix = 'linde'`
- CFL number 0.4
- radiative cooling with the `SPEX_DM` curve
- tracer `trc1` initially 1 in the cloud and 0 in the wind
- output every `0.5` code-time units

`time_max = 11.6` because `t_cc = 2.9`, so `4 t_cc = 11.6`.

The validated AMRVAC pin is:

```text
ecd567316666a1b60b914e0c5e88ab051ad44f5b
```

Do not treat results from another AMRVAC commit as replicated results.

## 1. Cluster vocabulary

- **login node**: the machine you land on through OnDemand. Use it for editing,
  submitting jobs, and small file operations. Do not compile or run simulations
  there.
- **compute node**: the machine that executes a Slurm job.
- **`$VSC_DATA`**: persistent storage, about 75 GB for this account. In this
  setup it is `/data/leuven/398/vsc39804`.
- **`$VSC_SCRATCH`**: fast temporary storage, about 500 GB when validated. In
  this setup it is `/scratch/leuven/398/vsc39804`. Files there can be purged
  after about 21 days.
- **`$VSC_DATA/coldclouds_mhd`**: the run directory. It is not a git repo. It
  contains the compiled executable, par files, Slurm scripts, logs, and small
  local test output.
- **`$HOME/amrvac`**: the AMRVAC source checkout. This is a git repo and must
  remain at the pinned commit.
- **partition**: a Slurm queue. Relevant ones here are `batch`,
  `batch_icelake_long`, `batch_sapphirerapids_long`, `interactive`,
  `bigmem`, and `hugemem`.
- **hugemem node**: a wice node with 72 cores and about 8 TB memory. It is
  useful for level-8 AMR because memory demand is high.
- **Ice Lake batch node**: 72 cores, with only about 3.4 GB memory
  available per allocated CPU.
- **Sapphire Rapids batch node**: 96 cores, with about 2.5 GB memory
  available per allocated CPU.

## 2. Open the correct shell

1. Go to <https://ondemand.hpc.kuleuven.be>.
2. Log in through the KU Leuven Authenticator flow.
3. Open a login-node shell. If it disconnects, reload the shell URL or open a
   fresh shell; this does not kill submitted Slurm jobs.
4. Verify that you are on the VSC login node:

```bash
hostname
echo $USER
echo $VSC_DATA
echo $VSC_SCRATCH
```

Expected user in the validated setup: `vsc39804`.

## 3. One-time shell environment

If this has not already been done, append the AMRVAC setup to your shell
startup file:

```bash
cat >> ~/.bashrc << 'EOF'

export AMRVAC_DIR="$HOME/amrvac"
export PATH=".:$AMRVAC_DIR:$AMRVAC_DIR/tools:$PATH"
case ${VSC_INSTITUTE_CLUSTER} in
  wice)
    module load foss/2025a
    ;;
esac
alias myjobs="squeue -M wice -u $USER"
EOF
source ~/.bashrc
```

The trailing `$USER` inside the alias is intentional in the single-quoted
heredoc: it is evaluated when the shell later reads `.bashrc`, not while you
paste the block.

## 4. Pin AMRVAC

Clone AMRVAC if necessary and pin the validated commit:

```bash
cd $HOME
if [ ! -d amrvac/.git ]; then
  git clone https://github.com/amrvac/amrvac.git
fi

cd $HOME/amrvac
git fetch origin
git checkout ecd567316666a1b60b914e0c5e88ab051ad44f5b
git rev-parse HEAD
```

The last command must print exactly:

```text
ecd567316666a1b60b914e0c5e88ab051ad44f5b
```

If `git checkout` complains about local modifications or stale build products,
do not delete them blindly. First inspect:

```bash
git status
ls -d lib/* 2>/dev/null | head
```

A stale compiled library directory such as an old `lib/3d*_default` can be
moved aside, for example:

```bash
mv lib/3d3_default lib/3d3_default_backup_$(date +%Y%m%d)
```

Then retry the build later.

## 5. Obtain the coldclouds input files

The private coldclouds repo cannot be cloned anonymously from the cluster, so
the supported transport is the public branch `coldclouds-vsc-files` in the
public fork `hugocamba-FTW/amrvac`.

Create or refresh the run directory:

```bash
mkdir -p $VSC_DATA/coldclouds_mhd
cd $VSC_DATA/coldclouds_mhd
```

Copy the current transport files:

```bash
TMPD=$(mktemp -d)
git clone --depth 1 -b coldclouds-vsc-files \
  https://github.com/hugocamba-FTW/amrvac.git "$TMPD/vscfiles"
cp "$TMPD"/vscfiles/* $VSC_DATA/coldclouds_mhd/
rm -rf "$TMPD"
```

Check that the important files exist:

```bash
ls -lh mod_usr.t makefile \
  MHD3A_l8t4cc_linde.par \
  MHD3Ai_l8t4cc_linde.par \
  MHD3Aa_l8t4cc_linde.par \
  job_build.slurm job_test.slurm job_run.slurm job_l8.slurm \
  check_dat.py
```

Do not paste these files into the browser shell. Long browser-shell pastes can
corrupt characters. Use git, the OnDemand Files interface, or `scp/rsync` if
you know how to use them.

## 6. Build AMRVAC on a compute node

Submit the build job:

```bash
cd $VSC_DATA/coldclouds_mhd
sbatch job_build.slurm
```

Watch it:

```bash
myjobs
```

When it finishes, inspect the log:

```bash
ls -lh slurm-*.out build.log 2>/dev/null
tail -30 build.log 2>/dev/null
ls -lh amrvac
```

Successful build signs:

- the Slurm job leaves the queue normally;
- `build.log` ends with `BUILD OK`;
- `$VSC_DATA/coldclouds_mhd/amrvac` exists and is executable.

The first build can compile the AMRVAC library and take tens of minutes. Later
builds are faster if the correct `lib/3d3_default` tree is reused.

## 7. Run a cheap smoke test first

Do not start with production. First run the level-4 Linde smoke test:

```bash
cd $VSC_DATA/coldclouds_mhd
sbatch job_test.slurm MHD3A_test_linde.par
```

Monitor the queue:

```bash
myjobs
```

When it starts, inspect progress:

```bash
ls output/MHD3A_test_linde/
tail -20 output/MHD3A_test_linde/MHD3A_test_linde.log
```

Success criteria:

```bash
grep "Finished AMRVAC" slurm-*.out | tail
ls -lh output/MHD3A_test_linde/MHD3A_test_linde0005.dat
```

A correct smoke test reaches `t=0.5` and writes final snapshot `0005.dat`.
On 8 cores the validated wice run took about two minutes after it started;
queueing time can be much longer.

To avoid overwriting the reference output, make a personal copy:

```bash
cp MHD3A_test_linde.par MHD3A_test_user.par
sed -i 's/MHD3A_test_linde/MHD3A_test_user/g' MHD3A_test_user.par
sbatch job_test.slurm MHD3A_test_user.par
```

The `sed` command edits the copied par file in place. It replaces every
`MHD3A_test_linde` string with `MHD3A_test_user`, so output goes to
`output/MHD3A_test_user/` instead of overwriting the reference directory.

## 8. Understand the solver choice

Do not change `typedivbfix` casually.

The controlled level-5 3D gate on wice gave:

- CT/`uct_contact`: crashed at `t=1.63` through small-value/timestep collapse;
- otherwise identical Linde: completed `t=2.9`.

Therefore the production copies use:

```fortran
typedivbfix = 'linde'
```

They intentionally preserve:

```fortran
courantpar = 0.4d0
small_values_method = 'replace'
small_pressure = 1.d-8
small_density  = 5.d-5
```

Do not launch the original `MHD3A.par`, `MHD3Ai.par`, or `MHD3Aa.par`
unchanged: those still target `t=18` and use CT. Use the production copies
ending in `_l8t4cc_linde.par`.

## 9. Inspect the production par files

Before submitting, verify the key lines:

```bash
grep -E 'base_filename|time_max|refine_max_level|max_blocks|typedivbfix|tc_k_' \
  MHD3A_l8t4cc_linde.par \
  MHD3Ai_l8t4cc_linde.par \
  MHD3Aa_l8t4cc_linde.par
```

Expected broad pattern:

- `time_max = 11.6d0`
- `refine_max_level = 8`
- `max_blocks = 2000`
- `typedivbfix = 'linde'`
- `base_filename` points under `/scratch/leuven/398/vsc39804/...`

Only the conduction files contain active conduction coefficients:

- `MHD3Ai`: `tc_k_para = 9.68d-7`, `tc_k_perp = 9.68d-7`
- `MHD3Aa`: `tc_k_para = 9.68d-7`, `tc_k_perp = 9.68d-11`

## 10. Check cluster capacity before submitting

Check the normal long batch partition:

```bash
sinfo -M wice -p batch_icelake_long -h -o '%n %T %C' | \
  awk '$2~/mixed|idle/{split($3,c,"/"); if(c[2]>=8)n++} END{print n+0 " nodes with >=8 idle cores"}'
```

Check the hugemem partition:

```bash
sinfo -M wice -p hugemem -o '%N %T %C'
```

Interpretation:

- many fragmented idle cores do not mean a large job will start;
- a 72-core full-node request can wait for days on ordinary batch;
- an idle `hugemem` node can run three 24-rank jobs immediately, using all 72
  cores;
- Slurm command-line flags override `#SBATCH` lines in `job_l8.slurm`.

## 11. Submit the three production runs

If `hugemem` is idle, use the validated immediate-capacity layout:

```bash
cd $VSC_DATA/coldclouds_mhd

sbatch -p hugemem --nodes=1 --ntasks-per-node=24 \
  job_l8.slurm MHD3A_l8t4cc_linde.par

sbatch -p hugemem --nodes=1 --ntasks-per-node=24 \
  job_l8.slurm MHD3Ai_l8t4cc_linde.par

sbatch -p hugemem --nodes=1 --ntasks-per-node=24 \
  job_l8.slurm MHD3Aa_l8t4cc_linde.par
```

Each submission prints a job ID. Record the mapping immediately because all
three jobs use the same Slurm job name `cc_l8`.

If `hugemem` is not available, the fallback inside `job_l8.slurm` is 10 nodes ×
8 cores on `batch_icelake_long`. That may queue for a long time. Submit only
after checking capacity:

```bash
sbatch job_l8.slurm MHD3A_l8t4cc_linde.par
sbatch job_l8.slurm MHD3Ai_l8t4cc_linde.par
sbatch job_l8.slurm MHD3Aa_l8t4cc_linde.par
```


## 11A. Patched production variant

A second production family uses the HLLD tracer-mass-flux patch. Its input
files end in `_linde_patch.par` and enable:

```fortran
mhd_tracer_massflux_fix = .true.
```

Do not run those files with an unpatched executable. The patched workflow uses
a separate source checkout `$HOME/amrvac_patch` and run directory
`$VSC_DATA/coldclouds_mhd_patch` so it cannot overwrite the unpatched runs.
Build it with:

```bash
cd $VSC_DATA/coldclouds_mhd_patch
sbatch job_build_patch.slurm
```

The patched binary was validated by level-4 smoke tests on both Ice Lake and
Sapphire Rapids before production submission.

The submitted hybrid capacity layout on 2026-12-06 was memory-weighted by run:

```bash
cd $VSC_DATA/coldclouds_mhd_patch

sbatch --spread-job --partition=batch_icelake_long \
  --time=12:00:00 --ntasks=480 --job-name=cc_l8p_ai \
  job_l8_patch.slurm MHD3Ai_l8t4cc_linde_patch.par

sbatch --spread-job --partition=batch_icelake_long \
  --time=12:00:00 --ntasks=384 --job-name=cc_l8p_aa \
  job_l8_patch.slurm MHD3Aa_l8t4cc_linde_patch.par

sbatch --spread-job --partition=batch_sapphirerapids_long \
  --time=12:00:00 --ntasks=480 --job-name=cc_l8p_a \
  job_l8_patch.slurm MHD3A_l8t4cc_linde_patch.par
```

Why this layout:

- `MHD3Ai` is the highest-memory case, so it receives 480 Ice Lake tasks
  (about 3.4 GB per allocated CPU, about 1.63 TB total memory allocation).
- `MHD3Aa` receives 384 Ice Lake tasks (about 1.31 TB total).
- `MHD3A` is the lowest-memory case and uses 480 Sapphire Rapids tasks
  (about 2.5 GB per allocated CPU, about 1.20 TB total).
- `--spread-job` lets Slurm use fragmented idle cores instead of waiting for
  completely empty nodes.
- The twelve-hour segment improves backfill. At 384-480 ranks the run may
  finish within that segment; otherwise continue with `-resume` using the
  same resources.

These jobs may still queue because the cluster is heavily reserved. Check
`StartTime` and state with:

```bash
for j in <jobid1> <jobid2> <jobid3>; do
  scontrol -M wice show job $j | grep -E 'JobState|StartTime|NumTasks'
done
```

Do not submit both a patched and unpatched job with the same `base_filename`.
The patched parameter files write to separate short prefixes ending in `_l8p`.
Do not lengthen those prefixes: AMRVAC's parallel VTU conversion uses a
fixed-length internal filename buffer, and the earlier `_l8t4cc_linde_patch`
prefixes were long enough to make startup fail with `Fortran runtime error:
End of record` in `mod_convert_files.f`.

### Restarting the unpatched walltime-limited runs

The first unpatched hugemem production segment reached its two-day walltime on
2026-12-08. Valid `.dat` snapshots existed and the runs could be resumed with a
different MPI rank count. Because hugemem was occupied and ordinary batch cores
were too fragmented/memory-limited, the memory-heavy conduction restarts were
moved to bigmem with `vsc/job_l8_spread.slurm`:

```bash
cd $VSC_DATA/coldclouds_mhd

sbatch --spread-job --partition=bigmem \
  --time=12:00:00 --ntasks=56 --job-name=cc_l8u_ai \
  job_l8_spread.slurm MHD3Ai_l8t4cc_linde.par -resume

sbatch --spread-job --partition=bigmem \
  --time=12:00:00 --ntasks=44 --job-name=cc_l8u_aa \
  job_l8_spread.slurm MHD3Aa_l8t4cc_linde.par -resume
```

The rank counts are memory-driven, not arbitrary. At the first walltime the
measured maximum per-rank RSS in the original 24-rank jobs was about 54 GB for
`MHD3Ai`, 45 GB for `MHD3Aa`, and 27 GB for `MHD3A`. Bigmem provides about
28 GB per allocated CPU, so the two conduction runs need substantially more
ranks than the original 24. The 56/44 split used all approximately 100 then-free
bigmem cores. `MHD3A` was queued separately on `batch_icelake_long` with 264
spread tasks because ordinary Ice Lake memory is only about 3.4 GB per CPU.

Do not try to squeeze all three unpatched runs into 100 bigmem cores. Their
combined measured memory footprint at the first walltime was already about
3 TB, above the roughly 2.8 TB memory ceiling represented by 100 bigmem CPUs.

A later hugemem restart showed a second restart constraint: `MHD3Ai` exceeded
`max_blocks=2000` per rank when restarted with only 24 ranks because it had
more than 48,000 active grid blocks. The physics-neutral workaround is
`mhd/Fl10/MHD3Ai_l8t4cc_linde_mb3000.par`, which keeps the same output prefix
but raises the allocation cap to `max_blocks=3000`. Use it only for memory-rich
hugemem restarts; do not use larger block caps on ordinary batch nodes without
checking memory.

## 12. Monitor whether the jobs are really running

Queue state:

```bash
myjobs -o '%.10i %.10P %.12j %.2t %.10M %.4D %.12R'
```

Meaning of important states:

- `PD`: pending, not running yet;
- `R`: running;
- `CG`: completing;
- no row: finished or failed and already left the queue.

Physical progress:

```bash
for x in MHD3A MHD3Ai MHD3Aa; do
  echo "=== $x"
  tail -8 /scratch/leuven/398/vsc39804/${x}_l8t4cc_linde/${x}_l8t4cc_linde.log
done
```

The Slurm `.out` files also contain compact timestep lines:

```bash
tail -10 slurm-<jobid>.out
```

Healthy startup signs:

1. initial `0000.dat` and `0000.vtu` files appear;
2. `amrvac` processes use close to 100 percent CPU;
3. the Slurm `.out` timestep counter and physical time increase;
4. there is no `small value encountered, run crash` message;
5. output directories grow over time.

Check output sizes:

```bash
du -sh /scratch/leuven/398/vsc39804/MHD3A*_l8t4cc_linde
df -h /scratch/leuven/398/vsc39804
```

Check memory for running jobs, replacing the IDs:

```bash
sstat -j <jobid1>.batch,<jobid2>.batch,<jobid3>.batch \
  --format=JobID,AveCPU,MaxRSS
```

`MaxRSS` is memory per task. The level-8 jobs began around 12-14 GB per MPI
rank. This is large but acceptable on the approximately 8 TB hugemem node.

## 13. Expected time and restart procedure

The current walltime request is two days because longer ordinary allocations
were blocked by reservations and users cannot necessarily extend queued time
limits. Level-8 production may need more than one two-day segment.

If a job hits walltime before `t=11.6`, restart it from the latest `.dat`
snapshot:

```bash
cd $VSC_DATA/coldclouds_mhd

sbatch -p hugemem --nodes=1 --ntasks-per-node=24 \
  job_l8.slurm MHD3A_l8t4cc_linde.par -resume

sbatch -p hugemem --nodes=1 --ntasks-per-node=24 \
  job_l8.slurm MHD3Ai_l8t4cc_linde.par -resume

sbatch -p hugemem --nodes=1 --ntasks-per-node=24 \
  job_l8.slurm MHD3Aa_l8t4cc_linde.par -resume
```

Important:

- use the same par file as the original run;
- do not change `base_filename` between restart segments;
- `-resume` makes AMRVAC locate the latest snapshot under that output prefix;
- if no snapshot exists, `-resume` starts a new run, so inspect the output
  directory first.

List snapshots before restarting:

```bash
ls -lh /scratch/leuven/398/vsc39804/MHD3A_l8t4cc_linde/*.dat | tail
```

## 14. Validate numerical output

The analysis environment lives in `$VSC_DATA/venv-viz`. Use it on a compute
node, not for heavy work on the login node. The existing visualization jobs are
the supported route.

For a quick direct check inside a job or interactive allocation:

```bash
source $VSC_DATA/venv-viz/bin/activate
python3 $VSC_DATA/coldclouds_mhd/check_dat.py \
  /scratch/leuven/398/vsc39804/MHD3A_l8t4cc_linde/MHD3A_l8t4cc_linde0005.dat
```

Replace the snapshot name with the file you actually have.

The checker reports density, pressure, velocity, Alfven speed, magnetic field,
and tracer-fraction ranges. Important warning signs:

- negative or NaN density/pressure;
- timestep collapse;
- velocity or Alfven speed exploding;
- `|B|` growing far beyond plausible compression;
- tracer fraction far outside `0..1` in many cells.

A small amount of tracer overshoot can occur in high-order compressive
schemes, but large persistent overshoot is a known upstream HLLD tracer issue
in this setup. Do not interpret tracer-derived cloud fractions without
considering that caveat.

## 15. Visualize output

Copy `job_viz.slurm` if you want a personal visualization job:

```bash
cd $VSC_DATA/coldclouds_mhd
cp job_viz.slurm job_viz_user.slurm
```

Edit the `DAT=` line so it points to the snapshot you want. Example:

```bash
sed -i 's|^DAT=.*|DAT=/scratch/leuven/398/vsc39804/MHD3A_l8t4cc_linde/MHD3A_l8t4cc_linde0005.dat|' \
  job_viz_user.slurm
sbatch job_viz_user.slurm
```

Output PNGs are written under `viz/` unless the script is changed.

## 16. Preserve results

Scratch is temporary. Before the roughly 21-day purge window, copy the files
you want to keep back to `$VSC_DATA` or another long-term location.

Do not copy blindly if scratch output is tens or hundreds of GB: `$VSC_DATA`
is much smaller. First check sizes and quota:

```bash
du -sh /scratch/leuven/398/vsc39804/MHD3A*_l8t4cc_linde
myquota
```

For reproducibility, preserve at minimum:

- the par files;
- the Slurm scripts;
- the Slurm `.out` logs;
- the AMRVAC commit hash;
- representative or final `.dat` snapshots;
- derived figures or analysis products.

## 17. Reproducibility checklist

A replication is comparable only if all of these are true:

- [ ] AMRVAC commit is `ecd567316666a1b60b914e0c5e88ab051ad44f5b`.
- [ ] `mod_usr.t` and `makefile` came from the coldclouds transport branch or
      the same coldclouds integration branch.
- [ ] the executable was built on wice with `foss/2025a`.
- [ ] a level-4 smoke test reached `t=0.5`.
- [ ] production uses the `_l8t4cc_linde.par` files, not the original CT pars.
- [ ] `time_max=11.6`, `refine_max_level=8`, `max_blocks=2000`.
- [ ] output went to scratch under the expected `*_l8t4cc_linde` prefixes.
- [ ] Slurm resource overrides were recorded next to the job IDs.
- [ ] restart segments used the same par file plus `-resume`.
- [ ] final output was checked with `check_dat.py` before scientific use.

## 18. Common failures

### Job pending for days

Check why:

```bash
squeue -M wice -u $USER -o '%.10i %.20R'
sprio -M wice -j <jobid>
```

If the reason is `Reservation` or `Priority`, ordinary batch may simply not be
usable now. Consider smaller allocations, `interactive` for short tests, or
`hugemem` when idle.

### `QOSMaxCpuPerUserLimit`

The interactive partition has a small per-user CPU allowance. Use fewer cores
or batch partitions.

### Missing executable

```text
ERROR: missing executable ./amrvac; run job_build.slurm first
```

Run `sbatch job_build.slurm` from `$VSC_DATA/coldclouds_mhd`.

### Wrong AMRVAC commit

```text
ERROR: expected pinned amrvac commit ...
```

Fix with:

```bash
cd $HOME/amrvac
git fetch origin
git checkout ecd567316666a1b60b914e0c5e88ab051ad44f5b
```

Then rebuild if the executable was built against another source tree.

### Shell disconnects

The OnDemand browser shell can disconnect. Submitted Slurm jobs continue. Open
a fresh shell and use `myjobs`; do not resubmit unless the jobs actually left
the queue without completing.

### Output directory missing

The job script creates the parent of `base_filename`, but if the par file was
edited incorrectly, output may go somewhere unexpected. Inspect:

```bash
grep base_filename MHD3A_l8t4cc_linde.par
```

Then check that exact directory.

## 19. Current known caveat: HLLD tracer flux

The parallel 2.5D investigation found that upstream HLLD tracer handling can
produce severe `trc1/rho` overshoots and tracer-driven over-refinement. There
are now two production families: the original unpatched runs and the additional
`_linde_patch` runs using `mhd_tracer_massflux_fix=.true.`. Keep their outputs
and interpretations separate.

Consequences:

- hydrodynamic execution and timing measurements remain useful;
- tracer-derived cloud fractions must be interpreted cautiously;
- a final science campaign should make an explicit patched/unpatched decision
  before consuming days of compute.
