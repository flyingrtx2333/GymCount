"""Run in Blender 4.5 with Xinglan.blend. See README.md for the mobile layout."""
from math import copysign, cos, exp, sin, tau
from pathlib import Path
import struct
import sys

import bpy
from mathutils import Vector

root = Path(__file__).resolve().parents[3]
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import face_sculpt
import fringe as front_hair
target = root / 'GymCount iOS/TrainingArtwork.xcassets/StarCompanion-model.dataset/Xinglan.bin'
textures = [bpy.data.images['Xinglan-' + name + '.png'].packed_file.data
            for name in ['face', 'art-direction', 'turnaround']]
vertices = {}
indices = []
scene = bpy.context.scene
scene.frame_set(1)
materials = {'Complexion': 10, 'Portrait': 11, 'Fringe': 12, 'Lids': 13, 'Ink': 14,
             'Satin': 11, 'Jewelry': 11, 'Mantle': 15, 'Ivory': 15, 'Atlantic': 15,
             'Gold': 16, 'Sleeve': 18}
bones = ['head', 'bob', 'bun', 'jacket', 'neck', 'lumbar', 'leftClavicle', 'rightClavicle',
         'leftArm', 'rightArm']


def byte(x):
    return round(max(0, min(1, x)) * 255)


def srgb(x):
    return byte(x*12.92 if x <= .0031308 else 1.055 * x**(1/2.4) - .055)


def collar(mesh):
    """Shape the top edge around the throat, following the painted gold piping."""
    for vertex in mesh.vertices:
        p = vertex.co
        y = (p.z*560-584)*.198
        top = face_sculpt.ease((y-42.25)/5.08)
        front = face_sculpt.ease((-p.y*560*.215-.4)/3.5)
        taper = abs(p.x*560*.26)
        drop = (-1.49+2.66*front*exp(-taper*.566))*top
        # Leave the jaw visible above the piping as the head turns.
        p.z -= (drop-.168*top)/(560*.198)
        p.x *= 1-.072*top
        p.y *= 1-.043*top
    # Keep the painted skin outside the new neckline.
    for loop, texel in zip(mesh.loops, mesh.uv_layers.active.data):
        p = mesh.vertices[loop.vertex_index].co
        u, v = texel.uv
        f = face_sculpt.ease((-p.y*560*.215-.4)/3.5)
        start = .156-.076*exp(-abs(u-.5247)*29)
        texel.uv.y -= (.163-start)*face_sculpt.ease((v-.026)/.137)*f
    mesh.update()


def bind(p, group, name):
    """Convert from illustration coordinates to the shared skeleton's local rest spaces."""
    x, y, d = p.x*560, 990-p.z*560, -p.y*560
    if group == '05':
        if name.startswith('Puffed silk'):
            # Undo the illustrated arm abduction. The shoulder pivots at 16.7,37.
            side = copysign(1, x)
            u, v = abs(x)-69, y-219
            pos = (side*(u*.86-v*.51)*.241, -(u*.51+v*.86)*.216, d*.239)
            return pos, 'leftArm' if x < 0 else 'rightArm', 'jacket', 0
        width = .26 + .051*max(0, min(1, (y-246)/94))
        pos = (x*width, (406-y)*.198, d*.215)
        if y <= 197:
            return pos, 'jacket', 'jacket', 0
        if y < 243:
            return pos, 'jacket', 'leftClavicle' if x < 0 else 'rightClavicle', min((243-y)/38, (abs(x)-28)/36)
        return pos, 'jacket', 'lumbar', (y-268)/70
    pos = (x*.233, (165-y)*.233, d*.222-1.52)
    # Compact the occipital volume together with the hair covering it.
    x0, y0, z0 = pos
    pull = face_sculpt.ease((-z0-2)/12) * face_sculpt.ease((y0-2)/8)
    pos = (x0, y0, z0 + (-z0-2)*.145*pull)
    if group == '03':
        return (pos[0], pos[1]-37.61, pos[2]-.69), 'bun', 'head', 0
    if group == '02' and name.startswith(('Loose', 'Long', 'Side wave')):
        return pos, 'head', 'bob', (y-110)/60
    if name.startswith('Ear'):
        # Keep the helix between the short layers and the longer curls.
        t = face_sculpt.ease((8.64-pos[1])/2.2)
        # Inset only the root into the skull.
        u = pos[0]*(1-.022*t)+copysign(.16,x)
        root = 1-face_sculpt.ease((abs(u)-8.26)/1.37)
        y = pos[1]+t*.45+.523
        z = pos[2]+t*(3.-pos[2])*.43-3.84
        x = u-copysign((.77+.68*t)*root,u)
        # The last rings close into the rim instead of flaring back out.
        crest = face_sculpt.ease((y-11.17)/1.36)
        z += (-1.69-z)*crest*.68
        x += (copysign(10.06,x)-x)*crest*.69
        base = face_sculpt.ease((8.18-y)/.61)
        z += (-1.19-z)*base*.91
        x += (copysign(9.37,x)-x)*base*.94
        y -= .218*crest + .213*face_sculpt.ease((y-12.03)/.43) + .107*crest*(z+1.82)**2
        y += .137*base + .072*face_sculpt.ease((7.92-y)/.31)
        pos = (x,y,z)
    if name in ('Blue ribbon', 'Hem', 'Flared ribbon', 'Hem.001', 'Lower ribbon'):
        # Let the narrow ribbon and its gold hem fall behind the temple.
        sweep = face_sculpt.ease((23-pos[1])/13)
        shift = 4.65 if name == 'Lower ribbon' else 7.3
        pos = (pos[0],pos[1],pos[2]-shift*sweep)
    return pos, 'head', 'head', 0


