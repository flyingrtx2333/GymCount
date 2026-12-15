"""Xinglan's front layers. Each lock has its own two curved edges and colour strip."""
from math import pi, sin
from mathutils import Vector


# The first two coordinates trace the flow on Xinglan-face.png. The third
# describes the projection in front of the head, in unscaled centimetres.
# Each row holds the inside edge, the outside edge, and the height of the arch.
LOCKS = (
    # Two narrow locks falling between brows, with the part visible between.
    (((649,295,11.65),(615,224,14.01),(520,499,12.28),(622,649,10.39)),
     ((646,279,11.87),(578,186,13.28),(453,523,11.08),(622,649,10.39)), .421),
    (((648,295,11.64),(677,224,14.26),(773,504,12.22),(669,653,10.38)),
     ((652,279,11.87),(724,186,13.59),(841,503,11.24),(669,653,10.38)), .422),
    # The lower edges sweep just over each brow.
    (((646,266,11.85),(551,219,13.59),(514,636,11.16),(253,608,6.88)),
     ((643,259,11.88),(456,105,13.86),(413,522,9.46),(253,608,6.88)), .813),
    (((648,274,11.85),(764,226,13.58),(739,621,11.19),(1021,602,7.28)),
     ((650,266,11.85),(790,148,13.71),(880,528,9.62),(1021,602,7.28)), .752),
    # Air between the fine secondary ends and the main wave.
    (((579,272,11.16),(558,493,12.09),(398,711,8.42),(201,642,3.26)),
     ((531,264,11.31),(441,385,11.63),(372,637,8.18),(201,642,3.26)), .53),
    (((674,285,11.29),(767,489,11.95),(874,699,8.57),(1060,644,3.87)),
     ((708,269,11.31),(898,444,11.91),(920,597,8.06),(1060,644,3.87)), .641),
    # Broad middle layers. Stagger their highlights across the part.
    (((647,257,11.77),(535,83,14.2),(339,397,12.27),(266,500,9.63)),
     ((642,235,11.85),(549,92,13.89),(320,293,11.87),(266,500,9.63)), .61),
    (((648,256,11.77),(767,97,14.85),(817,585,11.89),(1066,508,8.17)),
     ((653,238,11.85),(742,40,13.63),(919,477,11.66),(1066,508,8.17)), .73),
    (((646,251,11.11),(477,49,13.82),(366,347,12.34),(244,608,5.73)),
     ((641,220,11.13),(482,-16,13.17),(305,294,10.21),(244,608,5.73)), .645),
    (((649,255,11.48),(777,21,12.91),(958,504,10.81),(1173,631,3.65)),
     ((658,222,11.54),(862,-19,13.41),(1011,462,8.57),(1173,631,3.65)), .71),
    (((646,232,10.53),(557,56,13.92),(406,219,10.66),(333,357,9.18)),
     ((639,207,10.83),(566,-29,12.97),(385,132,10.16),(333,357,9.18)), .581),
    (((650,227,11.16),(821,-7,14.1),(1007,579,11.18),(1171,508,5.12)),
     ((653,204,11.37),(806,-85,12.68),(1078,496,8.11),(1171,508,5.12)), .781),
    # Smaller curls crossing the main layers and the lifted one by the clasp.
    (((519,319,13.03),(452,376,13.04),(313,435,13.23),(287,331,12.47)),
     ((519,319,13.07),(419,446,14.25),(292,461,13.39),(287,331,12.47)), .312),
    (((550,347,13.1),(463,436,13.36),(345,535,11.39),(249,596,7.03)),
     ((540,338,13.12),(438,428,13.29),(279,511,11.01),(249,596,7.03)), .29),
    (((680,289,12.06),(788,379,13.86),(917,538,11.18),(1072,508,8.63)),
     ((691,289,12.18),(822,373,13.88),(943,528,11.21),(1072,508,8.63)), .221),
    (((750,311,12.07),(875,478,12.86),(941,635,9.28),(1122,636,3.47)),
     ((757,309,12.21),(887,461,12.87),(975,677,9.54),(1122,636,3.47)), .197),
    # Underlayers rise into the part and wrap around each temple.
    (((628,257,10.1),(473,303,10.91),(448,603,7.62),(284,627,3.05)),
     ((623,252,10.28),(408,107,10.33),(362,481,6.42),(284,627,3.05)), .411),
    (((663,261,10.1),(799,303,10.54),(858,593,7.42),(1023,621,3.17)),
     ((662,250,10.13),(904,107,10.47),(956,481,6.23),(1023,621,3.17)), .418),
)


