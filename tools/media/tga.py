import struct, os
# The file format of Serene's textures, shared by the scripts in tools/media/: an uncompressed 32-bit TGA (type 2),
# descriptor 40 (8 alpha bits, rows from the top), one colour throughout and the shape in the alpha.

MEDIA = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'Media')


def write(path, width, height, alpha, colour=(255, 255, 255)):
    # alpha: width * height values 0..255, row by row from the top
    r, g, b = colour
    out = bytearray()
    for a in alpha:
        out += bytes((b, g, r, a))
    hdr = struct.pack('<BBBHHBHHHHBB', 0, 0, 2, 0, 0, 0, 0, 0, width, height, 32, 40)
    with open(path, 'wb') as f:
        f.write(hdr + out)


def read(path):
    # (width, height, pixels): pixels as B, G, R, A bytes, rows from the top
    d = open(path, 'rb').read()
    if d[2] != 2 or d[16] != 32:
        raise ValueError(path + ': not an uncompressed 32-bit TGA')
    width, height = struct.unpack('<HH', d[12:16])
    px = d[18 + d[0]:18 + d[0] + width * height * 4]
    if not d[17] & 0x20:  # (rows stored from the bottom)
        rows = [px[y * width * 4:(y + 1) * width * 4] for y in range(height)]
        px = b''.join(reversed(rows))
    return width, height, px


def supersample(width, height, cover, ss):
    # Each texel sampled ss x ss times: cover(x, y) gives 0..1 at a point, the texel gets the mean
    alpha = []
    offsets = [(i + 0.5) / ss for i in range(ss)]
    for y in range(height):
        for x in range(width):
            s = 0.0
            for oy in offsets:
                for ox in offsets:
                    s += cover(x + ox, y + oy)
            alpha.append(int(round(255 * s / (ss * ss))))
    return alpha


def picture(width, height, alpha, columns=32):
    # (a rough picture of it in the terminal)
    step = max(1, width // columns)
    for y in range(0, height, step * 2):
        print(''.join(' .:-=+*#%@'[alpha[y * width + x] * 10 // 256] for x in range(0, width, step)))
    print()
