#!/usr/bin/env python3
"""viz_series_dat.py — gif + montage from a series of AMRVAC .dat snapshots.

Fixed color scale across all frames (default nH 1e-2..1e2 cm^-3), time
labeled in units of the cloud crushing time.

Example:
  python3 viz_series_dat.py "output/MHD3A_test/MHD3A_test????.dat" \
      --width 4 --out vizout/MHD3A_test_nH
"""
import argparse
import glob
import os
import sys

import numpy as np
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from viz_dat import load, T_CC


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('pattern', help='quoted glob for the .dat snapshots')
    ap.add_argument('--axis', default='z')
    ap.add_argument('--width', type=float, default=None)
    ap.add_argument('--field', default='nH',
                    help='nH, vmag, or any raw field (rho, e, m1, trc1, ...)')
    ap.add_argument('--zlim', nargs=2, type=float, default=(1e-2, 1e2))
    ap.add_argument('--tcc', type=float, default=T_CC)
    ap.add_argument('--montage', type=int, default=5)
    ap.add_argument('--fps', type=float, default=2.0)
    ap.add_argument('--out', required=True)
    ap.add_argument('--kind', choices=('slice', 'proj'), default='slice')
    ap.add_argument('--keep-frames', action='store_true')
    args = ap.parse_args()

    import yt
    import imageio.v2 as imageio

    files = sorted(glob.glob(args.pattern))
    if not files:
        sys.exit('no files match: ' + args.pattern)
    print('rendering %d snapshots' % len(files))

    framedir = args.out + '_frames'
    os.makedirs(framedir, exist_ok=True)
    frames = []
    for f in files:
        tag = os.path.basename(f).replace('.dat', '')
        png = os.path.join(framedir, tag + '.png')
        ds = load(f)
        t_code = float(ds.current_time)
        kw = {}
        if args.width:
            kw['center'] = ds.domain_center
            kw['width'] = ((args.width, 'kpc'), (args.width, 'kpc'))
        field = ('gas', args.field) if args.field in ('nH', 'vmag') else ('amrvac', args.field)
        if args.kind == 'proj':
            p = yt.ProjectionPlot(ds, args.axis, field, weight_field=('amrvac', 'rho'), **kw)
        else:
            p = yt.SlicePlot(ds, args.axis, field, **kw)
        p.set_cmap(field, 'viridis')
        p.set_zlim(field, *args.zlim)
        if args.field == 'nH':
            p.set_colorbar_label(field, r'n$_{\rm H}$ (cm$^{-3}$)')
        p.annotate_text((0.05, 0.92), 't/tcc = %.2f' % (t_code / args.tcc),
                        coord_system='axis')
        p.save(png)
        frames.append(png)
        print('  %s (t/tcc=%.2f)' % (tag, t_code / args.tcc))

    # gif
    gifpath = args.out + '_series.gif'
    with imageio.get_writer(gifpath, mode='I', duration=1000.0 / args.fps, loop=0) as w:
        for png in frames:
            w.append_data(imageio.imread(png))
    print('wrote', gifpath)

    # montage: n evenly spaced frames
    n = min(args.montage, len(frames))
    idx = [int(round(i * (len(frames) - 1) / (n - 1))) for i in range(n)] if n > 1 else [0]
    fig, axes = plt.subplots(1, n, figsize=(3.2 * n, 3.6), constrained_layout=True)
    if n == 1:
        axes = [axes]
    for ax, i in zip(axes, idx):
        ax.imshow(imageio.imread(frames[i]))
        ax.set_axis_off()
    mont = args.out + '_montage.png'
    fig.savefig(mont, dpi=130)
    print('wrote', mont)

    if not args.keep_frames:
        import shutil
        shutil.rmtree(framedir)


if __name__ == '__main__':
    main()
