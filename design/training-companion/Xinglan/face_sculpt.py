"""Rest-space profile and mouth topology for Xinglan's mobile head, in centimetres."""
from math import cos, exp, pi, sqrt


def ease(t):
    t = min(1, max(0, t))
    return t*t*(3 - 2*t)


def profile(y):
    # Chin, labiomental fold, lower and upper lip, philtrum, tip, bridge, brow.
    keys = [(0, 8.12), (1.22, 9.04), (1.58, 9.032), (2.08, 8.984),
            (2.74, 9.201), (3.36, 9.593), (3.84, 9.854),
            (4.04, 9.92), (4.33, 9.812), (4.46, 9.833),
            (4.76, 10.095), (4.962, 10.125), (5.59, 10.005),
            (6.13, 10.164), (6.55, 10.4), (6.92, 10.788),
            (7.22, 11.219), (7.364, 11.36), (7.487, 11.407),
            (7.665, 11.30), (7.98, 10.946), (8.61, 10.297),
            (9.65, 9.93), (10.75, 9.734),
            (11.97, 9.926), (13.7, 10.39), (16, 10.64)]
    return curve(y, keys)


def curve(y, keys):
    for i, (hi, b) in enumerate(keys[1:]):
        if y <= hi:
            lo, a = keys[i]
            prev, p = keys[max(0, i-1)]
            nxt, q = keys[min(len(keys)-1, i+2)]
            t = max(0, (y-lo)/(hi-lo))
            ma = (b-p)/(hi-prev) * (hi-lo)
            mb = (q-a)/(nxt-lo) * (hi-lo)
            return a + (b-a)*ease(t) + t*(1-t)*((1-t)*ma - t*mb)
    return keys[-1][1]


def orbit(x, y):
    # Shared continuous surface for the eye opening, eyelash roots and lids.
    # Convex across the eye, rolling back into the temple at the outer corner.
    return (9.466 - .058*x*x
            - .32*ease((x-2.15)/1.81)*(1-ease((x-4.43)/2.32))
            - .13*ease((x-4.91)/1.79)
            + .512*ease((x-4.2)/1.63)*ease((12.85-y)/1.59)
            - .083*max(0,x-5.1)**2
            - .534*exp(-((x-2.72)/2.51)**2) + .044*(y-12)**2
            - .183*exp(-((x-5.32)/1.81)**2)
            - .81*ease((x-2.22)/3.0)*(1-ease((x-5.17)/2.38)))


def contour(x, y, z):
    # Blend a transverse section across the lips, the inner cheek and
    # the malar arch. Section heights are in the original Blender mesh.
    side = abs(x)
    temple = (.037 + .019*ease((y-4)/5)) * x*x * (1-ease((y-14)/8))
    base = z - min(1,z/9)*temple
    if side > 8.95 or y > 15:
        return base
    medial = curve(y, [(0,7.1),(2.35,8.07),(3.44,8.37),(4.48,8.61),
                       (5.66,8.80),(6.55,9.243),(7.42,9.423),(8.6,9.163),
                       (9.85,8.59),(11.2,8.61),(13.18,9.82),(15,10.03)])
    # At three-quarter angles the far cheek also projects along the
    # silhouette. Roll its broadest part back from the nasal ridge.
    cheek = curve(y, [(0,5.8),(2.95,6.77),(4.37,7.11),(5.54,7.961),
                      (6.84,8.39),(7.34,8.49),(8.46,8.34),
                      (9.78,7.77),(11.77,8.1),(13.22,9.06),(15,9.4)])
    outer = curve(y, [(0,4.48),(4.68,5.29),(6.3,6.38),(7.56,6.69),
                      (8.68,6.67),(10.33,6.53),(12,7.06),(14,7.62),(15,8.12)])
    center = profile(y) + .039*exp(-((y-7.65)/1.79)**2)
    # Keep the ridge narrow at the apex, wider at the root. Round the
    # upper lip into the corners rather than projecting a single plane.
    ridge = ease((y-5.89)/1.5)*(1-ease((y-7.75)/2.9))
    lip = ease((y-2.46)/1.5)*(1-ease((y-5.15)/1.0))
    inner = center - (center-medial)*(.211+.131*ridge+.042*lip)
    # Mirror the first tangent at the midline.
    surface = curve(side, [(-1,inner),(0,center),(1,inner),(2.38,medial),
                           (4.68,cheek),(6.54,outer),(8.4,outer-3.72)])
    blend = (1-ease((side-6.33)/1.82))*ease((base-2.6)/3.2)
    blend *= 1-ease((y-12.38)/2.62)
    depth = base + (surface-base)*blend
    # The lids and skin must meet on the same curved orbital surface.
    socket = ease((side-.56)/1.52)*(1-ease((side-7.79)/1.14))
    socket *= ease((y-7.32)/2.39)*(1-ease((y-12.47)/1.85))
    return depth + (orbit(side, elevation(y))-depth)*socket*ease((base-2.6)/2.65)


# Rows bounding the mouth on the original 106 x 156 head. Keep these intact
# when triangulating. Both lips meet at the two corners.
columns = 156
upper, lower, corner = 70, 71, 8


