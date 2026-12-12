import sys
import tga
# The copy icon (Media/IconCopy.tga): two sheets as rounded outlines, the back one cut where it passes behind
# the front one, sampled SS x SS times per texel for a smooth edge.
#   python3 tools/media/copyicon.py Media/IconCopy.tga
W=H=64; SS=4
def rr_dist(px,py,x0,y0,x1,y1,r):
    # signed distance to rounded rect
    cx=min(max(px,x0+r),x1-r); cy=min(max(py,y0+r),y1-r)
    dx=px-cx; dy=py-cy
    inside = x0<=px<=x1 and y0<=py<=y1
    d=(dx*dx+dy*dy)**0.5 - r
    return d
STROKE=5.0
front=(9,21,41,57,7)  # (x0, y0, x1, y1, corner radius)
back=(23,7,55,43,7)
GAP=4.0
def cover(px,py):
    # front outline
    d=rr_dist(px,py,*front)
    a = 1.0 if abs(d+STROKE/2)<=STROKE/2 else 0.0
    # back outline, cut where near/inside the front sheet
    db=rr_dist(px,py,*back)
    if abs(db+STROKE/2)<=STROKE/2 and d > GAP: a=1.0
    return a
alpha=tga.supersample(W,H,cover,SS)
tga.write(sys.argv[1],W,H,alpha)
tga.picture(W,H,alpha)
