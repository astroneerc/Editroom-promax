import CoreImage
import Foundation

/// Time-parametric two-camera transitions. Sampling is in canvas coordinates,
/// with premultiplied alpha preserved for titles and transparent upper tracks.
enum StudioMotionFX {
    private enum Stage: String, CaseIterable {
        case track, lens, spin, kick, optic, gate, paper, cube, space, cards, panes
    }
    private static func stage(_ n: Int) -> Stage {
        switch n {
        case 2,3,21,22,24,26,27,28,29,30,32,33,34,35,36,39,46,47,72,76,77,82,136,164,165,166,167,168,174,175,196,238,289,308,309,310,376,415,420: .track
        case 18,38,56,57,58,60,62,144,151,176,208,229,230,298,307,337,348,371,411: .lens
        case 4,55,108,109,114,115,123,124,126,132,178,190,215,217,255,256,258,260,261,263: .spin
        case 50,53,54,122,156,197,198,205,218,219,220,232,233,234,237,290,393,436,437,451: .kick
        case 75,83,159,191,214,239,254,301,302,313,346,394,395,412,445,446,447,448: .optic
        case 150,212,225,249,265,266,270,306,363,364,365: .gate
        case 1,106,107,204,245,262,368,369,378,380: .paper
        case 0,98,312,352,366,370: .cube
        case 116,353,354,355,356,357,358,359,360,361,362,367,379: .space
        case 6,157,163,200,349: .cards
        case 145,224,228,288,291: .panes
        default: .track
        }
    }

    static func render(_ index: Int, _ a: CIImage, _ z: CIImage, _ p: Double, _ b: CGRect) -> CIImage {
        guard p.isFinite, p > 0, !b.isEmpty, !b.isInfinite else { return a }
        guard p < 1 else { return z }
        let family = stage(index)
        let args: [Any] = [a, z, CIVector(cgRect: b), p, Double(index)]
        guard let k = programs["Motion_" + family.rawValue],
              var image = k.apply(extent: b, roiCallback: { _, _ in b }, arguments: args) else {
            return a.applyingFilter("CIDissolveTransition", parameters: [
                "inputTargetImage": z, "inputTime": p
            ]).cropped(to: b)
        }
        let peak = pow(4.0 * p * (1.0 - p), 5)
        let unit = min(b.width, b.height)
        switch index {
        case 58,60,62,151,208,229,230,260,265,266,270,337,363,364,365:
            let amount = (index == 62 ? 0.16 : index == 270 ? 0.095 : 0.039) * peak * unit
            if amount >= 0.25 {
                image = image.clampedToExtent().applyingFilter("CIZoomBlur", parameters: [
                    kCIInputCenterKey: CIVector(x: b.midX, y: b.midY), kCIInputAmountKey: amount
                ]).cropped(to: b)
            }
        case 22,24,27,33,165,234,290,393,420,451:
            let vertical = index == 22 || index == 24 || index == 165
            let radius = (index == 420 ? 0.087 : 0.021) * peak * unit
            if radius >= 0.25 {
                image = image.clampedToExtent().applyingFilter("CIMotionBlur", parameters: [
                    kCIInputRadiusKey: radius, kCIInputAngleKey: vertical ? Double.pi / 2 : 0
                ]).cropped(to: b)
            }
        default: break
        }
        return image
    }

