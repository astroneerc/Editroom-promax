import CoreImage
import Foundation

/// Original graphics in composition space. Progress always traverses the whole A/B seam.
/// Texture coordinates are bottom-left based. Illustration units use the shorter picture side.
enum StudioGraphicFX {
    static func render(_ index: Int, _ a: CIImage, _ z: CIImage, _ p: Double, _ b: CGRect) -> CIImage {
        guard p.isFinite, p > 0, !b.isEmpty, !b.isInfinite else { return a }
        guard p < 1 else { return z }
        if let fx = kernels["ERGraphic\(index)"],
           let image = fx.apply(extent: b, roiCallback: { _, _ in b },
                                arguments: [a, z, CIVector(cgRect: b), p]) { return image }
        return a.applyingFilter("CIDissolveTransition", parameters: ["inputTargetImage": z, "inputTime": p]).cropped(to: b)
    }

    // A single lazy library, immutable across preview, thumbnails and export workers.
    private static let kernels: [String: CIKernel] = {
        let functions = (0...452).compactMap { n -> String? in
            guard let body = mask(n) ?? panels(n) ?? artwork(n) ?? stickers(n) else { return nil }
            return """
            kernel vec4 ERGraphic\(n)(sampler srcA, sampler srcB, vec4 box, float t) {
                vec2 s=box.zw;
                vec2 uv=(destCoord()-box.xy)/s;
                float unit=min(s.x,s.y);
                float aa=0.84/unit;
                vec2 q=(uv-0.5)*s/unit;
                float x=uv.x, y=uv.y;
                float p=t*t*(3.0-2.0*t);
                float k=4.0*p*(1.0-p);
                float R=0.5*length(s)/unit;
                float r=length(q);
                float ang=atan(q.x+0.000001,q.y);
                float turn=fract(ang*0.159154943+1.0);
                float m=smoothstep(0.42,0.58,t);
                vec2 u=uv,v=uv;
                vec4 ink=vec4(0.0);
                vec3 paper=vec3(1.0,0.94,0.79);
                vec3 navy=vec3(0.013,0.015,0.035);
                vec3 hot=vec3(1.0,0.056,0.135);
                vec3 sun=vec3(1.0,0.62,0.033);
                vec3 sky=vec3(0.028,0.39,0.98);
                vec3 mint=vec3(0.015,0.86,0.49);
                \(body)
                float ends=smoothstep(0.0,0.055,min(t,1.0-t));
                m=mix(step(0.5,t),m,ends);
                u=mix(uv,u,ends);v=mix(uv,v,ends);
                vec2 ca=box.xy+clamp(u*s,vec2(0.5),s-0.5);
                vec2 cb=box.xy+clamp(v*s,vec2(0.5),s-0.5);
                vec4 px=mix(sample(srcA,samplerTransform(srcA,ca)),sample(srcB,samplerTransform(srcB,cb)),clamp(m,0.0,1.0));
                float opacity=smoothstep(0.0,0.22,k);
                return vec4(px.rgb*(1.0-opacity*ink.a)+opacity*ink.rgb*px.a,px.a);
            }
            """
        }
        let all = CIKernel.makeKernels(source: helpers + "\n" + functions.joined(separator: "\n")) ?? []
        return Dictionary(uniqueKeysWithValues: all.map { ($0.name,$0) })
    }()

    private static let helpers = """
    float noiseG(vec2 n) { return fract(sin(dot(n,vec2(41.37,79.13)))*2383.36); }
    vec2 rotG(vec2 n,float a) { return vec2(cos(a)*n.x-sin(a)*n.y,sin(a)*n.x+cos(a)*n.y); }
    float boxG(vec2 n,vec2 halfSize) { vec2 e=abs(n)-halfSize;return max(e.x,e.y); }
    float lineG(vec2 n,vec2 a,vec2 b) { vec2 d=b-a;return length(n-a-d*clamp(dot(n-a,d)/max(0.000001,dot(d,d)),0.0,1.0)); }
    float insideG(float d,float a) {return 1.0-smoothstep(-a,a,d);}
    float heartG(vec2 n) { n.y-=0.61*sqrt(abs(n.x))-0.26; return length(n); }
    float starG(vec2 n,float rays,float core) {
        float sector=3.14159265/rays;
        float a=abs(mod(atan(n.x+0.000001,n.y)+sector,2.0*sector)-sector);
        return length(n)*(cos(a)+sin(a)*(1.0/core-cos(sector))/sin(sector));
    }
    vec4 layG(vec4 ink,vec3 c,float o) { float a=clamp(o,0.0,1.0);return ink*(1.0-a)+vec4(c,1.0)*a; }
    vec4 fillG(vec4 ink,vec3 c,float d,float aa) { return layG(ink,c,insideG(d,aa)); }
    vec4 decalG(vec4 ink,vec3 c,float d,float aa) {
        vec4 z=fillG(ink,vec3(0.018,0.012,0.028),d-0.013,aa);
        return fillG(z,c,d,aa);
    }
    """

