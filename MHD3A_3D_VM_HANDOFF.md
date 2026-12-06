# Handoff: run the MHD3A 3D setup on a local Devin VM

Audience: the Devin session that previously ran the 2.5D cloud-shattering
suite. This document is self-contained. Follow it literally and report back
what actually happened; do not improvise production settings.

## 1. Objective

Build and run the genuine 3D MHD3A cloud-crushing setup on your VM, using the
validated numerical configuration. Because a normal Devin VM has only about
8 cores and 31 GB RAM, the objective is **not** to reproduce the level-8 VSC
production run locally. The realistic local objectives are:

1. compile the true 3D `mod_usr.t` against the pinned AMRVAC commit;
2. run the validated level-4 3D Linde smoke test to `t=0.5`;
3. optionally run a level-4 extended 3D MHD3A run toward `4 t_cc` if memory
   and time permit;
4. report diagnostics and artifacts so the local result can be compared with
   the wice production runs.

Do not claim success merely because the executable starts. Success means the
run reaches the requested `time_max` without small-value crashes, OOM, NaNs,
or silent truncation.

## 2. Hard memory warning

A typical Devin VM here has:

```text
8 CPU cores
about 31 GB RAM
no swap
```

Memory measurements from wice with `max_blocks=2000` and 8 MPI ranks:

- level-4 smoke tests: `MaxRSS` about 2.5–3.0 GB **per MPI rank**;
- level-5 gate tests: `MaxRSS` about 4.7–4.9 GB **per MPI rank**;
- level-8 production startup on hugemem: about 12–14 GB **per MPI rank** with
  24 ranks per simulation.

Therefore:

- level 4 on 8 ranks is feasible but memory-tight on a 31 GB VM;
- level 5 is not a validated local configuration and may OOM;
- level 8 is impossible on a 31 GB VM in the validated configuration;
- do not run the level-8 `MHD3A_l8t4cc_linde.par` locally;
- do not launch multiple 3D runs concurrently on the VM;
- avoid memory-heavy browser/visualization work while a run is active.

A quick test in the VSC session's 31 GB VM illustrated the problem: a level-5
4-rank copy with `max_blocks=2000` was SIGKILLed during startup. An additional
reduced-`max_blocks` experiment also failed before useful evolution, so no
level-5 VM configuration is currently validated. Do not treat ad-hoc
`max_blocks` reductions as safe or validated.

## 3. Validated facts you must preserve

These are results from the 3D/VSC work, not speculation:

1. The AMRVAC pin is:
   `ecd567316666a1b60b914e0c5e88ab051ad44f5b`.
2. The makefile must build a genuine 3D binary: `NDIM=3`, `NDIR=3`.
3. HLLD requires `typeboundspeed='cmaxleftright'` in this setup.
4. The controlled level-5 3D gate on wice showed:
   - CT/`uct_contact` crashed at `t=1.63` through small-value/timestep
     collapse;
   - otherwise identical Linde completed `t=2.9`.
5. Therefore use `typedivbfix='linde'` for successful local 3D execution.
6. The original `MHD3A.par` is scientifically important as a baseline, but it
   is not the validated execution configuration: it targets `t=18` and still
   uses CT.
7. `max_blocks=2000` is deliberate on wice. Do not raise it. In particular,
   `max_blocks=100000` caused memory failure in earlier multi-node tests.
8. AMRVAC does not reliably create missing output directories for you; create
   the directory part of `base_filename` before launch.
9. Delete or move stale compiled `lib/*d*_default` directories when switching
   AMRVAC versions or dimensionality. A stale 2D/2.5D library is not reusable
   for true 3D.
10. `.dat` files store conservative variables. The tracer variable is `trc1`;
    physical cloud fraction is `trc1/rho`, not `trc1` alone.
