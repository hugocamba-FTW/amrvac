# Running the simulations

## One run

```bash
cd <dir with makefile + mod_usr.t + pars>
export AMRVAC_DIR=<path to amrvac>
make                          # builds ./amrvac
mkdir -p output/<RUN>         # AMRVAC does not create output dirs
mpirun -np N ./amrvac -i <RUN>.par
```

Output lands in `output/<RUN>/` (`base_filename` in `&filelist`): `*.dat`
restart files, `*.vtu` snapshots (autoconvert on), `<RUN>.log` per-snapshot
statistics, and stdout you should tee/redirect yourself.

`N` = MPI ranks. Rule of thumb: one rank per physical core; level-8
production runs want at least 8–16 ranks.

## A series of runs

`run_series.sh` at the repo root runs a list of pars **sequentially**:
for each, it creates the output directory from `base_filename`, launches
`mpirun`, and appends `START / OK / FAILED` lines to `run_series.log`.

```bash
# all pars of the suite, one after the other
./run_series.sh -n 8 MHD{1,3,5}{N,A}{,'i','a'}.par

# or from a manifest file (one par path per line, '#' comments ok)
printf '%s\n' MHD{1,3,5}*.par > suite.txt
./run_series.sh -n 8 -l suite.txt
```

It needs `./amrvac` (or `-e /path/to/amrvac`), creates `output/<RUN>` per
par itself, and writes `<RUN>.out` with each run's stdout.

- Failures do **not** stop the series — check `run_series.log` after.
- Re-running a completed par overwrites its `output/` snapshots; delete or
  rename the dir if you want to keep the old one.
- Stop mid-series with Ctrl-C; kills the current mpirun, skip the rest by
  commenting them out of the manifest.

## 3D solver-method gate

Before committing level-8 production core-hours on the VSC, run the controlled
MHD3A comparisons `MHD3A_l5t3_ct.par` vs `MHD3A_l5t3_linde.par` and, if needed,
the level-6 pair. They are identical except for divergence control. The 2.5D
audit showed CT/uct_contact and CT/uct_hll failing through magnetic-field
runaway, while Linde completed `1 t_cc`; that evidence motivates the test but
does not by itself prove CT fails in true 3D. See `../../vsc/VSC_GUIDE.md` for
submission commands and the `check_dat.py` numerical-health probe.

The original production pars remain CT because that is closer to the paper's
method, but the level-5 3D gate on wice has now provided controlled evidence
against using CT unchanged in this setup: CT crashed at `t=1.63` through
small-value/timestep collapse, while the otherwise identical Linde run
completed `t=2.9`. Use the validated `_l8t4cc_linde.par` production copies for
resolution-8 `4 t_cc` work unless a newer controlled gate overturns that
result.

## Monitoring

```bash
tail -f output/<RUN>/<RUN>.log        # per-snapshot means of all vars
tail -f <RUN>.out                      # timestep lines: # steps dt_wall dt
```

`time` in the log is code units (unit_time ≈ 8.397 Myr); t=3.0 ≈ 25 Myr.

## Restarting / extending

`it` and `t` in `.dat` snapshots support restarts. For interrupted production
runs, keep the same par file and pass `-resume`; AMRVAC then finds the latest
snapshot under that par file's `base_filename` prefix. To restart from one
explicit snapshot instead, pass `-if <snapshot.dat>`. Do not change
`base_filename` between restart segments.

## Debugging

1. `ERROR for processor` line in stdout = real cause; MPI_ABORT lines are
   cleanup noise.
2. `Can't write to output directory` → `mkdir -p` the dir part of
   `base_filename`.
3. Crash mid-run → last good snapshot in `output/<RUN>/`; check `.log`
   for which variable blew up.