    private static func mask(_ index: Int) -> String? {
        switch index {
        case 23: return "m=insideG(1.0-y-p,aa);" // 向上
        case 25: return "m=insideG(y-p,aa);"
        case 31: return "m=insideG(x-p,aa);"
        case 37: return "m=insideG(1.0-x-p,aa);"
        case 13: // A/B comparison, horizontal slider with a moving thumb
            return """
            float d=y-(1.12*p-0.06);
            m=insideG(d,aa);
            ink=fillG(ink,paper,abs(d)-0.002,aa);
            float knob=length(vec2(q.x,d*s.y/unit));
            ink=fillG(ink,navy,knob-0.034,aa);
            ink=fillG(ink,paper,abs(knob-0.033)-0.003,aa);
            ink=fillG(ink,paper,abs(abs(d)*s.y/unit+abs(q.x)-0.014)-0.002,aa);
            """
        case 155:
            return """
            float d=x-(1.10*p-0.05);
            m=insideG(d,aa);
            ink=fillG(ink,vec3(1.0),abs(d)-0.002,aa);
            vec2 pt=abs(vec2(d*s.x/unit,q.y));
            ink=fillG(ink,navy,length(pt)-0.034,aa);
            ink=fillG(ink,vec3(1.0),abs(length(pt)-0.034)-0.003,aa);
            ink=fillG(ink,vec3(1.0),lineG(pt,vec2(0.008,0.010),vec2(0.019,0.0))-0.002,aa);
            """
        case 40:
            return """
            float ring=floor(r*9.0);
            float d=fract(turn+mod(ring,2.0)*0.5+0.064*ring);
            m=insideG(d-p,aa);
            u=0.5+rotG(uv-0.5,0.18*k*(mod(ring,2.0)-0.5));
            v=0.5+rotG(uv-0.5,-0.23*k*(mod(ring,2.0)-0.5));
            """
        case 41:
            return """
            m=insideG(turn-p,aa);
            float d=fract(p-turn+1.0);
            ink=layG(ink,mint,0.41*exp(-d*10.0)+0.65*insideG(d-0.003,aa));
            ink=layG(ink,mint,0.25*k*insideG(abs(fract(r*8.0)-0.5)-0.012,aa*5.0));
            """
        case 42: return "m=insideG(r-R*p,aa);"
        case 43: return "m=insideG((1.0-p)*R-r,0.035); u=0.5+(uv-0.5)/(1.0+0.24*k);"
        case 66: return "m=insideG(starG(q,5.0,0.51)-R*2.0*p,aa);"
        case 67:
            return """
            vec2 n=q*4.2;
            float f=noiseG(floor(n));
            float e=starG(rotG(fract(n)-0.5,3.14*f+1.6*p),5.0,0.48);
            float d=e-1.56*(p*1.45-0.45*f);
            m=insideG(d,aa*5.0); ink=fillG(ink,mix(sun,paper,f),abs(d)-0.052,aa*5.0);
            """
        case 80:
            return """
            vec2 h=q*14.0;
            h.x+=0.5*mod(floor(h.y),2.0);
            float d=length(fract(h)-0.5)-(1.38*p-x)*2.0;
            m=insideG(d,aa*14.0);
            ink=fillG(ink,vec3(1.0),abs(d)-0.029,aa*12.0);
            """
        case 85:
            return "float d=heartG(q/R)-p*1.9; m=insideG(d,aa); ink=fillG(ink,hot,abs(d)-0.024,aa);"
        case 86:
            return """
            float h=heartG(rotG(q/R,0.18*k));
            float d=(1.0-p)*1.95-h;
            m=insideG(d,aa);ink=fillG(ink,paper,abs(d)-0.084,aa);ink=fillG(ink,hot,abs(d+0.03)-0.042,aa);
            u=0.5+(uv-0.5)/(1.0+0.25*k);
            """
        case 87:
            return """
            vec2 cell=vec2(q.x*4.6,y*2.5-5.0*p);
            float h=noiseG(vec2(floor(cell.x),2.0));
            cell.y+=h;
            float d=heartG(fract(cell)-0.5)-0.395;
            m=insideG(y+0.24*h-(1.38*p-0.07),0.06);
            ink=layG(ink,mix(hot,vec3(1.0,0.38,0.48),h),insideG(d,aa*5.0)*k);
            """
        case 94: return "float d=fract(y*12.0)-p; m=insideG(d,aa*12.0); ink=layG(ink,navy,k*0.38*exp(-abs(d)*8.0));"
        case 95:
            return """
            float eye=abs(y-0.5)+k*0.68*(x-0.5)*(x-0.5);
            ink=fillG(ink,vec3(0.001),0.56*(1.0-k)-eye-0.01*k,0.013);
            """
        case 96:
            return """
            float d=max(abs(x-0.5),abs(y-0.5))-p*0.5;
            m=insideG(d,aa);
            u=0.5+(uv-0.5)/(1.0+0.16*k);v=0.5+(uv-0.5)/(0.82+0.18*p);
            ink=fillG(ink,paper,abs(d)-0.004,aa);
            """
        case 97:
            return """
            vec2 st=uv*vec2(5.0,3.0);
            float timeG=clamp(p*1.46-dot(floor(st),vec2(0.075,0.08)),0.0,1.0);
            vec2 pane=abs(fract(st)-0.5);
            m=insideG(max(pane.x,pane.y)-timeG*0.51,aa*2.0);
            ink=layG(ink,navy,k*0.55*insideG(0.485-max(pane.x,pane.y),aa));
            """
        case 103:
            return """
            float stripe=floor(x*35.0);
            float d=fract(x*35.0)-(1.4*p-0.4*noiseG(vec2(stripe,0.0)));
            m=insideG(d,aa*26.0);
            ink=fillG(ink,vec3(0.83,0.9,1.0),abs(d)-0.035,aa*20.0);
            """
        case 104:
            return """
            float d=x+0.53*abs(y-0.5)-1.53*p+0.12;
            m=insideG(d,aa);
            ink=fillG(ink,navy,abs(d)-0.08,aa);
            ink=fillG(ink,sun,abs(d+0.02)-0.036,aa);
            ink=fillG(ink,paper,abs(d-0.052)-0.008,aa);
            """
        case 177:
            return """
            float d=abs(fract(r*6.0)-0.5)-0.5*p;
            m=insideG(d,aa*5.0);u=0.5+(uv-0.5)*(1.0-0.08*k*sin(r*37.7));
            ink=layG(ink,navy,k*0.34*exp(-abs(d)*21.0));
            """
        case 188:
            return """
            float d=r/R-1.66*p+0.32;
            float h=fract((d+0.25)*7.0);
            m=insideG(d,aa);float gate=insideG(abs(d)-0.282,0.012);
            u=0.5+(uv-0.5)*(1.0-gate*0.16*h);
            v=0.5+(uv-0.5)*(1.0-gate*0.2*(1.0-h));
            ink=layG(ink,paper,gate*0.8*insideG(h-0.032,aa));
            """
        case 206: return "m=mix(p,insideG(heartG(q/R)-1.6*p,0.15),0.64*k);"
        case 248:
            return "vec2 n=abs(rotG(uv-0.5,1.57*p)); float d=max(n.x,n.y)-0.72*p; m=insideG(d,aa); ink=fillG(ink,paper,abs(d)-0.009,aa);"
        case 257:
            return """
            float blades=mod(ang+2.4*p,1.0472)-0.5236;
            float openG=r*cos(blades-0.24)-1.1*R*(1.0-k);
            ink=fillG(ink,navy+vec3(0.08*(blades+0.53)), -openG,aa);
            ink=layG(ink,paper,0.42*insideG(-openG,aa)*insideG(abs(blades+0.516)-0.004,aa));
            """
        case 274:
            return """
            float d=starG(rotG(q/R,1.8*p),6.0,0.38)-2.72*p;
            m=insideG(d,aa);ink=fillG(ink,sky,abs(d)-0.13,aa);ink=fillG(ink,sun,abs(d+0.04)-0.08,aa);
            """
        case 275:
            return """
            float d=starG(q/R,5.0,0.48)-2.15*p;
            m=insideG(d,aa);v=0.5+(uv-0.5)*(0.3+0.7*p);u=0.5+(uv-0.5)*(1.0-0.45*k);
            ink=layG(ink,paper,k*0.8*exp(-abs(d)*40.0));
            """
        case 276:
            return """
            float d=(1.0-p)*2.4-starG(rotG(q/R,3.8*p),5.0,0.43);
            m=insideG(d,aa);u=0.5+rotG(uv-0.5,2.65*p)/(1.0+1.4*p);
            ink=fillG(ink,vec3(0.88,0.09,0.97),abs(d)-0.034,aa);
            """
        case 332:
            return """
            float h=heartG(q*2.0);float wave=sin(31.0*h-24.0*p)*k;
            u=0.5+(uv-0.5)*(1.0-0.12*wave);v=u;
            ink=layG(ink,hot,k*(0.48+0.47*cos(24.0*h-26.0*p))*exp(-1.4*h));
            """
        case 336:
            return """
            float d=heartG((q/R)*1.15)-2.2*p;
            m=insideG(d,aa);ink=layG(ink,vec3(1.0,0.58,0.66),0.64*exp(-abs(d+0.045)*24.0));
            """
        case 347:
            return """
            vec2 vG=uv*vec2(10.0,1.0);float d=abs(fract(vG.x)-0.5)-0.5*p;
            m=insideG(d,aa*8.0);v.x=x+(0.5-fract(vG.x))*0.06*k;
            ink=layG(ink,navy,k*abs(fract(vG.x)-0.5)*0.70);
            """
        case 431:
            return """
            float wheel=atan((x-0.5)*s.x/s.y,y+0.16);
            float d=wheel+1.58-3.16*p;
            m=insideG(d,aa);
            ink=fillG(ink,navy,abs(d)-0.036,aa);ink=fillG(ink,vec3(0.22),abs(d)-0.011,aa);
            """
        case 440:
            return """
            float n=mod(ang+3.14159,2.094395)-1.0472;
            float d=(n+1.0472)/2.094395-p;
            m=insideG(d,aa);
            ink=fillG(ink,sun,abs(d)-0.015,aa);
            """
        case 449:
            return """
            vec2 h=abs(rotG(q/R,0.46*p));float sizeG=1.98*p*p;
            h=vec2(min(h.x,h.y),max(h.x,h.y));
            float tip=0.065*sizeG*smoothstep(0.50*sizeG,0.86*sizeG+0.0001,h.y)*(1.0-smoothstep(0.0,0.11*sizeG+0.0001,h.x));
            float d=length(h-vec2(0.0,0.412*sizeG))-0.47*sizeG+tip;
            m=insideG(d,aa);ink=fillG(ink,mint,abs(d)-0.04,aa);ink=fillG(ink,paper,abs(d)-0.009,aa);
            """
        default: return nil
        }
    }

