# SPDX-License-Identifier: GPL-3.0-or-later
"""Build and embed light and dark versions of the ribbon icons."""
from pathlib import Path
import subprocess
from export_icons import legacy_ico, rasterize

directory = Path(__file__).resolve().parent
resources = []
for svg in sorted((directory / 'toolbar').glob('*.svg')):
    for theme, color in [('dark', b'#eeeeee'), ('light', b'#202020')]:
        target = svg.with_name(f'{svg.stem}-{theme}.ico')
        target.write_bytes(legacy_ico(rasterize(svg, color), (16, 24, 32)))
        resources.append(str(target))
subprocess.run(['lazres', str(directory.parent / 'src/toolbaricons.lrs'), *sorted(resources)], check=True)
