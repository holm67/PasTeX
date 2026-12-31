#!/usr/bin/env python3
"""Rebuild the native preview resources from an installed TeX distribution."""
# SPDX-License-Identifier: GPL-3.0-or-later
import gzip
import hashlib
import io
from functools import cache
from pathlib import Path
import re
import struct
import subprocess
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]


@cache
def locate(name):
    path = subprocess.check_output(['kpsewhich', name], text=True).strip()
    if not path:
        raise FileNotFoundError(name)
    return Path(path)


def resource(name, data):
    identifier = name.encode('utf-16le') + b'\0\0'
    header = b'\xff\xff\x0a\0' + identifier
    header += bytes(-len(header) % 4)
    header += struct.pack('<IHHII', 0, 0x30, 0, 0, 0)
    return struct.pack('<II', len(data), len(header) + 8) + header + data + bytes(-len(data) % 4)


def math_unicode(names):
    """Match the bundled TeX declarations to Unicode math font characters."""
    from fontTools import agl

    table = locate('unicode-math-table.tex').read_text()
    symbols = {name: chr(int(code, 16)) for code, name in
               re.findall(r'\\UnicodeMathSymbol\{"(\w+)\}\{\\([A-Za-z]+)\s*\}', table)}
    # Traditional names for variants and symbols with different Unicode names.
    symbols.update(
        Arrowvert='‖', arrowvert='|', backepsilon='϶', bigcirc='◯', blacklozenge='⧫',
        blacksquare='■', bullet='∙', centerdot='·', circ='∘', circlearrowleft='↺',
        circlearrowright='↻', circledS='Ⓢ', colon=':', diamond='⋄', digamma='ϝ',
        doteqdot='≑', emptyset='∅', eth='ð', ge='≥', gets='←', gvertneqq='≩',
        intop='∫', land='∧', ldotp='.', le='≤', lnot='¬', lor='∨', lozenge='◊',
        lvertneqq='≨', ngeqq='≱', ngeqslant='≱', nleqq='≰', nleqslant='≰',
        npreceq='⋠', nshortmid='∤', nshortparallel='∦', nsubseteqq='⊈', nsucceq='⋡',
        nsupseteqq='⊉', ntriangleleft='⋪', ntriangleright='⋫', ointop='∮', owns='∋',
        shortmid='∣', shortparallel='∥', smallfrown='⌢', smallint='∫', smallsetminus='∖',
        smallsmile='⌣', square='□', thickapprox='≈', thicksim='∼', to='→', triangle='△',
        varbigtriangledown='▽', varbigtriangleup='△', varpropto='∝', varsubsetneq='⊊',
        varsubsetneqq='⫋', varsupsetneq='⊋', varsupsetneqq='⫌',
        lhd='⊲', rhd='⊳', unlhd='⊴', unrhd='⊵')
    for name in ('hookleftarrow', 'hookrightarrow', 'longmapsto', 'longrightarrow', 'longleftarrow',
                 'longleftrightarrow', 'Longrightarrow', 'Longleftarrow', 'Longleftrightarrow'):
        names[name] = name
    names.update(implies='Longrightarrow', impliedby='Longleftarrow', iff='Longleftrightarrow')
    rows = []
    for name, target in sorted(names.items()):
        key = 'mit' + target[3:] if re.fullmatch(r'var[A-Z][a-z]+', target) else 'mup' + target
        glyph = symbols.get(target, symbols.get(key))
        if glyph:
            rows.append(f'{name}\t{glyph}\n')
    for slot, name in re.findall(r'^C (\d+)\s*;.*? N (\S+)\s*;', locate('pzdr.afm').read_text(), re.M):
        glyph = agl.toUnicode(name, isZapfDingbats=True)
        if len(glyph) == 1:
            rows.append(f'ding/{slot}\t{glyph}\n')
    return ''.join(rows).encode()