    private static func panels(_ index: Int) -> String? {
        switch index {
        case 9:
            return """
            float dir=2.0*step(0.5,y)-1.0;
            u.x=x-dir*p;v.x=x+dir*(1.0-p);
            m=insideG(0.5-dir*(0.5-x)-p,aa);
            ink=layG(ink,paper,k*insideG(abs(y-0.5)-0.002,aa));
            """
        case 10:
            return """
            float dir=2.0*step(0.5,x)-1.0;
            u.y=y+dir*p;v.y=y-dir*(1.0-p);
            m=insideG(0.5+dir*(0.5-y)-p,aa);
            ink=layG(ink,navy,k*insideG(abs(x-0.5)-0.003,aa));
            """
        case 11:
            return """
            vec2 n=uv-0.5;
            u=uv-0.5*sign(n)*p;
            m=insideG(min(abs(n.x),abs(n.y))-0.5*p,aa);
            v=0.5+n/(1.0+0.38*(1.0-p));
            """
        case 12:
            return """
            vec2 n=uv-0.5;
            float d=step(0.0,n.x*n.y);
            vec2 shift=sign(n)*vec2(d,1.0-d);
            u=uv-0.5*shift*p;
            m=insideG(dot(abs(n),abs(shift))-0.5*p,aa);
            v=0.5+rotG(n,0.32*(1.0-p))*0.86+n*(0.14*p);
            """
        case 48:
            return """
            float opening=p*(0.91+0.22*y);
            float d=abs(2.0*x-1.0)-opening;
            m=insideG(d,aa);u.x=0.5+0.5*sign(x-0.5)*d/max(0.001,1.0-opening);
            ink=layG(ink,navy,(1.0-m)*k*(0.35+0.32*cos(66.0*u.x)));
            """
        case 65:
            return """
            float d=x+0.65*y-0.825;
            m=insideG(abs(d)-0.825*p,aa);
            u=uv-sign(d)*p*vec2(0.5,0.5);ink=fillG(ink,navy,abs(abs(d)-0.825*p)-0.008,aa);
            """
        case 69,99:
            let axis = index == 69 ? "y" : "x"
            return """
            float d=\(axis)-0.5;
            u.\(axis)=\(axis)-0.5*sign(d)*p;
            m=insideG(abs(d)-p*0.5,aa);
            """
        case 70,100:
            let axis = index == 70 ? "x" : "y"
            return """
            float d=abs(\(axis)-0.5)-p*0.5;
            m=insideG(d,aa);
            u.\(axis)=0.5+sign(\(axis)-0.5)*d/max(0.0001,1.0-p);
            v.\(axis)=0.5+(\(axis)-0.5)/max(p,0.0001);
            ink=layG(ink,paper,k*exp(-abs(d)*82.0));
            """
        case 127:
            return """
            float blocks=1.0+floor(k*k*unit*0.081);
            vec2 cell=floor(uv*s/blocks);
            u=(cell+0.5)*blocks/s;v=u;
            m=smoothstep(0.23,0.77,p+0.31*(noiseG(cell)-0.5));
            """
        case 128:
            return """
            vec2 id=floor(uv*vec2(9.0,5.0));
            float d=noiseG(id)*0.65+0.35*x-(1.6*p-0.3);
            m=step(d,0.0);ink=fillG(ink,vec3(0.002),abs(d)-0.22,aa);
            """
        case 133:
            return """
            float stripe=floor(x*3.0)-1.0;
            vec2 n=vec2(x-stripe*0.3333*k,y);
            u=0.5+(n-0.5)/(1.0+0.55*k);
            v=0.5+(n-0.5)/(1.0+0.35*k);
            m=smoothstep(0.26,0.68,p-abs(stripe)*0.12);
            ink=layG(ink,paper,k*insideG(abs(abs(x-0.5)-0.16666)-0.004,aa));
            """
        case 134,154:
            return """
            float stripe=floor(x*3.0);
            float delay=\(index == 134 ? "abs(stripe-1.0)*0.24" : "stripe*0.14");
            float slide=smoothstep(delay,delay+0.72,t);
            float signG=\(index == 134 ? "1.0-2.0*mod(stripe,2.0)" : "1.0");
            u.y=y+slide*signG;
            v.y=y-(1.0-slide)*signG;
            m=insideG(0.5+(0.5-y)*signG-slide,aa);
            ink=layG(ink,navy,k*insideG(abs(abs(x-0.5)-0.16666)-0.003,aa));
            """
        case 135:
            return """
            float stripe=floor(3.0*y);
            float startG=0.28+0.2*mod(stripe+2.0,3.0);
            m=step(startG,t);
            u.y=y+(1.0-stripe)*0.24*k;v.y=y+(1.0-stripe)*0.33*k;
            ink=layG(ink,paper,exp(-600.0*(t-startG)*(t-startG)));
            """
        case 137:
            return """
            vec2 d=uv-0.5;float edgeG=min(abs(d.x+d.y),abs(d.x-d.y));
            m=insideG(edgeG-p*0.5,aa);
            u=0.5+d/(1.0+0.42*k);
            ink=fillG(ink,paper,abs(edgeG-p*0.5)-0.007,aa);
            """
        case 147:
            return """
            float n=1.0+floor(unit*0.091*k);
            vec2 id=floor(uv*s/n);vec2 local=(id+0.5)*n/s-0.5;
            u=0.5+local*(1.0-k*0.54);v=0.5+local*(1.0-k*0.36);
            m=insideG(r/R-p*1.33+0.27*noiseG(id),0.07);
            ink=layG(ink,sky,k*0.39*step(0.77,noiseG(id)));
            """
        case 152:
            return """
            vec2 h=rotG(q,0.66)*3.5;vec2 d=fract(h)-0.5;
            float edgeG=0.5+0.5*(d.x+d.y)*sign(sin(floor(h.x)*4.0+floor(h.y)*7.0));
            m=insideG(edgeG-p,aa*3.0);
            ink=fillG(ink,sun,abs(edgeG-p)-0.018,aa*2.0);
            """
        case 153:
            return """
            float stripe=floor((y-0.25*x)*7.0);
            float slide=smoothstep(noiseG(vec2(stripe,1.0))*0.26,0.82+0.03*mod(stripe,6.0),t);
            u=uv-vec2(slide,0.25*slide);
            v=uv+vec2(1.0-slide,0.25*(1.0-slide));
            m=insideG(x-slide,aa);
            ink=fillG(ink,sky,abs(x-slide)-0.024,aa);
            """
        case 170:
            return """
            vec2 tile=floor(uv*2.0);
            float startG=(tile.x+2.0*tile.y)*0.135;
            m=smoothstep(startG+0.12,startG+0.45,t);
            u=mix(uv,fract(uv*2.0),k);v=u;
            ink=layG(ink,navy,k*insideG(min(abs(x-0.5),abs(y-0.5))-0.003,aa));
            """
        case 171:
            return """
            vec2 d=abs(fract(uv*2.0)-0.5);
            m=insideG(max(d.x,d.y)-0.5*p,aa);
            v=0.5+(fract(uv*2.0)-0.5)/(0.5+0.5*p);
            v=mix(v,uv,smoothstep(0.6,1.0,t));
            ink=layG(ink,paper,k*insideG(min(abs(x-0.5),abs(y-0.5))-0.006,aa));
            """
        case 189,350:
            return """
            vec2 grid=vec2(\(index == 189 ? "3.0,3.0" : "4.0,2.0"));
            vec2 tile=floor(uv*grid);
            float f=noiseG(tile);
            vec2 card=rotG(fract(uv*grid)-0.5,(f-0.5)*k*\(index == 189 ? "0.0" : "0.22"));
            m=\(index == 189 ? "step(0.28+0.44*f,t)" : "smoothstep(0.03+0.56*f,0.38+0.60*f,t)");
            u=mix(uv,card*0.78+0.5,k);v=u;
            float rim=boxG(card,vec2(0.477,\(index == 189 ? "0.477" : "0.414")));
            ink=layG(ink,\(index == 189 ? "navy" : "paper"),k*smoothstep(-aa,aa,rim));
            """
        case 252,400:
            let diamond = index == 400
            return """
            vec2 h=rotG(q,\(diamond ? "0.785398" : "0.0"))*4.0;
            vec2 card=fract(h)-0.5;
            float f=\(diamond ? "noiseG(floor(h))" : "(x*0.6+(1.0-y)*0.4)");
            float progressG=smoothstep(f*0.6,0.40+f*0.6,t);
            float scaleG=abs(cos(3.14159*progressG));
            vec2 local=vec2(card.x/max(0.03,scaleG),card.y);
            u=uv+rotG(local-card,\(diamond ? "-0.785398" : "0.0"))*(0.25*unit)/s;
            v=u;m=step(0.5,progressG);
            ink=layG(ink,\(diamond ? "vec3(0.13,0.018,0.32)" : "navy"),smoothstep(0.0,0.02,abs(local.x)-0.5));
            ink=layG(ink,paper,0.26*(1.0-scaleG));
            """
        case 311:
            return """
            float row=floor(y*5.0),d=mod(row,2.0)*2.0-1.0;
            float f=noiseG(vec2(row,0.0));
            float slide=smoothstep(0.36*f,0.64+0.36*f,t);
            u=vec2(fract(x+d*slide),y);v=u;
            m=insideG(0.5+d*(0.5-x)-slide,aa);
            ink=layG(ink,paper,k*insideG(min(abs(fract(y*5.0)-0.5)-0.485,abs(fract(u.x*4.0)-0.5)-0.493)*(-1.0),aa));
            """
        case 410:
            return """
            vec2 d=abs(uv-0.5);
            float e=max(d.x,d.y);
            float rim=abs(e-0.5*(1.0-p));
            m=step(0.5*(1.0-p),e);
            ink=fillG(ink,paper,rim-0.018,aa);
            ink=fillG(ink,navy,abs(rim-0.029)-0.005,aa);
            """
        case 443:
            return """
            vec2 tile=uv*vec2(16.0,10.0);float f=noiseG(floor(tile));
            m=smoothstep(f*0.76,0.24+f*0.76,t);
            u=mix(uv,(floor(tile)+0.5)/vec2(16.0,10.0),k*0.95);v=u;
            """
        case 444:
            return """
            vec2 cell=rotG(q,0.7854)*11.0;
            vec2 roundedG=rotG(floor(cell)+0.5,-0.7854)/11.0;
            u=mix(uv,0.5+roundedG*unit/s,k);v=u;
            m=insideG(length(roundedG)/R+0.24*noiseG(floor(cell))-1.25*p,0.035);
            """
        default: return nil
        }
    }