    // Each group is one immutable kernel. This limits shader compilation while
    // keeping screen-space operations independent of preview resolution or fps.
    private static let programs: [String: CIKernel] = {
        let src = Stage.allCases.map { family in
            let body = fragment(family)
            let extras = [.spin, .kick, .optic, .gate].contains(family)
            let channels = extras ? """
                vec2 ra = 1.0-abs(1.0-mod(A+delta,2.0));
                vec2 rz = 1.0-abs(1.0-mod(B+delta,2.0));
                vec2 ba = 1.0-abs(1.0-mod(A-delta,2.0));
                vec2 bz = 1.0-abs(1.0-mod(B-delta,2.0));
                vec4 red = mix(sample(a,samplerTransform(a,frame.xy+clamp(ra*size,vec2(0.5),size-0.5))),
                               sample(z,samplerTransform(z,frame.xy+clamp(rz*size,vec2(0.5),size-0.5))),opacity);
                vec4 blue = mix(sample(a,samplerTransform(a,frame.xy+clamp(ba*size,vec2(0.5),size-0.5))),
                                sample(z,samplerTransform(z,frame.xy+clamp(bz*size,vec2(0.5),size-0.5))),opacity);
                vec3 shift = vec3(red.r, result.g, blue.b);
                result.rgb = mix(result.rgb,shift,clamp(split,0.0,1.0));
                result.rgb = mix(result.rgb,(red.rgb+blue.rgb)*0.5,clamp(echo,0.0,1.0));
                float contour = abs(dot(red.rgb-blue.rgb,vec3(0.25,0.63,0.12)));
                result.rgb += edge * result.a * smoothstep(0.04,0.2,contour);
            """ : ""
            return """
            kernel vec4 Motion_\(family.rawValue)(sampler a,sampler z,vec4 frame,float t,float n) {
                vec2 size = frame.zw;
                vec2 uv = (destCoord()-frame.xy)/size;
                float unit = min(size.x,size.y);
                vec2 aspect = size/unit;
                vec2 q = uv-0.5;
                vec2 r = q*aspect;
                float radius = length(r);
                float dist = length(q)*1.414214;
                float aa = 1.0/unit;
                float pi = 3.14159265;
                float p = t*t*(3.0-2.0*t);
                float f = t < 0.5 ? 4.0*t*t*t : 1.0-4.0*(1.0-t)*(1.0-t)*(1.0-t);
                float w = 4.0*p*(1.0-p);
                float h = w*w;
                float s = smoothstep(0.33,0.67,t);
                vec2 A = uv;
                vec2 B = uv;
                float opacity = s;
                float gain = 1.0;
                vec3 light = vec3(0.0);
                float gray = 0.0;
                float split = 0.0;
                float echo = 0.0;
                float edge = 0.0;
                vec2 delta = vec2(0.0);
                \(body)
                opacity = clamp(opacity,0.0,1.0);
                vec2 ua = 1.0-abs(1.0-mod(A,2.0));
                vec2 ub = 1.0-abs(1.0-mod(B,2.0));
                vec4 ia = sample(a,samplerTransform(a,frame.xy+clamp(ua*size,vec2(0.5),size-0.5)));
                vec4 ib = sample(z,samplerTransform(z,frame.xy+clamp(ub*size,vec2(0.5),size-0.5)));
                vec4 result = mix(ia,ib,opacity);
                \(channels)
                float y = dot(result.rgb,vec3(0.22,0.70,0.08));
                vec3 rgb = mix(result.rgb,vec3(y),gray)*gain + result.a*light;
                return vec4(max(vec3(0.0),rgb),result.a);
            }
            """
        }
        let kernels = CIKernel.makeKernels(source: src.joined(separator: "\n")) ?? []
        return Dictionary(uniqueKeysWithValues: kernels.map { ($0.name, $0) })
    }()