def symbol_opentype(path, group, family, notice, metrics=None):
    """Encode Type 1 slots or composed glyphs for OpenType-only widgets."""
    from fontTools.fontBuilder import FontBuilder
    from fontTools.pens.boundsPen import BoundsPen
    from fontTools.pens.recordingPen import RecordingPen
    from fontTools.pens.t2CharStringPen import T2CharStringPen
    from fontTools.pens.teePen import TeePen
    from fontTools.pens.transformPen import TransformPen
    from fontTools.t1Lib import T1Font

    face = T1Font(str(path))
    encoding, glyphs = face['Encoding'], face.getGlyphSet()
    outlines = {'.notdef': T2CharStringPen(500, None).getCharString()}
    advances = {'.notdef': (500, 0)}
    cmap, rows = {}, []
    entries = (row.split('\t')[:6] for row in metrics.decode().splitlines()) if metrics else (
        (slot, path.stem, slot, '', '', '') for slot in range(128))
    for name, font, slot, _, plan, _ in entries:
        advance, *parts = plan.split(';')
        if font:
            parts = [f'{font}:{slot}:0:0']
        if not parts or any(not part.startswith(path.stem + ':') for part in parts):
            continue
        code = 0xE000 + len(cmap)
        glyph = f'uni{code:04X}'
        drawing = RecordingPen()
        for part in parts:
            _, slot, x, y = part.split(':')
            outline = glyphs[encoding[int(slot)]]
            outline.draw(TransformPen(drawing, (1, 0, 0, 1, 1000 * float(x), 1000 * float(y))))
        width = round(1000 * float(advance)) if advance else outline.width
        bounds, pen = BoundsPen(None), T2CharStringPen(width, None)
        drawing.replay(TeePen(pen, bounds))
        outlines[glyph] = pen.getCharString()
        advances[glyph] = width, round(bounds.bounds[0]) if bounds.bounds else 0
        cmap[code] = glyph
        rows.append(f'{group}/{name}\t{chr(code)}\n')

    ps_name = family.replace(' ', '') + '-Regular'
    builder = FontBuilder(1000, isTTF=False)
    builder.font.recalcTimestamp = False
    builder.font['head'].created = builder.font['head'].modified = 3818534400
    builder.setupGlyphOrder(list(outlines))
    builder.setupCharacterMap(cmap)
    builder.setupCFF(ps_name, dict(FullName=family, FamilyName=family), outlines, {})
    builder.setupHorizontalMetrics(advances)
    builder.setupHorizontalHeader(ascent=850, descent=-250)
    builder.setupNameTable(dict(familyName=family, styleName='Regular', psName=ps_name,
                                fullName=family, copyright=notice))
    builder.setupOS2(sTypoAscender=850, sTypoDescender=-250, usWinAscent=850, usWinDescent=250)
    builder.setupPost()
    builder.setupMaxp()
    output = io.BytesIO()
    builder.save(output)
    return output.getvalue(), ''.join(rows).encode()


def font_declarations(measured):
    modern = ('lmr', 'lmss', 'lmtt')
    pattern = re.compile(r'\\DeclareFontShape' + r'\s*\{([^{}]*)\}' * 4 + r'\s*\{((?:[^{}]|\{[^{}]*\})*)\}')
    latin = ('cmr', 'cmss', 'cmtt') + modern
    symbols = ('cmr', 'cmtt', 'cmsy', 'lmr', 'lmsy')
    for encoding, families in (('OT1', latin), ('T1', latin), ('TU', modern), ('OMS', symbols)):
        for family in families:
            text = re.sub(r'%[^\n]*', '', locate((encoding + family).lower() + '.fd').read_text())
            if family == 'lmtt':
                # The standard typewriter face is in the second branch of the lighttt option.
                text = re.sub(r'\\ifx\\lmtt@use@light@as@normal\\@empty.*?\\else(.*?)\\fi\b', r'\1', text, flags=re.S)
            for enc, fam, series, shape, definition in pattern.findall(text):
                if enc != '#1':
                    yield '/'.join((enc, fam, series, shape)) + '\t' + re.sub(r'\s+', ' ', definition).strip()
                    continue
                # EC declarations share a template for optical sizes and fixed substitute faces.
                template = re.sub(r'\s+', '', definition)
                for series, shape, stem in re.findall(r'\\EC@\w*family\{T1\}\{\w+\}\{(\w+)\}\{(\w+)\}\{(\w+)\}', text):
                    yield '/'.join((encoding, family, series, shape)) + '\t' + template.replace('#5', stem)
                    measured.update(stem + size for size in re.findall(r'#5(\d{4})', template))
                    for sizes in re.findall(r'((?:<[\d.]+>)+)genb\*#5', template):
                        measured.update(f'{stem}{round(float(size) * 100):04d}' for size in re.findall(r'<([\d.]+)>', sizes))


