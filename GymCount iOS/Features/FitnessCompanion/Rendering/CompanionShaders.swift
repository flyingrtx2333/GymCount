extension CompanionRenderer {
    static let shaders = """
    #include <metal_stdlib>
    using namespace metal;
    struct Input { float4 position, normal, tint; float2 secondary, uv; };
    // Rest landmarks after face_sculpt.elevation, in head-local centimetres.
    constant float lipSeamY = 5.64;
    constant float noseTipY = 8.49;
    struct Deformation {
        float4 fall, ends, leftLock, rightLock, leftCurl, rightCurl;
        float4 leftFold, leftHem, rightFold, rightHem, mantle, expression, viewAxis, turn;
    };
    \(angleShapes)
    // Use the same rest-space deformation for light, visible surface and ink.
    // Bend both the vertex and its normal to keep highlights on moving folds.
    void animate(thread Input &v, constant Deformation &d) {
        #if NAVIGATOR
        if (v.normal.w == 12 && v.tint.w*255. < 64.5 && any(d.turn.yzw > 0.)) comb(v,d.turn,d.viewAxis.z);
        // Let just the front lock tips clear the far eye on a downward turn.
        if (v.normal.w == 12 && abs(v.tint.w*255.-36.5) < 1. && v.tint.b*255. < 17.5) {
            float tip = smoothstep(.34,1.,v.tint.g)*(1.-smoothstep(5.2,9.,abs(v.position.x)));
            float lift = tip*downward(d.viewAxis.xyz);
            float centre = 1.-smoothstep(1.5,4.,v.tint.b*255.);
            v.position.x += 2.42*centre*d.viewAxis.x*lift;
            v.position.y += (1.4+1.83*d.turn.w)*lift;
        }
        float3 p = v.position.xyz;
        bool left = p.x < 0;
        float k = v.normal.w;
        float3 offset = 0, slope = 0;
        if (k == 12 && v.tint.w < .62) {
            if (abs(v.tint.w*255.-44.) < .5) return;
            if (v.tint.w > .38) {
                // The locks start at different heights. Blend arclength and
                // flow so the short flyaways stay attached to the tie.
                float u = saturate((-p.y-10.)/33.);
                float t = mix(u,v.tint.g,.16*smoothstep(.0,.37,u));
                float3 distal = d.ends.xyz - d.fall.xyz;
                float a = smoothstep(.0,.59,t), b = smoothstep(.37,1.,t);
                offset = a*d.fall.xyz + b*distal;
                float curl = (.5-v.tint.r)*.6 + .055*(p.z+5.);
                offset.xz += b*curl*float2(distal.z,-distal.x)*.26;
                slope = mix(d.fall.xyz,distal,smoothstep(.25,.74,t))*a/17.;
            } else {
                // The bangs cross the midline. All vertices of a lock
                // follow the same side, including its narrow tip.
                bool painted = v.tint.w*255. < 37.5;
                bool lockLeft = painted ? v.tint.w*255. < 36.5 : left;
                float3 sway = lockLeft ? d.leftLock.xyz : d.rightLock.xyz;
                if (abs(v.tint.w*255.-48.) < .5) {
                    float3 curl = lockLeft ? d.leftCurl.xyz : d.rightCurl.xyz;
                    sway = mix(sway,curl,v.uv.y);
                }
                // Short fringe stays out of the eyes. Longer temple locks
                // move away from the jaw as their tips swing inwards.
                float u = smoothstep(.16,1.,v.tint.g);
                float longLock = smoothstep(0.,14.,14.-p.y);
                float gain = u*(.24+.76*longLock);
                // The two short cheek locks on either side skim the skin.
                if (painted && v.tint.b*255. >= 17.5) {
                    gain *= .35;
                    // Let the tips ride over the fuller near cheek.
                    if (p.x*d.viewAxis.x > 0.) {
                        v.position.xz += float2(.88*sign(p.x),1.10)*cheekTurn(d.viewAxis.xyz)*u;
                    }
                }
                offset = sway * gain;
                offset.z = max(-.35*gain,offset.z)+.22*abs(offset.x);
                slope = offset/15.;
            }
        } else if (k == 19) {
            float4 fold = left ? d.leftFold : d.rightFold;
            float4 hem = left ? d.leftHem : d.rightHem;
            float t = v.tint.w;
            float a = smoothstep(.01,.56,t), b = smoothstep(.31,1.,t);
            float3 distal = hem.xyz - fold.xyz;
            float reach = saturate((8.5-p.y)/41.);
            float phase = abs(p.x)*.52 + p.z*.23 - 4.6*t;
            float ripple = .13*fold.w + .085*hem.w;
            offset = (a*fold.xyz + b*distal) * (.58+.42*reach);
            offset.z += (a*.28+b)*sin(phase)*ripple;
            slope = mix(fold.xyz,distal,smoothstep(.22,.72,t))*a/21.;
            v.normal.x -= sign(p.x)*b*.43*cos(phase)*ripple*v.normal.z;
        } else if ((k == 15 || k == 16) && v.position.w == \(CompanionBone.jacket.rawValue) && v.tint.w > .9) {
            // Blue mantle and its gold trim share the same displacement. Pin
            // the brooch, allow the free corner to lift off the tunic.
            float freeEdge = smoothstep(-6.,13.,p.x)*(1.-smoothstep(24.,38.,p.y));
            offset = freeEdge*d.mantle.xyz;
            offset.z = max(-.24*freeEdge,offset.z)+.31*abs(offset.y);
            slope = offset/14.;
        }
        v.position.xyz += offset;
        v.normal.y += dot(v.normal.xyz,slope);
        #endif
    }
    float3x4 skin(Input v, constant float3x4 *bones) {
        float3x4 base = bones[uint(v.position.w)];
        if (v.secondary.y == 0) return base;
        return base + (bones[uint(v.secondary.x)] - base) * v.secondary.y;
    }
    struct Output {
        float4 clip [[position]];
        float3 local, normal, tint, light;
        #if NAVIGATOR
        float3 projected;
        float pitch [[flat]];
        #endif
        float2 uv;
        float strand;
        float finish [[flat]];
    };
    constant float3 sun = float3(-0.48,0.64,0.6);
    float3 fromLight(float3 p, float span) {
        // Zoom the same shadow map with the portrait camera.
        float extent = NAVIGATOR ? clamp(.61*span,39.,136.) : 116.;
        return float3(dot(p,float3(0.8,0.6,0.0))/extent,
                      dot(p,float3(-0.36,0.48,-0.8))/extent, 0.5-dot(p,sun)*0.0025);
    }
    // Blend shapes in head space. The lids follow the cornea, the cheek
    // pushes up and the mandible moves down and back around the jaw hinge.
    float3 sculpt(Input v, float4 params, float4 face, constant Deformation &d) {
        float3 p = v.position.xyz;
        #if NAVIGATOR
        float blink = p.x < 0 ? params.y : params.z;
        float4 feeling = d.expression;
        if (v.normal.w == 13 || v.normal.w == 14) {
            p += blink*v.tint.xyz;
            // A fan has five different brush coordinates at the same tip.
            // Derive the arch from its actual place along the lid.
            float along = saturate((abs(p.x)-2.031)/4.61);
            float arch = 4.*along*(1.-along);
            p.y += blink*arch*(1.45*feeling.x-.3);
            // Lift the upper arc on acknowledgement. Share the same lift
            // on the lashes, fading it completely as the lids meet.
            float lift = smoothstep(.49,1.,feeling.x)*(1.-blink);
            float top = v.tint.w;
            p.y += ((.251-.094*d.turn.y*smoothstep(0.,1.,p.x*d.turn.x))*top+.074)*arch*lift;
            // Rotate the lid chord back toward level and restore its lower
            // arc. Measure from the closed rail in face_sculpt.eyelid
            // after blinking so the lid, cornea and lash stay together.
            float down = downward(d.viewAxis.xyz);
            float inner = 1.-smoothstep(2.03,6.94,abs(p.x));
            float rim = 11.64+.763*along;
            float lower = smoothstep(.0,1.02,rim-p.y);
            p.y += down*(.64*inner-.44-.17*lower*arch);
            p.z += down*(.18+.15*lower);
            return p;
        }
        if (v.normal.w == 11 && v.tint.w < .1) {
            float taper = smoothstep(46.3,50.54,p.y)*(1.-smoothstep(52.9,55.1,p.y));
            float trim = mix(-.042,.069,smoothstep(49.86,51.83,p.y));
            p.x *= 1.-trim*smoothstep(.906,.997,d.viewAxis.z)*taper;
        }
        // In front view the lower cheeks continue the arch to the chin.
        // Apply this to the lining too. Its boundary shares the two lip rims.
        if (v.normal.w == 10 || v.normal.w == 20) {
            float straight = smoothstep(.906,.997,d.viewAxis.z);
            float breadth = smoothstep(1.58,3.23,abs(p.x))*(1.-smoothstep(5.47,8.36,p.y));
            // Tuck the rear section behind the cheek so only the front
            // arc defines the silhouette on either side of the chin.
            float back = (1.-smoothstep(1.42,5.33,p.z))*smoothstep(1.41,3.23,abs(p.x));
            float recess = mix(0.91,0.325,smoothstep(3.27,4.51,p.y))*(1.-smoothstep(5.41,7.72,p.y));
            p.x += sign(p.x)*straight*((.322+.154*smoothstep(5.47,6.78,p.y))*breadth-back*recess);
            // Keep the chin tangent to the underside of both cheeks.
            float jawline = 1.-smoothstep(2.88,3.96,p.y);
            float wing = 1.-smoothstep(.28,1.52,abs(abs(p.x)-1.64));
            p.y -= straight*jawline*(-.038+.046*wing);
        }
        if ((v.normal.w == 10 || v.normal.w == 20) && p.z>1.0) {
            float jaw = 1.-smoothstep(-2.18,1.39,p.y-lipSeamY);
            float brow = (1.-smoothstep(.6,2.1,abs(p.y-14.6)))*v.tint.w;
            float cheek = (1.-smoothstep(.9,3.4,length(float2(abs(p.x)-5.,p.y-7.6))))*max(v.tint.w,v.tint.g);
            float lip = v.tint.g, x = 2.*v.tint.r-1., row = v.tint.b;
            float arc = saturate(1.-x*x);
            float gap = smoothstep(.12,.91,face.w);
            float opening = gap * mix(arc,sqrt(arc),.63*feeling.y);
            float bow = (.191+.207*params.w-.046*gap-.23*feeling.w-.15*feeling.y)*x*x - .074*x*feeling.z;
            bow += (.086-.062*gap)*arc*(1.-smoothstep(.0,.41,abs(x)));
            // Looking down projects both corners up and hides the far one.
            // Ease the wrap from the seam into the cheek. Both rims and
            // the lining share the same field, which fades as the jaw opens.
            float tilt = glance(d.viewAxis.xyz)*(1.-gap);
            float width = abs(v.position.x);
            if (tilt > 0. && width < 4.62 && abs(v.position.y-lipSeamY) < 1.96) {
                float t = min(width/1.97,1.);
                float corner = smoothstep(.5,1.81,width);
                float surround = (1.-smoothstep(2.,4.62,width))
                               * (1.-smoothstep(.33,1.96,abs(v.position.y-lipSeamY)));
                float wrap = mix(lip,surround,corner);
                p.z += wrap*tilt*(2.27*t*t/(1.25+t*t)-.12);
                bow -= tilt*(.35+.046*arc*(1.-smoothstep(.0,.41,abs(x)))-.26*d.viewAxis.x*x);
                p.x += .82*d.viewAxis.x*wrap*tilt;
            }
            p.x += lip*p.x*(.102*params.w+.073*gap-.24*feeling.y-.073*tilt);
            p.y += .33*brow*face.z + .35*cheek*feeling.x;
            // Open about the jaw hinge. Keep the nasal base fixed and draw
            // the lip rolls back slightly as the corners lift into a smile.
            // Fade into the fixed joint behind the cheek. A hard cut here
            // kinks the jaw where it crosses the neck during a smile.
            float hinge = jaw*face.w*smoothstep(1.,5.4,p.z);
            // Keep both ends of the mouth welded, even at full opening.
            p.y += lip*gap*(.029+(.095+.243*d.turn.z)*row*arc);
            float relaxed = smoothstep(.90,.998,d.viewAxis.z)*(1.-gap)*lip;
            p.x -= relaxed*.061*p.x;
            p.y -= relaxed*(.014+.082*arc*(1.-smoothstep(.0,.41,abs(x))));
            // Keep the same smile arc on the skin and its inner lining.
            float along = x*d.turn.x;
            float wide = gap*d.turn.y*lip;
            p.x += d.turn.x*wide*(-.133+.307*along*along-.055*along);
            p.y += wide*(.144*arc*(1.-row)+.048*along-.082+.066*row*arc);
            p.y += mix(-.19*hinge,bow + (.095-.726*row)*opening,lip);
            p.z += .22*cheek*feeling.x - .151*hinge;
            // Let the lip unroll as it follows the jaw. Fade the pull above the chin.
            float roll = smoothstep(-.80,-.34,v.position.y-lipSeamY);
            p.z += lip*(.12*feeling.y - .081*params.w*x*x + (.004-.104*roll)*row*opening);
            if (v.normal.w == 20) {
                p.z -= mix(.093-.024*gap,.021,d.turn.z)*arc*sin(3.14159265*row);
            }
        }
        return p;
        #else
        if (v.normal.w != 1 || p.z < 2.5) return p;
        float front = smoothstep(2.5,10.0,p.z);
        float side = abs(p.x);
        float mouth = 1.0-smoothstep(3.7,8.1,side);
        float jaw = (1.0-smoothstep(5.4,8.0,p.y)) * front;
        float lips = mouth*(1.0-smoothstep(1.2,3.1,abs(p.y-6.65)))*front;
        float cheek = (1.0-smoothstep(1.4,5.2,length(float2(side-7.1,p.y-11))))*front;
        float lift = params.w;
        float lid = p.x<0 ? params.y : params.z;
        float eye = (1.0-smoothstep(1.8,4.2,abs(p.y-16.4))) * smoothstep(0.7,4.7,side) * front;
        float brow = (1.0-smoothstep(1.7,4.3,abs(p.y-22.6))) * front;
        float open = face.w;
        p.x += lips*p.x*(0.115*lift-0.09);
        p.y += -0.67*open*jaw + lips*(lift-0.57)*0.75;
        p.y += (1.0-open)*mouth*jaw*0.35;
        p.y += cheek*0.55*lift + brow*(0.88*face.z - 0.25*lid);
        p.z += 0.39*cheek*lift - 0.46*jaw*open - 0.27*eye*lid;
        return p;
        #endif
    }
    float3 drape(float3 point, Input v, float support, constant float3x4 *bones) {
        #if NAVIGATOR
        if (v.normal.w == 19) {
            // Slide cloth along the outer thigh, especially the rear leg of a split squat.
            uint index = v.position.x < 0 ? \(CompanionBone.leftThigh.rawValue) : \(CompanionBone.rightThigh.rawValue);
            float3 hip = float4(0.,0.,0.,1.) * bones[index];
            float3 leg = float4(0.,-\(CompanionCharacter.xinglan.thighLength),0.,0.) * bones[index];
            float t = saturate(dot(point-hip,leg)/max(1.,dot(leg,leg)));
            float3 radial = point-hip-leg*t;
            float radius = length(radial);
            float clearance = max(0.,9.6-3.6*t-radius)*smoothstep(.0,.23,v.tint.w);
            point += radial * (clearance/max(.1,radius));
        }
        if (v.normal.w == 19 && point.y < support + 1.5) {
            float drop = max(0.,support+1.5-point.y);
            point.x += sign(point.x)*drop*.24;
            point.z -= drop*.71;
            point.y = support+1.5/(1+drop*.68);
        }
        if (v.normal.w == 12 && v.tint.w > .38 && v.tint.w < .62) {
            float drop = max(0.,support+1.2-point.y);
            point.x -= .41*drop;
            point.y += drop;
        }
        #endif
        return point;
    }
    vertex float4 shadowVertex(uint id [[vertex_id]], const device Input *mesh [[buffer(0)]],
                               constant float3x4 *bones [[buffer(1)]], constant float4x4 &view [[buffer(2)]],
                               constant float4 &params [[buffer(3)]], constant float4 &performance [[buffer(4)]],
                               constant float &support [[buffer(5)]], constant Deformation &d [[buffer(7)]]) {
        Input v = mesh[id];
        animate(v,d);
        float3 point = float4(portraitForm(v,sculpt(v,params,performance,d),d),1) * skin(v,bones);
        float4 p = view * float4(drape(point,v,support,bones),1);
        return v.position.w == 0 ? float4(2,2,2,1) : float4(fromLight(p.xyz,params.x),1);
    }
    float visibility(depth2d<float> shadow, float3 light, float bias) {
        constexpr sampler compare(filter::linear, address::clamp_to_edge, compare_func::less_equal);
        float2 uv = 0.5 + float2(0.5,-0.5)*light.xy;
        float sum = 0;
        for (int i=0; i<8; i++) {
            float a = float(i)*2.39996;
            float2 q = float2(cos(a),sin(a))*sqrt(float(i)+0.1)*0.00186;
            sum += shadow.sample_compare(compare,uv+q,light.z-bias);
        }
        return sum * 0.125;
    }
    vertex Output poseVertex(uint id [[vertex_id]], const device Input *mesh [[buffer(0)]],
                             constant float3x4 *bones [[buffer(1)]], constant float4x4 &view [[buffer(2)]],
                             constant float4 &params [[buffer(3)]], constant float4 &performance [[buffer(4)]],
                             constant float &support [[buffer(5)]], constant Deformation &d [[buffer(7)]]) {
        Input v = mesh[id];
        animate(v,d);
        float3x4 model = skin(v,bones);
        float3 local = sculpt(v,params,performance,d);
        float3 form = portraitForm(v,local,d);
        float3 point = float4(form,1) * model;
        float4 p = view * float4(drape(point,v,support,bones),1);
        Output o;
        o.clip = float4(2*p.xy/params.x, 0.5-p.z*0.002, 1);
        o.local = v.normal.w == 13 ? local : v.position.xyz;
        #if NAVIGATOR
        o.projected = p.xyz;
        o.pitch = glance(d.viewAxis.xyz);
        // Resolve neck vertices in the moving head frame. The cast shadow
        // follows the jaw even when the clavicles and head rotate apart.
        if (v.normal.w == 11 && v.tint.w < .1) {
            float3x4 head = bones[\(CompanionBone.head.rawValue)];
            float3 offset = point - float4(0,0,0,1)*head;
            float3 across = float4(1,0,0,0)*head;
            o.local = (head*offset).xyz / max(dot(across,across),.001);
        }
        #endif
        float3 normal = (view * float4(float4(v.normal.xyz,0) * model,0)).xyz;
        o.light = fromLight(p.xyz + normal*(NAVIGATOR ? .38 : .71),params.x);
        o.uv = v.uv;
        o.strand = v.tint.w;
        #if NAVIGATOR
        // The cornea uses the strand channel for the same pitch as the lids.
        if (v.normal.w == 13) o.strand = downward(d.viewAxis.xyz);
        // The skin has no strand index. Reuse it for the opposite
        // diagonal of the posed jaw, leaving the atlas on other materials.
        if (v.normal.w == 10) {
            o.uv = jawCurve(form,d.turn.x);
            o.strand = 1.414214*form.y-o.uv.x;
        }
        #endif
        o.normal = normal;
        o.tint = v.tint.xyz;
        o.finish = v.normal.w;
        return o;
    }
    // A rounded aperture sits over the eyeball. The top lash travels
    // down to meet the lower lid, without fading a second eye over it.
    float3 eyeColor(float2 pixel, float2 gaze, float lid, float3 skin, float3 base, float aa) {
        float side = pixel.x<474 ? -1.0 : 1.0;
        float x = abs(pixel.x-474.0), y = pixel.y;
        float v = (x-125.0)/59.0;
        float arc = sqrt(saturate(1.0-v*v));
        float top = 493.0 - 45.0*arc - 10.0*v;
        float bottom = 493.0 + 27.0*arc - 10.0*v;
        float closed = 501.0 - 21.0*arc - 6.0*v;
        float upper = mix(top-12.0*min(0.0,gaze.y),closed,lid);
        float lower = mix(bottom,closed,lid);
        float2 delta = float2(x-117.5-side*19.0*gaze.x, y-486.0+13.5*gaze.y);
        // Round, warm irises with a shaded rim, a pupil and a catchlight
        // which moves less than the eye. The upper lid casts a soft shadow.
        float radius = length(delta);
        float3 iris = mix(float3(0.20,0.093,0.048),float3(0.56,0.298,0.116),smoothstep(-23.0,33.0,delta.y));
        iris *= 1.0-0.49*smoothstep(31.0,39.0,radius);
        iris = mix(float3(0.095,0.045,0.027),iris,smoothstep(22.0-aa,22.0+aa,radius));
        float sclera = smoothstep(0.0,19.0,min(y-upper,lower-y));
        float3 eye = mix(iris,float3(1.0,0.924,0.844)*(0.79+0.21*sclera),smoothstep(39.0-aa,39.0+aa,radius));
        eye *= 0.73+0.27*smoothstep(0.0,19.0,y-upper);
        float shine = 1.0-smoothstep(5.8-aa,5.8+aa,length(delta+float2(side*10.0,14.0)));
        shine += 0.64*(1.0-smoothstep(2.7-aa,2.7+aa,length(delta-float2(side*9.0,12.0))));
        eye += (1.0-eye)*saturate(shine);
        float edge = min(59.0-abs(x-125.0),min(y-upper,lower-y));
        float opening = smoothstep(-aa,aa,edge) * (1.0-smoothstep(0.83,1.0,lid));
        float3 line = float3(0.193,0.086,0.052);
        float3 result = mix(skin,eye,opening);
        // A tapered sweep, including the upturned outer corner.
        float d = clamp(v,-1.0,0.84);
        float arch = sqrt(1.0-d*d);
        float eyelash = mix(493.0-45.0*arch-10.0*d-12.0*min(0.0,gaze.y),501.0-21.0*arch-6.0*d,lid);
        float tip = max(0.0,v-0.84);
        eyelash += tip*(55.0-126.0*tip);
        float weight = smoothstep(-1.04,-0.23,v)*(1.0-smoothstep(0.89,1.36,v));
        float thickness = (5.3+2.6*d)*weight;
        float lash = thickness-abs(y-eyelash+0.66*thickness);
        // Fine outer lashes lift with the same eyelid.
        float outside = saturate((v-0.14)*1.25);
        float hairs = sin(v*36.0+0.36*(y-eyelash));
        float flick = smoothstep(0.63,0.99,hairs)*outside*(1.0-smoothstep(0.84,1.1,v));
        float ink = smoothstep(-aa,aa,lash+flick*8.0)*smoothstep(0.0,0.23,weight);
        float shadow = 1.0-smoothstep(1.0,24.0,-lash);
        result *= 1.0 - float3(0.28,0.41,0.48)*shadow*weight;
        result = mix(result,line,ink);
        float bounds = smoothstep(51.0,65.0,x)*(1.0-smoothstep(201.0,213.0,x));
        bounds *= smoothstep(410.0,435.0,y)*(1.0-smoothstep(520.0,534.0,y));
        return mix(base,result,bounds);
    }
    #if NAVIGATOR
    // Depth-tested contour shell for the large viewer. Push the ink behind
    // the surface so open hair cards don't paint over the face or eyelids.
    struct Outline { float4 clip [[position]]; half4 color; };
    vertex Outline contourVertex(uint id [[vertex_id]], const device Input *mesh [[buffer(0)]],
                                 constant float3x4 *bones [[buffer(1)]], constant float4x4 &view [[buffer(2)]],
                                 constant float4 &params [[buffer(3)]], constant float4 &performance [[buffer(4)]],
                                 constant float &support [[buffer(5)]], constant float &stroke [[buffer(6)]],
                                 constant Deformation &d [[buffer(7)]]) {
        Input v = mesh[id];
        int k = int(v.normal.w);
        if (k == 5 || k == 13 || k == 14 || (k == 20 && d.turn.z < .01)) return {float4(2,2,2,1), half4(0)};
        animate(v,d);
        float3x4 model = skin(v,bones);
        float3 point = float4(portraitForm(v,sculpt(v,params,performance,d),d),1) * model;
        float3 p = (view * float4(drape(point,v,support,bones),1)).xyz;
        float3 n = (view * float4(float4(v.normal.xyz,0) * model,0)).xyz;
        n *= rsqrt(max(.01,dot(n,n)));
        bool skinTone = k == 6 || k == 10 || k == 20 || (k == 11 && v.tint.w < .4);
        bool metal = k == 4 || k == 16 || k == 8;
        float width = stroke*(metal ? .46 : k == 12 ? .85 : 1.);
        if (k == 10) {
            // Push the central contour into the head. A ridge that still
            // overlaps the cheek is then occluded by the painted skin.
            float3 q = v.position.xyz;
            float center = (1.-smoothstep(2.7,5.7,abs(q.x))) * smoothstep(1.55,3.65,q.y)
                         * (1.-smoothstep(12.2,14.1,q.y));
            float cheekEdge = smoothstep(2.4,4.6,abs(q.x)) * (1.-smoothstep(6.,8.74,q.y));
            float underJaw = 1.-smoothstep(1.79,3.43,q.y-.675*abs(q.x));
            p.z -= 8.*max(center,cheekEdge)*(1.-underJaw);
            width *= 1.+.314*underJaw;
            width *= 1.+(.155*d.turn.y+.103*smoothstep(.92,1.,d.viewAxis.z))*underJaw;
            width *= 1.-.31*center;
        }
        if (k == 20) {
            width *= .69*d.turn.z;
            p.z -= 8.;
        }
        p.xy += width*n.xy;
        p.z -= .25 + 2.2*width + 16.*saturate(n.z);
        half3 ink = skinTone ? half3(.58,.257,.267) : metal ? half3(.43,.215,.16)
                         : k == 12 ? half3(.307,.218,.455) : half3(.119,.093,.246);
        if (k == 10 || k == 20) {
            float lip = 1.-smoothstep(.28,1.09,abs(v.position.y-lipSeamY));
            ink = mix(ink,half3(.814,.485,.473),half(d.turn.z*.84*lip));
            float low = 1.-smoothstep(2.12,4.45,v.position.y-.42*abs(v.position.x));
            ink *= half3(1.)-half3(.115,.287,.274)*half(low*(1.-d.turn.z));
            ink += half3(.092,.156,.17)*half((1.-low)*d.turn.z*(1.-lip)*.81);
        }
        return {float4(2.*p.xy/params.x,.5-p.z*.002,1), half4(ink,1)};
    }
    fragment half4 contourFragment(Outline in [[stage_in]]) { return in.color; }

    \(portraitMaterials)

    // The fringe and cap use the same painted light band in head space.
    float3 hairColor(Output f, float3 dye, float3 n, float key, float vis, float side) {
        if (abs(f.strand*255.-44.) < .5) {
            float t = f.tint.y, x = abs(2.*f.tint.x-1.);
            float section = 5.2*x/(.52+1.94*t);
            float groove = 1.-smoothstep(.0,.028+fwidth(section),abs(fract(section)-.5));
            float3 base = mix(float3(.518,.421,.596),float3(.316,.251,.418),smoothstep(.03,.795,t));
            float3 root = base + float3(.121,.099,.128)*(fract(section)-groove);
            return mix(root,dye,.91*smoothstep(.0,.046,dye.b-dye.r));
        }
        bool fringe = f.strand < .38;
        bool crown = f.strand > .62;
        bool swept = f.strand > .81;
        bool bangs = f.strand < .2;
        float3 p = f.local;
        float t = f.tint.g;
        float u = f.tint.r;
        float id = (bangs || swept) ? f.tint.b : .52;
        float h = crown && !swept ? .5+.5*f.tint.b : u;
        if (crown && !swept) h = mix(h,.549,smoothstep(22.,29.,p.y));
        float edge = min(h,1.-h);
        float root = fringe ? smoothstep(17.,25.,p.y) : 0.;
        // A narrow reflected strip follows the curve of the lock. Vary its
        // width down the length rather than repeating a stripe on every tip.
        float bend = sin(3.6*t+id*5.2);
        float vein = abs(h-.184-.082*bend);
        float aa = clamp(.52*fwidth(h),.002,.21);
        float hairline = (1.-smoothstep(.001,.014+aa,vein))*(1.-smoothstep(.062,.173,aa));
        float streak = 1.-smoothstep(.012,.126,abs(h-.281-.079*bend));
        float ridge = 1.-smoothstep(.007,.039+aa,abs(h-.772+.075*bend));
        float tip = smoothstep(.44,.998,t);
        float oriented = saturate(.46+.4*key+.22*n.y);
        float bevel = smoothstep(.032,.538,h)*(1.-smoothstep(.74,1.,h));
        float lift = smoothstep(-.26,.34,key);
        float3 violet = mix(float3(.458,.386,.587),float3(.907,.842,.981),.44*bevel+.56*oriented);
        float shadow = smoothstep(.32,.69,vis);
        violet *= .776+.128*shadow+.096*vis;
        if (fringe) {
            // Cool bounce from the teal tail underneath the temple curls.
            if (abs(f.strand*255.-48.) < .5) {
                float shade = smoothstep(.28,.85,abs(p.z)*.15);
                float tint = 1.-smoothstep(-1.21,6.16,p.y);
                violet = mix(violet,float3(.574,.869,.97)*(.891+.206*bevel),(.544+.419*side)*tint*(1.-.43*shade));
            }
            float reflection = smoothstep(5.4,8.8,abs(p.x))*(1.-smoothstep(1.,10.6,p.y));
            violet += float3(.031,.086,.097)*reflection;
        }
        violet += float3(.173,.165,.154)*tip - root*float3(.074,.06,.043);
        if (!fringe && !crown) {
            float sea = smoothstep(.362,.78,t);
            violet = mix(violet,float3(.532,.89,.962)*(.565+.365*lift+.267*h),sea);
            violet = mix(violet,dye*float3(.824,.821,.976),.28);
        } else if (!bangs && !crown) {
            violet = mix(violet,dye*float3(.592,.503,.781),.145);
        }
        float field = fringe ? (p.y-21.64+.249*abs(p.x)) : (crown ? p.y-22.9 : p.y+18.);
        if (swept) {
            violet -= float3(.083,.069,.043)*tip;
            field += .091*p.x + .627*(id-.5);
        }
        float cut = field+.48*sin(4.91*h+id*11.)+.396*sin(3.8*h+t)
                    +(1.37*streak-1.41*ridge)*(swept ? .561 : 1.);
        float extent = .361+.562*bevel+.165*bend;
        float band = 1.-smoothstep(extent-.032,extent+.047+.69*fwidth(cut),abs(cut));
        float glow = 1.-smoothstep(.74,3.36,abs(field));
        float fiber = abs(h-.598-.096*bend);
        float split = 1.-smoothstep(.005,.024+aa,fiber);
        float fleck = (1.-smoothstep(.035,.167+aa,abs(fiber-.093)))*(1.-smoothstep(.09,.43,abs(cut-1.44)));
        violet += float3(.131,.118,.098)*bevel*glow;
        violet += float3(.119,.092,.048)*(band+.56*fleck)*(.35+.65*shadow)*(.67+.17*lift);
        violet += float3(.141,.125,.146)*(hairline+.51*streak+.46*ridge)*(.18+.644*vis);
        violet -= float3(.079,.071,.091)*(split*glow+1.-smoothstep(.036,.146,edge));
        if (fringe || swept) {
            float border = 1.-smoothstep(.006,.028+min(.031,aa),edge);
            violet = mix(violet,float3(.314,.264,.481),.636*border);
        }
        if (crown) {
            float rootFade = smoothstep(25.31,29.81,p.y);
            violet = mix(violet,float3(.634,.571,.815),rootFade);
        }
        if (f.strand*255. < 37.5) {
            // Each strip carries a brush stroke along its own length.
            // Keep the edge light and moving highlights in the lighting pass.
            float lilac = smoothstep(-.033,.028,dye.b-dye.r);
            lilac *= 1.-smoothstep(-.046,.007,dye.g-dye.r);
            float clean = smoothstep(.227,.541,dye.r);
            float center = smoothstep(.008,.082,edge);
            float3 stroke = dye * (.953+.047*vis+.025*oriented);
            stroke += float3(.062,.058,.034)*smoothstep(.0,.56,abs(n.x))*(1.-center);
            float coat = .922*lilac*clean*(.783+.217*center);
            float portrait = 1.-smoothstep(.025,.379,side);
            float pastel = smoothstep(-.03,.044,dye.b-dye.r)*smoothstep(.236,.456,dye.b);
            float pigment = max(pastel,lilac*clean);
            if (id*255. < 17.5) {
                stroke = mix(stroke,dye,portrait*.884);
                coat = mix(coat,pigment,portrait);
            }
            coat *= 1.-.72*(1.-portrait)*smoothstep(.38,.94,abs(n.x));
            if (id*255. > 17.5) {
                // A printed strand remains continuous as it winds around
                // the cheekbone. Keep the underside in cool shadow.
                float silk = .69*bevel+.31*oriented;
                float3 temple = mix(float3(.47,.391,.621),float3(.861,.791,.931),silk);
                temple += float3(.14,.131,.139)*tip + float3(.07,.08,.09)*streak;
                violet = mix(violet,temple,.79);
                coat *= .172;
            }
            violet = mix(violet,stroke,coat);
        }
        // Let one broad specular ribbon travel across the fringe.
        // Carry finer paired strokes along the local strand tangent.
        if (fringe || crown) {
            float oblique = smoothstep(.092,.44,side)*(1.-smoothstep(.551,.97,side));
            float sweep = field + .84*oblique+.254*bend;
            float phase = h-.471-.084*bend;
            float feather = .44*smoothstep(.014,.26,abs(phase)) + .447*split + .411*ridge;
            float shine = 1.-smoothstep(.566+feather,.756+feather+fwidth(sweep),abs(sweep));
            float glaze = smoothstep(.049,.27,t)*(1.-smoothstep(.69,.957,t));
            float cool = smoothstep(.694,.995,side);
            float weight = shine*glaze*(.23+.647*oblique)*(.14+.77*vis)*(.46+.53*bevel);
            violet = mix(violet,float3(1.,.955,.948),weight*.533);
            float silk = (.79*hairline+.402*ridge+.221*streak)*(.23+.68*vis);
            float glint = !bangs || id*255.>17.5 ? 1. : smoothstep(.008,.38,side);
            violet += float3(.061,.069,.075)*silk*glint;
            violet += float3(.036,.042,.048)*tip*oriented*glint;
            violet = mix(violet,float3(.744,.688,.819),cool*(crown ? .398 : .183));
        }
        // Comb the layers back towards the high tie. A single highlight
        // crosses the scalp arc and breaks into finer parallel wisps.
        float sweptSide = smoothstep(.723,.988,side);
        if (crown || (abs(f.strand*255.-64.)<.5 && abs(f.tint.b*255.-130.)<.5)) {
            float back = -p.z-4.48;
            float phase = (p.y-.036*back*back-.196*back)/(1.+.0023*back*back);
            float layer = (phase-14.48)*.238;
            layer += .093*sin(2.78*layer+.21*p.z);
            float wave = fract(layer);
            float line = min(wave,1.-wave);
            float blur = clamp(.49*fwidth(layer),.005,.16);
            float occl = 1.-smoothstep(.006,.032+blur,line);
            float stria = sin(33.*layer+.31*sin(49.*layer));
            float under = smoothstep(4.84,16.74,p.y+.003*p.z*p.z);
            float3 combed = mix(float3(.475,.431,.608),float3(.81,.746,.87),under);
            combed += (.008*stria + .029*wave - .041*(1.-smoothstep(.01,.24,line)));
            combed -= float3(.144,.137,.167)*occl;
            combed += .079*(1.-smoothstep(.0,.29,abs(p.y-23.44+.24*p.z)));
            violet = mix(violet,combed,sweptSide*.948);
        } else if (fringe && f.strand*255.>61. && f.tint.b>.3) {
            float stripe = 1.-smoothstep(.002,.046+aa,edge);
            float3 sweep = float3(.796,.733,.865)+.036*bevel+.024*streak-.04*edge;
            sweep -= float3(.239,.223,.243)*stripe;
            float stripeY = p.y-20.61+.003*p.z*p.z+.046*p.z+.141*bend;
            float fibre = sin(24.*h+.12*p.z);
            float glint = 1.-smoothstep(.24,.57+aa,abs(stripeY+.137*fibre+.284*streak-.113*ridge));
            sweep += (.062+.112*glint+.044*glint*fibre)*exp(-.516*abs(stripeY));
            sweep -= .079*(1.-smoothstep(.03,.39,edge));
            sweep += .016*streak+.018*hairline+.02*ridge;
            sweep -= float3(.13,.138,.146)*(1.-smoothstep(.018,.092+aa,edge));
            float grain = .006*sin(91.*h+1.28*bend)+.007*cos(33.*h-.96*bend);
            sweep += grain*(1.-smoothstep(.024,.1,aa));
            sweep = mix(sweep,float3(.411,.753,.893),.943*(1.-smoothstep(.645,6.91,p.y)));
            violet = mix(violet,sweep,sweptSide*.943);
        }
        float rim = (1.-smoothstep(.033,.34,abs(n.z)))*saturate(.793*n.x+.447*n.y);
        return violet + float3(.334,.41,.505)*rim;
    }

    float3 gilding(float3 n, float spec, float vis) {
        float axis = .63*n.y-.42*n.x+.38*n.z;
        float3 metal = mix(float3(.51,.27,.20),float3(1.,.81,.51),smoothstep(-.53,.57,axis));
        float glint = smoothstep(.76,.86,spec) + .62*(1.-smoothstep(.02,.18,abs(axis+.21)));
        return mix(metal,float3(1.,.983,.85),saturate(glint))*(.83+.17*vis);
    }
    #endif

    fragment float4 shadeFigure(Output f [[stage_in]], texture2d<float> face [[texture(0)]],
                                 #if NAVIGATOR
                                 texture2d<float> uniformArt [[texture(2)]], texture2d<float> panelArt [[texture(3)]],
                                 constant float4 &headLight [[buffer(3)]],
                                 constant float4 &expression [[buffer(4)]],
                                 #endif
                                 constant float4 &params [[buffer(0)]],
                                 constant float4 *contacts [[buffer(1)]], constant float4 &performance [[buffer(2)]], depth2d<float> shadow [[texture(1)]]) {
        if (f.finish == 5) {
            float opacity = 0.0;
            for (int i=0; i<3; ++i) {
                float4 center = contacts[i];
                float2 delta = (f.local.xz-center.xy)/center.z;
                opacity += center.w * pow(saturate(1.0-dot(delta,delta)),2.0);
            }
            if (opacity < 0.001) discard_fragment();
            return float4(0.17,0.10,0.075,opacity);
        }
        constexpr sampler art(filter::linear, mip_filter::linear, address::clamp_to_edge);
        float3 n = f.normal * rsqrt(max(1e-8,dot(f.normal,f.normal)));
        float3 p = f.local;
        int kind = int(f.finish);
        float key = dot(n,sun);
        float vis = visibility(shadow,f.light,(NAVIGATOR ? .00086 : .0017)+.0019*(1-saturate(key)));
        float light = mix(0.92,vis,smoothstep(-0.14,0.41,key));
        float sky = saturate(0.5+0.5*n.y);
        float soft = smoothstep(-0.95,1.0,key);
        float rim = pow(1.0-saturate(abs(n.z)),2.15);
        float kick = saturate(0.66*n.y + 0.76*n.x);
        float spec = saturate(dot(n,normalize(sun+float3(0,0,1))));
        float lit = (0.48*soft+0.52*saturate(key))*(0.28+0.72*light);
        float3 fill = float3(0.547,0.473,0.442) + float3(0.16,0.192,0.225)*sky;
        float3 glow = float3(0.23,0.18,0.134)*rim*kick + float3(0.042,0.026,0.016)*rim;
        float3 color = f.tint;
        float3 diffuse = (fill + float3(0.428,0.441,0.417)*lit) * (0.855+0.145*light);
        float3 shine = float3(0.031)*light*pow(spec,10.0);
        #if NAVIGATOR
        float edge = smoothstep(.52,.95,rim);
        float band = smoothstep(.15,.24,key);
        if (kind == 20) {
            return mouthColor(f,headLight.w,performance.w,expression.y,face,uniformArt,panelArt);
        }
        if (kind == 8) {
            float facet = smoothstep(.782,.918,spec);
            float3 water = color*(.723+.346*sky);
            water += float3(.105,.17,.194)*smoothstep(.47,.61,-n.x+.15*n.z);
            return float4(water+float3(.59,.43,.317)*facet,1);
        }
        if (kind == 12) {
            float3 dye = face.sample(art,f.uv,bias(-.24)).rgb;
            return float4(hairColor(f,dye,n,key,vis,abs(headLight.w)),1);
        }
        if (kind == 16 || (kind == 4 && color.r > .89 && color.g > .64)) {
            return float4(gilding(n,spec,vis),1);
        }
        if (kind >= 10) {
            float alpha = 1;
            if (kind == 10) {
                color = portraitColor(p,performance,expression,headLight,
                                      p.x<0 ? params.y : params.z,f.tint.g,face);
                color *= mix(float3(1.),complexion(p,n,key,headLight.w),.352+.371*smoothstep(.16,.96,abs(headLight.w)));
                band = faceLight(p,headLight.xyz);
                float lateral = smoothstep(.697,.996,abs(headLight.w));
                float sideSkin = lateral*smoothstep(.3,5.33,p.z)*(1.-smoothstep(9.22,11.55,p.y));
                float raised = smoothstep(5.89,8.79,p.y);
                float3 flare = mix(float3(1.,.847,.785),float3(1.,.786,.745),raised);
                float lip = (1.-smoothstep(.06,.45,abs(p.y-lipSeamY)))*f.tint.g;
                color = mix(color,flare,.76*sideSkin*(1.-lip));
                color = profileLips(color,p,f.tint.g,lateral);
                float bow = 1.-smoothstep(.17,.98,abs(p.x));
                float blush = smoothstep(3.42,4.66,p.y)*(1.-smoothstep(4.44,5.19,p.y));
                color += sideSkin*(float3(-.006,.016,.017)*(1.-lip)*smoothstep(4.5,6.1,p.y)*(1.-smoothstep(8.7,10.19,p.y))
                                 - float3(.003,.018,.016)*blush);
                float indent = (1.-smoothstep(.029,.282,abs(p.y-5.563)))*bow;
                color = mix(color,float3(.698,.333,.32),.53*indent*f.tint.g*lateral*(1.-smoothstep(.18,.63,performance.w)));
                // Catch the light on the near slope, leaving the silhouette intact.
                float bridge = (1.-smoothstep(.08,.59,abs(abs(p.x)-.613)))
                             *smoothstep(7.65,8.51,p.y)*(1.-smoothstep(9.37,10.21,p.y));
                color += float3(.023,.066,.057)*bridge*sideSkin;
                float cheekbone = smoothstep(8.24,10.44,p.y)*smoothstep(1.23,3.61,abs(p.x));
                color -= float3(.004,.049,.041)*sideSkin*cheekbone;
                band = mix(band,1.,.58*sideSkin);
                float fringe = (1.-vis)*smoothstep(10.9,14.46,p.y+.14*abs(p.x));
                color *= 1.-float3(.04,.078,.07)*fringe;
                float jawline = 1.-smoothstep(.64,2.69,p.y-.51*abs(p.x));
                color *= 1.-float3(.018,.037,.023)*jawline;
                float warmth = smoothstep(.03,.437,abs(headLight.w))*(1.-smoothstep(.581,1.,abs(headLight.w)));
                color += float3(.003,.005,.004)*warmth*smoothstep(3.,6.77,p.z);
                float glide = smoothstep(.52,.75,abs(headLight.w));
                float direct = 1.-smoothstep(.07,.402,abs(headLight.w));
                float bounce = (1.-.91*glide-.878*direct)*smoothstep(.51,.997,rim)*(1.-smoothstep(6.,10.,p.y));
                color += float3(.082,.176,.155)*bounce*(1.-.79*f.pitch)*smoothstep(3.,6.1,abs(p.x));
                float lightEdge = smoothstep(.162,.48,abs(headLight.w))*(1.-smoothstep(.52,.721,abs(headLight.w)));
                float line = (1.-smoothstep(.018,.166,abs(n.z)))*smoothstep(1.52,3.37,p.y);
                line *= smoothstep(3.44,5.2,abs(p.x))*smoothstep(2.65,4.81,p.z);
                color += float3(.128,.213,.249)*lightEdge*line*(1.-.95*warmth);
                // The throat overlaps the underside of the jaw. Extend the
                // neck's contact shadow only onto the rear underside.
                float hinge = (1.-smoothstep(1.24,5.41,p.z))*(1.-smoothstep(3.29,6.28,p.y));
                color *= 1.-float3(.046,.079,.081)*hinge*(1.-warmth);
                // Use the actual deformed jaw, independent of the smoothed
                // cel normals. A thin bounced highlight separates it from
                // the cast shadow on the throat during a turn.
                float3 section = cross(dfdx(f.projected),dfdy(f.projected));
                float facing = abs(section.z)*rsqrt(max(1e-16,dot(section,section)));
                float border = 1.-smoothstep(.17,.357,facing);
                float rimMask = (1.-.73*f.pitch)*(1.-smoothstep(2.21,3.49,p.y-.784*abs(p.x)))
                              * smoothstep(1.17,4.1,p.z)*(1.-lateral);
                rimMask *= 1.-.994*glide-0.54*direct;
                rimMask *= 1.-.94*warmth*smoothstep(-.64,.81,p.x*headLight.w);
                float near = smoothstep(.03,.89,p.x*headLight.w);
                float side = smoothstep(2.56,4.24,abs(p.x));
                float cheek = mix(side,(1.-near*.822)*smoothstep(.71,2.24,abs(p.x)),warmth);
                // The far lip roll also grazes the eye ray on a turn.
                // Keep its reflected light below the labiomental fold.
                float fold = smoothstep(2.72,3.96,p.y)*(1.-smoothstep(2.28,3.55,abs(p.x)));
                rimMask *= 1.-fold*max(f.pitch,smoothstep(.423,.579,abs(headLight.w)));
                float softJaw = 1.-smoothstep(1.41,2.46,p.y-.63*abs(p.x));
                float outline = (1.-smoothstep(.073,.224+.088*near,facing))*rimMask*(1.-.76*near*warmth);
                color += float3(.154,.311,.366)*border*rimMask*cheek;
                color *= 1.-float3(.206,.335,.329)*outline*(1.19-.62*cheek);
                color *= 1.-float3(.024,.058,.044)*softJaw*(1.-cheek)*(1.-lateral);
                color += float3(.063,.156,.183)*warmth*rimMask*border*(1.-near);
                float sweep = smoothstep(.16,.438,abs(headLight.w))*(1.-smoothstep(.56,.81,abs(headLight.w)));
                float cheekLight = smoothstep(.009,.36,f.uv.y)*(1.-smoothstep(.54,1.79,f.uv.y));
                color += float3(.022,.034,.009)*sweep*cheekLight*(1.-smoothstep(5.69,7.32,p.y))*smoothstep(-1.,3.3,f.uv.x);
                color = mix(jawHighlight(color,f.uv,abs(headLight.w),p),color,f.pitch);
                // Blend reflected light across the front of the chin.
                float chinMask = (1.-smoothstep(2.43,4.46,p.y-.42*abs(p.x)))*smoothstep(4.,7.,p.z);
                float3 diffuseChin = float3(.974,.816,.776);
                color = mix(color,diffuseChin,chinMask*(.548*direct+.472*sweep)*(1.-border)*(1.-smoothstep(1.45,3.6,abs(p.x))));
                // Distance to the opposite cheek, in the other diagonal.
                float v = clamp(f.strand-8.5,-4.5,4.61);
                float edgeDist = f.uv.x+2.229-v*(-.00475+v*(.0477+.00495*v));
                float threeQuarter = smoothstep(.25,.420,abs(headLight.w))*(1.-smoothstep(.46,.59,abs(headLight.w)));
                float far = smoothstep(3.81,5.54,f.strand)*(1.-smoothstep(10.87,13.02,f.strand));
                float roll = (1.-smoothstep(.063,.186,edgeDist))*threeQuarter*far;
                color += float3(.096,.166,.219)*roll*(1.-f.pitch);
                float join = smoothstep(.479,.712,abs(headLight.w))*(1.-smoothstep(2.19,4.87,p.z))
                           * (1.-smoothstep(4.63,7.51,p.y));
                color = mix(color,sideThroat(p),join);
                // Roll into the underside of the mandible. Keep this on
                // the curved cheek even when the neck rotates away.
                float rear = 1.-smoothstep(4.52,7.8,p.z);
                float underJaw = (1.-smoothstep(.14,.31,facing))*smoothstep(3.2,5.14,p.z);
                float lower = (1.-smoothstep(2.38,4.93,p.y))*lateral;
                color += lower*(float3(.008,.042,.048)*smoothstep(3.19,5.57,p.z)*(1.-smoothstep(6.71,8.19,p.z))
                             - float3(.063,.082,.078)*underJaw*(1.+rear));
                float u = 2.*f.tint.r-1.;
                color = cheekPigment(color,p,headLight.w,expression,f.pitch,face,uniformArt);
                float closed = direct*(1.-smoothstep(.1,.48,performance.w));
                float opened = sweep*smoothstep(.37,.84,performance.w)*(1.-expression.y);
                float zone = smoothstep(.16,.81,f.tint.g)*(1.-smoothstep(2.17,2.73,abs(p.x)));
                zone *= 1.-smoothstep(.42,.96,abs(p.y-lipSeamY));
                if (zone > 0.) {
                    // At grazing angles a lip pixel can span the adjacent atlas swatch.
                    // Cap the mip footprint so the cheek stays free of coloured flecks.
                    constexpr sampler lipInk(filter::linear, mip_filter::linear, address::clamp_to_edge, lod_clamp(0.,3.));
                    float2 closedUV = closedLip(p,u);
                    float3 shut = f.pitch > 0. ? face.sample(lipInk,closedUV,bias(-.44)).rgb
                                               : face.sample(art,closedUV,bias(-.44)).rgb;
                    float3 smile = uniformArt.sample(art,smileLip(p,u,f.tint.b,-sign(headLight.w)),bias(-.44)).rgb;
                    color = mix(color,shut,closed*zone);
                    color = mix(color,smile,opened*zone);
                    float profile = lateral*(1.-smoothstep(.13,.42,performance.w));
                    color = profilePaint(color,p,u,f.tint.b,profile*zone,panelArt);
                    // Use the soft closed stroke on both sides of a lowered face.
                    float blush = .22*(1.-smoothstep(.38,.80,abs(p.y-lipSeamY)));
                    float3 relaxed = mix(shut,float3(1.,.80,.767),blush);
                    color = mix(color,relaxed,f.pitch*(1.-smoothstep(.14,.47,performance.w))*zone);
                }
                band = mix(band,1.,join);
                edge = 0.;
            } else if (kind == 13) {
                // Keep a downward glance without losing the pupil under the lid.
                float2 gaze = performance.xy;
                gaze.y -= .66*f.strand*min(gaze.y,0.);
                float3 eye = cornea(p,f.uv,gaze,headLight.w,f.strand,face,uniformArt);
                return float4(eye*mix(float3(.943,.86,.935),float3(1),faceLight(p,headLight.xyz)),1);
            } else if (kind == 14) {
                float u = f.uv.x, v = f.uv.y;
                float3 ink = mix(float3(.217,.111,.16),float3(.312,.129,.138),smoothstep(.51,1.,u));
                float gloss = 1.-smoothstep(.172,.41,abs(v-.688+.57*(u-.54)));
                float light = (1.-smoothstep(.006,.214,abs(u-.534)))*gloss;
                ink += float3(.304,.201,.249)*light;
                float fibre = cos(23.8*v+4.32*u+1.43*sin(6.*u));
                ink *= .91+.116*smoothstep(.11,.64,v) + .084*fibre*(1.-smoothstep(.074,.193,fwidth(v)));
                // Tint the raised eyeliner from its rest-space swatch.
                float2 pixel = float2(658.5,1053.42)+p.xy*float2(32.667,-32.667);
                float3 brush = face.sample(art,pixel/1254.,bias(-.47)).rgb;
                float dark = 1.-smoothstep(.211,.438,brush.g);
                ink = mix(ink,brush,dark*(.89-.55*smoothstep(.03,.89,abs(headLight.w))));
                float bottom = 1.-smoothstep(.13,.48,f.strand);
                ink = mix(ink,float3(.566,.272,.253),bottom*.89);
                return float4(ink,1);
            } else if (kind == 15) {
                color = uniformArt.sample(art,f.uv,bias(-.34)).rgb;
                if (f.tint.r > .8) {
                    // The underside of the folded ivory cap can sample the
                    // painted shadow next to the sleeve on the source atlas.
                    color = max(color,float3(.67,.58,.67));
                } else if (f.strand < .1) {
                    // Woven side panels follow the taper of the tunic.
                    float d = abs(p.x)-4.3-.14*(p.y-17.)-.75*smoothstep(29.,38.,p.y);
                    float lengthMask = smoothstep(12.,17.,p.y)*(1.-smoothstep(38.,43.,p.y));
                    float aa = clamp(fwidth(d),.03,.56);
                    float trim = 1.-smoothstep(.057,.12+aa,abs(d));
                    float inner = 1.-smoothstep(.025,.056+aa,abs(d+.54));
                    float dart = abs(abs(d+2.)-.31*abs(p.y-21.));
                    float motif = (1.-smoothstep(.015,.08+aa,dart))*(1.-smoothstep(3.,6.,abs(p.y-21.)));
                    color = mix(color,float3(.15,.155,.36),.64*smoothstep(-.07,.07,d));
                    color = mix(color,float3(.44,.55,.86),(.56*inner+.41*motif)*lengthMask);
                    color = mix(color,float3(.97,.74,.49),trim*lengthMask);
                }
            } else if (kind == 18 || kind == 19) {
                color = panelArt.sample(art,f.uv).rgb;
            } else if (kind != 17) {
                color = face.sample(art,f.uv).rgb;
                if (kind == 11 && f.strand < .1) {
                    color = neckTone(p,n,f.uv,headLight,performance.w);
                    edge = 0.;
                    band = 1.;
                } else if (kind == 11 && f.strand < .35) {
                    color = earColor(p,headLight.w,vis);
                    band = 1.;
                    edge = 0.;
                }
            }
            bool skin = kind == 10 || (kind == 11 && f.strand < .35);
            float3 low = skin ? float3(.958,.823,.839) : float3(.735,.712,.91);
            if (kind == 10) {
                // A soft reflected fill keeps the expression readable on the unlit side.
                low += float3(.023,.073,.059)*smoothstep(4.,8.,p.z);
            }
            float shadowTone = skin ? 1.0 : .84+.16*vis;
            float3 ink = skin ? float3(.57,.23,.22) : float3(.18,.115,.31);
            if (kind == 19) {
                float trim = smoothstep(.963,.989,f.strand);
                float fold = sin(.76*p.x+.23*p.y);
                color *= mix(float3(.68,.69,.91),float3(1.03,1.16,1.21),f.strand);
                color += float3(.039,.05,.074)*fold;
                color = mix(color,float3(1,.82,.56),trim);
            }
            float3 litColor = color * mix(low,float3(1),band) * shadowTone;
            if (!skin) litColor += float3(.115,.146,.21)*rim*kick;
            return float4(mix(litColor,ink,edge*.52),alpha);
        }
        // Shared skeleton, hands, lower body, watch and exercise equipment.
        float3 tint = mix(float3(.64,.59,.78),float3(1),smoothstep(.13,.21,lit));
        if (kind == 6) {
            // Keep a distinct cel shadow and a softer halftone on curved limbs.
            float warm = smoothstep(-.06,.19,key)*(.68+.32*vis);
            tint = mix(float3(.94,.695,.735),float3(1,.93,.94),warm);
            tint += float3(.024,.072,.071)*smoothstep(.23,.76,key)*vis;
        }
        float3 enamel = kind == 4 ? float3(.19,.17,.13)*smoothstep(.71,.79,spec) : float3(0);
        if (kind == 4) tint = mix(float3(.69,.48,.34),float3(1),smoothstep(-.3,.53,key));
        if (kind == 7) {
            // Violet reflected light and a satin highlight tie the woven
            // panels to the painted jacket without flattening the folds.
            tint *= (.69+.31*vis)*(.74+.33*soft);
            enamel = float3(.046,.053,.105)*smoothstep(.66,.94,spec)*vis
                   + float3(.05,.061,.119)*rim;
        }
        float contour = kind == 6 ? smoothstep(.55,.92,rim) : edge;
        float3 ink = kind == 6 ? float3(.64,.27,.24) : float3(.18,.11,.29);
        return float4(mix(color*tint+enamel+rim*kick*.06,ink,contour*.59),1);
        #else
        if (kind == 1 || kind == 6) {
            float wrap = (0.60*soft+0.40*saturate(key))*(0.25+0.75*light);
            diffuse = mix(float3(0.722,0.471,0.456),float3(1.05,0.978,0.913),wrap);
            diffuse += float3(0.087,0.142,0.168)*sky;
            diffuse *= 0.927 + 0.073*light;
            shine = float3(0.055,0.047,0.04)*pow(spec,16.0)*light;
            if (kind == 1) {
                float2 px = float2(474.0 + p.x*18.2, 788.0 - p.y*18.25);
                float focus = smoothstep(0.0,3.7,abs(p.x))*(1.0-smoothstep(7.8,10.8,abs(p.x)));
                px.x -= sign(p.x)*9.55*focus*(1.0-smoothstep(2.35,4.2,abs(p.y-16.37)));
                float2 size = float2(1774.0,887.0);
                float2 uv = px/size;
                float3 expression = face.sample(art,uv).rgb;
                float aa = clamp(0.55*fwidth(px.y),1.1,8.0);
                if (p.y>13.6 && p.y<21.1 && abs(p.x)>2.5) {
                    float lid = p.x < 0 ? params.y : params.z;
                    float2 skinUV = float2(px.x+887.0,427.0+0.27*(px.y-427.0))/size;
                    float3 skin = face.sample(art,skinUV).rgb;
                    float3 lower = face.sample(art,float2(uv.x,533.0/887.0)).rgb;
                    skin = mix(skin,lower,smoothstep(479.0,529.0,px.y));
                    expression = eyeColor(px,performance.xy,lid,skin,expression,aa);
                }
                float mouth = (1.0-smoothstep(9.5,10.5,p.y))*(1.0-smoothstep(5.1,7.3,abs(p.x)));
                if (mouth > 0) {
                    float3 laugh = face.sample(art, uv+float2(0.5,0)).rgb;
                    expression = mix(expression,laugh,mouth*smoothstep(0.2,0.76,performance.w));
                }
                float mask = smoothstep(4.4,8.65,p.z)*(1.0-smoothstep(10.94,12.48,abs(p.x)));
                mask *= smoothstep(0.48,2.6,p.y)*(1.0-smoothstep(29.5,31.7,p.y));
                mask *= 1.0-smoothstep(24.2,28.51,p.y+0.313*abs(p.x));
                color = mix(color,expression,mask);
                diffuse = mix(diffuse,float3(1.019,1.004,0.989),mask*(0.686+0.153*light));
                shine *= 0.38;
            }
        } else if (kind == 3) {
            // Longitudinal grain and broad satin highlights follow the swept locks.
            float s = f.strand + 0.008*sin(p.y*0.71+p.z*0.37);
            float grain = sin(s*81.0) + 0.59*sin(s*168.0) + 0.29*sin(s*239.0);
            float fibre = 1.0 + 0.062*grain/(1.0+30.0*fwidth(s));
            float gloss = pow(spec,12.0);
            color *= fibre;
            diffuse = (float3(0.397,0.331,0.327) + 0.29*sky + 0.465*lit) * (0.68+0.32*light);
            shine = float3(0.091,0.068,0.054)*(0.5+0.5*light)*(gloss+0.64*pow(spec,3.2));
            glow *= 0.84;
        } else if (kind == 4) {
            shine = float3(0.29)*(pow(spec,26.0)+0.23*pow(spec,5.0))*light;
        } else if (kind == 7 || kind == 2) {
            float grain = fract(52.982*fract(dot(f.clip.xy,float2(0.06711,0.005837))));
            diffuse *= 0.985+(grain-0.5)*0.069;
            shine = float3(0.049)*sky*pow(spec,4.0);
            glow += float3(0.08,0.071,0.065)*rim*sky;
        }
        // Contact darkening under the fringe, hem and rolled sleeves.
        float ao = 1.0;
        if (kind == 1) {
            float fringe = smoothstep(18.1,28.7,p.y - min(0.0,0.42*p.x));
            ao -= 0.175*fringe + 0.089*smoothstep(9.7,13.2,abs(p.x));
        } else if (kind == 2) {
            ao -= 0.109*smoothstep(32.1,42.4,p.y);
            ao -= 0.083*exp(-0.27*(p.y-7.4)*(p.y-7.4));
        } else if (kind == 3) {
            ao -= 0.20*(1.0-smoothstep(1.0,14.0,p.y))*smoothstep(8.0,15.0,abs(p.x));
        } else if (kind == 7 && f.tint.r<0.4) {
            ao -= 0.19*smoothstep(-4.5,3.8,p.y);
        }
        return float4(saturate((color*diffuse+shine+glow)*ao),1);
        #endif
    }
    """
}