def flow(name, j, count, pos):
    """Store lock coordinates in the unused tint channels of textured hair."""
    x, y, z = pos
    if name == 'Crown':
        columns, mode = 100, 191
    elif name in ['Main fall', 'Inner fall', 'Aerial', 'Highlight', 'Hook', 'Ribbon curl', 'Windward']:
        columns, mode = 20, 128
    else:
        columns, mode = 13, 64
    assert count % columns == 0, name
    row, column = divmod(j, columns)
    t = row / (count // columns - 1)
    if mode == 64:
        # Indexed side sweeps. Store the layer independently of the strip's width.
        layer = 255 if name.startswith('Crown volume') else 210 if name.startswith('Mid volume') else 0
        if layer:
            z -= 2.43*face_sculpt.ease(z/5.9)*(1-face_sculpt.ease((y-23.)/5.7))
        return (x, y, z), (byte(column/12), byte(t), layer, mode)
    if name == 'Hook':
        # Keep the curled tip behind the face at three-quarter views.
        z -= 1.66*face_sculpt.ease((t-.67)/.33)
    angle = tau * column / columns
    if mode == 191:
        # Keep a smooth cap under the overlapping locks. The nape tucks
        # under the base instead of using the cap edge as a sawtooth fringe.
        depth = max(0, -cos(angle))
        angle = 7*angle + 1.25*sin(t*4.7+angle) + .47*sin(3*angle)
        z -= depth*t*t*(.22+.17*cos(angle))
        y += depth*t**9*.36
        # Blend the cap into the occiput. Its lower edge ends behind the
        # ear root, not on the visible surface of the neck.
        taper = face_sculpt.ease((10.5-y)/3.4)*face_sculpt.ease((z+5.7)/4.43)
        x *= 1.-.312*taper
        y += 2.54*taper + .48*face_sculpt.ease((8.6-y)/4.2)
        z -= .84*taper
    # Store a unit direction to interpolate continuously across the tube seam.
    return (x, y, z), (byte(.5+.5*cos(angle)), byte(t), byte(.5+.5*sin(angle)), mode)


def crown_locks(mesh):
    """Follow the cap from the side part to the nape, in head-local space."""
    assert len(mesh.vertices) == 38 * 100
    cap = [Vector(bind(v.co, '01', '')[0]) for v in mesh.vertices]

    def sample(col, row):
        i, j = int(col), min(36, int(row))
        a = j*100+i
        p = cap[a].lerp(cap[a+1], col-i)
        q = cap[a+100].lerp(cap[a+101], col-i)
        return p.lerp(q, row-j)

    # Root and tip around the head, swept middle, half-width, lift, free end.
    paths = [
        (23, 28, -2, 1.62, .63, 1.46), (24, 32, -1, 2.07, .84, 1.06),
        (25, 37, .1, 2.65, .92, 1.78), (28, 43, 1.4, 2.52, .79, .81),
        (26, 50, 3.5, 2.66, .82, 1.69), (29, 56, 4.35, 2.57, .93, 1.08),
        (31, 62, 5.2, 2.88, .89, 1.84), (35, 68, 5.4, 2.78, .81, 1.33),
        (44, 73, 4.1, 2.56, .76, 1.48), (53, 76, 3.7, 2.41, .86, .93),
        (60, 78, 3.2, 2.03, .69, 1.98), (67, 80, 2.6, 1.57, .72, 1.17),
        (27, 34, .02, .27, 1.09, 2.35), (33, 47, 1.4, .26, 1.11, 2.15),
        (28, 61, 1.87, .43, 1.15, 2.26), (59, 75, 3.3, .27, 1.13, 2.64),
    ]
    for number, (start, end, sweep, width, height, drop) in enumerate(paths):
        # The tips fold under the cap towards the neck.
        def center(t):
            col = start + (end-start)*face_sculpt.ease(t) + sweep*sin(.5*tau*t)
            row = 1.1 + 35.8*t
            p = sample(col,row)
            n = (sample(col+.2,row)-sample(col-.2,row)).cross(
                sample(col,row+.1)-sample(col,row-.1)).normalized()
            if n.dot(p-Vector((0,16,-3))) < 0:
                n.negate()
            s = face_sculpt.ease((t-.79)/.21)
            p += n * (height*face_sculpt.ease(t/.31)-.302+s*.05)
            p.z += s*.36
            p.x *= (1.-.083*s)*(1.-.15*s)
            p.y += s*(1.85-.16*drop)
            p -= n*(.46*face_sculpt.ease((t-.22)/.57)+.75*s)
            p.y += .94*face_sculpt.ease((13.9-p.y)/7.39)*exp(-((p.z+3.52)/4.65)**2)
            # Continue the outer layers down the nape. Tuck their ends
            # toward the centre as they pass under the cap behind the ears.
            inset = s*max(0.,p.y-7.22)
            p.y -= inset
            p.x *= 1.-.058*inset
            p.z += .066*inset
            return p,n

        steps = 34
        sections = 8 if width > 1 else 4
        for i in range(steps+1):
            t = i / steps
            point, normal = center(t)
            tangent = (center(min(1.,t+.004))[0]-center(max(0.,t-.004))[0]).normalized()
            axis = normal.cross(tangent).normalized()
            envelope = .004 + sin(t*tau*.5)**.69*(1.22-.34*t)
            for j in range(sections+1):
                u = j/sections
                h = 2*u-1
                p = point + axis*(width*h*envelope) - normal*(.81*height*h*h*envelope)
                n = (normal+axis*(h*.83)).normalized()
                data = struct.pack('<3h3bB2H3h4B4B',
                    *(round(k*512) for k in p), *(round(k*127) for k in n),
                    12,0,0,0,0,0,byte(u),byte(t),byte((number*.618)%1),224,0,0,0,0)
                assert data not in vertices
                k = vertices.setdefault(data,len(vertices))
                if i and j:
                    a = k-sections-2
                    indices.extend((a, a+1, k, a, k, k-1))


def parting():
    """A shallow fan below the swept fringe closes the temple-to-cap gap."""
    count = 48
    for i in range(9):
        t = i/8
        for j in range(count+1):
            u = 2*j/count-1
            x = -.19+u*(3.69-2.73*t)
            a = abs(u)
            # Broken hairline at the central root.
            edge = 20.427+.37*min(1,a*3.6)-.563*a*a+.067*sin(32*u)*(1-a)
            y = edge+(24.79-edge)*t
            z = 11.352+.302*sin(t*3.14159)-.031*x*x-1.54*t
            n = Vector((.052*x,.06,1)).normalized()
            data = struct.pack('<3h3bB2H3h4B4B',
                               *(round(k*512) for k in (x,y,z)), *(round(k*127) for k in n),
                               12,round(65535*(659.3+32.49*x)/1254),round(65535*(1053.9-32.49*y-6.)/1254),
                               0,0,0,byte(.5+.5*u),byte(t),0,44,0,0,0,0)
            v = vertices.setdefault(data,len(vertices))
            if i and j:
                k = v-count-2
                indices.extend((k,k+1,v,k,v,v-1))


def fringe():
    """Sweep tapered front locks in head space, from the part to each tip."""
    for number,left,strip in front_hair.strips():
        row = []
        for j,(p,n,uv,u,t) in enumerate(strip):
            data = struct.pack('<3h3bB2H3h4B4B',
                    *(round(k*512) for k in p), *(round(k*127) for k in n),
                    12,round(65535*uv.x/1254),round(65535*uv.y/1254),0,0,0,
                    byte(u),byte(t),number,36 if left else 37,0,0,0,0)
            row.append(vertices.setdefault(data,len(vertices)))
            if t > 0 and j:
                indices.extend((prev[j-1],row[j-1],row[j],prev[j-1],row[j],prev[j]))
        prev = row
    guides = []
    # Loose curls below the short temple locks.
    for side in (-1, 1):
        for guide in (
            ((8.1,15.14,4.96),(9.23,5.16,2.97),(10.26,1.72,1.76),(5.1,-5.64,5.74),1.056,.517),
            ((8.7,14.12,4.54),(8.21,4.59,4.36),(7.26,.63,1.88),(4.11,-1.98,4.37),1.04,.519),
            ((8.35,14.63,5.98),(7.84,6.35,5.57),(10.16,4.49,2.79),(7.12,-2.48,4.45),.138,.122),
            ((8.34,14.54,4.26),(8.95,5.17,4.39),(8.43,1.54,1.76),(4.62,-1.96,4.66),.146,.104),
        ):
            path = tuple((side*x,y,z-3.72*face_sculpt.ease((y-3.03)/9.48)) for x,y,z in guide[:4])
            guides.append((*path,*guide[4:]))
    for number, (a,b,c,d,width,camber) in enumerate(guides):
        a,b,c,d = map(Vector, (a,b,c,d))
        # Keep each fine strand on the same spring as the lock it follows.
        inner = number%2 == 1
        steps = 32
        sections = 10 if width > .45 else 4
        prev = []
        for i in range(steps+1):
            t = i/steps
            s = 1-t
            point = s**3*a + 3*s*s*t*b + 3*s*t*t*c + t**3*d
            tangent = (s*s*(b-a)+2*s*t*(c-b)+t*t*(d-c)).normalized()
            cross = Vector((-tangent.y,tangent.x,0)).normalized()
            if cross.length_squared < .1:
                cross = Vector((1,0,0))
            # Curve the cross section around the temple. Its width
            # must still read from the side and during a turn.
            cross.z = -copysign(.97,point.x)*cross.x
            cross = (cross-cross.dot(tangent)*tangent).normalized()
            lift = tangent.cross(cross)
            cross *= 1.21
            envelope = max(.004, sin(tau*.5*t)**.79 * (1.36-.86*t))
            row = []
            for j in range(sections+1):
                u = j/sections
                h = 2*u-1
                p = point + envelope*(cross*width*h + lift*(camber*(1-h*h)))
                n = lift + (2*camber*h/width)*cross/cross.length_squared
                n = (n - n.dot(tangent)*tangent).normalized()
                # UV.x selects the side even when a lock crosses the midline.
                # UV.y selects the short inner curl on each temple.
                data = struct.pack('<3h3bB2H3h4B4B',
                    *(round(k*512) for k in p), *(round(k*127) for k in n),
                    12,65535 if d.x > 0 else 0,65535 if inner else 0,0,0,0,
                    byte(u),byte(t),byte((number*.618)%1),48,0,0,0,0)
                row.append(vertices.setdefault(data,len(vertices)))
                if i and j:
                    indices.extend((prev[j-1],row[j-1],row[j],prev[j-1],row[j],prev[j]))
            prev = row


def collar_lining(mesh):
    """Turn the collar rim inward under the neck instead of capping its opening."""
    sides = 60
    assert len(mesh.vertices) == 16*sides
    for j in range(sides):
        p = Vector(bind(mesh.vertices[j].co, '05', 'High collar')[0])
        for t in (0., 1.):
            q = p.lerp(Vector((.56*p.x, 44.26, .56*p.z)), t)
            n = Vector((-p.x,2.,-p.z)).normalized()
            color = (36,29,76) if not t else (23,16,46)
            data = struct.pack('<3h3bB2H3h4B4B',
                               *(round(k*512) for k in q), *(round(k*127) for k in n),
                               17,0,0,0,0,0,*color,255, bones.index('jacket'),0,0,0)
            k = vertices.setdefault(data,len(vertices))
        if j:
            indices.extend((k-3,k-2,k,k-3,k,k-1))
        else:
            first = k-1
    indices.extend((k-1,k,first+1,k-1,first+1,first))


def temple_panels():
    """Paired upper sweep, lower curl and soft nape layer following the ear."""
    paths = [
        # Profile curves and the outer edge in head space.
        (((6.,24.,9.),(10.,18.,8.),(11.09,11.1,4.34),(10.92,11.68,-1.08)),
         ((6.,24.,9.),(13.2,19.7,6.9),(13.21,14.69,4.77),(10.92,11.68,-1.08)),.41),
        (((8.1,16.5,2.8),(8.7,9.9,2.81),(11.41,6.44,2.97),(6.11,2.38,4.61)),
         ((8.1,16.5,2.8),(9.18,11.84,-1.39),(11.08,4.48,-.42),(6.11,2.38,4.61)),.516),
        (((8.9,18.2,-1.62),(10.4,8.78,-.68),(5.01,6.57,-6.),(3.22,5.82,-7.21)),
         ((8.9,18.2,-1.62),(10.3,14.2,-6.98),(7.63,6.94,-10.06),(3.22,5.82,-7.21)),.51),
    ]
    for side in [-1,1]:
        for (a,b,rise), layer in zip(paths, (105, 132, 130)):
            inner,outer = [list(map(Vector, rail)) for rail in (a,b)]
            for i in range(29):
                t = .001+.998*i/28
                start,end = [front_hair.bezier(edge,t) for edge in (inner,outer)]
                axis = end-start
                tangent = front_hair.bezier(inner,t+.001)-front_hair.bezier(inner,t-.001)
                normal = tangent.cross(axis).normalized()
                if normal.x < 0:
                    normal.negate()
                arch = rise*sin(.5*tau*t)
                row = []
                for j in range(11):
                    u = j/10
                    p = start.lerp(end,u) + normal*(4*u*(1-u)*arch)
                    n = (normal-axis.normalized()*((4-8*u)*arch/axis.length)).normalized()
                    p.x *= side
                    n.x *= side
                    data = struct.pack('<3h3bB2H3h4B4B',
                                       *(round(k*512) for k in p), *(round(k*127) for k in n),
                                       12,0,0,0,0,0,byte(u),byte(i/28),layer,64,0,0,0,0)
                    row.append(vertices.setdefault(data,len(vertices)))
                    if j and i:
                        indices.extend((prev[j-1],row[j-1],row[j],prev[j-1],row[j],prev[j]))
                prev = row


def neck():
    """Elliptical cross sections in jacket space. Flare into the jaw and nape."""
    # height, half width, front of throat, back of neck
    rings = [
        (42.35, 4.91, 4.37, -4.14), (43.4, 4.34, 4.19, -3.93),
        (44.6, 3.80, 3.96, -3.64), (45.8, 3.36, 3.66, -3.39),
        (46.7, 3.13, 3.49, -3.17), (47.7, 2.98, 3.38, -2.98),
        (48.5, 2.88, 3.29, -2.88), (49.2, 2.86, 3.24, -2.75),
        (49.8, 2.90, 3.32, -2.66), (50.3, 3.00, 3.53, -2.63),
        (50.7, 3.11, 3.74, -2.70), (51.1, 3.22, 4.16, -2.76),
        (51.6, 3.36, 4.77, -2.89), (52.3, 3.54, 5.17, -3.12),
        (53.1, 3.61, 5.39, -3.44), (54.1, 3.66, 5.28, -3.88),
        (55.3, 3.54, 4.98, -4.19), (56.6, 3.31, 4.63, -4.36),
    ]
    sides = 48
    points = []
    for y, radius, front, back in rings:
        # Blend into the wider upper neck above the collar. Keep the root
        # seated on the original shoulders through turns and flexion.
        upper = face_sculpt.ease((y-45.5)/3.)
        radius *= 1+0.13*upper
        front *= 1+0.105*upper
        back *= 1+0.105*upper
        points.append([Vector((radius*.949*sin(tau*j/sides), y,
                               (front+back+(front-back)*cos(tau*j/sides))*.5))
                       for j in range(sides)])
    start = len(vertices)
    for i, row in enumerate(points):
        for j, p in enumerate(row):
            tangent = row[(j+1)%sides]-row[j-1]
            axis = points[min(len(points)-1,i+1)][j] - points[max(0,i-1)][j]
            n = tangent.cross(axis).normalized()
            w = face_sculpt.ease((p.y-46.8)/7.0)
            data = struct.pack('<3h3bB2H3h4B4B',
                               *(round(k*512) for k in p), *(round(k*127) for k in n),
                               11,round(65535*(.5+.5*sin(tau*j/sides))),round(65535*p.y/60),
                               0,0,0,255,255,255,0,
                               bones.index('jacket'),bones.index('neck'),byte(w),0)
            k = vertices.setdefault(data,len(vertices))
            assert k == start+i*sides+j
            if i:
                nxt = start+i*sides+(j+1)%sides
                indices.extend((k-sides,nxt-sides,k,nxt-sides,nxt,k))


def mouth(mesh):
    # Both rims use the same coordinates as the skin. Fold the middle
    # rows into the mouth when the jaw opens.
    steps = 8
    for i, (top, bottom) in enumerate(face_sculpt.lining(mesh, bind)):
        for j in range(steps+1):
            t = j/steps
            u = i/(2*face_sculpt.corner)
            pos = [round((a+(b-a)*t)*512) for a,b in zip(top,bottom)]
            data = struct.pack('<3h3bB2H3h4B4B', *pos, 0,0,127,20,
                               round(65535*u),round(65535*t),0,0,0,
                               byte(u),255,byte(t),255,0,0,0,0)
            assert data not in vertices
            index = vertices.setdefault(data, len(vertices))
            if i and j:
                a = index - steps - 2
                indices.extend([a, a+1, index, a, index, index-1])


def eyes():
    # Material 13 is the curved opening between the two lids. Collapse its
    # rows to the lash line on a blink, keeping the iris fixed in head space.
    parts = [(13, 40, 10, None), (14, 40, 2, None)]
    parts.extend((14, 8, 4, lash) for lash in face_sculpt.lashes)
    for side in (-1, 1):
        for kind, steps, rows, lash in parts:
            first = len(vertices)
            for i in range(steps+1):
                for j in range(rows+1):
                    u, v = i/steps, j/rows
                    if lash:
                        start, end = lash[:2]
                        u, v = start + (end-start)*v, u
                    pos = face_sculpt.eye_point(u,v,kind,lash,side,False)
                    shut = face_sculpt.eye_point(u,v,kind,lash,side,True)
                    # Derive the normal from the same surface used for the eyelids.
                    x, y = abs(pos[0]), pos[1]
                    orbit = face_sculpt.orbit
                    dx = orbit(x+.01, y) - orbit(x-.01, y)
                    dy = orbit(x, y+.01) - orbit(x, y-.01)
                    n = Vector((-side*dx, -dy, .02)).normalized()
                    # Store the share of upper-lid lift separately from brush UVs.
                    # The fan spans both lids and converges at one shared tip.
                    top = 1.-v if kind == 13 else 1.
                    if lash and end == 1:
                        top = v+(1.-v)*min(1.,2*j/rows)
                    elif lash and not lash[-1]:
                        top = .028
                    data = struct.pack('<3h3bB2H3h4B4B',
                                       *(round(a*512) for a in pos),
                                       *(round(a*127) for a in n),kind,
                                       round(u*65535),round(v*65535),
                                       *(round((b-a)*2048) for a,b in zip(pos,shut)),
                                       0,0,0,round(255*top),0,0,0,0)
                    k = vertices.setdefault(data, len(vertices))
                    assert k == first + i*(rows+1)+j
                    if i and j:
                        a = k - rows - 2
                        indices.extend([a, a+1, k, a, k, k-1])


def skin_normals(mesh):
    """Diffuse the shading normals along rings without changing the silhouette."""
    cols = face_sculpt.columns
    ns = [v.normal.copy() for v in mesh.vertices]
    # The mouth and nose have tightly spaced loops. Smooth across more
    # rows than columns. Wrap each closed row, but never cross the poles.
    for _ in range(10):
        out = ns.copy()
        for j in range(cols, len(ns)-cols):
            c = j % cols
            left, right = j-1 if c else j+cols-1, j+1 if c+1 < cols else j-cols+1
            out[j] = ns[j]*.30 + (ns[left]+ns[right])*.13 + (ns[j-cols]+ns[j+cols])*.22
        ns = out
    return ns


def encode(obj):
    group = obj.users_collection[0].name[:2]
    if obj.name == 'Neck':
        return  # neck() builds continuous throat and nape rings in rig space.
    if obj.name.startswith(('Upper arm', 'Gilded cuff', 'Edge •', 'Jawline', 'Piping', 'Shawl')):
        # Arm skin, tapered strand edges, jaw contour and tunic seams are
        # supplied by the runtime. Detached wires used to float on side views.
        return
    if obj.name.startswith(('Side layers','Side wave','Temple flick','Wind swept wisp',
                            'Forelock','Center part','Cheek flick','Cheek wisps','Chin fringe',
                            'Face frame','Loose wave','Temple undercut','Long lock','Taper','Swept tendril')):
        return
    src = obj.data
    mat = src.materials[0]
    kind = materials.get(mat.name, 17)
    rgb = tuple(srgb(x) for x in mat.diffuse_color[:3])
    if kind in (13,14):
        return  # Rebuilt against the new sockets in eyes().
    if kind == 10:
        face_sculpt.shape(src)
        shading = skin_normals(src)
    elif obj.name == 'High collar':
        collar(src)
    elif kind != 12 and mat.name != 'Ivory' and not obj.name.startswith('Ear') and len(src.vertices) > 160:
        mod = obj.modifiers.new('Mobile', 'DECIMATE')
        mod.ratio = .48
        mod.use_collapse_triangulate = True
        # The mobile pass shades both sides. Avoid a second shell for each lock.
        for m in obj.modifiers:
            if m.type == 'SOLIDIFY':
                m.show_viewport = False
        src = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
    layer = src.uv_layers.active
    mask = src.color_attributes.get('Temple') or src.color_attributes.get('SoftEdge')
    normals = src.corner_normals
    packed = []
    for i, corner in enumerate(src.loops):
        j = corner.vertex_index
        p = src.vertices[j].co
        pos, joint, secondary, weight = bind(p, group, obj.name)
        uv = layer.data[i].uv if layer else (0, 0)
        n = shading[j] if kind == 10 else normals[i].vector
        normal = Vector((n.x, n.z, -n.y))
        if joint.endswith('Arm'):
            side = copysign(1, p.x)
            normal = Vector((n.x*.86+side*n.z*.51, n.z*.86-side*n.x*.51, -n.y))
        if normal.length_squared < 1e-8:
            normal = Vector((0, 0, 1))
        detail = (*rgb, byte(mask.data[j].color[0]) if mask else 255)
        if kind == 10:
            detail = (*(byte(w) for w in face_sculpt.weights(j)), detail[3])
        elif kind == 12:
            pos, detail = flow(obj.name, j, len(src.vertices), pos)
        elif obj.name == 'Tunic':
            detail = (*rgb, 0)
        elif obj.name.startswith('Ear'):
            detail = (*rgb, 64)
        data = struct.pack('<3h3bB2H3h4B4B',
                           *(round(k*512) for k in pos),
                           *(round(k*127) for k in normal.normalized()), kind,
                           *(round(max(0,min(1,k))*65535) for k in (uv[0], 1-uv[1])),
                           0,0,0,
                           *detail,
                           bones.index(joint), bones.index(secondary), byte(weight), 0)
        packed.append(vertices.setdefault(data, len(vertices)))
    for tri in src.loop_triangles:
        if obj.name == 'High collar' and max(tri.vertices) < 60:
            continue
        if kind == 10 and face_sculpt.in_opening(tri.vertices):
            continue
        ids = [packed[i] for i in tri.loops]
        if len(set(ids)) == 3:
            indices.extend(ids)
    if kind == 10:
        mouth(src)
    elif obj.name == 'High collar':
        collar_lining(src)
    elif obj.name == "Crown":
        crown_locks(src)


for obj in sorted(scene.objects, key=lambda o: o.name):
    if obj.type == 'MESH':
        encode(obj)
eyes()
parting()
fringe()
temple_panels()
neck()
assert len(vertices) < 65536
with target.open('wb') as f:
    f.write(struct.pack('<4s5I', b'XLS4', len(vertices), len(indices), *map(len,textures)))
    f.writelines(vertices.keys())
    f.write(struct.pack('<%dH' % len(indices), *indices))
    f.writelines(textures)
print('Xinglan', len(vertices), 'vertices', len(indices)//3, 'triangles', target.stat().st_size, 'bytes')
