import sys, math, os
import tga
# The minimap's compass (Minimap.lua), 512 texels, its middle the minimap's:
#   CompassRing:   a thin white ring round the map, with a tick every 10 degrees outside it, longer and stronger
#                  every 30, none at the four points (the letters stand there).
#   CompassShadow: black, the ring's shadow: darkest just outside the ring, fading out to the texture's edge, and a
#                  lighter shade fading in under the ring from inside, so the map darkens towards it.
# Each texel is sampled SS x SS times for a smooth edge. Written into Media/, or a folder given as the argument:
#   python3 tools/media/compass.py
SS = 4
folder = sys.argv[1] if len(sys.argv) > 1 else tga.MEDIA
SIZE, MID = 512, 256

RING_IN, RING_OUT = 220.69, 225.81
TICK_IN = 228.35                                 # (both ticks start here, a little off the ring)
MINOR_OUT, MINOR_WIDE, MINOR_ALPHA = 234.0, 1.64, 0.55
MAJOR_OUT, MAJOR_WIDE, MAJOR_ALPHA = 238.1, 2.05, 0.9

SHADE_FROM, SHADE_IN = 202.75, 0.45              # inside: from nothing here to this at the ring, squared
SHADOW_OUT, SHADOW_POWER = 0.65, 2.2             # outside: this at the ring, to nothing at the edge


def ring(px, py):
    d = math.hypot(px, py)
    if RING_IN <= d <= RING_OUT:
        return 1.0
    if not TICK_IN <= d <= MAJOR_OUT:
        return 0.0
    k = round(math.degrees(math.atan2(px, -py)) / 10) # (the nearest tick, 0 at the top, clockwise)
    if k % 9 == 0:
        return 0.0
    a = math.radians(k * 10)
    along = px * math.sin(a) - py * math.cos(a)
    across = abs(px * math.cos(a) + py * math.sin(a))
    if k % 3 == 0:
        return MAJOR_ALPHA if TICK_IN <= along <= MAJOR_OUT and across <= MAJOR_WIDE / 2 else 0.0
    return MINOR_ALPHA if TICK_IN <= along <= MINOR_OUT and across <= MINOR_WIDE / 2 else 0.0


def shadow(px, py):
    d = math.hypot(px, py)
    if d < RING_IN:
        t = max(0.0, (d - SHADE_FROM) / (RING_IN - SHADE_FROM))
        return SHADE_IN * t * t
    t = max(0.0, (MID - d) / (MID - RING_IN))
    return SHADOW_OUT * t ** SHADOW_POWER


def bake(shape, near):
    # (only texels whose middle is near something drawn are sampled)
    alpha = []
    offsets = [(i + 0.5) / SS for i in range(SS)]
    for y in range(SIZE):
        for x in range(SIZE):
            if not near(math.hypot(x + 0.5 - MID, y + 0.5 - MID)):
                alpha.append(0)
                continue
            s = 0.0
            for oy in offsets:
                for ox in offsets:
                    s += shape(x + ox - MID, y + oy - MID)
            alpha.append(int(round(255 * s / (SS * SS))))
    return alpha


for name, shape, near, colour in (
    ('CompassRing', ring, lambda d: RING_IN - 1 < d < MAJOR_OUT + 1, (255, 255, 255)),
    ('CompassShadow', shadow, lambda d: SHADE_FROM - 1 < d < MID + 1, (0, 0, 0)),
):
    alpha = bake(shape, near)
    tga.write(os.path.join(folder, name + '.tga'), SIZE, SIZE, alpha, colour)
    tga.picture(SIZE, SIZE, alpha)