11. Upstream HLLD tracer handling can produce `trc1/rho` values outside the
    physical `0..1` interval and can drive excess refinement. A patch was
    validated in the parallel 2.5D investigation, but adoption was deferred.
    The current production setup uses unpatched upstream AMRVAC. Do not add
    `mhd_tracer_massflux_fix` to a par file unless AMRVAC has actually been
    patched; unpatched AMRVAC will not recognize that namelist option.

## 4. Preserve existing 2.5D work

Before doing anything, inspect and protect the existing checkout and outputs:

```bash
cd /home/ubuntu/repos/coldclouds 2>/dev/null && git status --short --branch
ls -lh /home/ubuntu/*.md /home/ubuntu/*.tar.zst 2>/dev/null | head
```

Do not delete or overwrite existing 2.5D outputs, reports, bundles, or local
branch changes. Use a separate 3D working directory:

```bash
mkdir -p /home/ubuntu/mhd3a_3d_vm
cd /home/ubuntu/mhd3a_3d_vm
```

## 5. Obtain the 3D source files

Preferred source: the public transport branch `coldclouds-vsc-files` in the
public fork. It contains flattened copies of the validated input files and
scripts.

```bash
cd /home/ubuntu/mhd3a_3d_vm
TMPD=$(mktemp -d)
git clone --depth 1 -b coldclouds-vsc-files \
  https://github.com/hugocamba-FTW/amrvac.git "$TMPD/vscfiles"
cp "$TMPD"/vscfiles/mod_usr.t \
   "$TMPD"/vscfiles/makefile \
   "$TMPD"/vscfiles/MHD3A_test_linde.par \
   "$TMPD"/vscfiles/MHD3A_l5t3_linde.par \
   "$TMPD"/vscfiles/MHD3A_l8t4cc_linde.par \
   "$TMPD"/vscfiles/check_dat.py \
   "$TMPD"/vscfiles/VSC_GUIDE.md \
   "$TMPD"/vscfiles/VSC_REPLICATION_GUIDE.md \
   .
rm -rf "$TMPD"
ls -lh mod_usr.t makefile MHD3A_test_linde.par check_dat.py
```

If the private coldclouds repo is already available and on a branch containing
`mhd/Fl10`, you may instead copy those same files from
`mhd/Fl10` and `vsc/`. Do not mix files from different branches without
recording exactly what you mixed.

## 6. Build a separate pinned 3D AMRVAC

Use a separate AMRVAC checkout so you do not disturb any existing 2.5D build:

```bash
cd /home/ubuntu
if [ ! -d amrvac33_3d/.git ]; then
  git clone https://github.com/amrvac/amrvac.git amrvac33_3d
fi
cd amrvac33_3d
git fetch origin
git checkout ecd567316666a1b60b914e0c5e88ab051ad44f5b
git rev-parse HEAD
```

The final command must print exactly:

```text
ecd567316666a1b60b914e0c5e88ab051ad44f5b
```

If this checkout was previously used for another dimensionality or another
AMRVAC interface, move stale library output aside:

```bash
cd /home/ubuntu/amrvac33_3d
for d in lib/*d*_default; do
  [ -e "$d" ] && mv "$d" "$d.backup_$(date +%Y%m%d_%H%M%S)"
done
```

Now build the 3D problem. Use `-j4`, not `-j8`, to reduce compile-time memory
pressure:

```bash
cd /home/ubuntu/mhd3a_3d_vm
export AMRVAC_DIR=/home/ubuntu/amrvac33_3d
touch amrvac.h
make -j4 > build.log 2>&1
echo "build exit: $?"
tail -20 build.log
ls -lh amrvac
```

Success means `amrvac` exists and is executable. If compilation fails, do not
try random edits. Report the last 50 lines of `build.log`.

## 7. Run the validated level-4 smoke test

`MHD3A_test_linde.par` is a genuine 3D MHD3A setup at refinement level 4,
running to `t=0.5`. It uses Linde divergence control.

Create the output directory and launch with all 8 VM cores:

```bash
cd /home/ubuntu/mhd3a_3d_vm
mkdir -p output/MHD3A_test_linde
mpirun -np 8 ./amrvac -i MHD3A_test_linde.par \
  > MHD3A_test_linde.out 2>&1
echo "run exit: $?"
```