    private static func fragment(_ family: Stage) -> String {
        switch family {
        case .track:
            return """
            // Direction is the travel of the picture in Core Image's y-up coordinates.
            vec2 d = vec2(-1.0,0.0);
            if (n==2.0 || n==22.0 || n==164.0 || n==376.0 || n==415.0) d=vec2(0.0,1.0);
            if (n==3.0 || n==24.0 || n==26.0 || n==39.0 || n==136.0 || n==165.0 || n==166.0 || n==175.0) d=vec2(0.0,-1.0);
            if (n==21.0 || n==27.0 || n==30.0 || n==32.0 || n==76.0 || n==289.0) d=vec2(1.0,0.0);
            if (n==28.0) d=vec2(1.0,1.0);
            if (n==29.0) d=vec2(1.0,-1.0);
            if (n==34.0) d=vec2(-1.0,1.0);
            if (n==35.0 || n==46.0) d=vec2(-1.0,-1.0);
            float progress = p;
            if (n==22.0 || n==24.0 || n==27.0 || n==33.0 || n==420.0) progress=f;
            if (n==289.0 || n==376.0) progress=t;
            if (n==196.0 || n==309.0) progress=p+0.21*w*sin(4.0*pi*t);
            vec2 normal = vec2(d.y,-d.x);
            float across = dot(q,normal);
            if (n==26.0 || n==32.0) progress+=w*0.095*sin(6.0*across+3.0*t);
            if (n==76.0 || n==77.0) progress+=w*0.048*sin(23.0*across+9.0*t);
            if (n==164.0 || n==168.0) progress+=w*0.19*sin(9.0*across-5.0*t);
            if (n==165.0) progress+=h*0.069*cos(t*47.0);
            if (n==166.0) progress-=w*0.6*across*across;
            if (n==167.0) progress+=w*0.17*across;
            if (n==72.0) progress+=w*0.20*sin(floor(uv.y*39.0)*17.5);
            if (n==82.0) progress+=w*0.32*across;
            if (n==420.0) progress=smoothstep(0.24,0.76,t)+0.035*w*across;
            float part = (dot(q,d)/dot(d,d))+0.5;
            float path = progress-part;
            float softness = (n==22.0 || n==24.0 || n==27.0 || n==33.0) ? 0.13*w+aa : aa;
            opacity=smoothstep(-softness,softness,path);
            A=uv-d*progress;
            B=uv+d*(1.0-progress);
            if (n==30.0 || n==36.0) {
                A+=d*0.30*h*(part-0.5);
                B+=d*0.60*h*(part-0.5);
            }
            if (n==136.0 || n==415.0 || n==309.0) {
                A=0.5+q/(1.0+w*0.07);
                gain=1.0-(1.0-opacity)*w*(0.14+0.21*exp(-abs(path)*34.0));
                if (n==415.0) A.y-=0.23*progress;
                if (n==309.0) B=0.5+(B-0.5)*(1.0+0.39*w);
            }
            if (n==39.0 || n==174.0 || n==175.0 || n==46.0) {
                A=0.5+q/(1.0+0.21*p)-d*progress*0.24;
                float border=1.0-smoothstep(0.007,0.011,abs(path));
                light=vec3(0.135,0.081,0.028)*w+vec3(0.9)*border*w;
                gray=w*0.72;
                if (n==175.0) B.x+=w*q.y*0.16;
                if (n==39.0) B.x+=0.055*w*sin(uv.y*2.6);
                if (n==46.0) B=0.5+(B-0.5)/(1.0+0.85*w);
            }
            if (n==238.0 || n==310.0) {
                A=0.5+(A-0.5)/(1.0+p*(n==238.0 ? 1.35 : 0.6));
                B=0.5+(B-0.5)/(1.0+(1.0-p)*(n==238.0 ? 0.32 : 1.45));
            }
            if (n==308.0) {
                A.x=uv.x/max(0.001,1.0-p);
                B.x=1.0-(1.0-uv.x)/max(0.001,p);
                gain-=w*0.4*exp(-abs(path)*13.0);
            }
            if (n==289.0 || n==376.0 || n==72.0) light+=vec3(0.67)*w*(1.0-smoothstep(0.0,0.004,abs(path)));
            """
        case .lens:
            return """
            float zoomA=1.0;
            float zoomB=1.0;
            vec2 offset=vec2(0.0);
            vec2 scale=vec2(1.0);
            if (n==18.0) scale=vec2(1.0+0.74*w,1.0+0.38*w);
            if (n==38.0) scale*=1.0+2.6*w*exp(-radius*3.0);
            if (n==56.0) scale.x-=0.82*h;
            if (n==57.0) scale-=vec2(0.77,0.45)*h*(1.0-dist*0.5);
            if (n==58.0) zoomB=1.0+2.2*(1.0-f);
            if (n==60.0) zoomA=1.0+2.2*f;
            if (n==62.0) { zoomA=1.0+0.5*p; zoomB=1.0+0.5*(1.0-p); gain+=h*0.52; }
            if (n==144.0) { scale.y-=0.5*w; offset.x=w*q.y*0.87; }
            if (n==151.0) { scale*=1.0-w*0.89*exp(-radius*1.8); zoomA=1.0+2.0*p; }
            if (n==176.0) { zoomB=0.22+0.78*p; opacity=smoothstep(max(abs(q.x),abs(q.y))*2.0-aa,max(abs(q.x),abs(q.y))*2.0+aa,p); }
            if (n==208.0) { zoomA=1.0+7.0*f; zoomB=0.3+0.7*f; }
            if (n==229.0) { zoomA=1.0+5.0*p; zoomB=0.37+0.63*p; offset=vec2(0.10,-0.06)*h; }
            if (n==230.0) { zoomA=1.0-0.67*p; zoomB=1.0+4.2*(1.0-p); }
            if (n==298.0) { offset=sign(q)*0.24*w*(1.0-dist); gain+=h*0.25; }
            if (n==307.0) { zoomA=1.0+1.7*p; zoomB=0.70+0.3*p; opacity=p; }
            if (n==337.0) { offset=0.15*w*vec2(cos(6.28*t),sin(6.28*t)); zoomA=1.0+2.6*t; zoomB=1.0+1.5*(1.0-t); }
            if (n==348.0) { zoomA=1.0-0.46*p; zoomB=1.0+2.0*(1.0-p); light=vec3(0.55)*h*h; gray=w*0.45; }
            if (n==371.0) scale.y-=0.85*h;
            if (n==411.0) { scale.x+=0.85*w; scale.y-=0.19*h; offset.x-=w*(t-0.32)*0.58; }
            A=0.5+(q*scale+offset)/zoomA;
            B=0.5+(q*scale+offset)/zoomB;
            """
        case .spin:
            return """
            float turns=1.45;
            float u=f;
            float sizeA=1.0+0.42*w;
            float sizeB=sizeA;
            vec2 pivot=vec2(0.0);
            if(n==4.0) { turns=2.0*pi; u=p; sizeA=1.0+0.83*w; sizeB=sizeA; }
            if(n==55.0) {
                turns=-pi;
                opacity=smoothstep(0.62*dist-aa,0.62*dist+aa,p);
                sizeB=0.26+0.74*p;
                sizeA=1.0;
                light=vec3(0.51,0.9,0.72)*w*exp(-150.0*abs(0.62*dist-p));
            }
            if(n==108.0 || n==109.0) {
                turns=(n==108.0?1.0:-1.0)*2.44;
                delta=vec2(-r.y,r.x)/aspect*w*0.10;
                split=w;
            }
            if(n==114.0 || n==123.0) turns=n==114.0?1.57:-1.57;
            if(n==115.0 || n==124.0) {
                turns=(n==115.0?1.0:-1.0)*pi;
                u=p;
                sizeA=1.0+1.8*f;
                sizeB=1.0+1.8*(1.0-f);
            }
            if(n==126.0 || n==132.0) {
                float a0=atan(r.y,r.x);
                if(n==126.0) {
                    float blade=fract(a0*0.79577-1.5*p);
                    opacity=smoothstep(-0.006,0.006,p-blade);
                    turns=-1.12;
                } else {
                    float phi=abs(mod(a0+2.5*p,pi/3.0)-pi/6.0);
                    r=mix(r,vec2(cos(phi),sin(phi))*radius,w);
                    turns=pi;
                }
            }
            if(n==178.0 || n==190.0 || n==255.0 || n==256.0 || n==258.0) {
                float ring=floor(radius*(n==256.0?12.0:6.0));
                float direction=1.0-2.0*mod(ring,2.0);
                if(n==178.0) { turns=pi*(1.0-smoothstep(0.34,0.36,radius)); sizeA=1.0; sizeB=1.0; }
                if(n==190.0) { pivot=vec2(0.0,-0.46); turns=2.26; u=p; }
                if(n==255.0) turns=direction*pi;
                if(n==256.0) { turns=(ring+1.0)*0.52; u=p; opacity=smoothstep(0.22,0.78,t+direction*w*0.21); }
                if(n==258.0) {
                    turns=pi*1.5; u=floor(t*12.0+0.5)/12.0;
                    float teeth=fract(atan(r.y,r.x)*9.549+3.0*u);
                    light=vec3(0.65,0.48,0.21)*w*step(0.78,teeth)*step(0.34,radius)*step(radius,0.44);
                }
            }
            if(n==215.0) turns=5.0*exp(-radius*2.8);
            if(n==217.0) { turns=-1.35; u=p+0.24*w*sin(4.0*pi*t); sizeA=1.0+0.32*w*sin(4.0*pi*t); }
            if(n==260.0) { turns=4.7; sizeA=1.0+5.7*p; sizeB=0.43+0.57*p; }
            if(n==261.0) { turns=-2.25; sizeA=1.0-0.63*p; sizeB=3.4-2.4*p; gain=1.0-0.48*w*dist; }
            if(n==263.0) { turns=-1.5; u=p+w*0.12*sin(t*51.0); pivot=w*vec2(0.025*cos(t*37.0),0.06*sin(t*48.0)); }
            float angleA=turns*u;
            float angleB=turns*(u-1.0);
            vec2 rr=r-pivot;
            A=0.5+(pivot+vec2(rr.x*cos(angleA)+rr.y*sin(angleA),rr.y*cos(angleA)-rr.x*sin(angleA))/sizeA)/aspect;
            B=0.5+(pivot+vec2(rr.x*cos(angleB)+rr.y*sin(angleB),rr.y*cos(angleB)-rr.x*sin(angleB))/sizeB)/aspect;
            """
        case .kick:
            return """
            vec2 jump=vec2(sin(t*59.0+0.9),cos(t*43.0));
            vec2 wiggle=vec2(sin(t*29.0),sin(t*37.0));
            vec2 drift=vec2(0.0);
            float roll=0.0;
            float magnify=1.0+0.15*w;
            float ramp=0.0;
            if(n==50.0) { drift.y=0.43*abs(sin(t*3.0*pi)); magnify=1.0+0.18*w*cos(6.0*pi*t); }
            if(n==53.0) drift=jump*0.09;
            if(n==54.0) { drift=wiggle*vec2(0.15,0.035); roll=0.08*jump.x; }
            if(n==122.0) { drift=vec2(0.009,0.135)*jump; magnify+=0.083*h*cos(t*51.0); }
            if(n==156.0) { drift=jump*0.23+wiggle*0.09; roll=0.24*wiggle.x; magnify+=0.26*h; }
            if(n==197.0) { drift=wiggle*0.018; delta=vec2(0.13,0.03)*w; echo=w*0.64; opacity=p; }
            if(n==198.0) { drift=vec2(0.08*cos(12.0*t),0.06*sin(12.0*t)); delta=vec2(-q.y,q.x)*w*0.19; split=w; echo=w*0.41; }
            if(n==205.0) { drift=0.021*wiggle; magnify=1.0+0.04*w; }
            if(n==218.0) { drift=0.053*jump; ramp=1.32; }
            if(n==219.0) { drift=0.083*wiggle; ramp=-0.56; }
            if(n==220.0) { drift=0.047*jump; magnify=1.0-0.32*w; roll=-0.10*cos(t*28.0); }
            if(n==232.0) { drift=0.085*wiggle; delta=vec2(0.004,-0.004)/aspect; edge=w; }
            if(n==233.0) { drift=vec2(0.15*sin(t*15.0),0.065*jump.y); roll=jump.x*0.12; }
            if(n==234.0) { drift.x=0.38*cos(t*5.3); roll=-0.14; }
            if(n==237.0) { drift=0.09*jump; magnify=1.0-0.55*h; }
            if(n==290.0) { drift.x=0.16*jump.x; }
            if(n==393.0) { drift=vec2(0.26,0.045)*sin(t*8.7); delta=vec2(0.068,0.017)*w; split=w; }
            if(n==436.0) { drift=0.18*jump*abs(2.0*t-1.0); magnify=1.0+0.34*h; light=vec3(0.18*h*sin(t*62.0)); }
            if(n==437.0) { drift=0.14*jump; ramp=-0.48; magnify=1.0+w*0.12*sin(t*35.0); }
            if(n==451.0) { drift=vec2(0.32,0.06)*cos(t*5.5); gray=w; roll=0.093; }
            float a0=roll*w;
            vec2 v=vec2(r.x*cos(a0)-r.y*sin(a0),r.x*sin(a0)+r.y*cos(a0))/aspect-drift*w;
            A=0.5+v/(magnify*(1.0+ramp*p));
            B=0.5+v/(magnify*(1.0-0.52*ramp*(1.0-p)));
            """
        case .optic:
            return """
            vec2 d=r;
            float a0=0.0;
            if(n==75.0) { d.y+=w*0.16*sin(r.x*13.0+8.0*t); a0=w*0.46*cos(radius*8.0-7.0*t); }
            if(n==83.0) a0=6.5*h*exp(-radius*3.0);
            if(n==159.0) { d+=0.043*w*vec2(sin(r.y*15.0+t*4.0),cos(r.x*16.0-t*5.0)); opacity=p; }
            if(n==191.0) d.y+=0.24*w*sin(6.0*r.x-t*10.0);
            if(n==214.0) d*=1.0+0.66*w*sin(18.0*t-radius*5.7);
            if(n==239.0) {
                vec2 center=vec2(0.54*(p-0.5),0.0);
                float rim=length(r-center);
                d=mix(r,center+0.48*(r-center),w*(1.0-smoothstep(0.257,0.265,rim)));
                light=vec3(0.92)*w*exp(-220.0*abs(rim-0.26));
                opacity=smoothstep(0.18,0.82,p-w*r.x*0.31);
            }
            if(n==254.0) {
                float sphere=sqrt(max(0.0,1.0-radius*radius*4.5));
                d.x+=0.42*sphere*w;
                a0=2.0*sphere*w;
                gain=1.0-0.36*(1.0-sphere)*w;
                light=vec3(0.54)*w*exp(-40.0*length(r-vec2(-0.15,0.21)));
            }
            if(n==301.0) d.x+=0.057*w*sin(22.0*r.y-12.0*t);
            if(n==302.0) d+=0.084*w*vec2(sin(11.0*r.y+t*6.0),sin(12.0*r.x-t*7.0));
            if(n==313.0) { a0=-8.2*w*exp(-2.5*radius); d*=1.0-0.53*h; }
            if(n==346.0) d*=1.0+0.77*w*cos(5.0*pi*t)*exp(-radius*1.46);
            if(n==394.0 || n==412.0 || n==448.0) {
                float pulse=w*sin(32.0*radius-14.0*t);
                d*=1.0+0.20*pulse;
                if(n==394.0) { split=w; delta=0.075*q*pulse; }
                if(n==412.0) { a0=pulse*0.33; delta=vec2(-q.y,q.x)*pulse*0.11; split=0.82*w; }
                if(n==448.0) d*=1.0-0.72*w*exp(-radius*2.1);
            }
            if(n==395.0) { a0=w*4.9*exp(-2.3*radius); delta=vec2(-q.y,q.x)*w*0.11; split=w; }
            if(n==445.0) d*=1.0-w*0.77*exp(-radius*2.5);
            if(n==446.0) d*=1.0+0.86*w*(radius-0.33);
            if(n==447.0) { d*=1.0-h*0.84*(1.0-dist*dist); opacity=smoothstep(0.27,0.73,t+w*(0.22-dist*0.39)); }
            A=0.5+vec2(d.x*cos(a0)-d.y*sin(a0),d.x*sin(a0)+d.y*cos(a0))/aspect;
            B=A;
            """
        case .gate:
            return """
            float square=max(abs(q.x),abs(q.y))*2.0;
            float metric=square;
            float zoom=0.20+0.80*p;
            float turn=0.0;
            float border=0.014;
            vec3 color=vec3(1.0,0.98,0.93);
            if(n==150.0) metric=max(abs(r.x)*0.866+abs(r.y)*0.50,abs(r.y))/(0.433*aspect.x+0.25*aspect.y);
            if(n==212.0) {
                vec2 v=abs(r)-vec2(0.147+0.5*aspect.x*p*p,0.328+0.5*aspect.y*p*p)*smoothstep(0.0,0.44,t);
                metric=length(max(v,0.0))+min(0.0,max(v.x,v.y))-0.02*w+p;
                color=vec3(0.07,0.071,0.09); border=0.026;
                zoom=0.40+0.6*p;
            }
            if(n==225.0) { metric=2.0*max(abs(q.x-0.16*w),abs(q.y+0.07*w)); border=0.023; }
            if(n==249.0) { turn=0.28*w; metric=2.0*max(abs(q.x+q.y*turn),abs(q.y-q.x*turn)); }
            if(n==306.0) {
                metric=dist+0.067*w*sin(atan(r.y,r.x)*21.0+6.0*t);
                color=vec3(1.0,0.72,0.06); border=0.053;
            }
            if(n==265.0 || n==266.0 || n==270.0 || n==363.0 || n==364.0 || n==365.0) {
                if(n==266.0 || n==365.0) { metric=dist; turn=2.5*w; }
                if(n==270.0) { metric=abs(q.x)+abs(q.y); color=vec3(0.12,0.64,0.92); delta=0.06*q*w; split=w; }
                if(n==364.0) { metric=1.6*abs(q.x)+0.4*abs(q.y); turn=-0.84*w; }
                float bands=(n==265.0 || n==266.0)?3.0:1.0;
                float exponent=log(max(0.003,metric))/log(2.0)-bands*p;
                float recursive=exp2(fract(exponent)-1.0)/max(0.05,metric);
                float rim=abs(fract(exponent)-0.5);
                float tunnel=1.0+w*(recursive-1.0);
                if(n==363.0) tunnel=1.0-0.88*h;
                if(n==365.0) tunnel=1.0+0.55*w*cos(5.0*pi*dist-7.0*t);
                gain=1.0-w*0.42*rim;
                light=color*w*(0.72*smoothstep(0.46,0.5,rim)+0.42*exp(-6.0*dist));
                opacity=smoothstep(0.04,0.96,p+w*(0.45-0.89*metric));
                A=0.5+vec2(r.x*cos(turn)-r.y*sin(turn),r.y*cos(turn)+r.x*sin(turn))*tunnel/aspect;
                B=0.5+(A-0.5)/(1.0+0.52*w);
            } else {
                float x=metric-p;
                opacity=1.0-smoothstep(-aa,aa,x);
                float outline=1.0-smoothstep(border,border+aa,abs(x));
                light=color*outline*w;
                gain=1.0-outline*w-0.24*w*step(0.0,x)*exp(-18.0*abs(x));
                A=0.5+q/(1.0+0.36*p);
                B=0.5+vec2(q.x+turn*q.y,q.y-turn*q.x)/zoom;
            }
            """
        case .paper:
            return """
            // Travel orthogonal to the crease, with a rolled reverse surface,
            // reflected highlight and shadow cast on the revealed sheet.
            vec2 axis=vec2(1.0,0.0);
            float bend=0.14;
            if(n==1.0 || n==204.0) axis=vec2(0.0,-1.0);
            if(n==106.0) {axis=vec2(-1.0,0.19);bend=0.22;}
            if(n==107.0) axis=vec2(1.0,-0.32);
            if(n==245.0) axis=vec2(1.0,1.0);
            if(n==262.0) axis=vec2(cos(-pi*0.79*p),sin(-pi*0.79*p));
            if(n==369.0) axis=vec2(-0.33,1.0);
            if(n==380.0) {axis=vec2(-1.0,-0.46);bend=0.37;}
            if(n==378.0) bend=0.052;
            if(n==1.0) axis.y=sign(q.y);
            axis=axis/max(0.001,abs(axis.x)+abs(axis.y));
            float location=dot(q,axis)+0.5;
            if(n==1.0) location=2.0*abs(q.y);
            float line=1.0-p;
            float along=location-line;
            float roll=max(0.00001,bend*w);
            float fold=clamp(along/roll,0.0,1.0);
            float behind=step(0.0,along);
            vec2 dir=axis/max(0.001,dot(axis,axis));
            float span=roll*0.73;
            opacity=smoothstep(span-aa,span+aa,along);
            A=uv-dir*max(0.0,along+roll*0.18)*1.66;
            gain=1.0-0.31*w*exp(-abs(along-span)*23.0);
            float tint=(n==368.0 || n==369.0)?0.33:0.68;
            light=vec3(1.0,0.965,0.89)*w*(1.0-opacity)*(tint*behind+0.24*exp(-90.0*abs(along)));
            gain-=tint*behind*(1.0-opacity)*w;
            if(n==368.0 || n==369.0 || n==204.0 || n==378.0) {
                float compression=1.0-0.58*w;
                A+=dir*min(0.0,along)*(1.0/compression-1.0);
                A+=w*(uv-0.5)*(0.53*location-0.28);
                if(n==378.0) { A.x=1.0-(1.0-uv.x)/(1.0-0.48*w); B.x=uv.x/(1.0-0.13*w); }
            }
            """
        case .cube:
            return """
            // Two turning faces share a projected hinge. Perspective varies
            // from the foreshortened outer edge to the ridge, not by layer.
            bool vertical=n==312.0 || n==352.0;
            vec2 v=vertical?vec2(1.0-uv.y,uv.x):uv;
            float yaw=p*1.570796;
            if(n==312.0) yaw=f*1.570796;
            if(n==366.0) v.x=1.0-v.x;
            if(n==370.0) { v.x+=w*0.24*(v.y-0.5); v.y-=0.19*w*(v.x-0.5); }
            float ridge=cos(yaw)/max(0.01,cos(yaw)+sin(yaw));
            float depth=(n==0.0?-0.52:n==352.0?-0.28:n==366.0?0.52:0.32)*w;
            float distanceA=(ridge-v.x)/max(0.001,ridge);
            float distanceB=(v.x-ridge)/max(0.001,1.0-ridge);
            float depthA=1.0+depth*(distanceA-0.42);
            float depthB=1.0+depth*(distanceB-0.42);
            float yA=(v.y-0.5)*depthA;
            float yB=(v.y-0.5)*depthB;
            float xA=1.0-distanceA*(1.0+0.61*depth)/max(0.01,1.0+distanceA*depth*0.61);
            float xB=distanceB*(1.0+0.61*depth)/max(0.01,1.0+distanceB*depth*0.61);
            if(n==366.0) { xA=1.0-xA; xB=1.0-xB; }
            A=vertical?vec2(yA+0.5,1.0-xA):vec2(xA,yA+0.5);
            B=vertical?vec2(yB+0.5,1.0-xB):vec2(xB,yB+0.5);
            opacity=smoothstep(ridge-aa,ridge+aa,v.x);
            float dim=mix(p,1.0-p,opacity);
            float floorMask=smoothstep(0.495,0.51,abs(mix(yA,yB,opacity)));
            gain=1.0-0.45*dim-w*(0.48*floorMask+0.13*abs(v.x-ridge));
            light=vec3(0.16*w*exp(-160.0*abs(v.x-ridge)));
            """
        case .space:
            return """
            bool vertical=n==361.0 || n==354.0 || n==362.0;
            vec2 v=vertical?q.yx:q;
            vec2 screen=vertical?aspect.yx:aspect;
            float yaw=0.0;
            float roll=0.0;
            float slide=0.0;
            float size0=1.0;
            float tilt=0.0;
            if(n==116.0) { yaw=pi*p; v.x=abs(v.x)*mix(sign(v.x),1.0,w); }
            if(n==353.0) { slide=0.55*w*cos(3.0*pi*t); size0=1.0-0.38*w; yaw=0.61*w; }
            if(n==354.0) { slide=0.24*w*sin(5.0*pi*t); tilt=0.60*h; size0=1.0-0.29*w; }
            if(n==355.0) { size0=1.0-0.37*w*cos(4.0*pi*t); roll=0.35*w*cos(pi*t); yaw=0.70*h; }
            if(n==356.0) { slide=-0.19*w*sin(4.0*pi*t); size0=1.0-0.36*w; roll=0.42*w; yaw=0.87*w*sin(pi*3.0*t); }
            if(n==357.0) { yaw=pi*p; roll=pi*0.36*w; size0=1.0-0.30*w; }
            if(n==358.0) { yaw=-pi*f; roll=-pi*0.19*w; tilt=w*0.42; }
            if(n==359.0) { roll=2.0*pi*p; yaw=0.84*w; size0=1.0-0.43*w; }
            if(n==360.0) { yaw=pi*p; size0=1.0-0.38*w; }
            if(n==361.0) { yaw=-pi*p; size0=1.0-0.34*w; }
            if(n==362.0) { slide=0.39*w; roll=0.16*w; size0=1.0-0.32*h; }
            if(n==367.0) { yaw=-pi*p; tilt=w*0.31; }
            if(n==379.0) { yaw=pi*f; size0=1.0+1.58*w; }
            vec2 d=(v-vec2(slide,0.0))*screen;
            d=vec2(d.x*cos(roll)+d.y*sin(roll),d.y*cos(roll)-d.x*sin(roll))/screen;
            float facing=cos(yaw);
            float lens=max(0.013,abs(facing)-d.x*0.65*sin(yaw));
            vec2 card=vec2(d.x/lens,(d.y-tilt*d.x)*abs(facing)/lens)/size0;
            float rim=max(abs(card.x),abs(card.y));
            float inside=1.0-smoothstep(0.5-aa,0.5+aa,rim);
            float matte=w*(1.0-inside);
            float side=smoothstep(-0.015,0.015,-facing);
            opacity=abs(yaw)>0.001 && (n==116.0 || n==357.0 || n==358.0 || n==360.0 || n==361.0 || n==367.0 || n==379.0)?side:s;
            vec2 coords=vertical?card.yx:card;
            A=0.5+mix(coords,q*0.77,matte);
            B=A;
            gain=1.0-0.54*matte-0.17*w*(1.0-abs(facing));
            light=vec3(0.32*w*exp(-100.0*abs(rim-0.5)));
            """
        case .cards:
            return """
            float scale=p;
            vec2 mid=vec2(0.5);
            float theta=0.0;
            float rim=0.012;
            if(n==6.0) {
                float line=1.0-p;
                A.y=uv.y+p;
                B.y=uv.y-line;
                opacity=smoothstep(line-aa,line+aa,uv.y);
                float water=max(0.0,line-uv.y);
                A.y=mix(A.y,1.0-water+0.018*sin(uv.y*130.0+t*14.0),w);
                A.x+=w*0.02*cos(uv.y*140.0+t*11.0);
                gain=1.0-w*(1.0-opacity)*(0.53+0.18*sin(water*9.0));
                light=vec3(0.57,0.8,1.0)*w*exp(-96.0*abs(uv.y-line));
            } else {
                if(n==157.0) { scale=p+0.18*w; theta=-0.18*w; mid.y-=0.12*w; }
                if(n==163.0) { scale=1.0-0.28*w; mid.x+=1.0-p; A=0.5+(q+vec2(p,0.0))/scale; rim=0.004; }
                if(n==200.0) { scale=p+0.21*w*sin(pi*t); rim=0.0; }
                if(n==349.0) { theta=0.34*w; scale=0.56+0.44*p; mid.y-=1.0-p; rim=0.035; A=0.5+q/(1.0+0.16*w); }
                vec2 v=(uv-mid)*aspect/max(0.001,scale);
                B=0.5+vec2(v.x*cos(theta)+v.y*sin(theta),v.y*cos(theta)-v.x*sin(theta))/aspect;
                float border=max(abs(B.x-0.5),abs(B.y-0.5))-0.5;
                opacity=1.0-smoothstep(-aa,aa,border);
                float frameEdge=w*opacity*(1.0-smoothstep(0.0,rim+0.001,abs(border)));
                gain=1.0-frameEdge-w*(1.0-opacity)*(0.22+0.46*exp(-25.0*abs(border)));
                light=vec3(1.0,0.98,0.92)*frameEdge;
            }
            """
        case .panes:
            return """
            float lane = n==291.0 ? floor(uv.y*11.0) : floor(uv.y*2.0);
            float side = n==288.0 || n==291.0 ? 1.0-2.0*mod(lane,2.0) : 1.0;
            float v=q.x;
            if(n==145.0) v+=0.53*q.y*w;
            if(n==228.0) v=abs(q.y);
            float line=abs(v)*2.0;
            opacity=1.0-smoothstep(p-aa,p+aa,line);
            float move=sign(v)*p*0.5;
            A.x-=move;
            if(n==224.0) { B=0.5+q/(1.0+0.61*(1.0-p)); }
            if(n==228.0) { A.x=uv.x; A.y=0.5+sign(q.y)*(abs(q.y)-p*0.5)/max(0.001,1.0-p); B.y=0.5+q.y/max(0.001,p); }
            if(n==288.0 || n==291.0) {
                float x=0.5+side*q.x;
                opacity=1.0-smoothstep(p-aa,p+aa,x);
                A.x=uv.x-p*side;
                B.x=uv.x+(1.0-p)*side;
                if(n==291.0) { A.x=0.5+side*((x-p)/max(0.001,1.0-p)-0.5); B.x=0.5+side*(x/max(0.001,p)-0.5); }
            }
            gain=1.0-w*0.23*exp(-16.0*abs(line-p));
            """
        }
    }
}