def address(index):
    row, col = divmod(index, columns)
    return row, col-columns if col > columns//2 else col


def elevation(y):
    """Place the lip seam at 5.64 and tip at 8.49 without moving the eyes."""
    if y >= 14.2:
        return y + 1.015
    return curve(y, [(0, 1.518), (1.3, 2.50), (2.72, 3.81),
                     (3.66, 4.91), (4.8, 6.02), (5.83, 6.94), (7.487, 8.49),
                     (9.2, 10.14), (11.7, 12.72), (14.2, 15.215)])


def jaw_arc(col, y):
    """Separate the front and underside of each narrowing ring at the chin."""
    turn = cos(2*pi*col/columns)
    height = max(0., y+.018)
    bottom = 8.12
    axis = bottom - .72*max(0.,y)
    if turn < 0:
        return axis + (1.62*sqrt(height)+1.05*y)*turn
    # The chin and underside share a horizontal tangent at the lowest ring.
    chin = bottom + .92*sqrt(1-min(0.,height/1.08-1)**2)
    chin -= .056*ease((y-1.27)/.93)
    return chin - (chin-axis)*(1-turn)**1.08


def shape(mesh):
    assert len(mesh.vertices) == 106*columns and not mesh.shape_keys
    for j, vertex in enumerate(mesh.vertices):
        p = vertex.co
        x, y, z = p.x*560*.233, (p.z*560-825)*.233, -p.y*560*.222-1.52
        if z <= 0:
            continue
        row, col = address(j)
        source_y = y
        if abs(col) <= 12:
            # Ease neighbouring rings into the lip crease. The cheek on
            # either side of each corner remains a continuous surface.
            u = col/corner
            across = 1-ease((abs(u)-.87)/.63)
            blend = across*(1-ease((abs(row-70.5)-.5)/6))
            x += (.248*col-x)*blend
            y += (.086*min(1,u*u) + (.059 if row >= lower else -.047))*blend
            if abs(col) == corner and row in (upper, lower):
                y = 4.48
                x = .248*col
            p.x = x/(560*.233)
        # Cluster the horizontal loops around the apex, leaving the bridge
        # and the nasal base at their original elevations.
        nasal = (1-ease(abs(x)/1.84))*ease(z/7)
        y -= .67*(y-7.5)*(1-ease(abs(y-7.5)/.625))*nasal
        depth = contour(x,y,z)
        if y < 2.57:
            depth += (jaw_arc(col,y)-depth)*(1-ease((y-.58)/1.99))*ease(z/2.8)
        # Lift the mandibular border towards the ear. Keep the bottom
        # ring round, with no shelf between the chin and the throat.
        throat = (1-ease((depth-1.44)/5.63))*(1-ease(y/5.4))
        under = exp(-((depth-5.1)/1.65)**2)*(1-ease((y-.82)/1.54))
        front = ease(z/3)
        # A narrower lower cheek meets the chin in a single arc.
        cheek = -.043*exp(-((y-7.6)/2.42)**2)
        taper = .072*exp(-((y-3.45)/2.75)**2)
        p.x *= 1 + front*(cheek-taper)*ease((abs(x)-2.4)/3.6)*(1-ease((y-8.4)/1.19))
        # Ease the lower jaw into a small rounded point under the lip.
        p.x *= 1 - .122*front*(1-ease((y-.2)/3.36))*ease(abs(x)/2.74)
        # The mouth lift should not steepen the underside of the jaw.
        elevation_y = elevation(y)
        if y < 2.57:
            underside = 1-ease((depth-6.6)/1.52)
            elevation_y += (1.518+.635*max(0,y)-elevation_y)*underside*(1-ease((y-1.1)/1.47))
        p.z += (elevation_y-source_y+.73*throat+.015*under)*front/(560*.233)
        p.y = -(depth+1.52)/(560*.222)
    # Both ends of the ring contribute to the three-quarter silhouette.
    # In the drawing the face is 11.3 cm wide at the mouth and 4 cm
    # wide one centimetre above the chin. Taper the back at the same height.
    for vertex in mesh.vertices:
        p = vertex.co
        h = (p.z*560-825)*.233
        if h >= 11.5:
            continue
        depth = -p.y*560*.222-1.52
        x = abs(p.x)*560*.233
        taper = .242*(1-ease((h-2.42)/2.49))
        x *= 1-taper
        width = curve(h, [(1.5,.15),(2,1.27),(2.5,2.14),(3,2.98),(3.5,3.72),
                          (4.52,4.91),(5.62,5.822),(6.5,6.27),(7.55,6.83),(9.75,8.45)])
        # Keep a single smooth turn from cheek to ear rather than a
        # vertical wall at the silhouette.
        width -= .021*min(13.,(depth-4.2)**2)
        u = ease((h-2.67)/1.52)*(1-ease((h-7.36)/2.39))
        excess = .5*(x-width+sqrt((x-width)**2+.17))
        p.x *= 1-taper
        p.x *= 1-u*excess/max(1.,x)
        # Roll the front of the chin slightly behind the lower lip.
        retraction = .078*ease((depth-4.85)/3.03)*(1-ease((h-3.9)/1.85))
        # Fit depth at the final elevations, after clustering the lip loops.
        # Keep the transition broad at the muzzle and narrow at the bridge.
        axial = curve(h, [(1.5,-.033),(2.43,.042),(3.13,.061),(3.73,.151),(4.35,.218),
                          (4.92,.377),(5.25,.446),(5.58,.36),(5.71,.358),(6.07,.47),(6.7,.494),
                          (7.46,.701),(8.17,.601),(8.49,.507),(8.79,.676),
                          (9.16,.601),(9.81,.298),(10.34,.079),(11.5,0.)])
        span = 3.21 + 1.22*ease((h-6.12)/1.88)
        influence = ease((depth-3.24)/3.71)*(1-ease(x/span))
        # Roll the commissures back into the cheek. The mouth lining
        # later shares these coordinates even when the jaw opens.
        corner_fold = .223*exp(-((h-5.75)/.77)**2)*ease(x/2.01)*(1-ease((x-2.)/1.05))
        p.y += (retraction-axial*influence+corner_fold*ease(depth/7.))/(560*.222)
    mesh.update()


