import CoreImage
import Foundation

/// Analogue optics, film stock and video signal transitions. Each recipe controls
/// the exposure envelope, movement and compositing of the two adjoining shots.
enum StudioLightFX {
    static func render(_ index: Int, _ a: CIImage, _ z: CIImage, _ p: Double, _ b: CGRect) -> CIImage {
        guard p.isFinite, p > 0, !b.isEmpty, !b.isInfinite else { return a }
        guard p < 1 else { return z }
        return Plate(a: a, z: z, t: p, box: b).render(index)
    }

    private struct Plate {
        let a: CIImage, z: CIImage, t: Double, box: CGRect
        var unit: Double { min(box.width, box.height) }
        var q: Double { t * t * (3 - 2*t) }
        var k: Double { 4*q*(1-q) }
        var pulse: Double { k*k }
        var mid: CIImage { mix(a, z, smooth(t, 0.37, 0.63)) }
        var cut: CIImage { t < 0.5 ? a : z }
        var jitter: Double { sin(45*t) * cos(t*22) * pulse }
        var bump: Double { exp(-70*(t-0.5)*(t-0.5)) }
        func smooth(_ x: Double, _ low: Double, _ high: Double) -> Double {
            let v = max(0,min(1,(x-low)/(high-low)))
            return v*v*(3-2*v)
        }
        func mix(_ x: CIImage, _ y: CIImage, _ f: Double) -> CIImage {
            guard f > 0 else { return x }
            guard f < 1 else { return y }
            return x.applyingFilter("CIDissolveTransition",parameters:["inputTargetImage":y,"inputTime":f]).cropped(to:box)
        }
        func run(_ name: String, _ x: CIImage, _ y: CIImage, _ u: Double = 0, _ v: Double = 0,
                 _ m: Double = 0, _ n: Double = 0, _ tint: Int = 0xffffff) -> CIImage {
            guard let program = programs[name] else { return mix(x,y,q) }
            let rgb = CIVector(x:Double(tint>>16)/255,y:Double((tint>>8)&255)/255,z:Double(tint&255)/255)
            let args:[Any] = [x,y,CIVector(cgRect:box),t,CIVector(x:u,y:v,z:m,w:n),rgb]
            if let color = program as? CIColorKernel {
                return color.apply(extent:box,arguments:args) ?? x
            }
            return program.apply(extent:box,roiCallback:{ _,_ in box },arguments:args) ?? x
        }
        func blur(_ x: CIImage, _ f: Double, _ angle: Double? = nil) -> CIImage {
            let size = min(120,unit*f)
            guard size > 0.2 else {return x}
            let input = x.clampedToExtent()
            if let angle {
                return input.applyingFilter("CIMotionBlur",parameters:["inputRadius":size,"inputAngle":angle]).cropped(to:box)
            }
            return input.applyingGaussianBlur(sigma:size).cropped(to:box)
        }
        func zoom(_ x: CIImage,_ scale: Double,_ angle: Double = 0,_ dx: Double = 0,_ dy: Double = 0) -> CIImage {
            let size = scale*(abs(cos(angle))+abs(sin(angle))*max(box.width/box.height,box.height/box.width))
            let tf = CGAffineTransform(translationX:box.midX+dx*box.width,y:box.midY+dy*box.height)
                .rotated(by:angle).scaledBy(x:size,y:size).translatedBy(x:-box.midX,y:-box.midY)
            return x.clampedToExtent().transformed(by:tf).cropped(to:box)
        }
        func radial(_ x:CIImage, _ amount:Double) -> CIImage {
            x.clampedToExtent().applyingFilter("CIZoomBlur",parameters:[
                "inputCenter":CIVector(x:box.midX,y:box.midY),"inputAmount":min(100,amount*unit)]).cropped(to:box)
        }
        func whip(_ dx: Double,_ dy: Double,_ width: Double) -> CIImage {
            let x = (dx*box.width*q).rounded(), y = (dy*box.height*q).rounded()
            let r = a.transformed(by:CGAffineTransform(translationX:x,y:y))
            let s = z.transformed(by:CGAffineTransform(translationX:x-dx*box.width,y:y-dy*box.height))
            return blur(r.composited(over:s).cropped(to:box),width*pulse,atan2(dy,dx))
        }
        func flash(_ x: CIImage,_ power: Double,_ color:Int = 0xffffff) -> CIImage {
            run("lfFlash",x,x,power,0,0,0,color)
        }
        func leak(_ x: CIImage,_ direction:Double,_ width:Double,_ power:Double,_ flair:Double,_ tint:Int) -> CIImage {
            run("lfLight",x,x,direction,width,power,flair,tint)
        }
        func particles(_ x: CIImage,_ density:Double,_ speed:Double,_ shape:Double,_ flash:Double,_ tint:Int) -> CIImage {
            run("lfParticles",x,x,density,speed,shape,flash,tint)
        }
        func emulsion(_ x: CIImage,_ tint:Int,_ sprockets:Double,_ scratches:Double,_ fade:Double,_ inversion:Double=0) -> CIImage {
            run("lfFilm",x,x,sprockets,scratches,fade,inversion,tint)
        }
        func shake(_ x:CIImage, _ v:Double) -> CIImage {
            zoom(x,1+1.8*v*pulse,jitter*v*0.4,jitter*v,cos(t*65)*v*pulse*0.7)
        }
        func spinBlur(_ x: CIImage,_ angle:Double) -> CIImage {
            var y=x
            // Successive symmetric exposures double the angular samples per pass.
            for n in [1.0, 2.0, 4.0] {
                let delta = angle*n/8
                y=mix(zoom(y,1,-delta),zoom(y,1,delta),0.5)
            }
            return y
        }
        func fx(_ x:CIImage,_ n:Double,_ jitter:Double,_ warp:Double,_ split:Double) -> CIImage {
            run("lfRGB",x,x,n,jitter,warp,split)
        }
        func render(_ i:Int) -> CIImage {
            let strobe = (1+sin(t*32+0.6))*0.5
            switch i {
            // Print, projection and memory
            case 44: return emulsion(shake(mid,0.009),0xffcb86,1,0.65,0.76)
            case 45: return emulsion(run("lfAge",a,z),0xe5ae5a,0,1.5,0.90)
            case 130: return run("lfReel",a,z,1,3,0.102,1)
            case 172: return emulsion(blur(mix(a,z,q),k*0.008),0xffc3ad,0,0.19,0.38)
            case 173: return leak(zoom(mix(a,z,t),1+0.12*k),2.56,0.39,1.1,0.4,0xe4c2ff)
            case 183: return emulsion(mix(zoom(a,1+q*0.34),zoom(z,1+(1-q)*0.56),q),0xfdbb86,0,0.42,0.52)
            case 184: return emulsion(whip(0,1,0.019),0xdcd8ba,1,1.4,0.81)
            case 185: return leak(emulsion(mid,0xf8b092,0,0.39,0.20),0.17,0.24,1.21,0,0xff3b09)
            case 186: return leak(emulsion(mix(a,z,q),0xff994d,0,0.57,0.42),2.86,0.32,1.46,0.81,0xfa861d)
            case 187: return run("lfReel",a,z,0,1,0.055,0.73)
            case 246: return run("lfChapter",a,z,1,0.35,0,0,0xffeac6)
            case 247: return run("lfChapter",a,z,0,0.69,1,0,0xaaceff)
            case 268: return emulsion(shake(mid,0.018),0xe5decd,0,1.23,1)
            case 269: return emulsion(shake(mix(a,z,q),0.025),0xffb569,1,1.66,0.93,0.44)
            case 374: return emulsion(mix(a,z,q),0xff64b8,0,0.21,0.65,1)
            case 382: return run("lfReel",a,z,1,1,0.075,0.28)
            case 383: return flash(emulsion(cut,0xffc698,1,0.66,0.45),pow(k,6)*(0.5+0.52*strobe),0xffe2b6)
            case 384: return emulsion(zoom(cut,1+0.06*k),0xe8e5da,1,0.07,0.91)
            case 387: return leak(emulsion(mid,0xd5beb1,1,0.93,0.64),1.41,0.33,2.1,0.18,0xff7949)
            case 392: return emulsion(mid,0xffffff,0,0,0,1)
            case 402: return emulsion(mid,0x457cff,0,0.11,0.57,1)
            case 407: return emulsion(whip(0,-1,0.012),0x9ff2db,0,0.1,0.1,1)
            case 427: return flash(emulsion(radial(mix(a,z,q),k*0.013),0xe3efef,0,0.47,0.66),bump,0xeaf8ff)
            case 452: return emulsion(mid,0x222328,0,0.21,1,1)
            // Viewfinders and shutters
            case 59: return run("lfFinder",mid,mid,0,0,0.26,0,0xffffff)
            case 210: return run("lfShutter",a,z)
            case 226: return run("lfFinder",blur(mid,k*0.01),mid,1,0,0,0,0x5dff79)
            case 227: return run("lfFinder",zoom(mid,1+0.22*k),mid,0,1,0.88,0,0xffc421)
            case 231: return run("lfFinder",shake(mid,0.031),mid,1,1,0.07,1,0xff6049)
            // Focus pulls, long exposures and lens masks
            case 68: return blur(mid,0.041*pulse)
            case 71: return blur(mid,0.105*pulse,0)
            case 101: return blur(mid,0.105*pulse,.pi/2)
            case 102: return blur(zoom(mix(a,z,q),1+0.22*k),0.17*k,.pi/2)
            case 140: return particles(blur(mid,0.03*k),5,0.14,0,0.42,0xffefd4)
            case 146: return blur(zoom(mid,1,0.19*k),0.081*pulse,-0.48)
            case 158: return flash(radial(zoom(mid,1+0.61*k),k*0.086),0.64*pulse,0xffefde)
            case 201: return leak(zoom(mid,1+0.28*k+0.19*jitter),0.3,0.35,1.23,0.7,0xfcd5a3)
            case 243: return blur(mix(a,z,q),0.13*k,.pi/4)
            case 250: return run("lfFocus",mid,blur(mid,0.038),1,0,0,0)
            case 251: return run("lfFocus",mid,blur(mid,0.056),2,0,0,0)
            case 253: return radial(zoom(mid,1+0.38*pulse,0.58*k),0.077*k)
            case 259: return spinBlur(zoom(mid,1,-0.37*k),0.13*pulse)
            case 277: return run("lfFocus",mid,blur(mid,0.041),3)
            case 280: return flash(blur(zoom(mid,1+0.14*pulse),0.12*k,-0.05),k*0.73,0xffedbf)
            case 281: return flash(whip(-1,0,0.128),pulse*0.71)
            case 284: return run("lfFocus",mid,blur(mid,0.071,.pi/2),4)
            case 285: return blur(mix(zoom(a,1+q*1.23),z,smooth(t,0.41,0.68)),0.046*pulse)
            case 286: return particles(blur(mid,0.034*k),13,-0.3,1,0.76,0xacf5ff)
            case 287: return blur(mix(a,zoom(z,1+(1-q)*1.47),smooth(t,0.27,0.58)),0.04*pulse)
            case 292: return whip(-1,0,0.122)
            case 299: return particles(blur(mid,0.022*k),3,0.37,2,0.7,0x78c6ff)
            case 333: return run("lfFocus",mid,blur(mid,0.049),5)
            case 341: return particles(radial(blur(mid,0.018*pulse),0.037*k),7,0.19,2,0.45,0xffc7e0)
            case 372: return whip(0,1,0.109)
            case 421: return mix(blur(zoom(a,1+0.35*q,0,0.08*q),0.081*k,0.08),blur(zoom(z,1+0.21*(1-q)),0.047*k,-0.32),t)
            // TV signal, chromatic offsets and electronic interference
            case 63: return fx(mid,35,0.19,0,0.012)
            case 64: return run("lfDigital",a,z,7,5,1,0)
            case 88: return run("lfTV",fx(mid,78,0.06,0.28,0.004),mid,0.4,0.12,0.1,0.7)
            case 89: return run("lfTV",fx(mid,8,0.04,0.54,0.014),mid,0.97,0.56,0.15,0.4)
            case 120: return run("lfTV",mid,mid,0.3,0.88,0.86,0.19)
            case 142: return fx(whip(0,-1,0.002),55,0.083,0.09,0.005)
            case 143: return run("lfDigital",a,z,4,55,0.72,0.12)
            case 149: return run("lfTV",fx(mid,140,0.014,0.07,0.018),mid,0.65,0.07,0.06,1)
            case 240: return run("lfSignal",a,z,0,0.16,0.04,0.018)
            case 241: return fx(blur(mid,0.045*k,0),38,0.18,0.13,0.036)
            case 242: return run("lfCode",a,z)
            case 303: return fx(mid,70,0.017,0.92,0.012)
            case 325: return run("lfThermal",a,z)
            case 338: return run("lfRing",a,z)
            case 342: return run("lfAnger",shake(mid,0.047),mid)
            case 388: return run("lfDigital",a,z,13,10,0.29,0.94)
            case 389: return fx(mid,15,0.13,0.05,0.054)
            case 396: return fx(mid,19,0,0,0.048*strobe)
            case 397: return fx(shake(mid,0.013),9,0.012,0.22*strobe,-0.09*strobe)
            case 408: return run("lfDigital",a,z,38,25,0,0.65)
            case 413: return run("lfSpectrum",fx(mid,14,0,0.21,0.025),mid,0,1,0.11,6)
            case 414: return fx(zoom(mid,1+0.26*k),31,0.15,-0.82,0.02)
            case 428: return flash(fx(mid,26,0.3,0.31,0.039),0.86*strobe*pulse,0xade8ff)
            // Flash bulbs and aperture changes
            case 78: return run("lfBloom",mid,blur(mid,0.038),2,0.13)
            case 79: return flash(mix(a,z,q),k*0.86)
            case 91: return flash(mid,pow(k,11))
            case 117: return flash(cut,1-abs(2*t-1))
            case 118: return flash(blur(mid,0.012*k),min(1,1.4*pulse),0xfff5e6)
            case 119: return flash(cut,1-abs(2*t-1),0)
            case 125: return flash(mid,pulse*pow(strobe,2))
            case 131: return run("lfX",shake(mid,0.08),mid)
            case 209: return flash(shake(mid,0.077),pow(k,5)*0.94)
            case 330: return flash(radial(mid,bump*0.051),min(1,bump*1.5))
            case 331: return flash(zoom(mid,1+0.31*pulse),min(1,pulse*(0.38+strobe*1.65)),0xffd5bb)
            case 399: return run("lfBloom",fx(mid,10,0.018,0,0.024),blur(mid,0.012),4.2,1)
            case 422: return flash(zoom(cut,1+0.035*k),pow(k,8),0xffefcc)
            case 423: return flash(shake(mid,0.014),k*(t<0.5 ? pow(2*t,7) : exp(-5*(t-0.5))),0xc7dcff)
            case 424: return flash(emulsion(mid,0xffffff,0,0,0.81),min(1,1.36*pow(k,3)*strobe))
            case 429: return flash(blur(mid,k*0.022),min(1,1.3*pulse),0)
            // Stage lighting and lens reflections
            case 148: return leak(mid,1.55,0.046,1.4,0.18,0x6fbaff)
            case 193: return run("lfSpot",a,z,1,0,0,0,0xffcd83)
            case 213: return leak(mid,0,0.09,1.02,0,0xfff7da)
            case 244: return leak(mid,0.73,0.13,1.7,0.23,0xfff5dd)
            case 279: return leak(blur(mid,0.012*k),-2.47,0.55,0.76,0.81,0xff6e87)
            case 282: return run("lfSpectrum",a,z,0,0,0.078,2.8)
            case 283: return run("lfSpectrum",a,z,1,0,0.039,7)
            case 305: return leak(mid,0.13,0.042,1.62,-0.65,0xff8731)
            case 316: return leak(mid,0.23,0.36,1.34,1,0xff9764)
            case 317: return leak(zoom(mid,1+0.13*k),2.94,0.18,1.74,1.3,0x698eff)
            case 318: return leak(mid,-0.95,0.17,1.44,1.5,0xff49a4)
            case 319: return leak(shake(zoom(mid,1+0.22*pulse),0.039),-0.09,0.29,1.22,1.6,0xffbf57)
            case 320: return leak(mid,-1.57,0.068,1.49,1.27,0x4cb9ff)
            case 321: return leak(zoom(mid,1,0.19*sin(t*9)*k),1.94+2*t,0.15,1.44,-1.18,0x67eab3)
            case 381: return run("lfSpot",a,z,0,1,0,0,0xffffff)
            case 401: return run("lfSignal",a,z,1,0.015,0.004,0.005)
            case 403: return run("lfSpectrum",zoom(a,1,0.35*q),z,0,0,0.11,3.6)
            case 438: return run("lfNeon",a,z,0)
            case 439: return run("lfNeon",a,z,1)
            // Floating points of light and electricity
            case 179: return particles(mid,3.7,-0.22,0,0.71,0xff5418)
            case 180: return particles(mid,6,0.18,1,0.69,0x4ede81)
            case 271: return particles(mid,6.2,-0.25,1,0.88,0xffce7a)
            case 272: return particles(mix(a,z,t),10,0.07,1,0.56,0xeab8ff)
            case 273: return particles(radial(mid,0.058*k),8,0.04,3,1.21,0xff9263)
            case 278: return particles(mix(a,z,q),4,-0.19,0,0.74,0xbeffb5)
            case 300: return run("lfWater",a,z)
            case 323: return particles(mid,11,0.18,3,0.92,0xff47b1)
            case 343: return run("lfBolt",a,z,0,0.13,0.88,1,0x55acff)
            case 344: return run("lfBolt",a,z,1,0.29,1.27,2,0xac57ff)
            case 345: return run("lfBolt",a,z,0.5,0.09,2.11,5,0x31fbd2)
            case 417: return particles(mid,26,0.39,0,1.22,0xdb8708)
            case 418: return particles(mid,3.1,0.14,0,0.95,0xffab21)
            case 425: return particles(mid,4.9,0.15,0,strobe,0x6cd3f5)
            case 426: return particles(zoom(mid,1+0.19*k),5.8,-0.23,2,1-strobe,0xffb063)
            default: return mid
            }
        }
    }