    private static func artwork(_ index: Int) -> String? {
        switch index {
        case 14:
            return """
            float h=fract(q.x*2.9+0.1*sin(p*5.0))-0.5;
            float d=y-1.71*p+0.32-0.36*sqrt(0.28-h*h);
            m=insideG(d,aa);ink=fillG(ink,navy,abs(d)-0.145,aa);
            ink=fillG(ink,vec3(0.34,0.68,0.99),abs(d)-0.136,aa);
            ink=fillG(ink,vec3(1.0),abs(d-0.034)-0.093,aa);
            """
        case 15:
            return """
            float whirl=sin(ang*5.0-r*16.0+22.0*p);
            float d=r/R-1.5*p+0.25+0.13*whirl;
            m=insideG(d,aa);u=0.5+rotG(uv-0.5,k*0.66)/(1.0+k);v=u;
            ink=fillG(ink,vec3(0.34,0.036,0.71),abs(d)-0.10,aa);
            ink=fillG(ink,paper,abs(d+0.03)-0.037,aa);
            """
        case 16:
            return """
            float f=q.x*21.0+1.7*sin(q.y*12.0-16.0*t);
            float d=y+0.14*sin(f)+0.08*sin(1.7*f+7.0*t)-2.0*p+0.5;
            m=insideG(d,aa);ink=fillG(ink,vec3(0.93,0.024,0.001),abs(d)-0.238,aa);
            ink=fillG(ink,vec3(1.0,0.26,0.01),abs(d+0.037)-0.143,aa);
            ink=fillG(ink,sun,abs(d+0.061)-0.070,aa);
            """
        case 17:
            return """
            float j=abs(fract(y*3.0+0.24)-0.5);
            float d=(x-0.5)*0.94+j*0.29-0.065+0.031*sin(40.0*y+floor(t*16.0))+0.18*(y-0.5)-1.6*p+0.8;
            m=insideG(d,aa);ink=layG(ink,sky,k*exp(-abs(d)*10.0));
            ink=fillG(ink,sky,abs(d)-0.034,aa);ink=fillG(ink,vec3(1.0),abs(d)-0.012,aa);
            """
        case 49: // Racing comic message strips with punctuation
            return """
            float row=floor(y*9.0),speedG=noiseG(vec2(row,1.0));
            vec2 n=vec2(fract(x*1.95+t*(2.4+speedG)+row*0.44),fract(y*9.0))-0.5;
            float cap=length(vec2(max(0.0,abs(n.x)-0.25),n.y*0.26))-0.078;
            m=insideG(1.0-x-speedG*0.15-1.38*p+0.2,0.06);
            ink=fillG(ink,mix(hot,sky,speedG),cap,aa);
            float glyph=boxG(vec2(fract(n.x*17.0)-0.5,n.y-0.05),vec2(0.13,0.115));
            glyph=min(glyph,boxG(vec2(fract(n.x*17.0)-0.5,n.y+0.16),vec2(0.13,0.032)));
            ink=fillG(ink,paper,max(abs(n.x)-0.27,glyph),aa);
            """
        case 51,52:
            return """
            vec2 n=rotG(q,\(index == 51 ? "0.0" : "-0.37"))/(0.28+k*1.24);
            float gap=0.48*abs(2.0*p-1.0);
            float stripe=mod(floor(n.x*8.0+n.y*7.0),2.0);
            float hinge=gap*\(index == 51 ? "(1.0+n.x)" : "(1.0-n.x)");
            ink=fillG(ink,navy,boxG(n+vec2(0.0,0.24+gap),vec2(0.61,0.3)),aa);
            ink=fillG(ink,vec3(stripe),boxG(n+vec2(0.0,gap),vec2(0.60,0.05)),aa);
            ink=decalG(ink,vec3(1.0-stripe),boxG(n-vec2(0.0,hinge+0.12),vec2(0.60,0.05)),aa);
            ink=fillG(ink,paper,boxG(n+vec2(0.0,0.26+gap),vec2(0.53,0.005)),aa);
            ink=fillG(ink,paper,boxG(n+vec2(0.0,0.40+gap),vec2(0.53,0.005)),aa);
            """
        case 73,105,202:
            let size = index == 73 ? "4.5" : (index == 105 ? "34.0" : "18.0")
            let shape = index == 73 ? "length(c)-0.18-seed*0.24" : (index == 105 ? "length(c)-0.22*seed" : "boxG(c,vec2(0.3+0.19*seed))")
            return """
            vec2 n=q*\(size)+vec2(0.0,\(index == 202 ? "0.0" : "-p*4.0"));
            float seed=noiseG(floor(n));vec2 c=fract(n)-0.5;
            float d=\(shape);
            float edgeG=\(index == 202 ? "y" : index == 105 ? "x" : "1.0-y")-1.6*p+0.3;
            m=insideG(edgeG+(seed-0.5)*0.52,0.025);
            float gate=exp(-edgeG*edgeG*9.0);
            ink=layG(ink,mix(sky,\(index == 73 ? "mint" : "hot"),seed),gate*insideG(d,aa*\(size))*\(index == 73 ? "0.42" : "1.0"));
            ink=layG(ink,paper,gate*insideG(abs(d)-0.026,aa*3.0)*\(index == 202 ? "0.0" : "1.0"));
            """
        case 113:
            return """
            float row=floor(y*36.0);float d=x+0.22*y-1.75*p+0.34*noiseG(vec2(row,6.0));
            m=insideG(d,aa);
            ink=fillG(ink,mix(sky,vec3(0.01,0.12,0.86),mod(row,2.0)),abs(d)-0.097,aa);
            ink=fillG(ink,paper,abs(d-0.098)-0.005,aa);
            """
        case 141,192:
            return """
            vec2 n=q*3.8;
            float h=noiseG(floor(n));
            vec2 c=rotG(fract(n)-0.5,(h-0.5)*0.42);
            float deltaG=t-0.31-h*0.38;
            m=step(0.0,deltaG);
            float d=boxG(c,vec2(0.43,0.42))-(0.17-abs(deltaG)*2.0);
            ink=fillG(ink,mix(\(index == 141 ? "sun,paper" : "paper,hot"),h),d,aa);
            \(index == 141 ? """
            ink=fillG(ink,sky,max(d,boxG(c-vec2(0.0,0.31),vec2(0.20,0.059))),aa);
            ink=fillG(ink,navy,max(d,max(abs(c.x)-0.29,max(abs(c.y)-0.13,abs(fract(c.y*9.0)-0.5)-0.04))),aa);
            """ : """
            float shape=abs(length(c)-0.22)-0.053;
            if (h>0.33) shape=max(abs(abs(c.x)-0.62*abs(c.y))-0.043,abs(c.y)-0.27);
            if (h>0.66) shape=min(boxG(c-vec2(0.0,0.22),vec2(0.23,0.044)),boxG(c,vec2(0.047,0.25)));
            ink=fillG(ink,navy,max(d,shape),aa);
            """)
            """
        case 203:
            return """
            float d=x-0.32*y-1.88*p+0.65;
            m=insideG(d,aa);ink=fillG(ink,sky,abs(d)-0.28,aa);
            ink=fillG(ink,hot,abs(d-0.08)-0.17,aa);
            ink=fillG(ink,sun,abs(d+0.05)-0.09,aa);
            """
        case 211:
            return """
            float ticks=floor(t*17.0);float j=noiseG(vec2(ticks,0.0));
            u.x=x+0.12*k*(j-0.5);v=u;
            float claw=abs(fract((x-0.3*y)*6.0+0.041*sin(y*53.0))-0.5);
            ink=layG(ink,vec3(0.46,0.001,0.002),k*(0.36+0.57*j));
            ink=layG(ink,navy,k*insideG(claw-0.05,aa));
            """
        case 221:
            return """
            vec2 n=rotG(uv-0.5,-0.33);float d=n.y+0.96-1.92*p+0.005*sin(n.x*412.0);
            m=insideG(d,aa);float shade=0.74+0.22*abs(sin(n.x*38.0+2.0*d));
            ink=fillG(ink,paper*shade,abs(d)-0.15,aa);ink=fillG(ink,navy,abs(d)-0.004,aa);
            """
        case 222,223:
            return """
            float d=\(index == 222 ? "x+0.16*cos(13.0*y-6.0*t)+0.08*sin(y*27.0)" : "r/R+0.12*sin(4.0*ang+5.0*t)")-2.1*p+0.55;
            m=insideG(d,aa);ink=fillG(ink,\(index == 222 ? "mint" : "hot"),abs(d)-0.29,aa);
            ink=fillG(ink,\(index == 222 ? "navy" : "sun"),abs(d+0.04)-0.18,aa);
            ink=fillG(ink,paper,abs(d-0.17)-0.039,aa);
            """
        case 267,406:
            return """
            vec2 n=rotG(q,0.18*(p-0.5))/(0.06+0.95*k);
            ink=decalG(ink,paper,boxG(n,vec2(0.38,0.40)),aa);
            \(index == 267 ? """
            ink=fillG(ink,hot,boxG(n-vec2(0.0,0.30),vec2(0.38,0.105)),aa);
            ink=fillG(ink,navy,boxG(vec2(abs(n.x)-0.22,n.y-0.39),vec2(0.02,0.054)),aa);
            vec2 h=vec2(abs(n.x)-0.093,n.y+0.09);
            ink=fillG(ink,navy,boxG(h,vec2(0.031,0.16)),aa);
            """ : """
            ink=fillG(ink,sky,boxG(n-vec2(0.0,0.22),vec2(0.32,0.084)),aa);
            ink=fillG(ink,navy,boxG(vec2(n.x,fract(n.y*12.0)-0.5),vec2(0.33,0.031))+max(0.0,abs(n.y+0.115)-0.18),aa);
            ink=fillG(ink,hot,boxG(vec2(n.x+0.24,n.y+0.09),vec2(0.002,0.25)),aa);
            """)
            """
        case 377:
            return """
            vec2 n=rotG(q*5.0,t*6.28);
            vec2 c=abs(fract(n)-0.5);
            float d=r-(0.32+0.21*k)*k-0.023*sin(17.0*ang);
            ink=fillG(ink,paper*(0.68+0.29*abs(sin(length(c)*4.0))),d,aa);
            """
        default:return nil
        }
    }