def weights(index):
    row, col = address(index)
    u = col/corner
    along = 1-ease((abs(row-70.5)-.5)/11)
    across = 1-ease((abs(u)-1)/.9)
    return min(1,max(0,.5+.5*u)), across*along, float(row >= lower)


def in_opening(triangle):
    return all(upper <= r <= lower and abs(c) <= corner for r, c in map(address, triangle))


def lining(mesh, bind):
    # Return edge coordinates in the same head space as the lip seam.
    for i in range(-corner,corner+1):
        yield [bind(mesh.vertices[row*columns+i%columns].co, '01', '')[0] for row in (upper,lower)]


def eyelid(u, v, lash, closed):
    """Upper lash and visible cornea share their entire upper boundary."""
    # Cubic lid rails traced in centimetres from the open-eye drawing.
    # The lower lid turns up sharply in the outer quarter.
    x = 2.031 + 4.61*u
    arch = 4*u*(1-u)
    top = curve(u, [(0,11.64),(.113,12.108),(.278,12.601),(.475,12.854),
                    (.645,12.91),(.85,12.715),(1,12.403)])
    bottom = curve(u, [(0,11.64),(.093,11.247),(.23,11.069),(.452,10.959),
                       (.655,10.912),(.781,11.014),(.923,11.54),(1,12.403)])
    corner = 11.64+.763*u
    if closed:
        bottom = top = corner - .09*arch
    y = top if lash else top - v*(top-bottom)
    rise = .045 + .061*arch
    if lash:
        thickness = curve(u, [(0,0.),(.15,.424),(.43,.559),(.75,.634),(.913,.621),(1,.642)])
        y += v*(.32*arch**.6 if closed else thickness)
        rise += v*.305*arch
    elif not closed:
        rise += .173*arch*4*v*(1-v)
    return x, y, orbit(x, y)+rise


# Start and end along the lid, extension in x and y, upper or lower lid.
lashes = (
    (.79, 1., 1.573, .475, True), (.751, .903, 1.061, .248, True),
    (.688, .803, .66, .266, True), (.538, .659, .476, .368, True),
    (.594, .747, .358, .192, True), (.261, .358, .359, .202, True),
    (.928, .952, .249, -.116, False), (.851, .89, .293, -.177, False),
    (.763, .802, .291, -.228, False), (.655, .688, .196, -.217, False),
    (.48, .513, .066, -.165, False)
)


def eye_point(u, v, kind, lash, side, closed):
    if lash is None:
        x, y, z = eyelid(u, v, kind == 14, closed)
        return side*x, y, z
    # Each tapered extension follows the same lid throughout the blink.
    start, end, dx, dy, upper_lash = lash
    if end == 1:
        # The outer wing joins the lower lash and the upper lid. It fans
        # into one continuous point without an abrupt cut at the canthus.
        r = (u-start)/(end-start)
        base = .976-.061*abs(2*r-1.)
        x,y,z = eyelid(base, 1.-r*2 if r < .5 else 2*r-1., r >= .5, closed)
        lift = .42 if closed else 1.
        a = x + (6.641+dx*lift-x)*v
        b = y + (12.39+dy*lift-y)*v + (.801-1.292*r)*v*(1.-v)*lift
        # Keep the fan ahead of the outer ridge as it folds round the eye.
        depth = (z+.115)*(1.-v)+6.044*v+.275*v*(1.-v)
        return side*a,b,depth
    x, y, z = eyelid(u, .74 if upper_lash else .972, upper_lash, closed)
    tip = eyelid(end, .92 if upper_lash else 1., upper_lash, closed)
    gain = .48 if closed else 1.
    a = x + (tip[0] + gain*dx - x)*v
    curve_down = .461 if upper_lash else -.155
    b = y + (tip[1] + gain*dy - y)*v - curve_down*v*(1-v)*gain
    return side*a, b, orbit(a,b)+max(.105,z-orbit(x,y))+(.272 if upper_lash else .043)*v