def tex_data(name):
    return re.sub(r'%[^\n]*\n', '', locate(name).read_text(encoding='latin-1'))


def unit_tables():
    """Resolve siunitx declarations and abbreviations to plain symbols."""
    code = tex_data('siunitx.sty')
    units = dict(re.findall(r'^\\siunitx_declare_unit:Nnn?\s+\\(\w+)\s*\{([\\a-zA-Z\s]+)\}',
                            code, re.M))
    units.update(degree='°', degreeCelsius='°C', percent='%', arcminute='′', arcsecond='″',
                 ohm='Ω', atomicmassunit='u', bar='bar', barn='b')
    prefixes = dict(re.findall(r'^\\siunitx_declare_prefix:Nnn?\s+\\(\w+)\s*(?:\{\s*-?\d+\s*\}\s*)?\{\s*([a-zA-Z]+)\s*\}',
                               code, re.M))
    prefixes['micro'] = 'µ'

    def symbol(name, path=()):
        if name in prefixes:
            return prefixes[name]
        if name in path:
            raise ValueError('Recursive unit ' + name)
        value = units[name].strip()
        return re.sub(r'\\(\w+)\s*', lambda m: symbol(m[1], (*path, name)), value)

    if not {'metre', 'kilogram', 'Hz', 'kWh', 'eV', 'mm'} <= units.keys() or 'milli' not in prefixes:
        raise ValueError('Incomplete siunitx unit definitions')
    for group, names in [('units', units), ('prefixes', prefixes)]:
        yield group + '.txt', ''.join(f'{key}={symbol(key)}\n' for key in sorted(names)).encode()


def color_tables():
    """Retain the original numeric color spaces for xcolor mixtures."""
    for family in ('xcolor', 'dvips', 'svg', 'x11'):
        code = tex_data('xcolor.sty' if family == 'xcolor' else family + 'nam.def')
        if family == 'dvips':
            rows = re.findall(r'\\DefineNamedColor\{named\}\{(\w+)\}\s*\{(\w+)\}\{([\d.,]+)\}', code)
        else:
            rows = []
            for model, data in re.findall(r'\\(?:prepare|define)colorset\{([\w/]+)\}\{\}\{\}\s*\{([^{}]+)\}', code):
                for entry in data.split(';'):
                    name, _, values = entry.strip().partition(',')
                    if name and values:
                        rows.append((name, model.split('/')[0], values.split('/')[0]))
        if not rows or any(not re.fullmatch(r'[\d.,]+', row[2]) for row in rows):
            raise ValueError(f'Invalid {family} color table')
        yield f'colors/{family}.tsv', ''.join('\t'.join(row) + '\n' for row in rows).encode()

    maps = []
    for name in ('pgfplots.code.tex', 'tikzlibrarypgfplots.colormaps.code.tex'):
        for key, value in re.findall(r'colormap\s*=\s*\{([\w -]+)\}\s*\{([^{}]+)\}', tex_data(name)):
            value = ' '.join(value.split())
            if re.fullmatch(r'[\w .;=,()\[\]-]+', value):
                maps.append(f'{key}={value}\n')
    yield 'colors/plots.txt', ''.join(maps).encode()