def bezier(points,t):
    s = 1-t
    a,b,c,d = points
    return a*s**3 + 3*b*s*s*t + 3*c*s*t*t + d*t**3


# Stack the layers along the scalp. Preserve each free end's curl.
ORDER = (.72,.72,.54,.54,-.32,-.32,.026,.026,-.42,-.42,-.56,-.56,.966,.641,.48,.133,-1.12,-1.12)


# These locks follow the cheek in front of the ear. Their tips curl
# towards the face in depth as well as in front view.
TEMPLES = (
    (((961,512,3.41),(894,598,5.92),(952,748,5.91),(850,794,7.68)),
     ((963,514,3.49),(985,612,3.52),(955,795,3.62),(850,794,7.68)), .428),
    (((951,555,3.47),(947,636,5.61),(919,809,5.29),(840,840,7.31)),
     ((958,557,3.54),(989,674,3.47),(977,818,2.79),(840,840,7.31)), .497),
    (((931,574,4.19),(921,789,5.81),(1039,831,4.27),(976,961,4.18)),
     ((937,571,4.14),(940,764,5.23),(1088,873,4.25),(976,961,4.18)), .207),
)


def vertex(inside,outside,height,t,u,layer):
    a,b = bezier(inside,t),bezier(outside,t)
    center = a.lerp(b,u)
    x,y,z = center
    swell = 4*u*(1-u)*sin(pi*t)**.71
    x, y = (x-659.3)/32.49, (1053.9-y)/32.49
    if layer is None:
        return Vector((x,y,z+height*swell))
    scalp = 12.38-.026*x*x-.025*(y-21.18)**2
    wrap = max(0.,min(1.,(abs(x)-4.5)/6.7))
    depth = .19*z+.81*scalp + layer + height*swell*.64
    depth -= 3.01*wrap*wrap*(3.-2*wrap)*max(0.,min(1.,(22.9-y)/7.21))
    depth -= .47*max(0.,min(1.,(14.5-y)/2.37))*(1.-wrap)
    return Vector((x,y,depth))


def strips():
    guides = list(LOCKS)
    for sign in (-1,1):
        def mirror(row):
            return [(659.3+sign*(x-659.3),y,z) for x,y,z in row]
        for inner,outer,height in TEMPLES:
            guides.append((mirror(inner),mirror(outer),height))
    for number,(inner,outer,height) in enumerate(guides):
        inside = tuple(map(Vector,inner))
        outside = tuple(map(Vector,outer))
        left = inner[-1][0] < 650
        layer = ORDER[number] if number < len(LOCKS) else None
        def point(t,u):
            return vertex(inside,outside,height,t,u,layer)
        steps = 36
        sections = 10 if height>.4 else 5
        for i in range(steps+1):
            t = i/steps
            row = []
            for j in range(sections+1):
                u = j/sections
                pos = point(t,u)
                # Evaluate the tangent inside the open interval at pointed tips.
                v = min(.991,max(.009,t))
                cross = point(v,u+.005)-point(v,u-.005)
                axis = point(v+.004,u)-point(v-.004,u)
                normal = axis.cross(cross).normalized()
                if normal.z < 0:
                    normal.negate()
                # Inset UVs so filtering doesn't bleed from exposed skin or sky.
                r = min(.968,max(.014,t))
                pixel = bezier(inside,r).lerp(bezier(outside,r),.025+.95*u)
                if layer is None and number%3 < 2:
                    pixel.x -= (-1 if left else 1)*(8.1*t*t)
                row.append((pos,normal,pixel,u,t))
            yield number,left,row
