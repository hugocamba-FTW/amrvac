#!/usr/bin/env python3
"""check_dat.py — numerical-health probe for an AMRVAC coldclouds snapshot.

Reports extrema relevant to the CT/Linde solver comparison: density and
pressure floors, velocity and Alfven-speed amplification, magnetic-field
strength, and tracer mass fraction. Uses conservative .dat fields directly.

Example:
  python3 check_dat.py output/MHD3A_l5t3_ct/MHD3A_l5t3_ct0014.dat
"""
import argparse
import numpy as np

UNITS = dict(length_unit=(3.086e21, 'cm'),
             temperature_unit=(1e6, 'K'),
             numberdensity_unit=(10, 'cm**-3'))
CM_PER_CODE_LENGTH = 3.086e21


def field_data(ad, name):
    return ad['amrvac', name].d


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('dat')
    ap.add_argument('--nworst', type=int, default=5,
                    help='print this many worst-signal-speed cells')
    args = ap.parse_args()

    import yt
    ds = yt.load(args.dat, units_override=UNITS, unit_system='cgs')
    ad = ds.all_data()

    rho = field_data(ad, 'rho')
    e = field_data(ad, 'e')
    m = []
    b = []
    for d in (1, 2, 3):
        m.append(field_data(ad, 'm%d' % d) if ('amrvac', 'm%d' % d) in ds.field_list else 0.0)
        b.append(field_data(ad, 'b%d' % d) if ('amrvac', 'b%d' % d) in ds.field_list else 0.0)
    m1, m2, m3 = m
    b1, b2, b3 = b

    mom2 = m1**2 + m2**2 + m3**2
    bmag2 = b1**2 + b2**2 + b3**2
    vmag = np.sqrt(mom2) / rho
    bmag = np.sqrt(bmag2)
    vA = np.sqrt(bmag2 / rho)
    csig = vmag + vA
    pressure = (2.0/3.0) * (e - 0.5*mom2/rho - 0.5*bmag2)

    out = []
    out.append('file    = %s' % args.dat)
    out.append('time    = %.6f code units (%.3f t_cc)' % (float(ds.current_time), float(ds.current_time)/2.9))
    out.append('rho min = %.3e (wind=0.01, floor=5e-5)' % rho.min())
    out.append('p min   = %.3e (equilibrium=1, floor=1e-8)' % pressure.min())
    out.append('|v| max = %.3e (wind=1.72)' % vmag.max())
    out.append('|B| max = %.3e (initial MHD3A=0.015)' % bmag.max())
    out.append('vA max  = %.3e' % vA.max())
    out.append('sig max = %.3e (|v|+vA)' % csig.max())

    if ('amrvac', 'trc1') in ds.field_list:
        trc = field_data(ad, 'trc1')
        tracer_frac = trc / rho
        out.append('trc min/max = %.3e / %.3e (density-weighted cloud tracer)' %
                   (trc.min(), trc.max()))
        out.append('trc/rho min/max = %.3e / %.3e (physical range 0..1)' %
                   (tracer_frac.min(), tracer_frac.max()))
    else:
        tracer_frac = np.zeros_like(rho)

    out.append('cells rho<1e-3: %d of %d' % (np.sum(rho < 1e-3), rho.size))
    out.append('cells p  <1e-6: %d of %d' % (np.sum(pressure < 1e-6), pressure.size))

    coords = []
    coord_fields = set(ds.field_list) | set(ds.derived_field_list)
    for axis in ('x', 'y', 'z'):
        if ('amrvac', axis) in coord_fields:
            coords.append(field_data(ad, axis) / CM_PER_CODE_LENGTH)
        else:
            coords.append(np.zeros_like(rho))
    x, y, z = coords

    worst = np.argsort(csig)[-args.nworst:][::-1]
    out.append('worst signal-speed cells: x,y,z in code units; rho, |B|, trc/rho')
    for i in worst:
        out.append('  x=%.2f y=%.2f z=%.2f rho=%.2e B=%.2e trc/rho=%.2e sig=%.2e' %
                   (x[i], y[i], z[i], rho[i], bmag[i], tracer_frac[i], csig[i]))

    print('\n'.join(out))


if __name__ == '__main__':
    main()
