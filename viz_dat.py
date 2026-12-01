#!/usr/bin/env python3
"""viz_dat.py — visualize AMRVAC .dat snapshots natively with yt.

Unlike viz_yt.py (which probes the coarsened .vtu outputs), this uses yt's
built-in AMRVAC frontend: full AMR resolution, exact physical units.

Examples:
  python3 viz_dat.py output/MHD3A_test/MHD3A_test0002.dat --out vizout/test
  python3 viz_dat.py output/MHD3A_test/MHD3A_test0002.dat --field nH --width 4
"""
import argparse
import numpy as np
import matplotlib
matplotlib.use('Agg')

UNITS = dict(length_unit=(3.086e21, 'cm'),
             temperature_unit=(1e6, 'K'),
             numberdensity_unit=(10, 'cm**-3'))

# cloud-crushing setup constants (code units): t_cc = sqrt(chi)*r_cl/v_w
T_CC = 2.9


def load(fname):
    import yt
    ds = yt.load(fname, units_override=UNITS, unit_system='cgs')

    def _nH(field, data):
        return data.ds.arr(data['amrvac', 'rho'].d * 10.0, 'cm**-3')

    def _vv_mag(field, data):
        v2 = sum((data['amrvac', 'm%d' % d].d / data['amrvac', 'rho'].d)**2
                 for d in range(1, 4) if ('amrvac', 'm%d' % d) in data.ds.field_list)
        return data.ds.arr(np.sqrt(v2) * float(data.ds.velocity_unit.in_units('km/s')), 'km/s')

    ds.add_field(('gas', 'nH'), function=_nH, sampling_type='local',
                 units='cm**-3', force_override=True)
    try:
        ds.add_field(('gas', 'vmag'), function=_vv_mag, sampling_type='local',
                     units='km/s', force_override=True)
    except Exception:
        pass
    return ds


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('dat', help='AMRVAC .dat snapshot')
    ap.add_argument('--field', default='nH',
                    help='nH, rho, vmag, or any raw field (b1, e, m1, trc1, ...)')
    ap.add_argument('--axis', default='z', help='line of sight: x, y or z (2D data: use z)')
    ap.add_argument('--width', type=float, default=None,
                    help='zoom window width in kpc, centered on domain center')
    ap.add_argument('--zlim', nargs=2, type=float, default=None,
                    help='fixed color scale limits (e.g. --zlim 1e-3 1e2)')
    ap.add_argument('--tcc', type=float, default=T_CC,
                    help='cloud crushing time in code units (for the time label)')
    ap.add_argument('--out', default=None, help='output prefix')
    args = ap.parse_args()

    import yt
    import matplotlib.pyplot as plt

    ds = load(args.dat)
    t_code = float(ds.current_time)
    label = 't/tcc = %.2f' % (t_code / args.tcc)

    fld = args.field
    field = ('gas', fld) if fld in ('nH', 'vmag') else ('amrvac', fld)
    out = args.out or args.dat.rsplit('/', 1)[-1].replace('.dat', '')

    kw = {}
    if args.width:
        c = ds.domain_center
        kw['center'] = c
        kw['width'] = ((args.width, 'kpc'), (args.width, 'kpc'))

    for kind, cls in (('slice', yt.SlicePlot), ('proj', yt.ProjectionPlot)):
        try:
            if kind == 'proj':
                p = cls(ds, args.axis, field, weight_field=('amrvac', 'rho'), **kw)
            else:
                p = cls(ds, args.axis, field, **kw)
            p.set_cmap(field, 'viridis')
            p.set_log(field, True)
            if args.zlim:
                p.set_zlim(field, *args.zlim)
            if fld == 'nH':
                p.set_colorbar_label(field, r'n$_{\rm H}$ (cm$^{-3}$)')
            p.annotate_text((0.05, 0.92), label, coord_system='axis')
            fname = '%s_%s_%s_%s.png' % (out, kind, fld, args.axis)
            p.save(fname)
            print('wrote', fname)
        except Exception as exc:
            print('FAILED %s: %s' % (kind, exc))


if __name__ == '__main__':
    main()