def main():
    files = dict(color_tables())
    files.update(unit_tables())
    files['hyphen.tex'] = locate('hyphen.tex').read_bytes()
    families = ('cmr cmmi cmsy cmbx cmbxti cmbxsl cmb cmu cmsltt cmvtt cmti cmsl cmtt cmss '
                'cmssi cmssbx cmcsc cmbsy lmsy lmbsy cmmib cmex msam msbm eufm rsfs stmary').split()
    names = [f'{family}{size}.{ext}' for family in families
             for size in (5, 6, 7, 8, 9, 10, 12) for ext in ('tfm', 'pfb')]
    # Each family ships a different subset of the optical sizes.
    paths = subprocess.run(['kpsewhich', *names], text=True, stdout=subprocess.PIPE).stdout
    for path in map(Path, paths.splitlines()):
        if path.name in names:
            files[path.name] = path.read_bytes()
    for family in families:
        if family + '10.tfm' not in files:
            raise FileNotFoundError(family + '10.tfm')
    for name in ('wasy10.tfm', 'wasy10.pfb'):
        files[name] = locate(name).read_bytes()
    with tempfile.TemporaryDirectory() as folder:
        def build(name):
            tool = Path(folder) / name
            subprocess.run(['fpc', '-dBuildNativeFonts', '-Fu./src', '-FU' + folder, '-o' + str(tool),
                            f'scripts/{name}.lpr'], cwd=ROOT, check=True)
            return tool

        metrics = build('symbol_metrics')
        files['font-features.tsv'] = subprocess.check_output(
            [metrics, locate('fontspec-xetex.sty')], cwd=ROOT).replace(b'\r\n', b'\n')
        for package in ('wasysym', 'stmaryrd'):
            files[package + '.tsv'] = subprocess.check_output([metrics, package], cwd=ROOT).replace(b'\r\n', b'\n')
        # Index option names, defaults and dependencies from the distribution.
        tex = locate('tikz.sty').parents[3]
        roots = ('generic/pgf', 'latex/pgf', 'generic/pgfplots', 'latex/pgfplots',
                 'generic/circuitikz', 'latex/circuitikz', 'generic/tikz-cd', 'latex/tikz-cd',
                 'latex/beamer', 'latex/xcolor', 'latex/colortbl', 'latex/graphics')
        names = re.compile(r'(?:(?:pgf|tikz|beamerbase)[\w.-]*|beamer|ctikzstyle[\w.-]*|'
                           r'circuitikz|xcolor[\d.-]*|color|colortbl)\.(tex|sty|cls|def)')
        paths = [str(p) for root in roots for p in sorted((tex / root).rglob('*'))
                 if names.fullmatch(p.name) and 'manual' not in p.name and p.is_file()]
        keys = Path(folder) / 'keys'
        keys.mkdir()
        subprocess.run([build('diagram_keys')], cwd=keys, input='\n'.join(paths) + '\n', text=True, check=True)
        for entry in keys.iterdir():
            files['keys/' + entry.name] = entry.read_bytes().replace(b'\r\n', b'\n')
        for entry in ('tikz.code.tex', 'pgfplots.code.tex', 'tikzlibrarydatavisualization.code.tex',
                      'pgflibraryshapes.geometric.code.tex', 'pgfcircbipoles.tex', 'tikzlibrarycd.code.tex'):
            if 'keys/' + entry not in files:
                raise FileNotFoundError(entry)
    lm = locate('lmroman10-regular.otf').parent
    for path in sorted(lm.glob('*.otf')):
        files[path.name] = path.read_bytes()
    math_font = locate('latinmodern-math.otf')
    files[math_font.name] = math_font.read_bytes()
    math_docs = math_font.parents[4] / 'doc/fonts/lm-math'
    # Font positions and NFSS size selections are data, not an embedded TeX engine.
    families = dict(operators='cmr', letters='cmmi', symbols='cmsy', largesymbols='cmex', AMSa='msam', AMSb='msbm')
    def slot(value):
        return int(value[1:], 16) if value.startswith('"') else ord(value[1]) if value.startswith('`') else int(value)
    symbol_names = {}
    for name in ('fontmath.ltx', 'amsfonts.sty', 'amssymb.sty', 'amsmath.sty'):
        text = re.sub(r'(?<!\\)%[^\n]*', '', locate(name).read_text())
        lines = []
        declarations = {}
        for match in re.finditer(r'\\(?:ams@)?DeclareMath(?:Symbol|Delimiter)\s*(?:\{([^{}]+)\}|(\\[a-zA-Z]+|\\.))\s*\{([^{}]+)\}\s*\{([^{}]+)\}\s*\{([^{}]+)\}', text):
            command, token, kind, family, code = match.groups()
            if family in families:
                command = command or token
                lines.append('\t'.join(('S', command, families[family], str(slot(code)), kind)))
                declarations[command] = match.start()
                if command.startswith('\\'):
                    symbol_names[command[1:]] = command[1:]
        for match in re.finditer(r'\\DeclareMathDelimiter\s*\{([^{}]+)\}\s*\{[^{}]+\}\s*\{([^{}]+)\}\s*\{([^{}]+)\}\s*\{([^{}]+)\}\s*\{([^{}]+)\}', text):
            command, small, small_code, large, large_code = match.groups()
            if small in families and large in families:
                lines.append('\t'.join(('D', command, families[small], str(slot(small_code)), families[large], str(slot(large_code)))))
        for match in re.finditer(r'\\(?:let\s*|DeclareRobustCommand\s*\{)(\\[a-zA-Z]+)\}?\s*=?\s*(\\[a-zA-Z]+)', text):
            alias, target = match.groups()
            # amssymb resets several names to \square before declaring their final slots.
            if declarations.get(alias, -1) < match.start() and target[1:] in symbol_names:
                lines.append('\t'.join(('L', alias, target)))
                symbol_names[alias[1:]] = symbol_names[target[1:]]
        files[name + '.symbols'] = ('\n'.join(lines) + '\n').encode()
    files['pastex-symbols.otf'], wasy = symbol_opentype(
        locate('wasy10.pfb'), 'wasy', 'PasTeX Symbols', 'Public-domain WASY outlines', files['wasysym.tsv'])
    files['pastex-supplement.otf'], stmary = symbol_opentype(
        locate('stmary10.pfb'), 'stmary', 'PasTeX Supplement',
        "St Mary's Road symbols by Jeremy Gibbons and Alan Jeffrey. PasTeX OpenType adaptation, LPPL.")
    files['math-unicode.tsv'] = math_unicode(symbol_names) + wasy + stmary
    measured = set()
    shapes = font_declarations(measured)
    declarations = '\n'.join(shapes) + '\n'
    files['font-shapes.tsv'] = declarations.encode()
    # NFSS also names optical sizes and faces outside the generated families.
    for stem in set(re.findall(r'\bcm[a-z]+\d+', declarations)):
        for extension in ('tfm', 'pfb'):
            name = f'{stem}.{extension}'
            if name not in files:
                files[name] = locate(name).read_bytes()
    metrics = locate('rm-lmr10.tfm').parent
    for stem in set(re.findall(r'\b(?:rm|ec)-lm\w+', declarations)):
        path = metrics / (stem + '.tfm')
        files[path.name] = path.read_bytes()
    with tempfile.TemporaryDirectory() as folder:
        subprocess.run(['texlua', str(ROOT / 'scripts/font_measurements.lua')], cwd=folder,
                       input='\n'.join(sorted(measured)) + '\n', text=True, check=True)
        for path in Path(folder).glob('*.ptm'):
            files[path.name] = path.read_bytes()
    from fontTools.agl import toUnicode
    vector = re.sub(r'%[^\n]*', '', locate('lm-ec.enc').read_text()).split('[', 1)[1]
    names = re.findall(r'/([.\w]+)', vector.split(']', 1)[0])
    if len(names) != 256:
        raise ValueError('Invalid Latin Modern EC encoding')
    special = {'cwm': '\ueb10', 'perthousandzero': '\ueb4d', 'Germandbls': '\u1e9e', 'dotlessj': '\u0237'}
    files['t1-unicode.txt'] = ''.join(str(ord(special.get(name) or toUnicode(name))) + '\n' for name in names).encode()
    kernel = locate('latex.ltx').read_text()
    rules = {}
    for axis, left, right, first, second in re.findall(
            r'\\DeclareFont(Shape|Series)ChangeRule\s*\{([^{}]*)\}\s*\{([^{}]*)\}\s*\{([^{}]*)\}\s*\{([^{}]*)\}', kernel):
        rules['/'.join((axis, left, right))] = first + '|' + second
    files['font-rules.tsv'] = ''.join(key + '\t' + value + '\n' for key, value in sorted(rules.items())).encode()
    sizes = dict(re.findall(r'\\def(\\(?:@[xiv]+pt|default(?:script){1,2}ratio))\{([\d.]+)\}', kernel))
    math = locate('fontmath.ltx').read_text()
    for key, text, script, subscript in re.findall(
            r'^\s*\\DeclareMathSizes\{([^{}]+)\}\{([^{}]+)\}\{([^{}]+)\}\{([^{}]+)\}', math, re.M):
        sizes['math/' + sizes.get(key, key)] = '/'.join(sizes.get(x, x) for x in (text, script, subscript))
    files['font-sizes.tsv'] = ''.join(key + '\t' + value + '\n' for key, value in sorted(sizes.items())).encode()
    notices = {
        'AMS-OFL.txt': locate('cmr10.pfb').parents[5] / 'doc/fonts/amsfonts/OFL.txt.gz',
        'AMS-README.txt': locate('cmr10.pfb').parents[5] / 'doc/fonts/amsfonts/README.gz',
        'GUST-FONT-LICENSE.txt': lm.parents[3] / 'doc/fonts/lm/GUST-FONT-LICENSE.TXT',
        'LM-README.txt': lm.parents[3] / 'doc/fonts/lm/README-Latin-Modern.TXT',
        'LM-MANIFEST.txt': lm.parents[3] / 'doc/fonts/lm/MANIFEST-Latin-Modern.TXT',
        'LM-MATH-LICENSE.txt': math_docs / 'GUST-FONT-LICENSE.txt',
        'LM-MATH-README.txt': math_docs / 'README-Latin-Modern-Math.txt',
        'LM-MATH-MANIFEST.txt': math_docs / 'MANIFEST-Latin-Modern-Math.txt',
        'RSFS-README.txt': locate('fontmath.ltx').parents[3] / 'doc/fonts/rsfs/README',
        'RSFS-TYPE1.txt': locate('fontmath.ltx').parents[3] / 'doc/fonts/rsfs/README.type1',
        'LPPL.txt': locate('fontmath.ltx').parents[3] / 'doc/latex/base/lppl.txt.gz',
    }
    for name, path in notices.items():
        files['licenses/' + name] = gzip.decompress(path.read_bytes()) if path.suffix == '.gz' else path.read_bytes()
    files['licenses/NOTICE.txt'] = (
        b'Computer Modern/AMS (SIL OFL), Latin Modern and Latin Modern Math (GUST Font License), RSFS and WASY retain their respective licenses.\n'
        b'WASY metrics and Type 1 outlines by Roland Waldi, Taco Hoekwater and Michael Sharpe are in the public domain.\n'
        b"St Mary's Road symbols by Jeremy Gibbons and Alan Jeffrey, Type 1 conversion by Taco Hoekwater.\n"
        b"Original fonts and metrics distributed under the LPPL. Sources at https://ctan.org/pkg/stmaryrd\n"
        b"PasTeX Supplement is an independently maintained OpenType re-encoding of stmary10 under the LPPL.\n"
        b'Font metadata is derived from LaTeX, AMS, unicode-math, stmaryrd and wasysym declarations.\n'
        b'T1 spacing uses measurements of the European Computer Modern fonts.\n')
    archive = io.BytesIO()
    with zipfile.ZipFile(archive, 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as output:
        for name, data in sorted(files.items()):
            entry = zipfile.ZipInfo(name, (2025, 1, 1, 0, 0, 0))
            entry.compress_type = zipfile.ZIP_DEFLATED
            output.writestr(entry, data)
    data = archive.getvalue()
    identity = hashlib.sha256(data).hexdigest()[:16]
    target = ROOT / 'resources/native-fonts.res'
    target.parent.mkdir(exist_ok=True)
    notices = '\n\n'.join(name + '\n' + data.decode(errors='replace')
                          for name, data in sorted(files.items()) if name.startswith('licenses/'))
    (target.parent / 'FONT-LICENSES.txt').write_text(re.sub(r'[ \t]+$', '', notices, flags=re.M))
    target.write_bytes(bytes.fromhex('0000000020000000ffff0000ffff000000000000000000000000000000000000') +
                       resource('NATIVEFONTS', data))
    # FPC tracks include dependencies but may reuse an old resource beside a cached unit.
    (ROOT / 'src/nativefontid.inc').write_text(f"const NativeFontID='{identity}';\n")
    print(f'{target.relative_to(ROOT)}: {len(files)} files, {len(data):,} compressed bytes')


if __name__ == '__main__':
    main()
