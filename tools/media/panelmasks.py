import sys, math, os
import tga
# The addons' panel's masks (Minimap.lua): its side facing the compass is an arc around the compass's middle.
# HoleMask: opaque, with a round hole in the middle (radius HOLE_R texels): the panel's glass outside a circle.
# DiscMask: a disc filling the texture (radius DISC_R): with the hole, a ring one pixel wide (the arc's hairline).
# Edges fade over FEATHER texels (about a screen pixel at the sizes they are drawn).
HOLE_W, HOLE_R = 512, 80.0
DISC_W, DISC_R = 256, 126.0
FEATHER = 1.0

def bake(path, width, alpha):
    out = []
    for y in range(width):
        for x in range(width):
            d = math.hypot(x + 0.5 - width / 2, y + 0.5 - width / 2)
            out.append(int(round(255 * max(0.0, min(1.0, alpha(d))))))
    tga.write(path, width, width, out)

media = sys.argv[1] if len(sys.argv) > 1 else tga.MEDIA
bake(os.path.join(media, 'HoleMask.tga'), HOLE_W, lambda d: (d - HOLE_R) / FEATHER + 0.5)
bake(os.path.join(media, 'DiscMask.tga'), DISC_W, lambda d: (DISC_R - d) / FEATHER + 0.5)
print('HoleMask: hole', HOLE_R, 'of', HOLE_W, '; DiscMask: disc', DISC_R, 'of', DISC_W)
