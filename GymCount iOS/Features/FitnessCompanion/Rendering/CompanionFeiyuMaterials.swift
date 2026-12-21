extension CompanionRenderer {
    private static func metalPoint(_ p: SIMD3<Float>) -> String {
        "float3(\(p.x),\(p.y),\(p.z))"
    }

    static let feiyuMotion = """
    #if FEIYU
    float3 turnCharm(float3 p, float4 q) {
        return p + 2.*cross(q.xyz,cross(q.xyz,p)+q.w*p);
    }
    void animateFeiyu(thread Input &v, constant Deformation &d) {
        float k = v.normal.w;
        bool head = v.position.w == \(CompanionBone.head.rawValue);
        bool hoop = head && k == 16 && v.uv.y < 0.;
        bool slider = v.position.w == \(CompanionBone.jacket.rawValue) && (k == 16 || k == 8) && v.uv.y == 1.;
        if (hoop || slider) {
            float3 pin = hoop ? \(metalPoint(CompanionBone.hoopHinge))*float3(v.uv.x,1.,1.)
                              : \(metalPoint(CompanionBone.zipperHinge));
            float4 q = hoop ? (v.uv.x < 0. ? d.leftCharm : d.rightCharm) : d.tab;
            v.position.xyz = pin+turnCharm(v.position.xyz-pin,q);
            v.normal.xyz = turnCharm(v.normal.xyz,q);
        } else if (head && (k == 16 || k == 4) && v.uv.y > 0.) {
            float3 flex = d.hairpin.xyz*(.76+.24*v.uv.x)*v.uv.y;
            flex.z = max(flex.z,-.23*v.uv.y);
            v.position.xyz += flex;
            v.normal.x += dot(v.normal.xyz,flex)/7.;
        } else if (k == 21) {
            float gain = v.tint.w*smoothstep(.17,1.,v.tint.g);
            if (gain == 0.) return;
            float4 back = mix(d.leftLock,d.rightLock,v.uv.x);
            float4 front = mix(d.leftCurl,d.rightCurl,v.uv.x);
            float4 motion = v.uv.y > 1. ? d.ends : mix(back,front,v.uv.y);
            float3 sway = motion.xyz;
            // Vertical acceleration compresses the short locks. Let the
            // nape fan out while the crown tuft bows across its arc.
            float bow = motion.w*(1.-v.tint.g);
            if (v.uv.y > 1.) {
                sway.y += 1.19*bow;
                sway.z += .34*bow;
            } else {
                float free = (1.-v.uv.y)*smoothstep(.46,1.,v.tint.g);
                float4 flick = d.tips-.5*(d.leftLock+d.rightLock);
                sway += free*flick.xyz;
                float curl = (.39*motion.w-.52*bow)*(1.-v.uv.y)+.33*free*flick.w;
                sway.x += (2.*v.uv.x-1.)*curl;
                sway.z -= .48*curl;
            }
            // Roll the outside flicks up slightly as they fan out.
            float opening = sway.x*(2.*v.uv.x-1.);
            sway.y += .34*opening*(1.-saturate(v.uv.y));
            sway.z += .15*abs(opening);
            // Preserve clearance above the eyes. Leave the roots on the skull.
            if (v.uv.y == 1.) sway.z = max(sway.z,-.27);
            v.position.xyz += gain*sway;
            v.normal.y += gain*dot(v.normal.xyz,sway)/13.;
        } else if ((k == 22 || k == 24) && v.uv.y > 0.) {
            bool cuff = k == 24;
            float4 lag = cuff ? mix(d.leftSleeve,d.rightSleeve,v.uv.x)
                              : mix(d.leftHem,d.rightHem,v.uv.x);
            // Slide along the fitted surface and lift the trailing edge.
            // Never push a sleeve through the arm or pull a hem into the hip.
            float2 radial = v.tint.xy;
            float pressure = dot(radial,lag.xz);
            float lift = max(0.,pressure);
            float2 slide = lag.xz - radial*pressure;
            float2 delta = slide*.37 + radial*(lift*.51);
            float pull = max(0.,lag.w);
            float rise = .43*abs(pressure) + (cuff ? .88 : 1.08)*pull;
            // A shallow compression ridge rolls up from the free edge
            // into the fabric. Its ends vanish at both anchors.
            float ridge = v.uv.y*(1.-v.uv.y);
            float roll = 7.*v.uv.y-1.2*pull+.38*pressure;
            float pinch = ridge*(pull+.44*abs(pressure));
            delta += radial*pinch*((cuff ? 1.21 : .92)+.32*sin(roll));
            delta -= slide*ridge*.51;
            v.normal.y += pinch*((1.-3.*v.uv.y)*.52+.38*cos(roll));
            if (cuff) v.tint.w *= 1.+pull*v.uv.y;
            else v.tint.w = saturate(6.*v.uv.y)*(.78*pressure + 1.21*lag.w);
            v.position.xz += v.uv.y*delta;
            v.position.y += v.uv.y*rise;
            v.normal.y += dot(v.normal.xz,delta)*v.uv.y*(cuff ? .12 : .08);
        }
    }
    #endif
    """

    static let feiyuMaterials = """
    #if FEIYU
    float3 vermilion(Output f, float3 n, float key, float vis) {
        float u = f.tint.x, t = f.tint.y, heat = f.tint.z;
        float3 p = f.local;
        float v = abs(u);
        float tip = saturate(heat*.35 + smoothstep(.49,.98,t)*(.33+.74*heat));
        float band = smoothstep(.04,.19,key+.29*vis-.12);
        float3 low = mix(float3(.274,.039,.094),float3(.713,.138,.059),tip);
        float3 high = mix(float3(.793,.159,.122),float3(1.,.58,.174),tip);
        float3 dye = mix(low,high,.14+.53*band+.33*saturate(.5+.54*key));
        dye *= (.79+.21*vis)*(.84+.16*smoothstep(.02,.41,t))*(1.-.29*v*v*v);
        dye += float3(.122,.053,.031)*(1.-smoothstep(.09,.29,abs(u+.36)))*band;
        // Break up a single wide band of reflected light with the lock's
        // comb direction, staying in head space through the whole turn.
        float detail = 1.-smoothstep(.06,.32,fwidth(u));
        float fine = sin(33.*u + 1.7*sin(4.1*t+3.*u))*detail;
        float field = p.y-21.1+.29*abs(p.x)+.51*sin(.48*p.x)+.25*fine+.32*u;
        float aa = min(1.,.46*fwidth(field));
        float sheen = smoothstep(-.22,.46,key)*(.26+.74*vis)*(1.-.69*v);
        float crest = abs(field) + .63*v;
        float flash = (1.-smoothstep(.49,.94+aa,crest))+.28*(1.-smoothstep(.45,2.35,crest));
        float streak = 1.-smoothstep(.012,.11,abs(u-.48+.085*t));
        float silk = (.026*fine+.18*streak*detail)*smoothstep(.23,.61,t);
        float catchLight = 1.-smoothstep(.05,.36+aa,abs(field+.12+.59*u));
        float accent = catchLight*detail*smoothstep(.21,.57,key);
        dye += float3(.51,.293,.205)*flash*sheen+float3(1,.63,.39)*silk;
        dye += float3(.23,.17,.13)*accent*(1.-smoothstep(.12,.49,v))+.072*tip*max(0.,n.y);
        dye *= 1.-.082*(1.-smoothstep(.07,.38,t));
        dye += float3(.11,.048,.031)*smoothstep(.83,.96,dot(n,normalize(float3(-.33,.57,1))));
        float rim = 1.-smoothstep(.0,.32,abs(n.z));
        return mix(dye,float3(.29,.04,.045),rim*.42+.47*smoothstep(.943,.998,v));
    }

    float3 trackFabric(float3 p, float fabricControl, int kind, float3 n, float key, float vis) {
        float3 red = float3(.91,.204,.113), dark = float3(.216,.152,.153);
        float3 fabric = float3(.982,.902,.847);
        float x = abs(p.x), y = p.y, z = abs(p.z);
        float aa = clamp(.52*length(fwidth(p.xy)),.025,.36);
        if (kind == 23) {
            float side = z-.52*sin(y*.24)-3.58 + 5.*(1.-smoothstep(3.,5.,fabricControl*p.x));
            fabric = mix(red,dark,smoothstep(-aa,aa,side));
            fabric = mix(fabric,float3(1.,.72,.31),1.-smoothstep(.06,.13+aa,abs(side)));
        } else if (kind == 24) {
            float stripe = z-1.61;
            float gather = abs(fabricControl)-1.;
            float outside = sign(fabricControl)*p.x;
            fabric = mix(fabric,red,(1.-smoothstep(-aa,aa,stripe))*smoothstep(-.51,.2,outside+max(0.,y)));
            float crease = y+10.9+.48*outside + 1.2*gather;
            float pinch = smoothstep(1.5,4.7,z)*(1.-smoothstep(-1.,3.,outside));
            fabric *= 1.-pinch*(.13+.13*gather)*(1.-smoothstep(.02,.72+aa,abs(crease)));
            fabric *= .88+.12*smoothstep(.02,.56+aa,abs(y+12.91));
        } else {
            float seam = x-7.45-.149*abs(y-17.)-.013*max(0.,17.-y)*(17.-y);
            float panel = (1.-smoothstep(34.,38.,y))*smoothstep(-aa,aa,seam);
            fabric = mix(fabric,dark,panel);
            fabric *= 1.-.162*(1.-smoothstep(.0,.15+aa,abs(seam+.35)))*(1.-smoothstep(34.,38.,y));
            float stripe = smoothstep(4.69,5.09,x)*smoothstep(38.,40.,y)*(1.-smoothstep(1.41,1.61+aa,z));
            fabric = mix(fabric,red,stripe);
            // Tension folds run from the side panels into the waist. Keep
            // them in garment coordinates through bends and camera turns.
            float waist = smoothstep(10.,17.,y)*(1.-smoothstep(18.,24.,y));
            // The jacket carries the tension of the corresponding side seam.
            float fork = y-15.65-.12*p.x-.93*fabricControl;
            float line = abs(fork)-.36*x-1.13;
            float fold = waist*smoothstep(.54,6.2,x)*(1.-.54*panel);
            float valley = 1.-smoothstep(.04,.53+aa+.05*x,abs(line));
            float edge = 1.-smoothstep(.02,.43+aa,abs(line+.66));
            fabric *= 1.-fold*(.041+.154*valley-.078*edge);
            float shoulder = smoothstep(32.,41.,y)*(1.-smoothstep(43.,46.,y));
            float collar = smoothstep(43.,47.,y);
            float under = 1.-smoothstep(.32,2.43,abs(y-42.6+.45*x));
            fabric *= 1.-shoulder*under*.078-.083*collar*smoothstep(1.,4.3,x);
            if (p.z < 0.) {
                float scapula = smoothstep(22.,31.,y)*(1.-smoothstep(36.,42.,y));
                fabric *= 1.-scapula*(.071*(1.-smoothstep(.1,3.,x))+.12*smoothstep(6.,12.,x));
            }
            fabric *= .93+.07*smoothstep(.02,.37,min(abs(y-6.62),abs(y-42.93)));
            if (p.z > 0.) {
                float teeth = .5+.5*cos(y*15.2+step(0.,p.x)*3.14)*(1.-smoothstep(.08,.29,fwidth(y)));
                float3 brass = mix(float3(.83,.54,.26),float3(1.,.85,.57),teeth);
                float3 zip = mix(brass,float3(.39,.22,.127),smoothstep(.21,.29,x));
                fabric = mix(zip,fabric,smoothstep(.32-aa,.38+aa,x));
                // Three feather badge stitched onto the left chest panel.
                float2 q = p.xy-float2(6.26,34.85);
                q.y -= .27*q.x;
                float wing = 20.;
                for (int i=0; i<3; i++) {
                    float2 h = q-float2(-.48*i,.89-.87*i);
                    h.y += .058*h.x*h.x;
                    wing = min(wing, length(h*float2(.218+.084*i,1.))-.42);
                }
                fabric = mix(fabric,float3(.91,.59,.22),1.-smoothstep(.09,.16+aa,wing));
                fabric = mix(fabric,red,1.-smoothstep(-.12,.01+aa,wing));
            }
        }
        float level = smoothstep(-.13,.05,key-.23*(1.-vis));
        float3 shade = mix(float3(.776,.67,.704),float3(1),level)*(.88+.12*vis);
        if (kind == 23) shade = mix(float3(.94,.89,.92),shade,.42);
        float bounce = smoothstep(.0,.31,abs(n.z));
        return fabric*shade*(.9+.12*saturate(.42+key)) + (.057-.033*bounce);
    }
    #endif
    """
}