    /// One compile shared by gallery, timeline and export. The only varying
    /// inputs are images, normalized time, frame bounds and recipe parameters.
    private static let programs: [String:CIKernel] = {
        let fragments = bodies()
        let source = fragments.keys.sorted().map { name -> String in
            let code = fragments[name]!
            let spatial = code.contains("samplerTransform")
            let inputs = spatial ? "sampler a, sampler b" : "__sample a, __sample b"
            return """
            kernel vec4 \(name)(\(inputs), vec4 rect, float t, vec4 opt, vec3 ink) {
                vec2 wh=rect.zw;
                float unit=min(wh.x,wh.y);
                vec2 uv=(destCoord()-rect.xy)/wh;
                vec2 q=(uv-0.5)*wh/unit;
                float r=length(q);
                float p=t*t*(3.0-2.0*t);
                float k=4.0*p*(1.0-p);
                float w=k*k;
                float aa=1.0/unit;
                float frame=floor(t*24.0);
                float theta=atan(q.y+0.000001,q.x+0.000001);
                float rnd=fract(sin(dot(floor(uv*vec2(831.0,517.0))+frame,vec2(12.9898,78.233)))*1731.13);
                \(code)
            }
            """
        }.joined(separator:"\n")
        let compiled = CIKernel.makeKernels(source:source) ?? []
        return Dictionary(uniqueKeysWithValues:compiled.map { ($0.name,$0) })
    }()

