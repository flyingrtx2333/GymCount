extension CompanionRenderer {
    // Interpolated into the Metal source before the depth, fill and ink passes.
    // All three passes use the same head-space correction and strand guides.
    static let angleShapes = """
    // A lock follows a cubic centreline in the head's sagittal plane.
    float3 sweepLock(float t, float3 a, float3 b, float3 c, float3 d) {
        float u = 1.-t;
        return u*u*(a*u+3.*b*t)+t*t*(3.*c*u+d*t);
    }

    // Keep the near and far ends in depth order as the view passes
    // the forehead. The three-quarter sweep and side sweep overlap.
    void comb(thread Input &v, float4 turn, float forward) {
        float3 p = v.position.xyz;
        float s = turn.x, a = turn.y;
        bool left = v.tint.w*255. < 36.5;
        float u = v.tint.r, t = v.tint.g, lock = v.tint.b*255.;
        // See fringe.py and export.py for atlas and lock indices.
        // 36/37 are painted locks, 44 the hairline and 48 the long curls.
        if (abs(v.tint.w*255.-44.) < .5) {
            p.x -= s*a*5.42;
            p.y -= .06*a;
            p.z -= .031*(p.x*p.x-v.position.x*v.position.x);
        } else if (v.tint.w*255. < 37.5 && lock < 1.5) {
            bool nearSide = left == (s>0.);
            float flare = sin(t*3.14159265);
            float flow = t*t*(.66+.34*t);
            float x = mix(-5.08,nearSide ? -.711 : 1.54,flow);
            x -= 1.96*flare;
            float outer = nearSide ? -1. : 1.;
            x += outer*(u-.343)*flare*(nearSide ? 2.69 : 4.56);
            float y = 25.86 - (nearSide ? 14.954 : 15.589)*t*(.31+.69*t);
            float z = 13.81-.031*x*x-.023*(y-20.)*(y-20.)+.37*flare*4.*u*(1.-u);
            z -= nearSide ? 0. : .213;
            p = mix(p,float3(s*x,y,z),a);
            float3 n = normalize(float3(s*(.062*x+outer*(u-.5)*.59),.046*(y-20.),1.));
            v.normal.xyz = normalize(mix(v.normal.xyz,n,a));
        } else if (v.tint.w*255. < 37.5 && lock < 17.5) {
            bool nearSide = left == (s>0.);
            float flare = sin(3.14159265*t);
            // Lower layers sweep around the temple, trailing ends stay free.
            float shift = smoothstep(11.4,21.45,p.y)*(1.-smoothstep(2.1,12.,abs(p.x)));
            float3 target = p;
            target.x -= s*4.47*shift;
            target.z += .027*(p.x*p.x-target.x*target.x);
            if (lock < 3.5) {
                float x = nearSide ? -5.65-2.463*t-1.127*flare-.54*u*flare
                                   : -5.1+9.49*t+(-2.16+5.57*u)*flare;
                float y = nearSide ? 25.87-13.21*t : 25.83-12.373*t+u*1.19*flare;
                float z = 13.24-.024*x*x-.021*(y-20.)*(y-20.)+.36*flare*4.*u*(1.-u);
                target = float3(s*x,y,z);
            } else if (lock < 5.5) {
                float x = nearSide ? -5.6-9.81*t + (3.86-4.7*u)*flare
                                   : -5.37+15.03*t+(-3.64+6.54*u)*flare;
                float y = nearSide ? 25.63-13.75*t-u*1.22*flare : 25.1-11.48*t-.94*u*flare;
                float z = 12.98-.019*x*x-.019*(y-20.)*(y-20.)+.55*flare*4.*u*(1.-u);
                target = float3(s*x,y,z);
            } else {
                float over = nearSide ? -1. : 1.;
                target.x += s*over*(nearSide ? 2.12 : 2.41)*t*t;
                target.z += 1.64*t*t;
                target.y -= (nearSide ? 1.09 : 1.595)*t*t;
                target.z -= 1.17*(1.-flare)*smoothstep(5.,10.,abs(target.x))*(1.-t);
            }
            if ((s > 0. && lock > 8.5 && lock < 9.5) || (s < 0. && lock > 7.5 && lock < 8.5)) {
                float x = mix(-4.86,16.35,t)-2.17*(1.-u)*flare;
                float y = 26.57-13.65*t-1.86*(1.-u)*flare-1.23*flare*t;
                target = float3(s*x,y,13.19-.021*x*x-.025*(y-20.)*(y-20.));
            }
            if (lock > 15.5) {
                float x = nearSide ? -6.24-4.21*t+(.75-3.43*u)*flare
                                   : -4.65+12.63*t+(-3.48+6.26*u)*flare;
                float y = nearSide ? 23.94-11.41*t-u*1.93*flare : 24.7-10.79*t-1.6*u*flare;
                float z = 12.28-.037*x*x-.026*(y-20.)*(y-20.)+.31*flare*4.*u*(1.-u);
                target = float3(s*x,y,z);
            }
            p = mix(p,target,a);
            float3 n = normalize(float3(.064*p.x,.049*(p.y-20.),1.));
            v.normal.xyz = normalize(mix(v.normal.xyz,n,.67*a));
        }
        // The ends lift over the distant eye at intermediate angles.
        if (v.tint.w*255. < 37.5) {
            if (lock < 1.5) {
                p.x -= s*turn.w*1.14*t;
                p.y += turn.w*1.25*t;
            } else if (lock > 17.5) {
                float free = smoothstep(.2,.89,t);
                bool wisp = abs(lock-20.) < .5 || lock > 22.5;
                if (wisp) {
                    p.x -= sign(p.x)*(2.48*turn.z+.29)*free;
                    p.x += sign(p.x)*a*(1.23-.61*free);
                    p.z -= turn.z*(1.74+smoothstep(.07,.86,t)*2.67);
                } else {
                    p.x += sign(p.x)*a*(.718-free*.68);
                    float sideLayer = abs(lock-18.) < .5 || abs(lock-21.) < .5 ? 1. : 0.;
                    float3 q = sweepLock(t,float3(9.530,14.595,3.859),float3(10.790,11.038,2.252),float3(11.210,8.302,3.039),float3(8.340,6.969,5.980));
                    q.z += sin(3.14159265*t)*(.90-2.76*u);
                    q.x += .33*sin(3.14159265*t)*(1.-4.*(u-.5)*(u-.5));
                    q.z += sideLayer*.054*t;
                    q.x -= sideLayer*.68;
                    q.y += sideLayer*.019*t;
                    q.x *= sign(p.x);
                    p = mix(p,q,turn.z);
                    p.z += a*(1.01*free-.96);
                    p.y += a*mix(-.51,-.26,t);
                    if (left != (s>0.)) {
                        float flare = sin(3.14159265*t);
                        float x = 8.82-(4.41+.17*sideLayer)*t*t+(-.34+2.38*u)*flare;
                        float y = 14.56-(7.49-.95*sideLayer)*t;
                        float z = 6.77+2.74*t+(.63-1.91*u)*flare;
                        p = mix(p,float3(s*x,y,z),a);
                        // Let the far tip pass behind the cheek before
                        // the nose clears it. Both endpoint poses stay put.
                        p.z -= 8.4*free*turn.z*(1.-turn.z);
                    }
                }
            }
        }
        if (abs(v.tint.w*255.-48.) < .5) {
            float loop = sin(t*3.14159265);
            p.z += turn.z*(-.188*loop-1.67*t);
            if (v.uv.y>.5) {
                float3 q = sweepLock(t,float3(9.130,13.569,1.055),float3(16.110,10.336,-1.12),float3(11.670,5.810,-3.049),float3(6.,2.762,-0.655));
                q.x *= sign(p.x);
                q.x += sign(p.x)*1.13*loop;
                q.z += (u-.5)*2.04*loop + .172*loop;
                q.z += min(forward,.46)*(p.x*s<0 ? 3.21 : -.94);
                p = mix(p,q,turn.z);
            }
            p.y += turn.z*3.41*(1.-v.uv.y)*t*t;
            p.z -= (u-.5)*turn.z*loop*.44;
            p.x += sign(p.x)*loop*.258*(1.-turn.z);
            if (s*p.x > 0.) {
                p.x += a*s*(1.389+.899*loop);
                p.z += a*(2.97+1.17*loop);
                p.y += a*t*(3.411+.179*v.uv.y);
            } else {
                p.x += a*s*(.631-1.326*loop);
                p.z += a*(1.02*t-1.38*loop);
            }
        }
        if (turn.z == 0.) {
            v.position.xyz = p;
            return;
        }
        float lateral = turn.z;
        float arch = sin(t*3.14159265);
        float h = 2.*u-1.;
        if (v.tint.w*255. < 37.5 && lock < 17.5) {
            bool near = left == (s>0.);
            float3 q;
            if (lock < 1.5) {
                q = near ? sweepLock(t,float3(8.610,25.984,7.485),float3(10.700,22.871,14.393),float3(7.500,13.159,13.025),float3(5.770,10.389,8.784))
                         : sweepLock(t,float3(8.,25.984,7.485),float3(10.,20.922,15.145),float3(8.500,13.159,12.204),float3(3.610,10.696,10.392));
                q.z += arch*(1.06*h-.14);
                q.y -= arch*(.56*h+.27);
            } else if (lock < 3.5) {
                q = sweepLock(t,float3(8.580,26.223,7.416),float3(11.500,23.453,12.444),float3(11.170,16.955,10.494),float3(9.180,14.458,9.468));
                q.z += arch*(1.61*h-.243);
                q.y -= .26*h*arch;
            } else if (lock < 5.5) {
                q = sweepLock(t,float3(7.450,26.257,7.382),float3(10.,23.487,13.401),float3(7.850,15.142,15.351),float3(5.250,11.893,12.546));
                q.z += .122*arch*h;
            } else {
                q = sweepLock(t,float3(7.360,26.326,7.553),float3(9.110,23.179,12.409),float3(8.540,18.186,7.348),float3(8.380,13.193,4.680));
                q.z += arch*(2.73*h-.068*lock);
                q.y += .068*lock*t;
            }
            q.z += min(forward,.45)*((near ? .774 : -1.12)*q.x+.74);
            if (near && lock > 5.5) {
                q.z += .32*arch;
                q.x -= .61*arch;
            }
            if (near && lock > 15.5) {
                q = sweepLock(t,float3(8.730,26.394,7.314),float3(12.530,23.316,12.820),float3(11.900,16.750,8.066),float3(9.570,13.398,5.125));
                q.z += (1.85*h-.54)*arch+.79*min(forward,.5)*q.x;
                q.y -= .53*arch*h;
                float roll = 4.*lateral*(1.-lateral);
                q.z += roll*arch*(4.94-4.68*h);
                q.x += roll*arch*3.14;
                q.y += roll*t*1.17;
            }
            // The upper and lower sheets fan apart as the free ends
            // point towards the camera. Leave a single tip above the lash.
            if (near && lock >= 1.5) {
                float roll = 4.*lateral*(1.-lateral);
                q.y += roll*t*t*(lock < 3.5 ? .87 : .33);
            }
            q.x *= left ? -1. : 1.;
            if (near && lock < 3.5) {
                float roll = 4.*lateral*(1.-lateral)*arch;
                q.z += 1.02*roll;
                q.x += s*.57*roll;
            }
            p = mix(p,q,lateral);
            if (near && lock < 5.5) {
                // Pass over the lid before the free end settles near the bridge.
                p.y += 4.*lateral*(1.-lateral)*t*t*t*(lock < 1.5 ? 2.45 : 1.52);
            }
        }
        // export.py assigns one byte per guide. The nape (130) and
        // loose wisps (0) keep their head-relative position.
        if (abs(v.tint.w*255.-64.) < .5) {
            float3 q = p;
            // The moving edge of each profile sweep corresponds to u=0
            // on the front lock. Keep both edges ordered throughout the turn.
            h = -h;
            float dir = sign(p.x);
            int layer = int(round(v.tint.b*255.));
            if (layer == 255) {
                q = sweepLock(t,float3(8.400,25.813,7.416),float3(10.,31.182,3.278),float3(12.800,21.982,0.508),float3(12.740,17.536,-0.860));
                q += arch*float3(.93-.45*h*h,.51*h,2.68*h);
            } else if (layer == 210) {
                q = sweepLock(t,float3(9.,26.120,7.485),float3(14.,26.291,4.543),float3(15.350,14.766,1.910),float3(13.700,15.963,-4.588));
                q += arch*float3(.94-.51*h*h,-1.37*h,2.28*h);
            } else if (layer == 105) {
                q = sweepLock(t,float3(9.330,26.018,7.382),float3(13.780,21.059,7.724),float3(15.310,11.654,3.175),float3(13.510,12.064,-3.288));
                q += arch*float3(1.22-.41*h*h,-1.146*h,1.978*h);
            } else if (layer == 132) {
                q = sweepLock(t,float3(10.,15.826,0.850),float3(13.500,11.449,1.705),float3(10.590,4.985,0.542),float3(6.800,2.865,4.441));
                q += arch*float3(.53-.25*h*h,.36*h,1.63*h);
            }
            if (layer != 0 && layer != 130) {
                q.z += min(forward,.48)*(dir == -s ? 6.83 : -12.)*(1.-.77*t);
                float roll = 4.*lateral*(1.-lateral)*arch;
                q.z += (dir == -s ? 3.84 : 0.)*roll;
                if (layer == 105) {
                    q.z += roll*(1.4*h+.43);
                    q.y -= roll*.72;
                }
                q.x += 1.17*roll;
            }
            q.x = dir*abs(q.x);
            p = mix(p,q,lateral);
        }
        v.position.xyz = p;
    }

    #if NAVIGATOR
    // Mandibular arch at the model sheet's three-quarter angle.
    // The diagonal coordinate and signed clearance are shared by the
    // geometry corrective and the narrow strip of reflected light.
    float2 jawCurve(float3 p, float side) {
        float width = side*p.x*.899 + p.z*.438;
        float2 q = .707107*float2(p.y-width,p.y+width);
        float u = clamp(q.x-5.7,-6.,6.5);
        q.y -= 1.797 + u*(.0314+u*(.05174+.002076*u));
        return q;
    }
    #endif

    // Angle above the face in head space. Fade out as we approach
    // the profile, where the side silhouette already controls the lids.
    float downward(float3 axis) {
        return smoothstep(.075,.44,axis.y)*smoothstep(.09,.56,axis.z);
    }

    // Blend back to the profile as the far lip disappears behind the cheek.
    float glance(float3 axis) {
        return downward(axis)*(1.-smoothstep(.686,.914,abs(axis.x)));
    }

    // A tilted face needs volume along the entire jaw, including the
    // receding cheek. Work around the chin after the three-quarter sweep.
    float3 tiltedJaw(float3 p, float3 rest, float side, float sweep, float pitch) {
        float x = p.x-side*.18*sweep;
        float radius = length(float2(x,.73*(p.z-8.4)));
        float rim = 1.-smoothstep(2.9,8.3,radius);
        // Exclude the mouth in rest space so the correction cannot follow
        // a moving lip or pull the skin away from its lining.
        float mouth = smoothstep(3.26,5.56,rest.y)*smoothstep(7.06,8.74,rest.z);
        float lower = pitch*(.66+.34*sweep)*(1.-smoothstep(3.56,8.47,p.y));
        float weight = lower*rim*(1.-mouth);
        float nearJaw = smoothstep(0.,1.34,-side*x);
        float farJaw = smoothstep(1.31,4.35,side*x);
        float center = 1.-smoothstep(0.,2.14,radius);
        p.y += weight*sweep*.168*nearJaw*(1.-smoothstep(.07,2.02,abs(radius-3.24)));
        // Leave enough room under the lip as the chin turns toward the neck.
        p.y += weight*(.28*center-.51);
        p.x += weight*x*(.86*rsqrt(1.+.70*x*x)+.036+.042*sweep*farJaw);
        return p;
    }

    // Work in an oblique frame fixed to the jaw. The first axis runs
    // along the mandible, the second follows its outer normal and the
    // third rounds the section from the cheek into the underside.
    // The two sections have different radii and centres in head-local cm.
    // Fit their shared border outside the mobile lip loops only.
    float3 cheekArc(float3 p, float3 rest, float side, float sweep, float3 axis) {
        float blend = glance(axis)*smoothstep(.035,.325,abs(axis.x));
        blend *= (1.-smoothstep(8.14,9.53,rest.y))*smoothstep(1.5,2.59,rest.y);
        if (blend <= 0.) return p;
        float3 q = float3(side*p.x,p.yz);
        // Near jaw, from the chin towards the ear.
        if (q.x < 0.) {
            float along = dot(q,float3(-.534,.662,-.526));
            float around = dot(q,float3(-.400,.350,.847));
            float u = along-1.74;
            float border = .013+.41*(1.-sweep)-.025*u*u;
            float arc = around-(7.45-.32*u);
            float3 normal = float3(-.745,-.662,-.0785);
            float delta = border-.034*arc*arc-dot(q,normal);
            float weight = smoothstep(-1.36,1.35,along)*(1.-smoothstep(6.29,9.18,along));
            weight *= 1.-smoothstep(.35,1.21,abs(delta));
            weight *= smoothstep(1.,3.2,-q.x)*smoothstep(-1.4,1.2,rest.z)*(1.-smoothstep(8.61,10.1,around));
            q += normal*(.93*delta*weight*blend);
            return float3(side*q.x,q.yz);
        }
        // Far cheek, from the underside up to the cheekbone.
        float3 normal = float3(.425,-.635,.646);
        float along = dot(q,float3(.763,.635,.122));
        float around = dot(q,float3(-.488,.44,.755));
        float u = along-3.5;
        float turn = (1.-sweep)*smoothstep(3.65,10.4,along);
        float border = 4.88-.064*u-.034*u*u-.72*turn;
        border -= .178*min(0.,u)*min(0.,u);
        float arc = around-(4.76+.12*(along-7.25)*(along-7.25));
        float delta = border-.143*arc*arc-dot(q,normal);
        float weight = smoothstep(1.85,3.49,along)*(1.-smoothstep(9.82,12.45,along));
        weight *= 1.-smoothstep(.34,1.65,abs(delta));
        weight *= smoothstep(1.7,3.88,around)*(1.-smoothstep(7.17,8.5,around));
        weight *= smoothstep(.03,.97,q.x);
        q += normal*(.96*delta*weight*blend);
        return float3(side*q.x,q.yz);
    }

    // Shared by the jaw and short locks that rest on its surface.
    float cheekTurn(float3 axis) {
        return glance(axis)*smoothstep(.16,.52,abs(axis.x))*smoothstep(.46,.73,axis.z);
    }

    // Carry the near cheek over the jaw as the head turns downward.
    // Follow the chin-to-ear diagonal in head space (cm). Keep the seam
    // and the region behind the ear fixed in rest space.
    float3 cheekVolume(float3 p, float3 rest, float side, float3 axis) {
        float weight = cheekTurn(axis)*(1.-smoothstep(6.6,9.53,rest.y));
        weight *= smoothstep(-3.9,2.1,rest.z);
        if (weight <= 0.) return p;
        float yaw = smoothstep(.38,.54,abs(axis.x));
        float lateral = -side*p.x;
        float along = dot(float3(lateral,p.yz),float3(.534,.662,-.526));
        float nearCheek = smoothstep(-1.24-.62*yaw,3.49-.74*yaw,along)*smoothstep(-.25,2.88,lateral);
        float chin = (1.-smoothstep(1.52,5.71,rest.y))*(1.-smoothstep(1.66,5.82,abs(lateral)));
        // Keep the chin centred under the smile on a shallow turn,
        // then let it follow the cheek on a deeper one.
        float tip = 1.-smoothstep(0.,2.42,abs(lateral));
        p.y -= weight*chin*(.062+.15*(1.-yaw)*tip);
        p.x += side*weight*chin*tip*(.30-.23*yaw);
        float farCheek = smoothstep(1.64,4.76,-lateral)*smoothstep(2.74,5.65,rest.y);
        p.x -= side*weight*((1.84+.1*yaw)*nearCheek+(.85*yaw-.19)*chin-(.54-.31*yaw)*farCheek);
        return p;
    }

    // The drawing keeps a wider far socket than a literal turn of the
    // neutral mesh. Move the skin, lids and lashes in one head-space field.
    float3 portraitForm(Input v, float3 p, constant Deformation &d) {
        #if NAVIGATOR
        float4 turn = d.turn;
        float s = turn.x, a = turn.y, k = v.normal.w;
        float x = s*p.x, y = p.y, z = p.z;
        if (k == 10 || k == 20 || k == 13 || k == 14) {
            float front = smoothstep(-1.4,5.73,z);
            float socket = smoothstep(3.5,12.58,y)*(1.-smoothstep(13.52,18.92,y));
            float cheek = smoothstep(2.,6.26,y)*(1.-smoothstep(6.27,11.78,y));
            float corner = smoothstep(1.1,6.83,x);
            float span = a*front*(1.-smoothstep(7.42,11.39,x));
            float reach = .102+1.29*smoothstep(2.15,7.22,x);
            float eye = socket*smoothstep(1.11,2.28,x);
            p.x += s*span*(reach*eye+(.646*cheek-.46*eye*cheek)*smoothstep(1.58,5.36,x));
            p.z += span*.833*corner*eye;
            p.y += span*eye*(.52*corner-.257);
            float inner = smoothstep(-4.53,-2.24,x)*(1.-smoothstep(-1.93,-.21,x));
            p.x -= s*span*socket*.354*inner*(1.-smoothstep(12.81,14.64,y));
            p.x -= s*span*.223*smoothstep(-7.1,-5.88,x)*(1.-smoothstep(-5.7,-2.24,x))*socket;
            p.y += span*socket*inner*.145*(1.-smoothstep(12.76,14.31,y));
            float canthus = smoothstep(4.91,7.75,-x)*smoothstep(9.,11.12,y)*(1.-smoothstep(13.3,14.76,y));
            p.x -= s*a*(.437*canthus+.151*inner*socket*(1.-smoothstep(12.63,14.,y)));
            float browArc = smoothstep(13.53,14.91,y)*(1.-smoothstep(15.74,18.3,y));
            p.x -= s*a*.306*browArc*smoothstep(1.65,4.68,-x)*front;
            p.y -= a*.128*browArc*smoothstep(1.65,4.68,-x)*front;
            p.y -= a*.021*smoothstep(1.6,3.68,x)*socket;
            p.y += a*.096*canthus;
            p.x -= s*.44*a*smoothstep(9.3,11.48,z)*smoothstep(6.,8.47,y);
            // Seat the outer lashes just forward of the far temple.
            if (k == 13 || k == 14) {
                float far = smoothstep(1.3,1.98,x);
                float outer = smoothstep(4.46,6.58,x);
                p.y += a*(.417*(1.-smoothstep(2.03,3.49,x))-.021*outer)*far;
                p.x -= s*a*(.905*outer+.089*far*(1.-smoothstep(2.41,4.18,x)));
                p.z += a*.973*smoothstep(3.83,6.47,x);
                float innerLid = 1.-smoothstep(2.05,3.62,-x);
                float tail = smoothstep(4.79,6.55,-x);
                p.x -= s*a*(1.-far)*(.057+.199*innerLid+.354*tail*(1.-smoothstep(6.76,8.2,-x)));
                p.y += a*(1.-far)*(.124*innerLid+.191*tail*(1.-smoothstep(6.48,7.66,-x)));
            }
            // Carry both lips and the lining toward the three-quarter smile.
            float perioral = (1.-smoothstep(2.24,5.12,abs(x)))*(1.-smoothstep(.74,2.46,abs(y-5.58)))*front;
            p.x -= s*a*.384*perioral;
            p.y += a*.079*perioral;
            // Round the three-quarter chin into the raised cheek.
            float chin = 1.-smoothstep(1.96,4.26,y);
            float mandible = (1.-smoothstep(1.31,4.57,y+.58*min(0.,x)))*smoothstep(-3.4,3.89,z);
            p.y += a*(.208*chin+1.175*mandible*smoothstep(1.24,5.49,-x));
            p.x += s*a*(.232*chin+.294*cheek*smoothstep(1.8,4.62,x));
            // Let the far cheek come around the mouth without dragging the lips.
            float flank = smoothstep(2.4,4.32,x)*(1.-smoothstep(5.11,8.31,x));
            float labial = .108*flank*(1.-smoothstep(3.64,6.71,y));
            float breadth = smoothstep(.62,2.42,x)*(1.-smoothstep(4.05,6.55,x));
            float cornerFalloff = 1.-smoothstep(.168,2.34,abs(y-2.76));
            float fullness = smoothstep(4.67,6.35,y)*(1.-smoothstep(6.45,8.14,y));
            p.x += s*a*(labial+.309*breadth*cornerFalloff+.202*flank*fullness);
            p.y += a*.455*smoothstep(2.15,4.88,-x)*(1.-smoothstep(1.86,4.78,y+.44*x))*smoothstep(-4.46,.71,z);
            // Sweep the posterior jaw upward as it turns under the ear.
            // Measure along and across its diagonal in head space (cm).
            if ((k == 10 || k == 20) && a > 0.) {
                float2 jaw = jawCurve(p,s);
                float along = jaw.x;
                float chinRoll = smoothstep(.11,1.57,along)*(1.-smoothstep(2.28,4.78,along));
                float back = 1.-smoothstep(-2.28,2.65,z);
                float dist = .161*back-.151*chinRoll-jaw.y;
                float lift = .5*(dist+sqrt(dist*dist+.073));
                float weight = a*smoothstep(.56,3.19,along)*(1.-smoothstep(11.47,15.7,along));
                float roll = weight*lift;
                p.y += .707107*roll;
                p.x += s*.636*roll;
                p.z += .31*roll;
                float farJaw = smoothstep(3.42,4.65,x)*(1.-smoothstep(5.43,6.31,x));
                p.x -= s*.068*a*smoothstep(-.34,.92,x)*(1.-smoothstep(1.41,3.7,x))*(1.-smoothstep(3.5,4.95,y));
                float cradle = smoothstep(-.42,.67,along)*(1.-smoothstep(2.41,5.93,along));
                float point = 1.-smoothstep(.23,1.21,abs(along+1.13));
                p.y += a*(.145-.102*point)*(1.-smoothstep(1.68,2.34,y));
                p.y += a*(.135*cradle-.201*(1.-smoothstep(.35,2.67,abs(along-5.16))))*(1.-smoothstep(4.52,6.05,y))*(1.-v.tint.g);
                p.y -= a*.19*(1.-smoothstep(.51,1.92,abs(x+2.43)))*(1.-smoothstep(3.02,4.72,y))*smoothstep(1.48,4.92,z);
                p.x += s*.104*a*farJaw*front*(1.-smoothstep(5.72,7.47,y));
                float malar = (1.-smoothstep(.11,.92,abs(y-5.19)))*smoothstep(3.8,4.88,x);
                p.x += s*.084*a*front*malar;
            }
            if (k == 10 && p.y < 8.47 && d.viewAxis.y > .075) {
                p = tiltedJaw(p,v.position.xyz,s,a,downward(d.viewAxis.xyz));
            }
            if (k == 10 && v.position.y < 9.53 && d.viewAxis.y > .075 && v.tint.g < 1.) {
                float3 rounded = cheekArc(p,v.position.xyz,s,a,d.viewAxis.xyz);
                rounded = cheekVolume(rounded,v.position.xyz,s,d.viewAxis.xyz);
                p = mix(rounded,p,smoothstep(.08,.87,v.tint.g));
            }
            // Preserve the eyelid opening and a visible outer corner in profile.
            float high = turn.z*smoothstep(8.42,10.46,y)*(1.-smoothstep(13.52,17.11,y))
                       *smoothstep(.45,2.01,-x)*smoothstep(.83,5.49,z);
            float lid = smoothstep(2.2,6.62,-x);
            float lower = 1.-smoothstep(10.87,12.51,y);
            // Equalize the foreshortening across the visible socket.
            float depth = 8.921-.673*(-x-2.03)+.132*(z-8.);
            depth += .298*lower*lid-.345*lower*(1.-smoothstep(2.15,3.96,-x));
            float tearDuct = (1.-smoothstep(1.91,3.63,-x))*(1.-smoothstep(11.86,13.2,y));
            p.y += high*((y-11.94)*.043+.032+.659*tearDuct+lower*(.616*lid-.615)+.161*lid);
            p.z += high*(depth-z);
            // Keep the curve of the mouth independent of the orbital lift.
            if (k == 10 || k == 20) {
                p.y += v.tint.g*turn.z*(.247*smoothstep(1.37,2.09,abs(x))-.175);
                // Carry the plane under the tip forward in profile. The
                // mouth lining shares this field, including the open smile.
                float midline = turn.z*(1.-smoothstep(.36,2.41,abs(x)))*smoothstep(5.91,8.44,z);
                float philtrum = smoothstep(5.26,5.93,y)*(1.-smoothstep(7.7,8.52,y));
                float bridge = smoothstep(8.54,9.17,y)*(1.-smoothstep(9.23,10.41,y));
                p.z += midline*(.185*philtrum+.094*bridge);
                // Lift the underside earlier so that the front of the
                // chin flows into a tapered jaw instead of a round shelf.
                float underChin = turn.z*(1.-smoothstep(1.93,3.54,y));
                float lift = smoothstep(3.28,6.48,z)*(1.-smoothstep(6.34,8.92,z));
                p.y += underChin*(.453*lift+.137*smoothstep(6.48,8.38,z)
                                  +.152*smoothstep(2.21,4.37,z)*(1.-smoothstep(4.54,5.83,z)));
                // Work from the lip's rest elevation, so the lower roll
                // follows the mandible when the mouth opens.
                float h = v.position.y-5.28;
                p.z += underChin*.034*smoothstep(8.26,8.97,z)*(1.-smoothstep(1.87,2.68,y));
                float width = h < 0. ? .308 : .378;
                float lowerRoll = exp(-h*h/(width*width));
                p.z -= midline*(.387*lowerRoll-.117*(1.-smoothstep(.044,.231,abs(h-.466))));
                p.y -= midline*.102*(1.-smoothstep(.07,.54,abs(h)));
                // Carry the philtrum into a short upper lip and round the
                // two planes of the nose into one soft tip.
                float base = 1.-smoothstep(.028,.51,abs(y-6.65));
                float plane = 1.-smoothstep(.04,.49,abs(y-7.817));
                float tip = 1.-smoothstep(.38,.876,abs(y-8.711));
                float local = y+.322*(8.722-y)*tip;
                float dy = local-8.833;
                float arc = 12.246-.48*dy-sqrt(1.234*dy*dy+.07);
                p.y += midline*(local-y);
                p.z += midline*tip*(arc-p.z-.118*x*x);
                p.z += midline*(.093*base-.068*(1.-smoothstep(.023,.36,abs(h-.798)))+.082*plane);
                float roll = smoothstep(.31,1.14,abs(x))*(1.-smoothstep(.91,2.09,abs(x)));
                p.y += turn.z*v.tint.g*(.082*roll-.042);
                float opened = smoothstep(.08,.49,v.position.y-y);
                float fold = 1.-smoothstep(.045,.555,abs(h+.474));
                p.z -= midline*(.132*opened*fold+.048*(1.-smoothstep(.037,.271,abs(h+.429))));
                p.z += midline*.051*(1.-smoothstep(.03,.336,abs(h+.606)));
                p.z += midline*(.091*(1.-smoothstep(.091,.434,abs(y-3.135)))
                              -.051*(1.-smoothstep(.065,.36,abs(y-3.85))));
                float cornerCurl = smoothstep(.24,2.34,abs(x))*(1.-smoothstep(2.48,5.96,abs(x)));
                p.z -= turn.z*(.769-.18*opened)*cornerCurl*(1.-smoothstep(.37,1.79,abs(y-5.64)));
            }
        } else if (k == 11 && v.tint.w < .1) {
            // Let the neck enter the back of the jaw above the collar.
            float throat = a*smoothstep(45.68,50.63,y);
            p.x += (s*(.876+.487*smoothstep(50.43,53.84,y)*smoothstep(.13,2.42,-s*p.x)))*throat;
        } else if (k == 11 && abs(v.tint.w*255.-64.) < .5) {
            p.x -= sign(p.x)*(.07+.29*smoothstep(8.,11.31,abs(p.x)))*(1.-.89*turn.z);
            p.y += .433+.193*(p.y-10.)+turn.z*(.332+.201*(y-10.));
            p.x += sign(p.x)*turn.z*(.32+1.32*smoothstep(8.4,10.1,abs(p.x)));
            float lobe = 1.-smoothstep(7.81,9.24,y);
            p.y -= lobe*.115;
            float helix = smoothstep(10.58,12.51,y);
            float rear = 1.-smoothstep(-3.39,-1.88,z);
            p.y -= turn.z*helix*(.229+.19*rear);
            p.z += turn.z*(.12*helix*rear-.244*smoothstep(-2.,.1,z)+.115*rear*smoothstep(9.52,11.56,y));
            float root = 1.-smoothstep(9.19,10.61,abs(p.x));
            p.x -= sign(p.x)*turn.z*.65*root;
            p.y += turn.z*(.197*root-.12*lobe);
            p.z -= .057*turn.z*rear;
            p.z += lobe*.302;
            p.z += 1.412+.884*a+.247*(z+.51)-(.183*(p.y-10.)+2.584)*turn.z;
        }
        #endif
        return p;
    }
    """
}
