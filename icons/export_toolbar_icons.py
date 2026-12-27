# SPDX-License-Identifier: GPL-3.0-or-later
"""Refresh the button glyphs shown by the Lazarus form designer."""
from io import BytesIO
from pathlib import Path
import re
import struct

from PIL import Image
from export_icons import rasterize


def main():
    directory = Path(__file__).resolve().parent
    form = directory.parent / 'src/mainform.lfm'
    # Bind existing designer glyphs to their SVG masters by component name.
    pattern = re.compile(
        r'(object (?:Quick|HomeEditing|HomeText|HomeMode)(\w+)Button: TSpeedButton\n'
        r'(?:(?!\n *end\b).)*?\n( +)Glyph\.Data = \{)[^}]+}', re.S)

    def embed(match):
        rgba = rasterize(directory / 'toolbar' / (match[2].lower() + '.svg'))
        bitmap = Image.new('RGB', rgba.size, (255, 0, 255))
        bitmap.paste(rgba, mask=rgba.getchannel('A').point(lambda a: 255 if a > 96 else 0))
        stream = BytesIO()
        bitmap.save(stream, format='BMP')
        data = stream.getvalue()
        encoded = (struct.pack('<I', len(data)) + data).hex().upper()
        lines = [match[3] + '  ' + encoded[i:i + 64] for i in range(0, len(encoded), 64)]
        return match[1] + '\n' + '\n'.join(lines) + '\n' + match[3] + '}'

    source = form.read_text(encoding='utf-8')
    result, count = pattern.subn(embed, source)
    if count != source.count('Glyph.Data = {'):
        raise ValueError('A designer button needs an SVG master')
    form.write_text(result, encoding='utf-8')


if __name__ == '__main__':
    main()