    private static func bodies() -> [String:String] {
        // Sample coordinates are normalized against the *output*, then transformed
        // into each input's coordinate system. Prevent filtering outside the image.
        func read(_ s:String,_ pos:String) -> String {
            "sample(\(s),samplerTransform(\(s),rect.xy+clamp((\(pos))*wh,vec2(0.5),wh-0.5)))"
        }
        let glow = """
            return vec4(c.rgb+max(vec3(0.0),vec3(c.a)-c.rgb)*(1.0-exp(-k*max(vec3(0.0),light))),c.a);
            """
        return [
        "lfFlash": "return vec4(mix(a.rgb,a.a*ink,clamp(opt.x,0.0,1.0)),a.a);",
        "lfBloom": """
            float l=dot(b.rgb,vec3(0.24,0.64,0.12))/max(0.0001,b.a);
            vec3 neon=0.51+0.49*cos(vec3(0.0,2.1,4.2)+l*6.7+6.0*t);
            vec3 light=opt.x*(0.2+l)*mix(b.rgb/max(0.001,b.a)+0.28,neon,opt.y);
            vec4 c=a;
            """ + glow,
        "lfLight": """
            vec2 dir=vec2(cos(opt.x),sin(opt.x));
            float spread=dot(abs(dir),wh)/unit;
            float h=dot(q,vec2(-dir.y,dir.x));
            float d=dot(q,dir)-spread*(p-0.5)*1.35;
            d+=min(0.0,opt.w)*0.26*sin(5.9*h+5.7*t);
            float tube=exp(-abs(d)/opt.y);
            float tail=exp(-4.0*abs(h)-abs(d)*1.8);
            float ring=abs(length(vec2(d,h))+0.016*sin(8.0*theta)-0.22);
            float ray=exp(-abs(h)*72.0-abs(d)*2.1);
            float corona=exp(-ring*90.0);
            vec3 light=opt.z*(ink*tube*1.92+vec3(1.3)*pow(tube,7.0));
            light+=abs(opt.w)*(ray*vec3(1.1)+ink*(0.35*corona+tail));
            vec4 c=a;
            """ + glow,
        "lfFilm": """
            float film=dot(a.rgb,vec3(0.26,0.62,0.12));
            float dust=step(0.997,rnd)*0.47;
            float sx=abs(uv.x-0.31-0.006*sin(frame));
            float sy=abs(uv.x-0.85+0.009*sin(3.7*frame));
            float streak=1.0-smoothstep(0.0,max(0.0017,aa),min(sx,sy));
            float marks=opt.y*((rnd-0.5)*0.22+streak*0.23+dust+0.07*cos(frame*3.7));
            vec3 stock=mix(a.rgb,film*ink,opt.z);
            float inv=opt.w*(0.91+0.09*cos(t*41.0));
            stock=mix(stock,(vec3(a.a)-a.rgb)*(0.54+0.73*ink),inv);
            stock=stock*(1.0-0.52*smoothstep(0.13,1.1,r))+a.a*(marks+ink*0.047);
            float edge=min(uv.x,1.0-uv.x);
            float pierce=abs(fract(uv.y*10.0+floor(t*17.0)*0.145)-0.5);
            float hole=step(0.009,edge)*step(edge,0.027)*step(pierce,0.21);
            float band=opt.x*(1.0-smoothstep(0.035,0.038,edge));
            stock=mix(stock,a.a*vec3(0.025+hole*0.94),band);
            return vec4(mix(a.rgb,max(vec3(0.0),stock),k),a.a);
            """,
        "lfAge": """
            float grain=sin(q.y*32.0+sin(q.x*57.0))*0.055+0.03*rnd;
            float line=(uv.x+uv.y*0.32+grain)-(1.68*p-0.18);
            vec4 c=mix(a,b,1.0-smoothstep(-0.07,0.07,line));
            vec3 light=vec3(1.0,0.62,0.19)*exp(-abs(line)*29.0);
            """ + glow,
        "lfReel": """
            vec2 direction=vec2(opt.x,1.0-opt.x);
            float zoom=1.0+(opt.y-1.0)*k;
            vec2 pos=(uv-0.5)*(vec2(1.0)+(zoom-1.0)*direction)+0.5+direction*p;
            float page=dot(direction,pos);
            vec2 axis=pos-direction*floor(page);
            vec2 st=clamp((axis-0.5)*(1.0+opt.z*2.0*k)+0.5,vec2(0.0),vec2(1.0));
            vec4 ca=\(read("a","st"));
            vec4 cb=\(read("b","st"));
            vec4 c=mix(ca,cb,step(1.0,page));
            float alt=abs(dot(1.0-direction,uv)-0.5);
            float margin=step(0.5-opt.z*k,alt);
            float hole=step(abs(alt-0.5+0.5*opt.z*k),0.24*opt.z*k)*step(abs(fract(page*14.0)-0.5),0.27);
            float bar=step(0.5-0.013*k,abs(fract(page)-0.5));
            float l=dot(c.rgb,vec3(0.3,0.6,0.1));
            vec3 stock=mix(c.rgb,l*vec3(1.18,0.92,0.63),k*opt.w*0.76);
            return vec4(mix(stock,vec3(c.a*(0.028+0.9*hole)),max(margin,bar)),c.a);
            """,
        "lfChapter": """
            float coord=mix(1.0-uv.y,uv.x,opt.x);
            float edge=coord-(1.4*p-0.2)+opt.z*q.x*0.13;
            vec4 c=mix(a,b,1.0-smoothstep(-0.02,0.02,edge));
            float strip=1.0-smoothstep(0.025,0.027,abs(edge));
            float line=1.0-smoothstep(0.001,0.004,abs(abs(edge)-0.048));
            float crop=smoothstep(0.5-opt.y*k*0.29,0.502-opt.y*k*0.29,abs(uv.y-0.5));
            vec3 rgb=mix(c.rgb,ink*c.a,(strip+line)*k);
            return vec4(rgb*(1.0-crop),c.a);
            """,
        "lfFinder": """
            vec2 edge=abs(uv-0.5);
            vec2 area=abs(edge-vec2(0.415,0.385));
            float boxline=min(area.x,area.y);
            float corners=step(0.345,edge.x)*step(0.303,edge.y)*step(edge.x,0.417)*step(edge.y,0.387);
            float framing=(1.0-smoothstep(0.001,0.004+aa,boxline))*corners;
            vec2 ret=abs(q);
            float ring=1.0-smoothstep(0.002,0.004+aa,abs(r-0.115+0.041*k));
            float focus=step(max(ret.x,ret.y),0.09)*step(0.082,max(ret.x,ret.y))*step(0.052,min(ret.x,ret.y));
            float brackets=mix(ring,focus,opt.x);
            float cross=step(min(ret.x,ret.y),0.001+aa)*step(r,0.044);
            vec2 thirds=abs(edge-0.16667);
            float grid=opt.y*step(min(thirds.x,thirds.y),aa)*0.54;
            float dotrec=opt.w*step(length((uv-vec2(0.135,0.815))*wh/unit),0.012);
            float m=max(max(framing,brackets),max(max(cross,grid),dotrec));
            vec3 c=mix(a.rgb,a.a*ink,k*m);
            c=mix(c,vec3(a.a),opt.z*pow(w,4.0));
            return vec4(c,a.a);
            """,
        "lfShutter": """
            float h=6.2831853/8.0;
            float angle=mod(theta+2.5*p,h)-0.5*h;
            float radius=length(wh)*0.56/unit*abs(2.0*p-1.0);
            float blades=smoothstep(radius-aa,radius+aa,r*cos(angle));
            float facet=0.015+0.061*fract(theta/h+3.18*p);
            vec4 c=mix(a,b,step(0.5,p));
            return vec4(mix(c.rgb,vec3(facet*c.a),blades),c.a);
            """,
        "lfFocus": """
            float d=max(abs(uv.x-0.5),abs(uv.y-0.5));
            float mask=smoothstep(0.24,0.31,d);
            mask=mix(mask,1.0-mask,step(1.5,opt.x));
            mask=mix(mask,smoothstep(0.18,0.21,r-0.089*cos(5.0*theta-1.57)),step(2.5,opt.x));
            mask=mix(mask,smoothstep(0.26,0.47,abs(fract(uv.y*8.0+q.x*0.23)-0.5)),step(3.5,opt.x));
            vec2 h=q*4.8;
            float hr=dot(h,h)-1.0;
            float heart=hr*hr*hr-h.x*h.x*h.y*h.y*h.y;
            mask=mix(mask,smoothstep(-0.009,0.009,heart),step(4.5,opt.x));
            return mix(a,b,(0.16+0.84*mask)*k);
            """,
        "lfRGB": """
            float cell=floor(uv.y*opt.x);
            float shift=fract(sin(cell*26.3+frame*31.3)*112.61)-0.5;
            vec2 st=uv;
            st.x+=k*(opt.y*shift+opt.z*0.12*sin(26.0*uv.y+19.0*t));
            st+=min(0.0,opt.z)*k*0.54*(uv-0.5)*exp(-4.0*r*r);
            vec2 delta=vec2(opt.w*k,0.0);
            vec4 red=\(read("a","st-delta"));
            vec4 c=\(read("a","st"));
            vec4 blue=\(read("a","st+delta"));
            return vec4(min(vec3(c.a),vec3(red.r,c.g,blue.b)),c.a);
            """,
        "lfTV": """
            float beam=0.5+0.5*sin(uv.y*830.0+58.0*t);
            float band=exp(-15.0*abs(uv.y-1.37*p+0.16));
            float l=dot(a.rgb,vec3(0.27,0.63,0.10));
            vec3 c=mix(a.rgb,l*vec3(0.22,0.93,1.18),k*opt.w);
            c*=1.0-(1.0-beam)*opt.x*k*0.45;
            c=mix(c,vec3(a.a*rnd),k*opt.z);
            c+=a.a*k*band*opt.y*vec3(0.69,0.96,1.0)*(0.8+rnd);
            return vec4(c,a.a);
            """,
        "lfDigital": """
            vec2 cells=opt.xy;
            vec2 id=floor(uv*cells);
            float rn=fract(sin(dot(id+frame,vec2(9.13,17.29)))*873.95);
            vec2 st=mix(uv,(id+0.5)/cells,(1.0-opt.z)*w);
            st.x+=w*opt.z*(rn-0.5)*0.44;
            vec4 ca=\(read("a","st"));
            vec4 cb=\(read("b","st"));
            vec4 c=mix(ca,cb,smoothstep(-0.06,0.06,p*1.12-rn-0.06));
            vec3 tint=0.5+0.5*cos(rn*29.8+vec3(0.0,2.1,4.2));
            return vec4(mix(c.rgb,tint*c.a,step(0.61,rn)*opt.w*w),c.a);
            """,
        "lfSignal": """
            float s=mix(uv.x,1.0-uv.y,opt.x);
            float edge=s-(1.36*p-0.18);
            float scan=exp(-abs(edge)*18.0);
            float row=floor(uv.y*44.0);
            float d=fract(731.07*sin(frame+row))-0.5;
            vec2 pos=uv+vec2(d*opt.y,sin(145.0*uv.x)*opt.z)*k*scan;
            vec4 ca=\(read("a","pos"));
            vec4 cb=\(read("b","pos"));
            vec4 c=mix(ca,cb,1.0-smoothstep(-opt.w,opt.w,edge));
            vec3 light=mix(vec3(0.98,0.14,0.29),vec3(0.044,0.38,1.0),opt.x)*scan*3.6;
            """ + glow,
        "lfCode": """
            vec2 grid=uv*vec2(74.0,32.0);
            float line=fract(sin(floor(grid.x)*35.13)*765.1);
            float head=uv.y+(p*1.82-1.39)+0.45*(line-0.4);
            vec4 c=mix(a,b,smoothstep(-0.055,0.21,head));
            vec2 d=abs(fract(grid)-0.5);
            float digit=fract(sin(dot(floor(grid)+frame,vec2(51.3,76.9)))*418.11);
            float zero=step(abs(length(d*vec2(1.32,0.87))-0.27),0.047);
            float one=step(d.x,0.047)*step(d.y,0.33);
            float alpha=exp(-abs(head)*5.1)*k;
            vec3 rgb=mix(c.rgb,vec3(0.001,0.025,0.012)*c.a,alpha);
            rgb+=c.a*alpha*mix(zero,one,step(0.53,digit))*vec3(0.12,1.7,0.42);
            return vec4(rgb,c.a);
            """,
        "lfThermal": """
            vec4 c=mix(a,b,smoothstep(0.39,0.61,t));
            float l=pow(max(0.0,dot(c.rgb,vec3(0.26,0.64,0.10))/max(c.a,0.0001)),0.69);
            vec3 val=vec3(smoothstep(0.04,0.49,l),smoothstep(0.38,0.85,l),1.0-smoothstep(0.17,0.46,l)+smoothstep(0.82,0.99,l));
            return vec4(mix(c.rgb,val*c.a,k),c.a);
            """,
        "lfRing": """
            float d=0.096*w*exp(-12.0*abs(r-p*0.81));
            vec2 offset=(uv-0.5)*d;
            float f=smoothstep(-0.14,0.14,1.30*p-0.15-2.0*r*unit/length(wh));
            vec4 ca=\(read("a","uv+offset"));
            vec4 cb=\(read("b","uv-offset"));
            vec4 mid=mix(\(read("a","uv")),\(read("b","uv")),f);
            vec4 col=mix(ca,cb,f);
            return vec4(min(vec3(mid.a),vec3(col.r,mid.g,col.b)),mid.a);
            """,
        "lfAnger": """
            float streak=pow(0.5+0.5*sin(theta*91.0+sin(theta*22.0)*12.0+frame),7.0);
            float d=r*(0.85+streak*0.45);
            float m=k*smoothstep(0.21,0.78,d);
            return vec4(mix(a.rgb,vec3(0.95,0.015,0.01)*a.a,m),a.a);
            """,
        "lfX": """
            float cross=abs(abs(uv.x-0.5)-abs(uv.y-0.5));
            vec3 light=vec3(1.7,1.9,2.5)*w*(exp(-23.0*cross)+exp(-9.0*r));
            vec4 c=a;
            """ + glow,
        "lfSpot": """
            vec2 focus=vec2(0.5+0.47*sin(p*4.72-2.36)*opt.x,0.45);
            vec2 st=(uv-focus)*wh/unit;
            float beam=abs(st.x+(uv.y-0.45)*(focus.x-0.5)*1.52);
            float cone=(1.0-smoothstep(0.04,0.13,beam-(1.0-uv.y)*0.29))*opt.x;
            float rad=mix(0.045+0.83*abs(2.0*p-1.0),0.17,opt.x);
            float spot=1.0-smoothstep(rad,rad+0.124,length(st));
            vec4 c=mix(a,b,smoothstep(0.42,0.58,p));
            vec3 color=c.rgb*(1.0-w*0.86*(1.0-max(spot,cone*0.4)));
            return vec4(color+k*c.a*ink*(0.41*spot+0.26*cone),c.a);
            """,
        "lfSpectrum": """
            float u=mix(uv.x,r*1.34,opt.x);
            float shift=u+0.26*sin(theta+4.0*p)+opt.z*sin(q.y*opt.w*4.5);
            vec4 c=mix(a,b,smoothstep(0.34,0.66,p));
            vec3 color=0.5+0.5*cos(6.28*(shift*opt.w-2.0*p)+vec3(0.0,2.1,4.2));
            float sweep=exp(-abs(shift-1.72*p+0.3)*8.0);
            float flash=0.5+0.5*cos(34.0*t);
            vec3 light=mix(2.5*sweep+0.38,2.2*flash,opt.y)*color;
            """ + glow,
        "lfNeon": """
            float pat=mix(max(abs(uv.x-0.5),abs(uv.y-0.5))*2.0,2.0*r*unit/length(wh),opt.x);
            float position=pat-1.34*p+0.17;
            vec3 hot=mix(vec3(0.87,0.04,1.0),vec3(0.02,0.91,0.97),opt.x);
            vec4 c=mix(a,b,1.0-smoothstep(-0.16,0.16,position));
            float glow=exp(-abs(position)*14.0);
            float glow2=exp(-abs(position+0.21)*39.0);
            vec3 light=hot*glow*3.1+hot.brg*glow2*2.2+vec3(1.0)*pow(glow,8.0);
            """ + glow,
        "lfParticles": """
            float burst=step(2.5,opt.z);
            vec2 st=(q-vec2(0.04*sin(t*3.0),t*opt.y))*opt.x/(1.0+burst*(2.71*p-0.61));
            vec3 light=vec3(0.0);
            """ + (0..<2).map { i in
                """
                {
                    vec2 g=st*\(i == 0 ? "1.0" : "1.74")+vec2(0.23,0.37)*\(i == 0 ? "0.0" : "(1.0+t)");
                    vec2 id=floor(g);
                    float rnd1=fract(sin(dot(id,vec2(34.7,15.9)))*3297.7);
                    float rnd2=fract(sin(dot(id,vec2(21.3,85.7)))*2753.4);
                    vec2 offset=fract(g)-vec2(0.31+0.38*rnd1,0.31+0.38*rnd2);
                    vec2 d=abs(offset);
                    float dist=length(d);
                    float size=0.08+0.19*rnd2;
                    float flicker=0.5+0.5*cos(rnd1*11.0+17.0*t);
                    float disk=1.0-smoothstep(size*0.58,size,dist);
                    float halo=exp(-abs(dist-size*0.86)*55.0);
                    float star=exp(-min(d.x,d.y)*77.0-dist*8.0);
                    float hotspot=pow(max(0.0,1.0-dist/0.38),5.0);
                    float fac=mix(disk,star*1.76+hotspot,step(0.5,opt.z));
                    fac=mix(fac,0.67*halo+0.18*disk,step(1.5,opt.z));
                    fac=mix(fac,0.99*disk+0.87*hotspot,burst);
                    float mask=mix(1.0,exp(-4.8*abs(r-0.65*p)),burst);
                    float strength=mask*(0.4+0.84*flicker)*(0.6+0.7*rnd1)*opt.w;
                    vec3 color=mix(ink,vec3(1.0,0.88,0.64),0.35*rnd1);
                    light+=strength*color*fac;
                }
                """
            }.joined(separator:"\n") + """
            vec4 c=a;
            """ + glow,
        "lfWater": """
            float ripple=sin(136.0*q.y+3.0*sin(34.0*q.x-4.0*t)+2.3*cos(24.0*q.y-7.0*t));
            float glint=pow(0.5+0.5*ripple,12.0);
            float band=exp(-2.1*abs(q.x+0.24*ripple-1.3*p+0.65));
            vec3 light=band*glint*vec3(1.62,2.1,2.7);
            vec4 c=mix(a,b,smoothstep(0.22,0.78,p+0.16*ripple));
            """ + glow,
        "lfBolt": """
            float x=mix(uv.x,1.0-uv.y,opt.x);
            float y=mix(uv.y,uv.x,opt.x);
            float offset=k*(0.65*sin(y*21.0+frame*2.7)+0.21*cos(y*42.0+frame)+0.14*sin(y*126.0-frame));
            float d=abs(x-1.38*p+0.19+offset*opt.y);
            float echo=abs(x-1.38*p+0.19-offset*opt.y*0.51+sin(y*8.0)*0.04);
            vec4 c=mix(a,b,smoothstep(-0.03,0.03,1.38*p-0.19-x-offset*opt.y));
            float core=exp(-d*175.0);
            float halo=exp(-d*14.0)+max(0.0,opt.w-1.0)*exp(-echo*84.0)*0.37;
            vec3 light=ink*(1.6*halo+core)*opt.z+vec3(0.98)*core*3.7;
            """ + glow
        ]
    }
}
