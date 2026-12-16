extension CompanionRenderer {
    static let portraitMaterials = """
    // A single gradient spans the overlap of the head and the neck.
    float3 sideThroat(float3 p) {
        float under = smoothstep(-.93,4.81,p.y+.036*p.z);
        float3 tone = mix(float3(.99,.831,.79),float3(.963,.754,.705),under);
        float contact = smoothstep(.16,3.96,p.y)*smoothstep(1.24,4.73,p.z);
        tone -= float3(.14,.179,.167)*contact;
        float nape = 1.-smoothstep(-2.,.17,p.z);
        float cast = smoothstep(2.18,6.41,p.y)*(1.-smoothstep(.43,3.41,p.z));
        tone += float3(.003,.025,.018)*nape - float3(.048,.065,.059)*cast;
        return tone;
    }

    float3 profileLips(float3 color, float3 p, float support, float lateral) {
        float h = p.y-lipSeamY;
        float seam = 1.-smoothstep(.0,.151,abs(h));
        float lipEdge = (1.-smoothstep(1.51,2.41,abs(p.x)))*support;
        float warm = (1.-smoothstep(.085,.47,abs(h)))*lipEdge;
        color = mix(color,float3(.971,.726,.691),lateral*warm*(.40+.593*seam));
        float lower = exp(-8.*(h+.37)*(h+.37))*lipEdge;
        float gloss = (1.-smoothstep(.014,.139,abs(h+.397-.157*abs(p.x))))*(1.-smoothstep(.092,.41,abs(abs(p.x)-.724)));
        color = mix(color,float3(.998,.704,.65),.34*lateral*lower);
        color += float3(.064,.117,.142)*gloss*lateral*lipEdge;
        float rolls = abs(h-.186+.036*abs(p.x));
        float upper = (1.-smoothstep(.032,.22,rolls))*(1.-smoothstep(.16,1.19,abs(p.x)));
        color += float3(.041,.142,.112)*upper*lateral*lipEdge;
        float crease = 1.-smoothstep(.038,.263,abs(h-.023));
        float centre = 1.-smoothstep(.388,.935,abs(p.x));
        float corner = smoothstep(1.36,1.88,abs(p.x))*(1.-smoothstep(1.9,2.2,abs(p.x)));
        color = mix(color,float3(.813,.459,.447),crease*support*(.81*centre+.11*corner)*lateral);
        return color;
    }

    float3 jawHighlight(float3 color, float2 jaw, float view, float3 p) {
        // Measure the rim along the diagonal of the cheek to the chin.
        float x = abs(p.x), a = clamp(.707107*(p.y+x)-6.,-2.,2.72);
        float d = .707107*(p.y-x)-(.057+a*(-.079+a*(.053+.0176*a)));
        float frontal = (1.-smoothstep(.04,.329,view))*smoothstep(4.48,6.11,p.z);
        float arc = smoothstep(2.84,4.19,x)*(1.-smoothstep(5.21,6.03,x))*(1.-smoothstep(5.96,6.62,p.y));
        float rim = (1.-smoothstep(.013,.113,abs(d-.044)))*smoothstep(-.086,.019,d);
        color += float3(.096,.149,.203)*frontal*arc*rim;
        // The edge turns under the chin just past the soft reflected spot.
        float roll = smoothstep(.79,.99,view)*smoothstep(8.21,8.63,p.z);
        float glint = length(float2((x-.84)*1.4,(p.y-1.99)*2.21));
        float underside = (1.-smoothstep(.32,.76,x))*(1.-smoothstep(1.66,2.36,p.y));
        color += roll*(float3(.018,.047,.051)*(1.-smoothstep(.14,.54,glint))
                       - float3(.166,.209,.182)*underside);
        float axis = jaw.x;
        float dist = jaw.y+.129*smoothstep(2.34,5.78,axis);
        float bandEdge = smoothstep(.73,2.57,axis)*(1.-smoothstep(8.,9.24,axis));
        float shine = (1.-smoothstep(.012,.089,abs(dist-.144)))*bandEdge;
        float turnEdge = smoothstep(.239,.389,view)*(1.-smoothstep(.451,.579,view));
        color += float3(.111,.246,.276)*shine*turnEdge*smoothstep(2.42,5.86,axis);
        // A narrow contact edge under the cheek, fading before the chin.
        float ink = (1.-smoothstep(.051,.119,dist))*smoothstep(-.9,1.3,axis)*(1.-smoothstep(5.86,7.74,axis));
        color *= 1.-float3(.387,.55,.541)*turnEdge*ink;
        return color;
    }

    float3 earColor(float3 p, float lateral, float vis) {
        // A warm helix and a shaded concha on both ears.
        float3 lobe = float3(\(CompanionBone.earLobe.x), \(CompanionBone.earLobe.y),
                             \(CompanionBone.earLobe.z));
        float3 ear = float3(abs(p.x),p.yz)-lobe;
        float2 q = float2(.242*(ear.x+.03)-.477*(ear.z+.901),.422*(ear.y-1.99));
        q.x -= .187*q.y;
        float profile = smoothstep(.35,.956,abs(lateral));
        q.x = mix(q.x,-.588*(ear.z+1.12)-.127*q.y,profile);
        // Helix curving into the ear, with a gap at the tragus.
        float r = length((q+float2(.05,-.03))*float2(1.05+.17*q.y,1.));
        float helix = 1.-smoothstep(.035,.17,abs(r-.793));
        float helixShade = 1.-smoothstep(.01,.16,abs(r-.626));
        float2 inner = q+float2(.023,.208);
        float bowl = length(inner*float2(1.49,1.49))+.203*inner.x;
        float hollow = 1.-smoothstep(.33,.604,bowl);
        float ridge = abs(length((q+float2(.33,.046))*float2(.941,1.24))-.591);
        float fold = (1.-smoothstep(.031,.138,ridge))*smoothstep(-.37,.24,q.x);
        float notch = abs(q.y-.012-.51*q.x+.44*q.x*q.x);
        float crus = (1.-smoothstep(.016,.112,notch))*(1.-smoothstep(.09,.367,abs(q.x+.1)));
        float tragus = 1.-smoothstep(.066,.246,length(q+float2(.50,.173)));
        float shadow = .58*smoothstep(.04,.89,q.y) + .61*helixShade + .45*hollow;
        float3 color = float3(.99,.789,.733)-float3(.143,.258,.196)*shadow;
        color -= float3(.108,.184,.161)*hollow*(1.-fold);
        color += float3(.116,.182,.141)*(.61*helix+1.02*fold+.89*tragus+1.11*crus);
        color -= float3(.084,.221,.179)*crus*smoothstep(.09,.167,notch);
        color *= 1.-float3(.065,.104,.077)*(1.-vis);
        float2 canal = float2(-.61*(ear.z+1.08),.445*(ear.y-2.07));
        float2 bowlUV = float2(.84*canal.x-.208*canal.y,canal.y);
        float dish = length(bowlUV);
        float earRim = 1.-smoothstep(.027,.111,abs(dish-.88));
        float rimShade = 1.-smoothstep(.029,.118,abs(dish-.69));
        float bend = .42-.313*canal.y-1.72*canal.y*canal.y;
        float crura = 1.-smoothstep(.021,.153,abs(canal.x-bend));
        float cavity = 1.-smoothstep(.48,.69,dish);
        float3 shell = float3(1.,.828,.745)-float3(.052,.179,.141)*rimShade;
        shell -= float3(.11,.223,.20)*cavity*(1.-.47*canal.x);
        shell += float3(.135,.17,.16)*(earRim+crura*cavity);
        float cavityRim = 1.-smoothstep(.02,.121,abs(canal.y+.456-.27*canal.x-.179*canal.x*canal.x));
        float tragusFold = 1.-smoothstep(.023,.133,abs(canal.x+.27+.118*canal.y+1.13*canal.y*canal.y));
        shell -= float3(.12,.203,.179)*cavity*max(cavityRim,tragusFold);
        float canalLight = 1.-smoothstep(.041,.283,length((canal-float2(-.409,-.108))*float2(1.27,.59)));
        shell += float3(.191,.234,.243)*canalLight;
        shell += float3(.07,.089,.083)*(1.-smoothstep(.09,.38,length(canal-float2(.11,-.021))));
        return mix(color,shell,profile*.897);
    }

    // The iris is fixed in head space. Only the lids close over it.
    float3 cornea(float3 p, float2 uv, float2 gaze, float sideView, float down, texture2d<float> portrait,
                   texture2d<float> artwork) {
        float side = sign(p.x);
        float profile = smoothstep(.22,1.,sideView*side);
        float lateral = smoothstep(.789,.998,sideView*side);
        float farEye = smoothstep(.53,.94,-sideView*side);
        constexpr sampler detail(filter::linear, mip_filter::linear, address::clamp_to_edge);
        float perspective = smoothstep(.02,.52,abs(sideView))*(1.-smoothstep(.53,.974,abs(sideView)));
        // Keep the gaze centred as the visible area of the two corneas changes.
        float2 q = float2(abs(p.x)-4.315+.222*profile+.017*lateral-.585*perspective,p.y-12.038+.029*profile);
        float recede = smoothstep(.0,.36,-sideView*side)*perspective;
        q.x += 1.041*recede+.265*lateral*(q.y+.521);
        q.y += .042*recede+.146*lateral+.118*perspective*(1.-recede);
        q -= float2(side*gaze.x*.84,gaze.y*.8);
        q += float2(.136,-.127)*(perspective-recede)+float2(-.027,.029)*recede;
        q *= float2(.711+.49*profile-.106*lateral-.022*perspective+.129*recede,.689-.005*perspective);
        float straight = 1.-smoothstep(.0,.38,abs(sideView));
        float2 at = float2(side<0. ? 514. : 800.,658.);
        // The two iris centres differ slightly in the original design.
        // Keep the brushwork on the cornea, independent of the moving lids.
        float2 rest = p.xy-float2(.84,.8)*gaze+float2(.021,.048);
        float2 island = float2(658.5,1053.42)+float2(32.667,-32.667)*rest;
        float2 front = (island-at)/float2(side*43.3,-44.6);
        q = mix(q,front,straight);
        // The curved socket shears the far iris more than the near one.
        q.y += down*((.13+.185*recede)*q.x+.033);
        q.x -= down*recede*(.125-.105*q.y);
        q.x *= 1.+down*(.026-.096*recede);
        float r = length(q), aa = clamp(.5*fwidth(r),.008,.21);
        float lid = smoothstep(.199*perspective+.047,.678-.386*lateral-.064*perspective,uv.y+.208*straight+.09*perspective);
        float corners = smoothstep(.57,.99,uv.x)+1.-smoothstep(.0,.14,uv.x);
        float3 white = mix(float3(.575,.427,.459),float3(.993,.944,.944),lid);
        white *= 1.-float3(.124,.22,.206)*corners*(1.+.48*perspective);
        // Both iris islands are cut out of the painted eye. Clamp the
        // exposed crescents to the iris when the gaze leaves neutral.
        // Round the foreshortened pupil while keeping the iris rim fixed.
        float2 offset = q*float2(side*43.3,-44.6);
        float inner = 1.-smoothstep(.21,1.,r);
        offset *= 1.+float2(-.294,.392)*inner*lateral;
        offset.y = clamp(offset.y,-23.+.004*offset.x*offset.x-4.4*straight,32.+5.4*straight);
        float3 iris = portrait.sample(detail,(at+offset)/1254.,bias(-.61)).rgb;
        iris *= 1.-float3(.143,.122,.157)*lateral;
        float gleam = length(q-float2(-.048,.424));
        iris += float3(.287,.315,.372)*(1.-.94*straight-.138*perspective)*(1.-smoothstep(.084,.156+aa,gleam));
        iris *= mix(float3(.713,.655,.743),float3(1.),smoothstep(.0,.367,uv.y+.31*straight+.134*perspective));
        // Foreshortening and the cast shadow across the upper sclera.
        float view = smoothstep(.079,.421,abs(sideView))*(1.-smoothstep(.51,.818,abs(sideView)));
        float rise = uv.y-.266-.208*uv.x+.081*(1.-straight);
        float3 sclera = mix(float3(.749,.64,.656),float3(.991,.95,.96),smoothstep(-.056,.038,rise));
        sclera *= 1.-float3(.058,.067,.059)*smoothstep(.43,.96,uv.x);
        white = mix(white,sclera,.825*(1.-smoothstep(.61,.909,abs(sideView))));
        if (view > 0.) {
            // Keep the glint on the moving iris while the lid closes.
            float a = clamp(q.x,-1.1,1.1), b = clamp(q.y,-.68+.198*a*a,.58-.316*a*a);
            float2 nearUV = float2(512.59-25.1*a-4.8*b-2.29*a*a-5.16*b*b-1.86*a*b,
                                   329.92+2.55*a-23.58*b-1.69*a*a-1.99*b*b+.32*a*b);
            float2 farUV = float2(654.57+20.2*a-3.47*b+1.27*a*a-.51*b*b-.59*a*b,
                                  313.25-3.6*a-23.49*b-1.77*a*a-2.09*b*b-.20*a*b);
            float2 tile = sideView*side > 0. ? nearUV : farUV;
            float3 brush = artwork.sample(detail,tile/float2(1536.,1024.),bias(-.35)).rgb;
            iris = mix(iris,brush,view*(1.-smoothstep(.91,1.085,r)));
        }
        #if FEIYU
        float value = dot(iris,float3(.25,.54,.21));
        float3 jade = mix(float3(.045,.071,.067),float3(.069,.53,.359),smoothstep(.11,.67,value));
        jade = mix(jade,float3(.901,.93,.346),smoothstep(.62,.94,value));
        iris = mix(jade,float3(1,.985,.881),smoothstep(.792,.95,min(iris.r,iris.b)));
        #endif
        float radius = mix(.976,1.023-.015*side,straight)-.047*view+.039*recede*view;
        float curve = q.x+view*(.057-.115*recede-.043*q.y);
        float dist = mix(r,length(float2(curve,q.y*1.036)),view);
        float3 color = mix(iris,white,smoothstep(radius-aa,radius+aa,dist));
        float warmth = 1.-smoothstep(.0,.436,uv.x);
        color = mix(color,float3(.99,.869,.851),warmth*(.61+.289*lateral-.41*perspective)*(1.-.259*smoothstep(.38,.86,sideView*side)));
        color = mix(color,float3(.995,.87,.825),lateral*(1.-smoothstep(.13,.326,uv.x))*(1.-smoothstep(.39,.576,uv.y)*.214));
        color *= 1.-float3(.213,.33,.266)*farEye;
        color *= 1.-float3(.076,.143,.128)*straight*smoothstep(.771,1.09,uv.x);
        color *= 1.-float3(.057,.089,.097)*perspective*smoothstep(.76,1.,r);
        float outer = smoothstep(.66,.946,uv.x);
        float line = smoothstep(.926-.112*outer,.998-.099*outer,uv.y);
        line = max(line,straight*(1.-smoothstep(.009,.067,1.-uv.y))*smoothstep(.29,.7,uv.x));
        float tear = length(float2((uv.x-.44)*2.,uv.y-.953));
        color += float3(.17,.198,.175)*(1.-smoothstep(.021,.061,tear));
        return mix(color,float3(.67,.313,.237),line*(.013+.874*smoothstep(.21,.65,uv.x)));
    }

    // Shape the terminator in head space. The shadow clears the brow, curls
    // around the cheek and narrows again at the chin as the key light moves.
    float faceLight(float3 p, float3 light) {
        float2 key = normalize(light.xz + float2(0,.0001));
        float y = p.y;
        float cheek = 1.-smoothstep(0.,4.5,abs(y-8.));
        float jaw = 1.-smoothstep(1.,7.5,y);
        float bridge = 1.-smoothstep(.15,2.,abs(y-8.0));
        float threshold = key.y * (8.9 - 2.1*jaw) + 1.74 + .81*cheek;
        threshold += (1.-smoothstep(1.2,3.01,abs(p.x)))*(.7*jaw+.45*cheek);
        threshold -= .42*jaw;
        threshold -= bridge*(1.-smoothstep(.8,2.1,abs(p.x)))*.89;
        float distance = threshold + p.x*key.x;
        float aa = .27+.61*jaw+clamp(fwidth(distance),.052,.25)+.865*cheek;
        return smoothstep(-aa,aa,distance);
    }

    // Let the key follow the sculpt within the broad cel shadow. The inner
    // cheek faces forward and the zygomatic arch catches light as it turns.
    float3 complexion(float3 p, float3 n, float key, float azimuth) {
        float x = abs(p.x);
        float side = smoothstep(.13,.94,abs(azimuth));
        float face = smoothstep(1.65,5.86,p.z) * (1.-smoothstep(13.5,16.,p.y));
        float cheek = 1.-smoothstep(.12,1.,length((float2(x,p.y)-float2(4.6,8.43))/float2(4.3,3.42)));
        float bridge = (1.-smoothstep(.21,1.91,x)) * smoothstep(6.42,8.11,p.y)
                     * (1.-smoothstep(10.35,12.61,p.y));
        float arch = smoothstep(1.23,4.42,x) * (1.-smoothstep(6.43,8.3,x));
        float socket = arch*(1.-smoothstep(.21,2.36,abs(p.y-11.92)));
        float jaw = 1.-smoothstep(1.88,4.67,p.y);
        float lower = 1.-smoothstep(-.52,.11,n.y);
        // The plane below the cheek turns away from the key before the
        // jaw. Use a soft transition so the mouth corner stays continuous.
        float hollow = arch*(1.-smoothstep(.14,2.71,abs(p.y-5.84-.28*(x-4.))));
        float shade = mix(.41,.76,side)*(1.-smoothstep(-.23,.88,key));
        float turn = smoothstep(.05,.66,n.z);
        shade += .40*(1.-turn)*smoothstep(2.,5.7,x);
        shade += .49*socket + .22*lower*(.48*jaw+.45*arch+bridge);
        shade += hollow*(.17+.30*lower)*(.39+.48*side);
        // Keep a broad terminator on the lower cheek. The narrow plane
        // under the nose turns much more quickly than the malar surface.
        float plane = smoothstep(.86,4.7,x) * (1.-smoothstep(7.5,9.4,x));
        float underEye = smoothstep(5.6,8.6,p.y)*(1.-smoothstep(9.,11.,p.y));
        float alar = (1.-smoothstep(.52,1.99,x)) * (1.-smoothstep(.06,1.1,abs(p.y-7.75)));
        shade += (.22+.62*side)*(.265*plane+.13*hollow+.38*alar*lower);
        shade += .25*(1.-smoothstep(-.64,.45,n.y))*arch*(1.-underEye);
        float3 tone = float3(1.)-float3(.049,.143,.119)*shade;
        float lift = smoothstep(.46,.92,key);
        tone += float3(.036,.082,.069)*cheek*lift;
        tone += float3(.044,.083,.073)*bridge*lift*(1.-.69*side);
        tone += float3(.023,.058,.047)*underEye*plane*lift;
        float front = 1.-smoothstep(1.2,3.73,x);
        float mid = (1.-smoothstep(.32,2.45,abs(p.y-6.91)))*front;
        tone -= float3(.034,.104,.088)*mid*(.15+.36*lower+.25*(1.-turn));
        tone += float3(.033,.086,.077)*front*jaw*lift;
        tone += float3(.043,.065,.064)*smoothstep(.13,.88,key)*lower*jaw;
        float roll = smoothstep(.34,.94,n.y)*smoothstep(.25,.74,key);
        tone += float3(.036,.056,.048)*cheek*roll;
        return mix(float3(1.),tone,face);
    }

    // Both lip rims and the lining use the same rest-space brush coordinates.
    float2 closedLip(float3 p, float u) {
        return float2(658.9+31.31*p.x,869.17-32.58*(p.y-5.654)-7.41*u*u)/1254.;
    }

    // The smile was painted from the side. Fit each rim separately to the
    // 496 px atlas crop. Vertex weights hold column, influence and row.
    float2 smileLip(float3 p, float u, float row, float side) {
        float s = side*u, s2 = s*s, arc = 1.-s2;
        // Keep brushwork on the lip rolls while the jaw is moving.
        float rim = 5.654+.074*s2-.052*row*(1.-smoothstep(.87,1.,abs(u)));
        float along = 492.6+59.7*s+s2*(-23.5+3.07*s+4.12*abs(u)+9.4*s2)+1.68*row*arc;
        along += 29.*side*(p.x-1.97*u);
        float height = 609.12-8.87*s-3.63*s2+row*arc*(22.23+4.8*s2);
        height -= 29.66*(p.y-rim);
        return (float2(339.,85.)+.5535714*float2(along,height))/float2(1536.,1024.);
    }

    // Anchor both nose and cheek UV charts in head space, before the jaw moves.
    float3 cheekPigment(float3 color, float3 p, float lateral, float4 feeling, float pitch,
                         texture2d<float> face, texture2d<float> art) {
        float angle = abs(lateral), x = abs(p.x), h = p.y-noseTipY;
        float turn = smoothstep(.034,.428,angle), side = -sign(lateral);
        float cheek = smoothstep(.63,3.28,x);
        float weight = (1.-smoothstep(4.84,6.24,x))*smoothstep(4.92,6.59,p.z);
        weight *= smoothstep(6.19-.99*cheek,7.09-.46*cheek,p.y)*(1.-smoothstep(10.81-.47*cheek,12.69-1.49*cheek,p.y));
        weight *= 1.-smoothstep(.47,.853,angle);
        if (weight <= 0.) return color;
        constexpr sampler detail(filter::linear, mip_filter::linear, address::clamp_to_edge);
        float2 area = float2(p.x+.162*side*turn,h-.034*turn);
        float2 uv = float2(658.5,776.11)+area*float2(32.651,-32.65);
        // Taper the swatch before reaching hair, lashes or lipstick.
        uv.y += .68*max(0.,720.-uv.y)-.82*max(0.,uv.y-811.);
        uv = clamp(uv,float2(506.,708.),float2(809.,823.));
        float3 front = face.sample(detail,uv/1254.,bias(-.45)).rgb;
        // Keep the highlight registered with the brush stroke under the nose.
        float3 plane = float3(side*p.x-.156*(1.-turn),h+.034*(1.-turn),p.z-11.58);
        float2 slope = float2(dot(plane,float3(15.576,-2.01,4.907)),
                              dot(plane,float3(-1.77,-16.19,-.495)));
        float2 nearUV = float2(dot(plane,float3(13.08,-2.33,7.42))+616.44,
                               dot(plane,float3(-1.02,-16.1,-1.71))+376.58);
        float2 farUV = float2(dot(plane,float3(20.23,-2.31,7.37))+613.47,
                              dot(plane,float3(-5.37,-15.84,-2.59))+382.38);
        float2 swatch = mix(float2(617.82,378.75)+slope,plane.x < 0. ? nearUV : farUV,cheek);
        swatch.y += .62*max(0.,360.-swatch.y)-.77*max(0.,swatch.y-405.);
        swatch = clamp(swatch,float2(510.,354.),float2(669.,412.));
        float3 angled = art.sample(detail,swatch/float2(1536.,1024.),bias(-.44)).rgb;
        // The smile swatch already includes the warm colour in the cheek.
        float flush = max(0.,feeling.x-.15-turn*.85)+.55*feeling.w;
        float3 paint = mix(front,angled,turn)*(1.-float3(.009,.046,.034)*cheek*flush);
        color = mix(color,paint,.974*weight);
        // Let the soft shadow at the base follow the actual nasal tip.
        // The painted three-quarter highlight alone reads as a white wedge.
        if (pitch > 0. && x < 1.4 && abs(h) < 1.49) {
            float soft = (1.-smoothstep(.1,1.4,x))*(1.-smoothstep(.43,1.49,abs(h)));
            float shade = 1.-smoothstep(.01,.46,abs(h+.68-.20*x));
            float nostril = length(float2((x-.79)*.49,h+.55-.16*(x-.79)));
            float amount = pitch*smoothstep(8.7,9.45,p.z);
            color = mix(color,float3(1.,.864,.821),.125*amount*soft);
            color -= amount*(soft*shade*float3(.022,.149,.115)
                           + float3(.081,.138,.124)*(1.-smoothstep(.014,.109,nostril)));
        }
        return color;
    }

    float3 portraitColor(float3 p, float4 motion,
                         float4 feeling, float4 light, float blink, float lip, texture2d<float> portrait) {
        float x = abs(p.x);
        float3 skin = float3(1.,.886,.846);
        float azimuth = abs(light.w);
        float side = smoothstep(.47,.853,azimuth);
        float warmSide = smoothstep(1.,8.9,-p.x*light.x);
        skin *= 1.-float3(.012,.041,.023)*warmSide;
        float contour = smoothstep(4.9,8.65,x)+.36*(1.-smoothstep(.6,4.8,p.y));
        skin *= 1.-float3(.006,.066,.052)*contour;
        // Follow the turn under the ear so the rear of the jaw meets the
        // shadow on the neck instead of ending in a bright horizontal strip.
        float under = (1.-smoothstep(.75,5.49,p.z))*(1.-smoothstep(2.94,7.7,p.y));
        // Match the deepest neck shadow at the nape and fade it out
        // across the visible mandibular plane towards the ear.
        skin = mix(skin,float3(.92,.771,.746),under*(1.-smoothstep(.15,.46,azimuth)));
        float3 baseSkin = skin;
        float forehead = smoothstep(13.,16.,p.y);
        skin *= 1.-float3(.004,.04,.048)*forehead;
        // The original painting is a material atlas. Only sample bare
        // cheek skin here, never the eye, hair, nose or mouth silhouettes.
        constexpr sampler detail(filter::linear, mip_filter::linear, address::clamp_to_edge);
        float2 pixel = float2(659.3,1053.9)+p.xy*float2(32.49,-32.49);
        float blush = smoothstep(.62,3.84,x)*(1.-smoothstep(4.64,7.59,x))
                    * smoothstep(5.93,8.86,p.y)*(1.-smoothstep(9.21,11.14,p.y));
        float2 patch = clamp(pixel,float2(486.,711.),float2(829.,779.));
        float3 pigment = portrait.sample(detail,patch/1254.,bias(-.46)).rgb;
        skin = mix(skin,pigment,blush*(.66+.269*side));
        skin *= 1.-float3(.009,.046,.034)*blush*(feeling.x+.55*feeling.w);
        // Taper each brow along its own arc. The head mesh already lifts
        // with motion.z. An asymmetric expression adds a tilt to the arc.
        float t = saturate((x-1.43)/5.35), arch = 4.*t*(1.-t);
        float browHeight = 14.188 + .618*arch + .705*t + (.431-.473*arch)*smoothstep(.83,.99,azimuth) + .21*motion.z
                         + .264*sign(p.x)*feeling.z - .442*(1.-t)*feeling.w;
        float browWidth = .38*sqrt(arch)*(1.-.536*t)*(1.-.39*smoothstep(.84,1.,azimuth));
        float feather = clamp(.66*fwidth(p.y-browHeight),.021,.17);
        float brow = 1.-smoothstep(browWidth-feather,browWidth+feather,abs(p.y-browHeight));
        brow *= smoothstep(.0,.056,t)*(1.-smoothstep(.948,1.,t))*smoothstep(3.,6.,p.z);
        float sweep = (p.y-browHeight)*6.27 - 2.18*t;
        float fleck = cos(sweep*9.3)*.042*(1.-smoothstep(.27,1.9,fwidth(sweep)));
        float3 browColor = FEIYU ? float3(.43,.071,.061) : float3(.341,.291,.432);
        skin = mix(skin,browColor+fleck,brow*(.64+.151*t));
        float fold = 13.816 - .154*(x-4.754)*(x-4.754);
        float centered = (1.-smoothstep(.03,.35,azimuth))*(1.-blink);
        float shadowArc = 10.983+.085*(x-4.36)*(x-4.36);
        float lidShadow = 1.-smoothstep(.031,.64,abs(p.y-shadowArc));
        skin *= 1.-float3(.012,.041,.032)*lidShadow*arch*centered;
        float shadow = 1.-smoothstep(.12,1.22,abs(p.y-fold+.36));
        skin *= 1.-float3(.049,.219,.222)*arch*shadow*(1.-.84*blink);
        float lower = 1.-smoothstep(.04,.57,abs(p.y-10.97-.119*(x-4.428)*(x-4.428)));
        skin *= 1.-float3(.025,.095,.079)*lower*arch*(1.-blink)*(1.-.66*centered);
        float crease = 1.-smoothstep(.012,.121,abs(p.y-fold));
        skin *= 1.-float3(.213,.367,.293)*crease*arch*(1.-blink);
        float socket = (1.-smoothstep(.21,.83,abs(p.y-fold+.51)))*(1.-blink);
        skin *= 1.-float3(.052,.139,.113)*socket*arch;
        skin += float3(.037,.082,.073)*(1.-smoothstep(.0,.27,abs(p.y-fold+.174)))*arch*(1.-blink);
        // Follow the lower lid with a warm, soft edge.
        float returnArc = 11.014+.084*(x-4.05)*(x-4.05)+.46*smoothstep(5.44,6.598,x);
        float edge = smoothstep(4.28,6.17,x)*(1.-smoothstep(6.64,7.64,x));
        skin *= 1.-float3(.068,.221,.167)*edge*(1.-smoothstep(.032,.491,abs(p.y-returnArc)))*centered;
        float tail = length(float2((x-6.58)*.95,p.y-12.218));
        skin *= 1.-float3(.087,.151,.138)*(1.-smoothstep(.14,1.03,tail))*(1.-blink);
        float canthus = length(float2((x-6.69)*.807,p.y-12.26));
        skin *= 1.-float3(.087,.204,.177)*(1.-smoothstep(.33,1.53,canthus))*(1.-blink)*(1.-smoothstep(.16,.664,azimuth));
                // The seam is rigged to the two lip rims. Its painted border
        // separates with the mouth without moving the teeth or the tongue.
        float h = p.y-lipSeamY;
        float2 vermilion = float2(659.7+30.96*p.x,869.6-32.3*h-1.55*x*x);
        float3 lips = portrait.sample(detail,vermilion/1254.,bias(-.41)).rgb;
        lips += float3(0.,.006,.008);
        float lipMask = (1.-smoothstep(1.91,2.86,x))*(1.-smoothstep(.36,1.47,abs(h+.134)));
        skin = mix(skin,lips,lipMask*smoothstep(.015,.258,lip));
        return mix(baseSkin,skin,smoothstep(.2,3.26,p.z));
    }

    // The profile in the turnaround has a short dip at the centre and
    // a small flick at the corner. Unwrap it along the actual rolled lips.
    float3 profilePaint(float3 color, float3 p, float u, float row, float strength,
                        texture2d<float> panel) {
        if (strength <= 0.) return color;
        constexpr sampler ink(filter::linear, address::clamp_to_edge);
        float t = abs(u), arc = t*t;
        float rim = 5.654+.074*arc-.052*row*(1.-smoothstep(.87,1.,t));
        float h = p.y-rim;
        float along = 247.3+arc*(104.-40.*t)+33.*(abs(p.x)-1.97*t);
        along += (1.-arc)*(2.*row-18.*h-13.*max(h,0.));
        float height = 624.7+2.3*row*(1.-arc)-arc*(9.2+9.1*arc)-34.6*h;
        // Keep the pale background beyond the silhouette out of the pigment.
        along = max(along,257.+clamp(height-625.,-11.,0.)*1.28);
        float2 uv = (float2(671.,48.)+.1607143*float2(along,height))/float2(1536.,1024.);
        float3 tint = panel.sample(ink,uv,level(0)).rgb;
        float corner = smoothstep(.52,.957,t)*(1.-smoothstep(1.95,2.24,abs(p.x)));
        float crease = 1.-smoothstep(.031,.246,abs(h+.035));
        float streak = (1.-smoothstep(.025,.235,abs(h-.27)))*(1.-smoothstep(.39,.75,t));
        tint += float3(.039,.072,.066)*streak;
        tint -= float3(.119,.141,.114)*crease*corner;
        float highlight = (1.-smoothstep(.019,.108,abs(h+.248-.165*t)))
                        * (1.-smoothstep(.056,.222,abs(t-.482)));
        float dip = (1.-smoothstep(.024,.184,abs(h+.043)))*(1.-smoothstep(.28,.49,t));
        tint += float3(.027,.063,.064)*highlight-float3(.033,.061,.038)*dip;
        return mix(color,tint,.672*strength);
    }

    float4 mouthColor(Output f, float view, float opening, float purse,
                      texture2d<float> face, texture2d<float> uniformArt, texture2d<float> panel) {
        constexpr sampler art(filter::linear, mip_filter::linear, address::clamp_to_edge);
        float3 p = f.local;
        float x = 2.*f.uv.x-1., t = f.uv.y;
        float tongue = smoothstep(.45,.838,t-.28*x*x);
        float3 inside = mix(float3(.674,.279,.245),float3(.981,.615,.568),tongue);
        float seam = 1.-smoothstep(.13,.42,opening);
        float3 tone = mix(float3(.741,.372,.376),float3(.837,.544,.51),smoothstep(.71,.99,abs(view)));
        inside = mix(inside,tone,seam*(1.-smoothstep(.017,.36,abs(x))));
        float teeth = (1.-smoothstep(.291,.462,t+.154*x*x))*(1.-purse);
        teeth *= smoothstep(.18,.54,opening)*(1.-smoothstep(.61,.91,abs(x)));
        teeth *= 1.-smoothstep(.51,.94,abs(view));
        inside *= 1.-float3(.406,.617,.52)*smoothstep(.686,.953,abs(x));
        inside = mix(inside,float3(.996,.91,.874),teeth);
        // The mouth lining stretches between the moving rims. Sample
        // only its interior from the smile in the costume atlas.
        float u = 2.*f.tint.r-1.;
        float2 uv = smileLip(p,u,f.tint.b,1.);
        float reverse = smoothstep(.0,.38,view);
        float2 opposite = smileLip(p,u,f.tint.b,-1.);
        float3 farSmile = uniformArt.sample(art,opposite,bias(-.44)).rgb;
        float3 enamel = uniformArt.sample(art,uv,bias(-.44)).rgb;
        float visible = smoothstep(.21,.55,opening)*(1.-purse)*(1.-smoothstep(.56,.95,abs(view)));
        float profile = smoothstep(.72,.985,abs(view));
        float rim = (1.-smoothstep(.089,.356,t))*smoothstep(.47,.78,opening);
        inside = mix(inside,float3(.962,.758,.718),rim*profile*(1.-smoothstep(.35,.91,abs(x)))*.44);
        float centre = smoothstep(.164,.529,abs(x))*(1.-smoothstep(.69,1.03,abs(x)));
        float3 fold = mix(float3(.693,.343,.33),float3(.986,.734,.672),centre);
        inside = mix(inside,fold,profile*seam*.97);
        float3 paint = mix(inside,mix(enamel,farSmile,reverse),visible*.985);
        float soft = smoothstep(.43,.86,opening)*profile;
        float3 reflected = mix(float3(.766,.423,.388),float3(.985,.703,.68),smoothstep(.11,.85,t));
        paint = mix(paint,reflected,soft*(1.-smoothstep(.69,1.,abs(x)))*.865);
        float close = (1.-smoothstep(.1,.48,opening))*(1.-smoothstep(.07,.402,abs(view)));
        paint = mix(paint,face.sample(art,closedLip(p,u),bias(-.44)).rgb,close);
        paint = profilePaint(paint,p,u,f.tint.b,profile*seam,panel);
        paint = mix(paint,float3(.778,.403,.399),.92*seam*f.pitch);
        return float4(paint,1);
    }

    float3 neckTone(float3 p, float3 n, float2 uv, float4 headLight, float opening) {
        // Round the shadow under the jaw. Let it disperse
        // towards the collar instead of cutting across the throat.
        float side = p.x + 1.12*headLight.x;
        float height = p.y + .82 - .533*sqrt(.245+side*side) + .223*(p.z-3.);
        float neck = smoothstep(-.71,.89,height-.06);
        float ambient = smoothstep(-4.1,.81,p.y);
        float nape = 1.-smoothstep(-4.1,2.31,p.z);
        float3 color = mix(float3(1.,.866,.831),float3(.866,.627,.592),neck);
        color *= 1.-float3(.041,.078,.076)*ambient - float3(.027,.075,.051)*nape;
        // The two planes running down from behind the ears converge
        // towards the collar. Work in rest coordinates so the
        // reflected light bends with the neck.
        float y = uv.y*60.;
        float x = abs(2.*uv.x-1.);
        float plane = smoothstep(.24,.96,x-.103*(y-48.));
        float hollow = 1.-smoothstep(.0,.47,x);
        color *= 1.-float3(.029,.069,.058)*plane*(1.-nape);
        color *= 1.-float3(.026,.063,.049)*(1.-smoothstep(45.48,48.13,y+.5*hollow));
        color += float3(.015,.036,.039)*hollow*(1.-neck)*(1.-nape);
        color += float3(.008,.028,.028)*smoothstep(2.7,4.4,abs(p.x));
        float edgeLight = 1.-smoothstep(.155,.583,abs(n.z));
        color += float3(.212,.318,.319)*edgeLight*(1.-.503*neck);
        // The jaw and its shadow share the same origin in the moving head.
        float turn = abs(headLight.w);
        float front = 1.-smoothstep(.066,.4,turn);
        float sweep = smoothstep(.11,.433,turn)*(1.-smoothstep(.53,.788,turn));
        float gap = 1.34+.583*sqrt(.138+p.x*p.x)-p.y-.43*opening;
        float width = 1.925-1.02*smoothstep(1.83,3.62,abs(p.x));
        float scatter = smoothstep(-.15,1.9,gap);
        float3 shade = float3(.791,.548,.53)+float3(.048,.06,.056)*scatter;
        float3 spill = float3(.922,.718,.691);
        float3 direct = mix(shade,spill,smoothstep(width-.45,width+.21,gap));
        direct += float3(.016,.036,.064)*smoothstep(2.67,3.76,abs(p.x));
        direct += float3(.12,.183,.217)*edgeLight*smoothstep(3.41,3.898,abs(p.x));
        float2 arc = jawCurve(p,-sign(headLight.w));
        float distance = .093-arc.y;
        // The diagonal jaw guide ends near the chin. Round the
        // shadow over the tip before following the opposite cheek.
        float along = -.899*p.x*sign(headLight.w)+.438*p.z;
        float far = smoothstep(1.9,3.74,along);
        float tip = along-3.53;
        float arch = 3.266+along*(-.625+.032*along);
        float clearance = mix(arch,1.557+.309*tip*tip,smoothstep(2.44,3.22,along))-p.y;
        distance = mix(distance,clearance,smoothstep(1.51,2.22,along))+.32*(.88-opening);
        float near = smoothstep(2.34,4.49,arc.x+.62*distance);
        float fall = smoothstep(.46,1.83,distance+.49*near+.413*far+.396*smoothstep(1.18,2.46,arc.x));
        float3 bounced = mix(float3(.839,.631,.581),float3(.973,.801,.763),far);
        float3 angled = mix(float3(.711,.476,.442),bounced,fall);
        angled = mix(angled,float3(.815,.619,.601),near*.91);
        angled += mix(float3(.336,.455,.518),float3(.442,.617,.677),far)
                 *(1.-smoothstep(.052+.05*far,.372+.054*far,abs(n.z)));
        angled *= 1.-float3(.172,.235,.25)*(1.-smoothstep(-.016,.156,distance))*(1.-.58*far);
        color = mix(color,direct,.95*front);
        color = mix(color,angled,.93*sweep);
        color = mix(color,sideThroat(p),smoothstep(.479,.712,turn));
        return color;
    }
    """
}
