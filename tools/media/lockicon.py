import sys
import tga
# The lock icon (Media/IconLock.tga): a padlock in outline, its shackle a half ring over a rounded body with a
# small keyhole, sampled SS x SS times per texel for a smooth edge.
#   python3 tools/media/lockicon.py Media/IconLock.tga
W=H=64; SS=4
def rr_dist(px,py,x0,y0,x1,y1,r):
    # signed distance to a rounded rect
    cx=min(max(px,x0+r),x1-r); cy=min(max(py,y0+r),y1-r)
    dx=px-cx; dy=py-cy
    return (dx*dx+dy*dy)**0.5 - r
STROKE=5.0
body=(12,28,52,58,7)      # (x0, y0, x1, y1, corner radius)
CX, CY, R = 32.0, 26.0, 13.0  # the shackle: a ring's centre and radius, its upper half and legs down to the body
def cover(px,py):
    d=rr_dist(px,py,*body)
    if abs(d+STROKE/2)<=STROKE/2: return 1.0
    # the shackle: the upper half of a ring, then straight legs into the body
    if py<=CY:
        r=((px-CX)**2+(py-CY)**2)**0.5
        if abs(r-R)<=STROKE/2: return 1.0
    elif py<=body[1]+1:
        if abs(abs(px-CX)-R)<=STROKE/2: return 1.0
    # the keyhole: a small disc
    if ((px-CX)**2+(py-42)**2)**0.5<=4.0: return 1.0
    return 0.0
alpha=tga.supersample(W,H,cover,SS)
tga.write(sys.argv[1],W,H,alpha)
tga.picture(W,H,alpha)
