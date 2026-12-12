// 栗栗 – local, deterministic, right-handed exercise rig. X lateral, Y down, Z forward.
// The torso rotates about the pelvis, feet stay planted, and the head stays level.
// A frame can be evaluated at any measured progress, including a long mid-set hold.
;(function () {
  'use strict'
  const { sin, cos, PI, sqrt, hypot, max, min, atan2, abs } = Math,
    tau = 2 * PI
  const clamp = (p, a = 0, b = 1) => max(a, min(b, p)),
    add = (a, b) => a.map((x, i) => x + b[i]),
    sub = (a, b) => a.map((x, i) => x - b[i]),
    mul = (a, k) => a.map((x) => x * k),
    dot = (a, b) => a.reduce((v, x, i) => v + x * b[i], 0),
    len = (a) => hypot(...a),
    unit = (a) => mul(a, 1 / max(0.0001, len(a)))
  const lerp = (a, b, k) => add(a, mul(sub(b, a), k))
  function bend(a, b, pole, r, s = r) {
    const off = sub(b, a),
      d = len(off),
      axis = unit(off)
    const across = unit(sub(pole, mul(axis, dot(axis, pole))))
    const q = (r * r - s * s + d * d) / (2 * d)
    return add(add(a, mul(axis, q)), mul(across, sqrt(max(0, r * r - q * q))))
  }
  const clips = [
    'bicep_curl',
    'hammer_curl',
    'lateral_raise',
    'front_raise',
    'dumbbell_shoulder_press',
    'squat',
    'bulgarian_split_squat',
    'bench_press',
    'crunch',
    'russian_twist',
    'idle',
    'rest',
  ]
  const sheets = {}
  const base = new URL('.', document.currentScript.src)
  const ready = Promise.all(
    ['face', 'coat', 'shoe'].map(async (key) => {
      const im = new Image()
      im.src = new URL(key + '.png', base)
      await im.decode()
      sheets[key] = im
    }),
  )
  // Keep the pelvic pivot and legs independent of the upper body's rotation.
  // The two angles describe a spinal curl and a seated axial turn respectively.
  function floorRig(clip, p, t) {
    const twist = clip === 'russian_twist'
    const yaw = twist ? 0.76 : 1.11
    const lean = twist ? -0.61 : -1.39 + 0.54 * p
    const turn = twist ? (2 * p - 1) * 0.96 : 0
    const project = ([x, y, z]) => [x * cos(yaw) + z * sin(yaw), y + 0.1 * (z * cos(yaw) - x * sin(yaw))]
    const hip = [0, -72, 0]
    const chest = (x, y, z) => {
      const depth = z * cos(turn) - x * sin(turn)
      return add(hip, [
        x * cos(turn) + z * sin(turn),
        y * cos(lean) + depth * sin(lean),
        -y * sin(lean) + depth * cos(lean),
      ])
    }
    const legs = [],
      arms = []
    for (const s of [-1, 1]) {
      const h = add(hip, [s * 52, 0, 0])
      const ankle = twist ? [s * 51, -126, 363] : [s * 82, -46, 268]
      const k = bend(h, ankle, [s * 0.05, -1, 0], 212, 210)
      legs.push({ h, k, ankle, s })
      const a = chest(s * 103, -221, 0)
      const w = twist ? chest(s * 21, -112, 230) : chest(s * 25, -201, 97)
      const b = bend(a, w, [s * 0.46, 1, -0.24], 140, 145)
      arms.push({ a, b, w, s })
    }
    const neck = chest(0, -276, 0)
    const roll = twist ? -0.13 : lean + 0.36
    const face = add(project(neck), [41 * sin(roll), -41 * cos(roll)])
    return {
      clip,
      p,
      t,
      project,
      arms,
      legs,
      hip,
      neck,
      face,
      yaw,
      lean,
      roll,
      floor: true,
      breath: 0,
      straight: false,
      shift: twist ? -31 : 51,
      shiftY: twist ? 277 : 219,
      scale: twist ? 1.045 : 0.91,
    }
  }

  function rig(clip, p, t = 0) {
    if (clip === 'crunch' || clip === 'russian_twist') return floorRig(clip, p, t)
    const squat = clip === 'squat',
      press = clip === 'dumbbell_shoulder_press',
      lateral = clip === 'lateral_raise'
    const straight = press || lateral || clip === 'idle',
      front = clip === 'front_raise',
      hammer = clip === 'hammer_curl'
    const split = clip === 'bulgarian_split_squat',
      bench = clip === 'bench_press',
      idle = clip === 'idle',
      rest = clip === 'rest'
    const yaw = straight
      ? 0
      : split
        ? 1.075
        : rest
          ? 0.78
          : squat
            ? 1.035
            : front
              ? 1.02
              : hammer
                ? 0.76
                : 0.94
    const co = cos(yaw),
      si = sin(yaw)
    const az = (x, z) => x * co + z * si
    const tilt = 0.075
    const project = ([x, y, z]) =>
      bench
        ? [0.81 * z - 0.58 * x, y - 0.16 * (0.81 * x + 0.58 * z)]
        : [az(x, z), y + tilt * (z * co - x * si)]
    const lean = bench
      ? -PI / 2
      : split
        ? 0.06 + 0.205 * p
        : rest
          ? 0.2 - 0.19 * p
          : squat
            ? 0.035 + 0.525 * p
            : 0.009
    const hip = bench
      ? [0, -251, 0]
      : split
        ? [0, -432 + 183 * p, -15 - 29 * p]
        : rest
          ? [0, -255, -38]
          : [0, -459 + (squat ? 226 * p : 0), squat ? -8 - 114 * p : 0]
    const breath = sin(t * 2.45) * 1.6
    const local = (x, y, z = 0) =>
      add(hip, [x, y * cos(lean) + z * sin(lean), -y * sin(lean) + z * cos(lean)])
    const neck = local(0, -276 + breath, 3),
      face = bench ? [-315, -257] : add(project(neck), [straight ? 0 : 6, -43])
    const arms = [],
      legs = []
    for (const side of [-1, 1]) {
      const h = add(hip, [side * 53, 0, 0]),
        ankle = [side * (squat ? 139 : 117), -46, 0]
      if (split) {
        ankle[0] = side * 79
        ankle[2] = side < 0 ? 139 : -328
        if (side > 0) ankle[1] = -207
      }
      if (rest || bench) {
        ankle[0] = side * 135
        ankle[2] = rest ? 151 + side * 13 + 28 * p : 287
      }
      const k = bend(
        h,
        ankle,
        split && side > 0
          ? [0.12, 1, 0.48]
          : rest || bench
            ? [side * 0.27, -1, 0.46]
            : [side * (squat ? 0.14 : 0.18), 0, 1],
        212,
        210,
      )
      legs.push({ h, k, ankle, s: side })
      const a = local(side * (straight ? 92 : 106), -222 + breath, 0)
      if (!straight && side === -1) {
        a[1] -= 6 + (squat ? 41 * p : 0)
        a[0] -= squat ? 17 : 10
      }
      let b, w, axis
      if (bench) {
        a[1] = side < 0 ? -217 : -251
        a[2] = side < 0 ? -333 : -201
        w = [side * 170, -468 + 137 * p, -216 + 96 * p]
        b = bend(a, w, [side, 1, 0.51], 143, 151)
      } else if (idle) {
        if (side > 0) {
          const raise = 0.27 + 1.56 * sin(1.58 * p)
          const sweep = 0.22 + 2.41 * sin(1.5 * p) - 0.65 * sin(4.79 * p)
          b = add(a, [136 * sin(raise), 136 * cos(raise), -45])
          w = add(b, [144 * sin(sweep), 144 * cos(sweep), 42])
        } else {
          w = local(-99, -21, 47)
          b = bend(a, w, [-1, 0.24, 0.18], 143, 151)
        }
      } else if (rest) {
        w = local(side * (93 + 46 * p), -43 - 174 * p, 151 - 85 * p)
        b = bend(a, w, [side, 0.82, -0.2], 143, 150)
      } else if (split) {
        if (side === -1) {
          a[1] -= 19 * p
          a[0] -= 12
        }
        w = local(12 * side, -176, 145)
        b = bend(a, w, [side * 0.24, 1, -0.19], 143, 150)
      } else if (press) {
        w = add(a, [side * (142 - 78 * p), -50 - 230 * p, 32 - 22 * p])
        b = bend(a, w, [side, 0.72, -0.26], 143, 151)
        axis = [1, -0.025 * side, 0.18 * side]
      } else if (squat) {
        w = add(hip, [22 * side, -186 + 18 * p, 150 + 119 * p])
        b = bend(a, w, side > 0 ? [0.03, 1, -0.64] : [-0.4, 1, 0.14], 143, 150)
        axis = [0, 1, 0]
      } else if (lateral || front) {
        const theta = 0.125 + p * (front ? 1.38 : 1.48)
        const dir = front ? [side * 0.16, 0, 0.987] : [side * 0.97, 0, 0.243]
        const delta = (angle, k) => add(mul(dir, k * sin(angle)), [0, k * cos(angle), 0])
        b = add(a, delta(theta, 143))
        w = add(b, delta(theta + (front ? 0.15 : -0.11), 150))
        axis = front ? [1, 0, 0.1 * side] : [0.18 * side, 0.045, 1]
      } else {
        const angle = 0.145 + 2.235 * p
        b = add(a, [side * 20, 140, 7])
        w = add(b, [side * 11, 149 * cos(angle), 149 * sin(angle)])
        axis = hammer ? [0.07 * side, -sin(angle), cos(angle)] : [1, 0.07 * side, 0.076]
      }
      arms.push({ a, b, w, axis, s: side })
    }
    return {
      p,
      t,
      clip,
      project,
      arms,
      legs,
      face,
      neck,
      hip,
      yaw,
      straight,
      lean,
      breath,
      squat,
      press,
      hammer,
      front,
      lateral,
      idle,
      rest,
      bench,
      split,
      roll: bench ? -1.51 : 0,
      shiftY: bench ? 298 : rest ? 364 : press ? 516 : 465,
      shift: bench ? 12 : rest ? 16 : straight ? 0 : squat ? 20 : front ? -23 : 0,
      scale: bench ? 0.934 : rest ? 1.19 : press ? 0.919 : 1,
    }
  }
  let g
  const edge = '#382235',
    skinInk = '#632d32',
    hairEdge = '#171326',
    clothEdge = '#102431'
  function path(d, fill, stroke, w = 2.4) {
    const shape = typeof d === 'string' ? new Path2D(d) : d
    if (fill) {
      g.fillStyle = fill
      g.fill(shape)
    }
    if (stroke && w > 0) {
      g.strokeStyle = stroke
      g.lineWidth = w
      g.stroke(shape)
    }
    return shape
  }
  function line(d, col, w = 2) {
    path(d, null, col, w)
  }
  function oval(x, y, rx, ry, fill, stroke, w) {
    const s = new Path2D()
    s.ellipse(x, y, rx, ry, 0, 0, tau)
    return path(s, fill, stroke, w)
  }
  function stops(x1, y1, x2, y2, ...colors) {
    const c = g.createLinearGradient(x1, y1, x2, y2)
    colors.forEach((v, i) =>
      Array.isArray(v) ? c.addColorStop(...v) : c.addColorStop(i / (colors.length - 1), v),
    )
    return c
  }
  function at(x, y, r = 0, s = 1, j = s) {
    g.save()
    g.translate(x, y)
    if (r) g.rotate(r)
    g.scale(s, j)
  }
  const end = () => g.restore()
  function limb(a, b) {
    const [x, y] = sub(b, a)
    at(...a, atan2(-x, y))
    return hypot(x, y)
  }
  function ink(d, f, s, w, cb) {
    const sh = path(d, f)
    g.save()
    g.clip(sh)
    cb()
    g.restore()
    path(sh, null, s, w)
  }
  function tex(name, x, y, w, h, u, v, width, height) {
    g.drawImage(sheets[name], x, y, w, h, u, v, width, height)
  }
  const flesh = (r, far = false) =>
    stops(
      -r,
      0,
      r,
      0,
      ...(far ? ['#bd6147', '#e89065', '#eba276', '#ffc89f'] : ['#e47f50', '#ffbf91', '#ffd1a5', '#ffb284']),
    )
  const shadowSkin = '#bd5742',
    cream = '#fff4db'
  function legs(R, L) {
    const { project: P, straight, squat } = R
    const h = P(L.h),
      k = P(L.k),
      a = P(L.ankle),
      s = L.s,
      far = !straight && s === 1,
      side = straight ? s : -1
    const shin = limb(k, a)
    const shade = far ? '#b6583c' : '#d9714e'
    const sh =
      'M-30 -3 Q-26 -37 23 -16 Q34 -8 28 23 C26 51 34 58 20 ' +
      (shin - 43) +
      ' Q18 ' +
      (shin - 30) +
      ' 18 ' +
      (shin + 8) +
      ' L-18 ' +
      (shin + 10) +
      ' C-15 ' +
      shin * 0.64 +
      ' -43 85 -30 -3Z'
    ink(sh, flesh(37, far), skinInk, 2.6, () => {
      path('M-23 -8 Q-7 36 -10 46 C-15 78 -8 135 -7 180 L-45 190 -45 -18Z', shade)
      path('M-3 46 C22 70 8 110 4 121 Q6 92 -3 46Z', '#ffe1ba8c')
    })
    at(0, shin)
    path(
      'M-24 -65 Q0 -59 24 -65 Q27 -54 22 -45 L22 6 Q-4 20 -22 11 L-23 -34 Q-28 -46 -24 -65Z',
      stops(-25, 0, 22, 0, '#ba9d9b', '#fff4e4', '#fffdf3', '#e5d9d6'),
      edge,
      2.2,
    )
    line('M-23 -55 Q-1 -50 22 -55', '#f87d2d', 5)
    line('M-23 -46 Q0 -42 21 -46', '#f87d2d', 2)
    for (let x = -16; x <= 18; x += 6) line('M' + x + ' -37 l0 30', '#68555c28', 1.1)
    end()
    end()
    at(...a, R.split && s > 0 ? 0.92 : 0, straight || far ? s : 1, 1)
    if (straight) tex('shoe', 987, 192, 720, 520, -43, -35, 108, 86)
    else if (far) tex('shoe', 987, 192, 720, 520, -46, -34, 117, 86)
    else tex('shoe', 42, 206, 835, 459, -48, -23, 140, 80)
    end()
    const thigh = limb(h, k)
    const q = thigh
    const fg =
      'M-51 -9 C-56 ' +
      q * 0.34 +
      ' -33 ' +
      q * 0.65 +
      ' -32 ' +
      (q - 20) +
      ' C-33 ' +
      (q + 15) +
      ' -25 ' +
      (q + 28) +
      ' 4 ' +
      (q + 28) +
      ' Q31 ' +
      (q + 26) +
      ' 32 ' +
      q +
      ' C41 ' +
      q * 0.7 +
      ' 72 ' +
      q * 0.2 +
      ' 48 -7 Q0 -26 -51 -9Z'
    ink(fg, flesh(59, far), skinInk, 2.5, () => {
      path(
        'M-58 -1 L55 18 L49 67 Q3 84 -25 99 Q-21 ' + (q - 17) + ' -6 ' + (q + 31) + ' L-69 ' + (q + 26) + 'Z',
        shade,
      )
      oval(8, q - 13, 22, 16, '#f18e6630')
      line('M6 ' + (q + 23) + ' q12 -2 15 -9', '#ec8d67', 2.6)
      path('M31 71 Q36 107 14 ' + (q - 45) + ' Q20 103 31 71', '#ffebcc75')
    })
    // Continuous patella and the leading edge of the shin share the skin highlight.
    const tib = sub(a, k),
      thighAxis = atan2(k[0] - h[0], k[1] - h[1])
    const tx = tib[0] * cos(thighAxis) - tib[1] * sin(thighAxis)
    const ty = tib[0] * sin(thighAxis) + tib[1] * cos(thighAxis)
    at(0, q, atan2(-tx, ty))
    path(
      'M-24 33 Q-21 11 -25 -3 Q-13 -20 15 -16 L26 5 Q20 37 21 49 Q10 36 -2 41Z',
      stops(
        -26,
        0,
        31,
        0,
        far ? '#b55839' : '#db764a',
        far ? '#de875c' : '#feb883',
        far ? '#f4aa78' : '#ffcca1',
      ),
    )
    line('M-14 5 Q-4 10 5 7', far ? '#c06642' : '#d9754e', 2.5)
    end()
    end()
  }
  function shorts(R, L) {
    const a = R.project(L.h),
      k = R.project(L.k),
      s = L.s
    const l = limb(a, k)
    const side = R.straight ? s : -1
    g.scale(side, 1)
    const bottom = min(94, l * 0.47),
      back = !R.straight && s === 1
    const color = back ? '#102b37' : '#20505c'
    path(
      'M-47 0 Q-54 38 -49 ' + bottom + ' Q1 ' + (bottom + 17) + ' 51 ' + bottom + ' L54 8Z',
      stops(-55, 0, 57, 0, '#112939', '#1a3d4d', '#20495a', '#153343'),
      clothEdge,
      2,
    )
    const b = bottom - 22
    const hem =
      'M-55 ' + (b - 4) + ' Q-14 ' + (b + 14) + ' 31 ' + (b - 6) + ' Q57 ' + (b - 19) + ' 59 ' + (b - 42)
    ink(
      hem + ' L50 -19 Q26 -51 -39 -49 L-54 -8 Q-63 30 -55 ' + (b - 4) + 'Z',
      stops(-56, 0, 51, 0, '#102a37', color, '#306275', color),
      clothEdge,
      2,
      () => {
        path('M-47 4 Q-19 30 -22 52 L-12 42 L0 48 L-31 -3Z', '#0d253499')
        path('M43 16 Q25 19 12 39 L29 27 L18 42 Q36 34 43 16Z', '#588594ad')
        path('M-33 40 Q-13 58 18 48 Q5 60 -33 40Z', '#10243580')
      },
    )
    line(hem, '#e4c9ae', 7.4)
    line(hem, '#fff3de', 5)
    line('M57 ' + (b - 40) + ' Q48 8 29 -17', cream, 5)
    end()
  }

  function trunk(R) {
    const { hip, project: P, straight, breath, lean } = R
    const angle = atan2(sin(R.yaw) * sin(lean), cos(lean))
    at(...P(hip), angle)
    const r = straight ? 105 : 95
    at(0, 0, 0, r / 100, 1)
    path(
      'M-97 28 Q-109 -2 -91 -32 L-77 -72 L79 -70 Q91 -25 102 18 Q68 50 22 47 L-6 42 Q-77 57 -97 28Z',
      stops(-100, 0, 100, 0, '#163541', '#2b5866', '#1c4354', '#163949'),
      clothEdge,
      2.4,
    )
    line('M-80 -48 Q-11 -25 82 -46', '#102735', 9)
    end()
    end()
  }
  function jersey(R) {
    const { hip, project: P, straight, breath, lean } = R
    const a = atan2(sin(R.yaw) * sin(lean), cos(lean))
    at(...P(hip), a)
    const h = 290 - breath
    if (straight) tex('coat', 1068, 24, 505, 842, -95, -38 - h, 190, h + 9)
    else tex('coat', 205, 20, 574, 855, -116, -36 - h, 218, h + 9)
    at(0, breath, 0, straight ? 1 : 0.94, 1)
    const neck = straight
      ? 'M-28 -337 Q-23 -299 -36 -283 Q0 -257 35 -283 Q22 -315 28 -349 L25 -362 L-27 -364Z'
      : 'M-21 -348 Q-16 -309 -18 -283 Q-3 -268 26 -265 Q30 -274 25 -285 L34 -350Z'
    ink(neck, stops(-19, -321, 31, -282, '#b8543d', '#eb8950', '#ffd1a0'), skinInk, 2.4, () => {
      path('M-41 -300 L14 -274 L12 -300 L51 -334 L-39 -374Z', '#ac4c39')
    })
    end()
    end()
  }
  function armUpper(R, L, far) {
    const { project: P } = R
    const a = P(L.a),
      b = P(L.b)
    const h = limb(a, b)
    const shape =
      'M-31 -7 C-39 39 -31 ' +
      h * 0.52 +
      ' -23 ' +
      (h - 12) +
      ' Q-22 ' +
      (h + 24) +
      ' 0 ' +
      (h + 21) +
      ' Q21 ' +
      (h + 21) +
      ' 22 ' +
      h +
      ' Q23 ' +
      (h - 11) +
      ' 28 ' +
      (h - 41) +
      ' C34 ' +
      h * 0.45 +
      ' 37 30 32 -7Z'
    ink(shape, flesh(38, far), skinInk, 2.45, () => {
      path(
        'M-34 2 L40 4 L34 52 Q17 56 -13 50 L-18 72 Q-12 ' +
          (h - 7) +
          ' 4 ' +
          (h + 23) +
          ' L-32 ' +
          (h + 16) +
          'Z',
        far ? '#b65138' : '#da6a44',
      )
      path('M16 54 Q31 70 12 ' + (h - 32) + ' Q17 81 16 54Z', '#ffe3bba9')
    })
    const sl = 'M-39 46 Q-43 27 -38 -7 Q-32 -38 0 -39 Q29 -38 36 -10 Q44 16 38 46 Q1 38 -39 46Z'
    ink(sl, stops(-40, 0, 41, 0, '#272435', '#4a414e', '#393442', '#222033'), edge, 2.55, () => {
      path('M-50 9 L-21 -29 Q-30 -2 -17 4 L-22 34 L11 19 L-6 37 L47 35 L45 54 L-47 49Z', '#262332')
      path('M-26 -22 Q14 -48 30 -5 Q8 -26 -26 -22', '#766879')
      line('M-42 39 Q-16 30 44 39', '#746679', 2)
    })
    end()
  }
  function forearm(R, L, far) {
    const { project: P } = R
    const b = P(L.b),
      w = P(L.w),
      h = limb(b, w)
    const lower =
      'M-21 4 Q-25 -18 -4 -21 Q14 -26 22 -3 C27 ' +
      h * 0.25 +
      ' 23 ' +
      h * 0.4 +
      ' 15 ' +
      (h - 22) +
      ' L15 ' +
      h +
      ' L-15 ' +
      h +
      ' Q-17 ' +
      (h - 22) +
      ' -23 ' +
      h * 0.48 +
      ' Q-28 ' +
      h * 0.24 +
      ' -21 4Z'
    ink(lower, flesh(25, far), skinInk, 2.35, () => {
      path(
        'M-15 -18 Q-10 40 -4 ' + (h - 36) + ' L13 ' + (h + 5) + ' L-32 ' + h + ' L-34 -24Z',
        far ? '#b8563b' : '#dd784c',
      )
      path('M9 3 Q22 35 10 ' + h * 0.68 + ' Q13 43 9 3', '#fff1cb70')
      line('M-12 -10 Q-4 -14 1 -10', '#c17058', 1.4)
    })
    oval(0, 0, 20.4, 19.3, far ? '#dc875d' : '#fba979')
    // Conceal the cap where the continuous skin meets at the elbow.
    const v = sub(P(L.a), b),
      q = sub(w, b),
      theta = atan2(-q[0], q[1])
    const adj = [v[0] * cos(theta) + v[1] * sin(theta), v[1] * cos(theta) - v[0] * sin(theta)]
    at(0, 0, atan2(-adj[0], adj[1]))
    path(
      'M-18 29 Q-24 -8 0 -17 Q21 -12 18 28 L9 25 Q0 21 -18 29',
      stops(-21, 0, 24, 0, ...(far ? ['#dc835b', '#e99066', '#f8ae78'] : ['#ef915d', '#ffbd89', '#ffcf9f'])),
    )
    end()
    at(0, h - 41)
    const band =
      L.s === 1 ? ['#a397a0', '#fdf3ed', '#faf3eb', '#aba1a4'] : ['#0e2632', '#1e4f5d', '#276071', '#0c2a34']
    path('M-21 -13 Q0 -8 20 -13 L18 13 Q-2 19 -18 13Z', stops(-20, 0, 20, 0, ...band), edge, 2)
    line('M-18 -8 Q-3 -3 16 -8', '#ffffff50', 1.6)
    end()
    end()
  }
  function plate(x, r, k, d, show, dir) {
    at(x, 0)
    const f = r * k,
      w = dir * d
    const pal = stops(0, -r, 0, r, '#312c37', '#716a70', '#44414b', '#282533', '#171725')
    path('M0 ' + -r + ' H' + w + ' V' + r + ' H0Z', pal, '#201923', 2)
    oval(0, 0, f, r, pal)
    oval(w, 0, f, r, show ? '#34303a' : '#403d49', '#231a28', 2.6)
    if (show) {
      g.save()
      g.globalAlpha *= clamp(k / 0.17)
      oval(
        w + dir * 1.8,
        0,
        f * 0.78,
        r * 0.78,
        stops(0, -r, 0, r, '#ffb15c', '#f87219', '#d94410'),
        '#211c25',
        2.3,
      )
      oval(w + dir * 2, 0, f * 0.38, r * 0.38, '#ad380b', '#fa9146', 1.6)
      oval(w + dir * 2, 0, f * 0.214, r * 0.214, '#383344', '#712d13', 1.3)
      g.restore()
    }
    line('M0 ' + (-r + 3) + ' h' + w, '#afa3a2', 2)
    end()
  }
  function fist(far, side) {
    at(0, 0, 0, side, 1)
    ink(
      'M-24 -12 Q-20 -23 -10 -24 Q-5 -27 1 -23 Q6 -25 11 -21 Q19 -22 22 -13 L23 8 Q20 21 6 23 L-13 20 Q-24 17 -24 7Z',
      flesh(24, far),
      skinInk,
      2.5,
      () => {
        path('M-24 3 Q-7 11 24 2 L28 23 L-25 26Z', '#bc5c41')
        line('M-12 -19 L-12 -3 M0 -21 L0 -6 M11 -18 L12 -4', '#b25a47', 1.9)
        line('M-17 -16 L-15 -17 M-7 -18 L-4 -19 M5 -17 L7 -17', '#ffe6b8', 3.1)
      },
    )
    path(
      'M-20 15 Q-29 9 -26 -2 Q-25 -12 -17 -9 L-9 0 Q1 6 1 11 Q-4 19 -17 12',
      far ? '#df8053' : '#ffb77e',
      skinInk,
      2.25,
    )
    end()
  }
  function dumbbell(R, L, far) {
    const c = R.project(L.w),
      axis = unit(L.axis),
      v = R.project(axis)
    const dep = cos(R.yaw) * axis[2] - sin(R.yaw) * axis[0]
    let theta = atan2(v[1], v[0])
    const scale = R.lateral ? 0.95 : 1
    at(...c, theta, scale)
    const k = clamp(abs(dep), 0.016, 1),
      q = clamp(len(v), 0.35, 1)
    const half = 36 * q + 6
    path(
      'M' + -half + ' -9 h' + 2 * half + ' v18 h' + -2 * half + 'Z',
      stops(0, -9, 0, 10, '#27243a', '#e3ddde', '#55505b', '#262333'),
      '#281c2c',
      1.8,
    )
    const dir = dep < 0 ? -1 : 1
    plate(-dir * half, 35, k, 28 * q, false, -dir)
    fist(far, L.s)
    plate(dir * half, 35, k, 28 * q, true, dir)
    end()
  }
  function goblet(R) {
    const c = lerp(R.project(R.arms[0].w), R.project(R.arms[1].w), 0.5)
    at(...c, PI / 2 - 0.03)
    path('M-57 -11 H60 V11 H-57Z', stops(0, -11, 0, 11, '#493c4a', '#62565d', '#312b35'), edge, 2.6)
    plate(-43, 42, 0.16, 28, true, -1)
    plate(44, 42, 0.16, 28, false, 1)
    end()
    for (const L of R.arms.slice().reverse()) {
      const hand = R.project(L.w)
      at(...hand, L.s < 0 ? -1.25 : 0.91, 0.91, 0.92)
      fist(L.s > 0, L.s)
      end()
    }
  }

  function equipment(R) {
    if (R.bench || R.rest || R.split) {
      const [x, y, w] = R.bench ? [-420, -188, 560] : R.rest ? [-216, -190, 321] : [-374, -163, 181]
      at(x, y)
      for (const a of [26, w - 53])
        path('M' + a + ' 12 h28 v' + (-y - 12) + ' h-28Z', '#373343', '#1b1a24', 3)
      path(
        'M0 0 q0 -8 9 -8 h' + (w - 18) + ' q9 0 9 8 V26 H0Z',
        stops(0, -5, 0, 26, '#726879', '#343442'),
        '#201d2d',
        3,
      )
      line('M2 22 H' + (w - 2), '#fd8234', 7)
      end()
    }
  }
  function hand(R, L) {
    const atHand = R.project(L.w)
    if (R.idle && L.s === 1) {
      const v = sub(atHand, R.project(L.b))
      at(...atHand, atan2(v[0], -v[1]))
      path(
        'M-17 5 Q-41 -15 -38 -21 Q-36 -28 -23 -18 L-20 -15 L-28 -46 Q-27 -59 -19 -51 L-11 -25 L-14 -58 Q-10 -70 -3 -58 L1 -25 L3 -61 Q9 -69 13 -60 L12 -24 L19 -51 Q27 -60 28 -46 L23 -14 Q22 9 7 13 Q-9 16 -17 5Z',
        flesh(24),
        skinInk,
        2.3,
      )
      line('M-19 -13 Q-1 -10 -7 4', '#cd6a4a', 2)
      end()
    } else {
      at(...atHand, R.split ? -1.2 : 0)
      fist(false, L.s)
      end()
    }
  }
  function bar(R, near) {
    const c = R.project([0, R.arms[0].w[1], R.arms[0].w[2]])
    const endcap = R.project([near ? -270 : 270, R.arms[0].w[1], R.arms[0].w[2]])
    const vec = sub(endcap, c)
    const angle = atan2(vec[1], vec[0])
    at(...c, angle)
    const w = len(vec)
    path('M-2 -9 H' + (w + 36) + ' V9 H-2Z', stops(0, -9, 0, 9, '#887f85', '#f5eee3', '#91888e'), edge, 2)
    plate(w, 73, 0.76, 24, near, 1)
    end()
    hand(R, R.arms[near ? 0 : 1])
  }
  function headPlace(R) {
    return [R.face[0], R.face[1] + (R.press ? -1.6 * R.p : 1.45 * R.p) + 0.85 * cos(2.5 * R.t)]
  }
  function tail(R, m) {
    const wave = sin(2.3 * R.t + 0.34),
      eddy = sin(3 * R.t + 1.1)
    const theta = (R.straight ? -0.18 : 0.07) + wave * 0.045 + clamp(m, -0.75, 0.75) * 0.35
    const flick = eddy * 7 + 35 * m
    at(...headPlace(R))
    at(R.straight ? -21 : -35, -140, theta)
    for (let layer = 0; layer < 3; layer++) {
      at(
        layer * 8 - 12,
        layer * -5,
        layer * 0.145 - 0.14 + sin(R.t * 2.6 + layer) * 0.032,
        1 - layer * 0.08,
        1 - layer * 0.125,
      )
      const c = layer === 2 ? '#41407d' : layer === 1 ? '#292754' : '#1d1b3f'
      const locks =
        'M17 3 C-33 -46 -79 -2 -100 51 C-138 139 -221 119 -210 ' +
        (213 + flick) +
        ' C-209 ' +
        (248 + flick) +
        ' -179 ' +
        (263 + flick) +
        ' -163 ' +
        (259 + flick) +
        ' C-212 ' +
        (225 + flick) +
        ' -151 ' +
        (197 + flick) +
        ' -110 179 C-103 214 -121 246 -83 ' +
        (271 + flick) +
        ' C-111 215 -62 195 -51 137 C-50 182 -26 175 -27 221 C-10 188 -40 152 -24 88 Q-7 33 17 3Z'
      ink(locks, stops(-171, 187, -43, 14, '#1d1d40', c, '#26254c'), hairEdge, 2.7, () => {
        path('M-112 71 C-86 42 -68 10 -5 17 C-59 16 -63 72 -98 85 L-73 63 L-87 68 L-65 40Z', '#7373cb65')
        path('M-196 184 C-146 149 -78 141 -53 67 C-55 145 -142 192 -196 195Z', '#14163688')
        line('M-176 191 C-112 159 -57 114 -39 58', '#53548f', 2)
        line('M-172 206 C-76 164 -91 132 -47 133', hairEdge, 1.9)
        line('M-19 1 Q-68 -5 -104 94', '#9493f970', 3.6)
      })
      end()
    }
    line('M14 10 C-128 -95 -114 154 -199 119 C-215 116 -215 101 -206 95', '#383967', 2.2)
    line('M-30 59 C-50 163 -13 190 -47 226', '#24224e', 2.3)
    at(0, 4, 0.05 - 0.18 * m + 0.047 * eddy)
    const tip = flick * 0.86
    ink(
      'M8 1 C-51 60 -133 -8 -185 ' +
        (69 + tip) +
        ' Q-154 ' +
        (44 + tip) +
        ' -145 ' +
        (77 + tip) +
        ' C-107 30 -48 98 8 1Z',
      stops(-175, 68, -4, 6, '#f3730d', '#ff9d09', '#ff5700'),
      '#862a13',
      2,
      () => {
        path('M-98 7 L-53 47 L-45 51 L-63 8Z', '#c62a07')
        line('M-137 37 C-101 20 -42 53 8 1', '#ffdc66', 2.2)
      },
    )
    at(0, 0, -0.09 * wave)
    path(
      'M9 7 C-16 31 -4 69 -55 ' +
        (118 + tip) +
        ' L-37 ' +
        (105 + tip) +
        ' L-32 ' +
        (132 + tip) +
        ' Q9 74 9 7Z',
      '#f87509',
      '#863010',
      2,
    )
    end()
    end()
    end()
    end()
  }
  function face(R, expression) {
    const f = R.straight
    at(...headPlace(R), 0, 0.231)
    at(f ? -1347 : -474, f ? -725 : -710)
    if (f) tex('face', 1020, 66, 650, 760, 1020, 66, 650, 760)
    else tex('face', 180, 62, 698, 759, 180, 62, 698, 759)
    const wink = expression === 2 || expression === 3
    const closed = expression === 1 || expression === 4
    if (expression >= 2) {
      at(f ? 1345 : 590, f ? 690 : 678, f ? 0 : 0.162)
      path('M-54 -4 Q-12 12 53 -2 Q8 67 -54 -4Z', '#992837', '#481a22', 6)
      line('M-14 23 Q1 29 21 21', '#ff8c71', 7)
      end()
    }
    if (closed || wink) {
      const eyes = f
        ? [
            [1241, 546, 1, 0],
            [1439, 546, 0.98, 0],
          ]
        : [
            [502, 533, 1, 0.19],
            [681, 552, 0.61, -0.37],
          ]
      for (const [i, [x, y, s, a]] of eyes.entries()) {
        if (wink && i !== expression - 2) continue
        at(x, y, a, s, 1)
        path(
          'M-93 -33 Q-72 -61 -2 -45 Q69 -50 86 0 L82 29 Q31 51 -42 37 L-61 9Z',
          stops(0, -44, 0, 43, '#da704d', '#fda579', '#ffbc92'),
        )
        line('M-77 -15 Q-24 39 64 -1 Q16 20 -29 15', '#391521', 12)
        line('M-47 4 L-65 10', '#371524', 6)
        end()
      }
    }
    end()
    end()
  }

  function back(R) {
    const [near, far] = R.arms
    equipment(R)
    legs(R, R.legs[1])
    trunk(R)
    shorts(R, R.legs[1])
    legs(R, R.legs[0])
    shorts(R, R.legs[0])
    armUpper(R, far, true)
    if (R.bench) {
      forearm(R, far, true)
      bar(R, false)
    } else if (!R.idle) {
      forearm(R, far, !R.straight)
      if (R.rest || R.split || R.floor) hand(R, far)
      else if (!R.squat) dumbbell(R, far, true)
    }
    jersey(R)
    if (!R.bench) armUpper(R, near, false)
    if (R.idle) {
      forearm(R, near, false)
      hand(R, near)
    }
  }
  function frontLayer(R) {
    const [near, far] = R.arms
    if (R.idle) {
      forearm(R, far, false)
      hand(R, far)
    } else if (R.bench) {
      armUpper(R, near, false)
      forearm(R, near, false)
      bar(R, true)
    } else {
      forearm(R, near, false)
      if (R.squat) goblet(R)
      else if (R.rest || R.split || R.floor) hand(R, near)
      else dumbbell(R, near, false)
    }
  }
  function setup(ctx) {
    g = ctx
    g.save()
    g.lineJoin = 'round'
    g.lineCap = 'round'
  }
  function draw(ctx, w, h, clip, p, layer = 'complete') {
    const R = rig(clip, clamp(p))
    const s = (Math.min(w, h) / 1036) * R.scale
    setup(ctx)
    g.clearRect(0, 0, w, h)
    g.translate(w * 0.5 + R.shift * s, h * 0.5 + s * R.shiftY)
    g.scale(s, s)
    function portrait(fn) {
      at(...headPlace(R), R.roll)
      fn({ ...R, face: [0, -0.85], press: false, p: 0 }, 0)
      end()
    }
    if (layer === 'complete') portrait(tail)
    if (layer !== 'front') back(R)
    if (layer === 'complete') portrait(face)
    if (layer !== 'back') frontLayer(R)
    end()
    const [x, y] = headPlace(R)
    const hand = R.project(R.arms[R.idle ? 1 : 0].w)
    return {
      x: 60 + ((R.shift + x) * 120 * s) / w,
      y: 60 + ((R.shiftY + y) * 120 * s) / w,
      scale: (120 * s) / w,
      roll: R.roll,
      yaw: R.straight ? 0 : 1,
      frontX: (hand[0] * 120 * s) / w,
      frontY: (hand[1] * 120 * s) / w,
    }
  }
  function headTile(ctx, n, size) {
    setup(ctx)
    const k = size / 160
    g.scale(k, k)
    g.translate(115, 62)
    g.scale(0.255, 0.255)
    const R = { straight: n < 26 ? n >= 13 : n >= 31, face: [0, -0.85], p: 0, t: 0 }
    if (n < 26) tail(R, ((n % 13) - 6) / 8)
    else face(R, (n - 26) % 5)
    end()
  }
  window.Lili = { draw, ready, headTile, clips }
})()