Reference timings already observed:

- local VM level-4 Linde smoke: completed `t=0.5` in about 238 seconds;
- wice level-4 Linde smoke: completed `t=0.5` in about 107 seconds on 8 cores.

Do not worry if your runtime differs; VM load and MPI implementation matter.
Do worry if memory climbs toward the machine limit or the run is killed.

While it runs, monitor in another shell or with periodic commands:

```bash
tail -10 /home/ubuntu/mhd3a_3d_vm/MHD3A_test_linde.out
tail -5 /home/ubuntu/mhd3a_3d_vm/output/MHD3A_test_linde/MHD3A_test_linde.log
ps -C amrvac -o pid,pcpu,rss,etime,comm
free -h
```

The timestep stdout lines have the step count early in the line and physical
time shortly after. The `.log` is per-snapshot statistics; it may remain at
`t=0` until the first output time.

Success criteria:

```bash
grep -E 'Finished AMRVAC|end time' MHD3A_test_linde.out || true
ls -lh output/MHD3A_test_linde/MHD3A_test_linde0005.dat
ls -lh output/MHD3A_test_linde/MHD3A_test_linde0005.vtu
```

At minimum, final `.dat` and `.vtu` files should exist and there should be no
small-value crash in stdout.

## 8. Optional extended local run: level 4 to `4 t_cc`

Only attempt this after the smoke test succeeds. This is not a substitute for
the level-8 production run, but it is the largest locally sensible long 3D
run in the validated configuration family.

Create a separate par copy:

```bash
cd /home/ubuntu/mhd3a_3d_vm
cp MHD3A_test_linde.par MHD3A_l4t4cc_linde.par
sed -i \
  -e 's/MHD3A_test_linde/MHD3A_l4t4cc_linde/g' \
  -e 's/time_max    = 0.5d0/time_max    = 11.6d0/' \
  -e 's/dtsave      = 0.1d0, 0.1d0/dtsave      = 0.5d0, 0.5d0/' \
  MHD3A_l4t4cc_linde.par
```

Verify the edit:

```bash
grep -E 'base_filename|time_max|dtsave|refine_max_level|max_blocks|typedivbfix' \
  MHD3A_l4t4cc_linde.par
```

Expected essentials:

```text
base_filename = 'output/MHD3A_l4t4cc_linde/MHD3A_l4t4cc_linde'
time_max    = 11.6d0
dtsave      = 0.5d0, 0.5d0
refine_max_level = 4
max_blocks = 2000
typedivbfix = 'linde'
```

Launch:

```bash
mkdir -p output/MHD3A_l4t4cc_linde
mpirun -np 8 ./amrvac -i MHD3A_l4t4cc_linde.par \
  > MHD3A_l4t4cc_linde.out 2>&1
echo "run exit: $?"
```

A linear scaling of the smoke runtime suggests order 1–2 hours, but this is
only an estimate because AMR refinement and timestep size evolve. Monitor at
least every 10–15 minutes. Do not run anything else memory-intensive while it
is active.

If the VM starts swapping, freezing, or the process is SIGKILLed, stop and
report the exact final stdout lines, memory observations, and output files.
That is a resource limitation, not a physics failure.

## 9. What not to run locally

Do **not** run these on the VM:

```text
MHD3A_l8t4cc_linde.par
MHD3Ai_l8t4cc_linde.par
MHD3Aa_l8t4cc_linde.par
```

They are for the wice hugemem node. They use level 8 and will exceed a 31 GB
VM's memory capacity.

Do **not** treat level 5 as automatically safe. The wice level-5 gate used
about 4.7–4.9 GB MaxRSS per rank on 8 ranks with `max_blocks=2000`, implying
a memory footprint too close to or above a 31 GB VM when all ranks are
considered. If Hugo explicitly asks for a level-5 local experiment, first
make a short `time_max=0.2` copy, monitor memory continuously, and report if
it dies. Do not silently reduce `max_blocks`; an ad-hoc reduction already
crashed in one quick test.

