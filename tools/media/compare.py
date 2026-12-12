import sys, os
import tga
# Checks textures a script made against the ones in Media/ of the same name: identical, or how far the worst channel of
# the worst texel is off. Fails if any is off by more than TOLERANCE, or isn't the same size.
# Make them into a scratch folder first, never over Media/ (a changed texture needs a full game restart):
#   python3 tools/media/badgesky.py /tmp/media && python3 tools/media/compare.py /tmp/media
# Takes folders (every .tga in them) or files.
TOLERANCE = 2

paths = []
for a in sys.argv[1:]:
    if os.path.isdir(a):
        paths += [os.path.join(a, f) for f in sorted(os.listdir(a)) if f.endswith('.tga')]
    else:
        paths.append(a)
if not paths:
    sys.exit('usage: compare.py folder-or-file...')

failed = False
for path in paths:
    name = os.path.basename(path)
    w, h, px = tga.read(path)
    W, H, PX = tga.read(os.path.join(tga.MEDIA, name))
    if (w, h) != (W, H):
        print('%-18s %dx%d, but Media has %dx%d' % (name, w, h, W, H))
        failed = True
        continue
    worst = max(abs(a - b) for a, b in zip(px, PX))
    off = sum(1 for i in range(0, len(px), 4) if px[i:i + 4] != PX[i:i + 4])
    if worst == 0:
        print('%-18s identical' % name)
    else:
        print('%-18s off by up to %d, on %d of %d texels' % (name, worst, off, w * h))
    failed = failed or worst > TOLERANCE
sys.exit(1 if failed else 0)