    private static func stickers(_ index: Int) -> String? {
        let draw: String
        switch index {
        case 8: // duck racing across the seam
            draw = """
            n=q-vec2((p-0.5)*(s.x/unit+1.18),0.06*sin(18.0*p));
            m=insideG(n.x,0.03);
            ink=decalG(ink,sun,length((n+vec2(0.09,0.105))*vec2(0.78,1.3))-0.222,aa);
            ink=decalG(ink,vec3(1.0,0.81,0.075),length(n-vec2(0.073,0.12))-0.185,aa);
            ink=decalG(ink,vec3(1.0,0.21,0.008),length((n-vec2(0.27,0.09))*vec2(0.55,1.5))-0.054,aa);
            ink=fillG(ink,navy,length(n-vec2(0.137,0.16))-0.023,aa);
            ink=decalG(ink,paper,length(rotG(n+vec2(0.19,0.09),-0.41*sin(t*24.0))*vec2(0.73,1.32))-0.094,aa);
            ink=fillG(ink,paper,max(abs(n.x+0.54)-0.116,abs(abs(n.y)-0.051)-0.007),aa);
            """
        case 160:
            draw = """
            float d=starG(rotG(n,t*0.65),12.0,0.67);
            ink=decalG(ink,hot,d-0.49,aa);ink=fillG(ink,sun,d-0.38,aa);
            ink=fillG(ink,navy,boxG(vec2(abs(n.x)-0.057,n.y-0.044),vec2(0.025,0.10)),aa);
            ink=fillG(ink,navy,length(vec2(abs(n.x)-0.057,n.y+0.136))-0.027,aa);
            """
        case 161,195,199,419:
            let skin = [161:"mint",195:"vec3(0.43,0.055,0.88)",199:"sun",419:"paper"][index]!
            let ears = index == 419 ? """
                ink=decalG(ink,paper,length((h-vec2(0.122,0.26))*vec2(1.0,0.36))-0.075,aa);
                ink=fillG(ink,vec3(1.0,0.27,0.35),length((h-vec2(0.122,0.26))*vec2(1.0,0.4))-0.042,aa);
                """ : index == 199 ? "" : """
                float horn=max(abs(h.x-0.17-0.23*h.y)+0.5*(h.y-0.374),abs(h.y-0.25)-0.126);
                ink=decalG(ink,\(index == 161 ? "sun" : "hot"),horn,aa);
                """
            let mouth = index == 161 ? """
                ink=decalG(ink,paper,length((n+vec2(0.0,0.125))*vec2(0.63,1.1))-0.112,aa);
                ink=fillG(ink,navy,length(h-vec2(0.057,-0.105))-0.014,aa);
                """ : """
                ink=fillG(ink,navy,max(abs(length(n-vec2(0.0,0.025))-0.149)-0.012,n.y+0.050),aa);
                ink=fillG(ink,hot,length(h-vec2(0.191,-0.062))-0.034,aa);
                """
            draw = """
            vec2 h=vec2(abs(n.x),n.y);
            \(ears)
            ink=decalG(ink,\(skin),length(n)-0.30,aa);
            ink=fillG(ink,navy,length((h-vec2(0.108,0.05))*vec2(1.0,0.67))-0.025,aa);
            \(mouth)
            """ + (index == 195 ? """
            ink=fillG(ink,navy,lineG(h,vec2(0.04,0.07),vec2(0.177,0.148))-0.023,aa);
            """ : index == 419 ? """
            ink=decalG(ink,sun,length(n+vec2(0.0,0.261))-0.124,aa);
            ink=fillG(ink,hot,boxG(n+vec2(0.0,0.261),vec2(0.048)),aa);
            """ : index == 199 ? """
            ink=fillG(ink,paper,starG(h-vec2(0.33,0.23),4.0,0.32)-0.103,aa);
            """ : "")
        case 162:
            draw = """
            float row=step(0.5,y);
            float tooth=abs(fract(x*12.0+row*0.5)-0.5);
            float closeG=0.64*(1.0-k);
            float jaw=closeG+0.068-abs(y-0.5);
            ink=fillG(ink,vec3(0.39,0.016,0.08),jaw-0.111,aa);
            ink=fillG(ink,hot,jaw,aa);
            ink=fillG(ink,paper,max(0.138*tooth-0.078+jaw,-jaw-0.008),aa);
            ink=fillG(ink,vec3(1.0,0.39,0.56),abs(jaw+0.023)-0.009,aa);
            """
        case 169,334,335:
            let offset = index == 334 ? "vec2(0.094*sin(p*6.28),1.9*(p-0.5))" : "vec2(0.0)"
            draw = """
            n-=\(offset);
            float d=heartG(n*vec2(3.48,3.20))-0.94;
            \(index == 334 ? "ink=fillG(ink,paper,max(abs(n.x-0.025*sin(n.y*16.0))-0.004,n.y+0.25),aa);" : "")
            ink=decalG(ink,\(index == 335 ? "vec3(1.0,0.18,0.52)" : "hot"),d,aa*3.0);
            ink=fillG(ink,paper,lineG(n,vec2(-0.19,0.14),vec2(-0.147,0.189))-0.017,aa);
            """ + (index == 335 ? """
            ink=layG(ink,vec3(0.49,0.005,0.055),insideG(d,aa)*smoothstep(-0.5,0.0,d)*0.63);
            ink=fillG(ink,navy,length(vec2(abs(n.x)-0.064,n.y))-0.014,aa);
            """ : index == 169 ? """
            ink=fillG(ink,paper,max(abs(length(n)-0.382)-0.035,abs(sin(6.0*ang))-0.15),aa);
            """ : "")
        case 181:
            draw = """
            ink=decalG(ink,vec3(0.34,0.07,0.02),boxG(n+vec2(0.0,0.3),vec2(0.046,0.13)),aa);
            float d=abs(n.x)+0.63*n.y;
            float tree=min(max(d-0.178,-0.035-n.y),min(max(d-0.16,-0.16-n.y),max(d-0.143,-0.29-n.y)));
            ink=decalG(ink,vec3(0.025,0.45,0.12),tree,aa);
            ink=fillG(ink,hot,max(tree,length(fract(n*7.0)-0.5)-0.14),aa);
            ink=fillG(ink,sun,starG(n-vec2(0.0,0.315),5.0,0.48)-0.116,aa);
            """
        case 182,351,375,416,329:
            let rain = index == 182 ? "" : """
            vec2 layer=q*\(index == 329 ? "3.6" : "2.7");
            layer.y+=\(index == 329 ? "-4.5" : "4.5")*p+noiseG(vec2(floor(layer.x),0.0));
            float rnd=noiseG(floor(layer));
            n=rotG(fract(layer)-0.5,0.88*(rnd-0.5)+0.45*sin(9.0*t));
            m=insideG(\(index == 329 ? "y" : "1.0-y")-1.4*p+0.35*rnd,0.05);
            """
            if index == 375 {
                draw = rain + """
                ink=decalG(ink,vec3(0.94,0.017,0.019),boxG(n,vec2(0.195,0.305)),aa);
                ink=fillG(ink,vec3(0.71,0.013,0.02),max(boxG(n,vec2(0.195,0.305)),abs(n.x)*0.51-n.y+0.08),aa);
                ink=fillG(ink,sun,length(n-vec2(0.0,0.104))-0.056,aa);
                """
            } else if index == 416 {
                draw = rain + """
                n.x/=0.22+0.78*abs(cos(t*13.0+7.0*rnd));
                ink=decalG(ink,sun,length(n)-0.285,aa);
                ink=fillG(ink,paper,abs(length(n)-0.234)-0.014,aa);
                ink=fillG(ink,vec3(0.59,0.16,0.0),boxG(n,vec2(0.077)),aa);
                """
            } else if index == 329 {
                draw = rain + """
                float d=length(n)-0.24-0.054*cos(5.0*atan(n.y,n.x+0.00001));
                ink=decalG(ink,paper,d,aa);
                ink=fillG(ink,sun,length(n-vec2(-0.04,0.04))-0.084,aa);
                """
            } else {
                draw = rain + """
                ink=decalG(ink,hot,boxG(n+vec2(0.0,0.062),vec2(0.235,0.213)),aa);
                ink=decalG(ink,sun,boxG(n-vec2(0.0,0.114),vec2(0.257,0.054)),aa);
                ink=fillG(ink,paper,boxG(n+vec2(0.0,0.052),vec2(0.045,0.221)),aa);
                ink=decalG(ink,sun,abs(length(vec2(abs(n.x)-0.071,n.y-0.23))-0.066)-0.019,aa);
                """
            }
        case 194:
            draw = """
            ink=decalG(ink,navy,lineG(n,vec2(-0.11,0.0),vec2(-0.04,-0.25))-0.05,aa);
            ink=decalG(ink,hot,boxG(n+vec2(0.18,0.0),vec2(0.124,0.082)),aa);
            ink=decalG(ink,sun,max(abs(n.x-0.055)-0.192,abs(n.y)-0.13-0.37*n.x),aa);
            ink=decalG(ink,paper,boxG(n-vec2(0.256,0.0),vec2(0.031,0.239)),aa);
            ink=fillG(ink,paper,lineG(abs(n),vec2(0.34,0.052),vec2(0.425,0.114))-0.011,aa);
            """
        case 322:
            draw = """
            ink=decalG(ink,navy,length(n+vec2(0.0,0.063))-0.274,aa);
            ink=fillG(ink,paper,length(n-vec2(-0.127,0.046))-0.042,aa);
            ink=decalG(ink,sun,lineG(n,vec2(0.0,0.211),vec2(0.107,0.366))-0.018,aa);
            ink=fillG(ink,hot,starG(n-vec2(0.11,0.37),7.0,0.32)-0.139,aa);
            ink=fillG(ink,sun,starG(n,13.0,0.49)-0.72*exp(-280.0*(t-0.61)*(t-0.61)),aa);
            """
        case 409:
            draw = """
            float hand=min(boxG(n-vec2(0.03,-0.052),vec2(0.196,0.137)),lineG(n,vec2(-0.11,0.064),vec2(0.02,0.245))-0.063);
            ink=decalG(ink,sun,hand,aa);
            ink=decalG(ink,sky,boxG(n+vec2(0.236,0.058),vec2(0.064,0.168)),aa);
            ink=fillG(ink,navy,max(abs(n.x-0.193)-0.042,abs(fract(n.y*12.0)-0.5)-0.038)+max(0.0,abs(n.y+0.05)-0.125),aa);
            ink=fillG(ink,paper,starG(n-vec2(0.245,0.237),4.0,0.33)-0.121,aa);
            """
        case 430:
            draw = """
            n=rotG(n,sin(t*58.0)*0.16);
            ink=decalG(ink,hot,length(vec2(abs(n.x)-0.208,n.y-0.208))-0.119,aa);
            ink=decalG(ink,hot,length(n)-0.316,aa);
            ink=fillG(ink,paper,length(n)-0.265,aa);
            ink=fillG(ink,navy,lineG(n,vec2(0.0),rotG(vec2(0.0,0.207),-t*12.56))-0.013,aa);
            ink=fillG(ink,navy,lineG(n,vec2(0.0),vec2(-0.11,0.045))-0.016,aa);
            ink=fillG(ink,hot,length(n)-0.028,aa);
            """
        default:return nil
        }
        return """
        vec2 n=rotG(q,0.16*sin(9.4248*t+1.57))/(0.05+1.05*k);
        u=0.5+(uv-0.5)/(1.0+0.12*k);
        v=u;
        \(draw)
        """
    }
}
