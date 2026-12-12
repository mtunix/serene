import sys, math, os
import tga, draw
# The discs and rings, white on alpha, tinted in the game:
#   Disc:      256 texels, the round knobs, dots and caps; drawn four times over and shrunk with draw.py.
#   BadgeDisc: 64 texels, the mask of round portraits and icons, and the calendar badge's glass; drawn eight
#              times over.
#   BadgeRim:  64 texels, BadgeDisc's edge as a ring 3.5 texels deep, the rim of the tooltip's round icons.
#   DiscSoft:  256 texels, a disc whose edge fades over its outer 13 percent: the dark glass over a round minimap
#              as it fades.
#   RoundMask: 64 texels, a disc filling the texture, the toasts' round icons.
#   Ring:      64 texels, RoundMask's outer 2.4 texels, the rims round totems, cooldowns and toasts.
# RoundMask and Ring are sampled SS x SS times per texel. Written into Media/, or a folder given as the argument:
#   python3 tools/media/discs.py
SS = 8
folder = sys.argv[1] if len(sys.argv) > 1 else tga.MEDIA


def save(name, size, alpha):
    tga.write(os.path.join(folder, name + '.tga'), size, size, alpha)
    print(name)
    tga.picture(size, size, alpha)


def drawn(size, scale, discs):
    # discs: (margin in texels, value) from the edge inwards, each drawn over the last
    rows = draw.canvas(size * scale, size * scale)
    for margin, value in discs:
        lo, hi = int(margin * scale), int((size - margin) * scale)
        draw.ellipse(rows, (lo, lo, hi, hi), value)
    return draw.shrink(rows, size, size)


def smoothstep(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


def soft(size, fade):
    alpha = []
    for y in range(size):
        for x in range(size):
            r = math.hypot(x + 0.5 - size / 2, y + 0.5 - size / 2) / (size / 2)
            alpha.append(int(255 * smoothstep((1 - r) / fade)))
    return alpha


def ring(inner, outer):
    return lambda x, y: 1.0 if inner <= math.hypot(x - 32, y - 32) <= outer else 0.0


save('Disc', 256, drawn(256, 4, [(1, 255)]))
save('BadgeDisc', 64, drawn(64, 8, [(2, 255)]))
save('BadgeRim', 64, drawn(64, 8, [(2, 255), (5.5, 0)]))
save('DiscSoft', 256, soft(256, 0.13))
save('RoundMask', 64, tga.supersample(64, 64, ring(0, 32), SS))
save('Ring', 64, tga.supersample(64, 64, ring(29.6, 32), SS))
