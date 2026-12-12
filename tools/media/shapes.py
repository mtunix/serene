import sys, math, os
import tga, draw
# The other small shapes, white on alpha, tinted in the game:
#   Pill:       128 x 32 texels, a capsule a texel in from the edge: the chips, buttons and the auras' time.
#   Track:      64 x 32, a capsule filling the texture: the settings' switches.
#   Grip:       32 x 32, six dots in a corner triangle: the chat's resize grip.
#   ToastNotch: 32 x 64, the toast card's left end, cut round where the icon sits (a circle's outside, sampled
#               SS x SS times per texel).
#   Blank:      8 x 8, nothing at all: a space of any width in a chat line.
# Pill, Track and Grip are drawn four times over and shrunk with draw.py. Written into Media/, or a folder given as
# the argument:
#   python3 tools/media/shapes.py
SS = 8
S = 4
folder = sys.argv[1] if len(sys.argv) > 1 else tga.MEDIA


def save(name, width, height, alpha, colour=(255, 255, 255)):
    tga.write(os.path.join(folder, name + '.tga'), width, height, alpha, colour)
    print(name)
    tga.picture(width, height, alpha)


def capsule(width, height, box):
    # (the ends are circles as high as the box, joined by a rectangle)
    rows = draw.canvas(width * S, height * S)
    x0, y0, x1, y1 = box
    d = y1 - y0
    draw.ellipse(rows, (x0, y0, x0 + d, y1))
    draw.ellipse(rows, (x1 - d, y0, x1, y1))
    draw.rectangle(rows, (x0 + d // 2 + 1, y0, x1 - d // 2 - 1, y1))
    return draw.shrink(rows, width, height)


def grip():
    rows = draw.canvas(32 * S, 32 * S)
    for col, row in ((2, 0), (1, 1), (2, 1), (0, 2), (1, 2), (2, 2)):
        x, y = 10 + 8 * col, 10 + 8 * row # (each dot 5 texels across)
        draw.ellipse(rows, (int((x - 2.5) * S), int((y - 2.5) * S), int((x + 2.5) * S), int((y + 2.5) * S)))
    return draw.shrink(rows, 32, 32)


def notch(x, y):
    return 1.0 if math.hypot(x, y - 32) >= 31.2 else 0.0


save('Pill', 128, 32, capsule(128, 32, (S, S, 127 * S, 31 * S)))
save('Track', 64, 32, capsule(64, 32, (0, 0, 64 * S - 1, 32 * S - 1)))
save('Grip', 32, 32, grip())
save('ToastNotch', 32, 64, tga.supersample(32, 64, notch, SS))
save('Blank', 8, 8, [0] * 64, (0, 0, 0))
