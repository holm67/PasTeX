# SPDX-License-Identifier: GPL-3.0-or-later
"""Export the project icon and the vector About artwork."""
from io import BytesIO
from pathlib import Path
from tempfile import TemporaryDirectory
import struct
import subprocess

from PIL import Image


def rasterize(svg, color=None, size=None):
    args = ['convert', '-background', 'none']
    with TemporaryDirectory() as folder:
        if color:
            source = svg.read_bytes().replace(b'#173653', color)
            svg = Path(folder) / 'icon.svg'
            svg.write_bytes(source)
            args.extend(['-density', '768'])
        args.append(str(svg))
        if size:
            args.extend(['-resize', size])
        data = subprocess.check_output([*args, 'png:-'])
    with Image.open(BytesIO(data)) as image:
        return image.convert('RGBA')


def legacy_ico(image, sizes=(16, 24, 32, 48, 64, 128, 256)):
    """Classic BI_RGB frames, including the AND mask expected by Lazarus."""
    entries, frames = [], []
    offset = 6 + 16 * len(sizes)
    for size in sizes:
        frame = image.resize((size, size), Image.Resampling.LANCZOS)
        pixels = frame.load()
        stride = ((size + 31) // 32) * 4
        color, mask = bytearray(), bytearray()
        for y in range(size - 1, -1, -1):
            row_mask = bytearray(stride)
            for x in range(size):
                r, g, b, a = pixels[x, y]
                color.extend((b, g, r, a))
                if a == 0:
                    row_mask[x // 8] |= 0x80 >> (x % 8)
            mask.extend(row_mask)
        header = struct.pack('<IiiHHIIiiII', 40, size, size * 2,
                             1, 32, 0, len(color), 0, 0, 0, 0)
        data = header + color + mask
        entries.append(struct.pack('<BBBBHHII', size % 256, size % 256,
                                   0, 0, 1, 32, len(data), offset))
        frames.append(data)
        offset += len(data)
    return struct.pack('<HHH', 0, 1, len(sizes)) + b''.join(entries + frames)


def main():
    directory = Path(__file__).resolve().parent
    svg = directory / 'pastex.svg'
    image = rasterize(svg, size='256x256')
    image.save(directory / 'pastex.png')
    data = legacy_ico(image)
    (directory / 'pastex.ico').write_bytes(data)
    (directory.parent / 'pastex.ico').write_bytes(data)
    vector = svg.read_text(encoding='utf-8').replace("\n", " ")
    chunks = [vector[i:i + 100].replace("'", "''")
              for i in range(0, len(vector), 100)]
    (directory.parent / "src/vectorartwork.lrs").write_text(
        "LazarusResources.Add('pastex-vector','SVG',[\n  '" +
        "'\n  +'".join(chunks) + "']);\n")


if __name__ == "__main__":
    main()
