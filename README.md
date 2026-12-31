# PasTeX

PasTeX is a visual LaTeX editor for Linux and Windows. Edit text and equations
in place, preview the document in continuous or paged view, and navigate
between source and compiled PDF with SyncTeX.

Release candidate 0.10.0-rc.5.

## Build and run

Build with Free Pascal and Lazarus including LCL and SynEdit. Native preview
runs independently with bundled text and math fonts. A TeX distribution
enables compilation and export. Poppler enables PDF display.

| Platform | Build | Run |
| --- | --- | --- |
| Linux | `./build.sh default qt6` | `./bin/default/pastex examples/math.tex` |
| Windows | `.\build-windows.ps1` | `.\bin\default\pastex.exe examples\math.tex` |

Linux supports Qt6, Qt5, GTK2, and GTK3. Qt builds require the matching
QtPas library. Windows uses Win32.

## Getting started

Open a `.tex` file with **Ctrl+O** and click text or a formula to edit it.
Choose **Source** for the paragraph’s LaTeX or press **Ctrl+Shift+U** for
the full document. **Ctrl+S** saves and **Escape** returns to preview.

- [User’s guide and reference](docs/user-guide.tex)
- [Examples](examples/)
- [Developer reference](docs/developer-guide.tex)

Licensed under the [GNU General Public License, version 3 or later](LICENSE).
Bundled fonts retain their [original licenses](resources/FONT-LICENSES.txt).
