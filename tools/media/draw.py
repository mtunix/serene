import math
# Drawing the way Pillow draws, for the textures first made with it: shapes filled on a canvas several times the
# texture's size, then shrunk with Pillow's Lanczos filter (the faint ripple just outside an edge is that filter's).
# Each step follows Pillow 10's own arithmetic, so the result is the same to the byte, without needing Pillow.
# A canvas is a list of rows, each a bytearray; boxes are (x0, y0, x1, y1), both ends included.


def canvas(width, height):
    return [bytearray(width) for _ in range(height)]


def span(rows, x0, y, x1, value=255):
    if 0 <= y < len(rows):
        row = rows[y]
        x0, x1 = max(x0, 0), min(x1, len(row) - 1)
        if x0 <= x1:
            row[x0:x1 + 1] = bytes([value]) * (x1 - x0 + 1)


def rectangle(rows, box, value=255):
    x0, y0, x1, y1 = box
    for y in range(y0, y1 + 1):
        span(rows, x0, y, x1, value)


def _quarter(a, b):
    # The points of a quarter ellipse, on a grid of half pixels (Pillow's quarter_init and quarter_next)
    if a < 0 or b < 0:
        return
    a2, b2 = a * a, b * b
    a2b2 = a2 * b2
    cx, cy, ex, ey = a, b % 2, a % 2, b

    def delta(x, y):
        return abs(a2 * y * y + b2 * x * x - a2b2)

    while True:
        yield cx, cy
        if cx == ex and cy == ey:
            return
        nx, ny = cx, cy + 2
        nd = delta(nx, ny)
        if nx > 1:
            d = delta(cx - 2, cy + 2)
            if nd > d:
                nx, ny, nd = cx - 2, cy + 2, d
            d = delta(cx - 2, cy)
            if nd > d:
                nx, ny = cx - 2, cy
        cx, cy = nx, ny


def _spans(a, b, w):
    # The rows of an ellipse w pixels thick, as (left, y, right) on the half-pixel grid (Pillow's ellipse_next)
    leftmost = a % 2
    outer = _quarter(a, b)
    first = next(outer, None)
    if w < 1 or first is None:
        return
    pr, py = first
    inner = _quarter(a - 2 * (w - 1), b - 2 * (w - 1))
    pl = leftmost
    finished = False
    while not finished:
        y, l, r = py, pl, pr
        p = None
        for p in outer:
            if p[1] > y:
                break
        else:
            p = None
        if p is None:
            finished = True
        else:
            pr, py = p
        q = None
        for q in inner:
            if q[1] > y:
                break
            l = q[0]
        else:
            q = None
        pl = leftmost if q is None else q[0]
        out = []
        if (l > 0 or l < r) and y > 0:
            out.append((2 if l == 0 else l, y, r))
        if y > 0:
            out.append((-r, y, -l))
        if l > 0 or l < r:
            out.append((2 if l == 0 else l, -y, r))
        out.append((-r, -y, -l))
        for s in reversed(out):
            yield s


def ellipse(rows, box, value=255):
    # A filled ellipse inside the box
    x0, y0, x1, y1 = box
    a, b = x1 - x0, y1 - y0
    if a < 0 or b < 0:
        return
    for l, y, r in _spans(a, b, a + b):
        span(rows, x0 + (l + a) // 2, y0 + (y + b) // 2, x0 + (r + a) // 2, value)


def _lanczos(x):
    if -3.0 <= x < 3.0:
        return _sinc(x) * _sinc(x / 3)
    return 0.0


def _sinc(x):
    if x == 0.0:
        return 1.0
    x = x * math.pi
    return math.sin(x) / x


PRECISION = 22  # (bits of the fixed-point weights for 8-bit images: 32 - 8 - 2)


def _weights(in_size, out_size):
    # For each output texel, the first input texel it reads and the weights (Pillow's precompute_coeffs)
    scale = in_size / out_size
    filterscale = max(scale, 1.0)
    support = 3.0 * filterscale
    out = []
    for xx in range(out_size):
        center = (xx + 0.5) * scale
        xmin = max(int(center - support + 0.5), 0)
        xmax = min(int(center + support + 0.5), in_size) - xmin
        k = [_lanczos((x + xmin - center + 0.5) / filterscale) for x in range(xmax)]
        ww = sum(k)
        if ww != 0.0:
            k = [w / ww for w in k]
        k = [int(-0.5 + w * (1 << PRECISION)) if w < 0 else int(0.5 + w * (1 << PRECISION)) for w in k]
        out.append((xmin, k))
    return out


def _clip(ss):
    if ss >= 1 << PRECISION << 8:
        return 255
    if ss <= 0:
        return 0
    return ss >> PRECISION


def shrink(rows, width, height):
    # The canvas resized to width x height with Pillow's Lanczos: rows first, then columns
    half = 1 << (PRECISION - 1)
    wx = _weights(len(rows[0]), width)
    wide = []
    for row in rows:
        out = bytearray(width)
        for xx, (xmin, k) in enumerate(wx):
            ss = half
            for i, w in enumerate(k):
                ss += row[xmin + i] * w
            out[xx] = _clip(ss)
        wide.append(out)
    wy = _weights(len(rows), height)
    alpha = []
    for yy, (ymin, k) in enumerate(wy):
        for xx in range(width):
            ss = half
            for i, w in enumerate(k):
                ss += wide[ymin + i][xx] * w
            alpha.append(_clip(ss))
    return alpha