Do **not** use CT just because the original paper or original pars do. CT is
a valid method in general, but this exact AMRVAC/setup combination failed the
controlled 3D gate.

## 10. Restarting an interrupted run

If a long local run is interrupted after writing snapshots, restart it with
the same par file:

```bash
cd /home/ubuntu/mhd3a_3d_vm
mpirun -np 8 ./amrvac -i MHD3A_l4t4cc_linde.par -resume \
  >> MHD3A_l4t4cc_linde.out 2>&1
```

Important rules:

- use the same par file;
- do not change `base_filename`;
- check that `.dat` snapshots exist first;

```bash
ls -lh output/MHD3A_l4t4cc_linde/*.dat | tail
```

`-resume` tells AMRVAC to locate the latest snapshot under the output prefix.
If no snapshot exists, it starts a new run, so always inspect the directory
first.

## 11. Numerical-health checks

After a run completes or crashes, inspect the newest `.dat` file with
`check_dat.py` if Python dependencies are available. If `f90nml` or `yt` is
missing, report that instead of improvising.

```bash
cd /home/ubuntu/mhd3a_3d_vm
python3 check_dat.py output/MHD3A_test_linde/MHD3A_test_linde0005.dat
```

For the extended run, substitute the newest snapshot:

```bash
ls output/MHD3A_l4t4cc_linde/*.dat | tail -1
```

Important warning signs:

- NaN or negative density/pressure;
- timestep collapsing toward `dtmin`;
- velocity or Alfven speed exploding;
- `|B|` growing far beyond plausible compression;
- tracer fraction `trc1/rho` persistently far outside `0..1`.

Moderate tracer overshoots are a known caveat of the current unpatched HLLD
configuration; do not hide them. Report the actual min/max.

## 12. Troubleshooting

### `Can't write to output directory`

Create the directory component of `base_filename`:

```bash
grep base_filename MHD3A_test_linde.par
mkdir -p output/MHD3A_test_linde
```

### Process exits with `Killed (signal 9)` or shell exit 137

Treat this as probable OOM unless proven otherwise. Report memory state and do
not retry the same configuration repeatedly.

### SIGFPE before evolution

Report it. Do not assume it is a physics instability. In the quick memory
experiment it appeared during initial grid construction after an unvalidated
`max_blocks` reduction.

### `Error: small value encountered, run crash`

This is the numerical failure mode seen with CT in the level-5 gate. Check
whether the par accidentally uses CT or another unvalidated solver setting.

### Unknown namelist option involving tracer mass flux

You added `mhd_tracer_massflux_fix` without patching AMRVAC. Remove it or use
a correctly patched AMRVAC build. For this handoff, use unpatched AMRVAC and
do not add that option.

### Compilation errors in `mod_usr.t`

Check the AMRVAC commit first. The validated source expects the pinned 3.3
commit and its `usr_special_bc` interface.

## 13. What to report back

When finished, report concisely:

1. exact AMRVAC commit from `git rev-parse HEAD`;
2. exact par files used and any local modifications;
3. MPI rank count;
4. VM resources from `nproc` and `free -h`;
5. build success/failure;
6. final physical time reached;
7. wall-clock runtime;
8. maximum observed RSS/memory pressure, if measured;
9. whether final `.dat`/`.vtu` files exist;
10. numerical diagnostics from `check_dat.py`, or why they could not be run;
11. paths to stdout logs, `.log` files, and output directories;
12. any crash signature verbatim.

Do not overwrite or delete failed-run logs: failure evidence is useful.

## 14. Bottom line

A successful local VM result means a genuine 3D MHD3A Linde run, not a 2.5D
run and not the unstable original CT configuration. Given memory constraints,
level 4 is the validated local target. Level 8 belongs on wice hugemem. Be
explicit about that distinction in any report to Hugo.
