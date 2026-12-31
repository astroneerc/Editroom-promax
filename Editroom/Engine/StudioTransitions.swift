// Editroom Studio. The inspector's animated examples and the movie use this same renderer.
import CoreImage
import Foundation

enum StudioTransitions {
    /// Renders just the two neighbouring pictures in the composition's pixel space.
    /// All animation is a pure function of source time, including the film grain
    /// and signal breakup. No random state, wall clock or frame-rate dependency.
    static func preview(_ kind: TransitionKind, from: CIImage, to: CIImage,
                        progress: Double, bounds b: CGRect) -> CIImage {
        guard !b.isEmpty, !b.isInfinite else { return from }
        let clear = CIImage(color: .clear).cropped(to: b)
        func fit(_ image: CIImage) -> CIImage {
            let clipped = image.cropped(to: b)
            return clipped.extent.contains(b) ? clipped : clipped.composited(over: clear).cropped(to: b)
        }
        let a = fit(from), z = fit(to)
        guard progress.isFinite, progress > 0 else { return a }
        guard progress < 1 else { return z }
        let entry = kind.details
        switch entry.engine {
        case "Atmosphere":
            let keys = ["snow","sakura","leak","gold","prism","glitch","waves","dust","bubble","confetti","hearts","trail"]
            let ease = progress*progress*(3-2*progress)
            let blend = a.applyingFilter("CIDissolveTransition",parameters:["inputTargetImage":z,"inputTime":ease]).cropped(to:b)
            return StudioPictureFX.render(keys[entry.index],blend,amount:4*ease*(1-ease),time:progress*1.4)
        case "Motion": return StudioMotionFX.render(entry.index, a, z, progress, b)
        case "Light": return StudioLightFX.render(entry.index, a, z, progress, b)
        case "Graphic": return StudioGraphicFX.render(entry.index, a, z, progress, b)
        case "Organic": return StudioOrganicFX.render(entry.index, a, z, progress, b)
        default: break
        }
        let t = progress
        let p = t * t * (3 - 2 * t)
        let w = b.width, h = b.height, unit = min(w, h)
        let wave = 4 * p * (1 - p)
        let fast = t < 0.5 ? 4 * t * t * t : 1 - 4 * pow(1 - t, 3)
        let crest = pow(wave, 2)
        func mix(_ f: CIImage, _ g: CIImage, _ u: Double) -> CIImage {
            if u <= 0 { return f }
            if u >= 1 { return g }
            return f.applyingFilter("CIDissolveTransition", parameters: [
                "inputTargetImage": g, "inputTime": u,
            ]).cropped(to: b)
        }
        func feather(_ x: Double) -> Double {
            let m = max(0, min(1, x))
            return m * m * (3 - 2 * m)
        }
        func blur(_ src: CIImage, _ radius: Double, angle: Double? = nil) -> CIImage {
            guard radius > 0.1 else { return src }
            if let angle {
                return src.clampedToExtent().applyingFilter("CIMotionBlur", parameters: [
                    kCIInputRadiusKey: radius, kCIInputAngleKey: angle,
                ]).cropped(to: b)
            }
            return src.clampedToExtent().applyingFilter("CIGaussianBlur",
                parameters: [kCIInputRadiusKey: radius]).cropped(to: b)
        }
        func motion(_ source: CIImage, scale: Double = 1, angle: Double = 0,
                    x: Double = 0, y: Double = 0) -> CIImage {
            // Compensate rotation exactly so no uncovered corners are visible.
            let size = scale * (abs(cos(angle)) + abs(sin(angle)) * max(w / h, h / w))
            let tf = CGAffineTransform(translationX: b.midX + x * w, y: b.midY + y * h)
                .rotated(by: angle).scaledBy(x: size, y: size).translatedBy(x: -b.midX, y: -b.midY)
            return source.clampedToExtent().transformed(by: tf).cropped(to: b)
        }
        func push(_ x: Double, _ y: Double, time: Double) -> CIImage {
            let dx = x * w, dy = y * h
            let tx = round(dx * time), ty = round(dy * time)
            let q = a.transformed(by: CGAffineTransform(translationX: tx, y: ty))
            let r = z.transformed(by: CGAffineTransform(translationX: tx - dx, y: ty - dy))
            return r.composited(over: q).cropped(to: b)
        }
        let blend = feather((t - 0.31) / 0.38)
        let center = CIVector(x: b.midX, y: b.midY)
        switch kind {
        case .dissolve:
            return mix(a, z, t)
        case .dipToBlack:
            let black = CIImage(color: .black).cropped(to: b)
            return t < 0.5 ? mix(a, black, 2 * t) : mix(black, z, 2 * t - 1)
        case .wipe:
            return z.cropped(to: CGRect(x: b.minX, y: b.minY, width: w * p, height: h)).composited(over: a).cropped(to: b)
        case .smoothDissolve: return mix(a, z, p)
        case .slideLeft: return push(-1, 0, time: p)
        case .slideRight: return push(1, 0, time: p)
        case .slideUp: return push(0, 1, time: p)
        case .slideDown: return push(0, -1, time: p)
        case .coverLeft, .pullRight:
            // Don't double the opacity of semitransparent foreground clips on overlap.
            let cover = kind == .coverLeft
            let edge = round((cover ? 1 - p : p) * w)
            if edge <= 0 { return cover ? z : a }
            if edge >= w { return cover ? a : z }
            let base = (cover ? a : z).cropped(to: CGRect(x: b.minX, y: b.minY, width: edge, height: h))
            let card = (cover ? z : a).transformed(by: CGAffineTransform(translationX: edge, y: 0))
            return card.composited(over: base).cropped(to: b)
        case .whipPan, .whipTilt:
            let pan = kind == .whipPan
            let distance = pan ? w : h
            return blur(push(pan ? -1 : 0, pan ? 0 : 1, time: fast), 0.076 * distance * crest,
                        angle: pan ? 0 : Double.pi / 2)
        case .zoomIn, .zoomOut:
            let f = kind == .zoomIn ? motion(a, scale: 1 + 1.6 * fast) : a
            let g = kind == .zoomOut ? motion(z, scale: 2.6 - 1.6 * fast) : z
            let mid = mix(f, g, blend)
            return mid.clampedToExtent().applyingFilter("CIZoomBlur", parameters: [
                kCIInputCenterKey: center, kCIInputAmountKey: unit * 0.035 * crest
            ]).cropped(to: b)
        case .spin, .spinBack:
            let turn = (kind == .spin ? -1.0 : 1.0) * Double.pi * 0.49
            return blur(mix(motion(a, angle: turn * fast), motion(z, angle: turn * (fast - 1)), blend), unit * 0.004 * crest)
        case .defocus:
            return blur(mix(a, z, blend), 0.045 * unit * crest)
        case .bokeh:
            // The expensive radius is applied to a reduced plate, rescaled for the viewer/export.
            let mid = mix(a, z, blend)
            let scale = min(1, 540 / unit)
            let small = mid.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            let soft = small.clampedToExtent().applyingFilter("CIBokehBlur", parameters: [
                "inputRadius": 0.037 * unit * scale, "inputRingAmount": 0.55,
                "inputRingSize": 0.28, "inputSoftness": 0.35,
            ]).transformed(by: CGAffineTransform(scaleX: 1 / scale, y: 1 / scale)).cropped(to: b)
            return mix(mid, soft, wave)
        case .streakBlur:
            return blur(mix(a, z, p), 0.087 * w * crest, angle: 0)
        case .radialBlur:
            return mix(a, z, blend).clampedToExtent().applyingFilter("CIZoomBlur", parameters: [
                kCIInputCenterKey: CIVector(x: b.minX + w * 0.36, y: b.minY + h * 0.57),
                kCIInputAmountKey: unit * 0.19 * wave,
            ]).cropped(to: b)
        case .pixelate:
            let mid = mix(a, z, blend)
            let side = 0.071 * unit * crest
            if side < 1 { return mid }
            return mid.clampedToExtent().applyingFilter("CIPixellate", parameters: [
                kCIInputCenterKey: center, kCIInputScaleKey: round(side)
            ]).cropped(to: b)
        case .bloom:
            let mid = mix(a, z, blend)
            let bright = mid.applyingFilter("CIColorControls", parameters: [kCIInputBrightnessKey: wave * 0.32])
                .unpremultiplyingAlpha().settingAlphaOne(in: b)
            return bright.clampedToExtent().applyingFilter("CIBloom", parameters: [
                kCIInputRadiusKey: unit * 0.05, kCIInputIntensityKey: 1.05 * crest,
            ]).cropped(to: b).applyingFilter("CISourceInCompositing", parameters: [kCIInputBackgroundImageKey: mid])
        case .tiltShift:
            let mid = mix(a, z, blend)
            return shader(kind, mid, blur(mid, 0.047 * unit), b, t) ?? mid
        case .filmRoll:
            let roll = blur(push(0, 1, time: fast), 0.034 * h * wave, angle: .pi / 2)
            return shader(kind, roll, roll, b, t) ?? roll
        default:
            return shader(kind, a, z, b, t) ?? mix(a, z, p)
        }
    }

    // Narrow spatial kernels for the effects that aren't Core Image stock filters.
    // Compile one library on demand. Its immutable functions are shared by preview panes
    // and concurrent movie renders; mutable per-frame values are arguments only.
    private static let programs: [String: CIKernel] = {
        let groups = TransitionKind.allCases.filter { $0.details.engine == "Base" }.compactMap { kind -> String? in
            let body = fragment(kind)
            guard !body.isEmpty else { return nil }
            let geometry = body.contains("samplerTransform")
            let signature = geometry ? "sampler a, sampler b" : "__sample a, __sample b"
            return """
            kernel vec4 Studio_\(kind.rawValue)(\(signature), vec4 viewport, float t) {
                vec2 s = viewport.zw;
                vec2 uv = (destCoord() - viewport.xy) / s;
                vec2 q = (uv - 0.5) * s / min(s.x, s.y);
                float p = t * t * (3.0 - 2.0 * t);
                float k = 4.0 * p * (1.0 - p);
                float aa = max(0.001, 1.0 / min(s.x, s.y));
                \(body)
            }
            """
        }
        let kernels = CIKernel.makeKernels(source: groups.joined(separator: "\n")) ?? []
        return Dictionary(uniqueKeysWithValues: kernels.map { ($0.name, $0) })
    }()

    private static func shader(_ kind: TransitionKind, _ a: CIImage, _ b: CIImage, _ box: CGRect, _ t: Double) -> CIImage? {
        guard let kernel = programs["Studio_" + kind.rawValue] else { return nil }
        let args: [Any] = [a, b, CIVector(cgRect: box), t]
        if let color = kernel as? CIColorKernel {
            return color.apply(extent: box, arguments: args)
        }
        return kernel.apply(extent: box, roiCallback: { _, _ in box }, arguments: args)
    }

    private static func fragment(_ kind: TransitionKind) -> String {
        switch kind {
        case .dipToWhite:
            return """
            vec4 c = mix(a,b,smoothstep(0.42,0.58,p));
            return vec4(mix(c.rgb,vec3(c.a),1.0-abs(2.0*t-1.0)),c.a);
            """
        case .diagonalSlide:
            return """
            vec2 start = uv+vec2(p,-0.39*p);
            vec2 stop = uv+vec2(p-1.0,0.39*(1.0-p));
            vec2 x0=clamp(vec2(start.x,abs(start.y))*s,vec2(0.5),s-0.5);
            vec2 x1=clamp(vec2(stop.x,1.0-abs(1.0-stop.y))*s,vec2(0.5),s-0.5);
            vec4 f = sample(a,samplerTransform(a,viewport.xy+x0));
            vec4 g = sample(b,samplerTransform(b,viewport.xy+x1));
            return mix(f,g,smoothstep(1.0-aa,1.0+aa,start.x));
            """
        case .barrel, .ripple:
            let amount = kind == .barrel ? "(-0.80*k*exp(-2.5*r*r))" : "(k*0.074*sin(36.0*r-17.0*t)*exp(-3.0*abs(r-t)))"
            return """
            float r = length(q);
            vec2 pos = uv+(uv-0.5)*\(amount);
            pos = clamp(pos,vec2(0.5)/s,vec2(1.0)-vec2(0.5)/s);
            vec4 f = sample(a,samplerTransform(a,viewport.xy+pos*s));
            vec4 g = sample(b,samplerTransform(b,viewport.xy+pos*s));
            return mix(f,g,smoothstep(0.33,0.67,t));
            """
        case .iris, .irisClose:
            let radius = kind == .iris ? "r" : "(1.0-r)"
            return """
            float r = length(q)*min(s.x,s.y)*2.0/length(s);
            float edge = \(radius);
            return mix(a,b,smoothstep(edge-aa,edge+aa,p));
            """
        case .diamond:
            return "float u=abs(uv.x-0.5)+abs(uv.y-0.5); return mix(a,b,smoothstep(u-aa,u+aa,p));"
        case .split:
            return "float u=2.0*abs(uv.x-0.5); return mix(a,b,smoothstep(u-aa,u+aa,p));"
        case .letterbox:
            return "float u=2.0*abs(uv.y-0.5); return mix(a,b,smoothstep(u-aa,u+aa,p));"
        case .diagonal:
            return "float u=0.72*uv.x+0.28*uv.y; return mix(a,b,smoothstep(u-0.012,u+0.012,1.024*p-0.012));"
        case .clock:
            return """
            float sweep=fract(atan(q.x+0.0000001,q.y)*0.1591549431+1.0);
            return mix(a,b,smoothstep(-aa,aa,(p-sweep)*max(length(q),0.08)*6.2831853));
            """
        case .flash:
            return """
            vec4 c=mix(a,b,smoothstep(0.46,0.54,t));
            float pulse=exp(-85.0*(t-0.5)*(t-0.5));
            return vec4(mix(c.rgb,vec3(c.a),pulse),c.a);
            """
        case .warmLeak, .blueLeak:
            let warm = kind == .warmLeak
            return """
            float d=\(warm ? "uv.x+0.17*uv.y" : "1.0-uv.x+0.17*uv.y")-1.75*p+0.29;
            vec4 c=mix(a,b,smoothstep(-0.24,0.24,-d));
            vec3 light=\(warm ? "vec3(1.0,0.31,0.055)" : "vec3(0.11,0.48,1.0)");
            vec3 halo=light*exp(-7.0*d*d)+vec3(0.85)*exp(-83.0*d*d);
            return vec4(c.rgb+max(vec3(0.0),vec3(c.a)-c.rgb)*(1.0-exp(-1.7*k*halo)),c.a);
            """
        case .streak:
            return """
            float edge = uv.y - (1.15*p - 0.075);
            vec4 c=mix(a,b,1.0-smoothstep(-0.04,0.04,edge));
            float light=k*(0.62*exp(-abs(edge)*20.0)+0.83*exp(-abs(edge)*200.0));
            return vec4(mix(c.rgb,vec3(0.79,0.90,1.0)*c.a,min(light,1.0)),c.a);
            """
        case .prism, .glitch:
            let motion = kind == .prism ? """
            float j=0.0;
            float d=k*0.018*(1.0+0.5*sin(uv.y*4.0+6.0*t));
            """ : """
            float j=k*(fract(sin(dot(vec2(floor(uv.y*33.0),floor(t*15.0)),vec2(12.81,45.13)))*813.18)-0.5);
            float d=k*0.008;
            """
            return """
            \(motion)
            float c=smoothstep(0.38,0.62,t+0.23*j);
            vec2 st=vec2(uv.x+0.18*j,uv.y);
            vec2 x0=viewport.xy+clamp(vec2(fract(st.x-d),st.y)*s,vec2(0.5),s-0.5);
            vec2 x1=viewport.xy+clamp(vec2(fract(st.x),st.y)*s,vec2(0.5),s-0.5);
            vec2 x2=viewport.xy+clamp(vec2(fract(st.x+d),st.y)*s,vec2(0.5),s-0.5);
            vec4 red=mix(sample(a,samplerTransform(a,x0)),sample(b,samplerTransform(b,x0)),c);
            vec4 green=mix(sample(a,samplerTransform(a,x1)),sample(b,samplerTransform(b,x1)),c);
            vec4 blue=mix(sample(a,samplerTransform(a,x2)),sample(b,samplerTransform(b,x2)),c);
            return vec4(min(vec3(green.a),vec3(red.r,green.g,blue.b)),green.a);
            """
        case .tiltShift:
            return """
            float edge=abs(uv.y+0.21*uv.x-(1.75*p-0.27));
            return mix(a,b,k*smoothstep(0.025,0.17,edge));
            """
        case .blinds:
            return "float u=fract(uv.x*12.0); return mix(a,b,smoothstep(-aa,aa,p-u));"
        case .checker:
            return """
            vec2 cell=uv*vec2(12.0,8.0);
            float offset=mod(floor(cell.x)+floor(cell.y),2.0);
            float edge=max(abs(fract(cell.x)-0.5),abs(fract(cell.y)-0.5))+offset*0.5;
            return mix(a,b,smoothstep(-0.010,0.010,p-edge));
            """
        case .mosaic:
            return """
            vec2 cell=floor(uv*vec2(25.0,16.0));
            float u=fract(sin(dot(cell,vec2(12.81,45.13)))*813.18);
            return mix(a,b,smoothstep(-0.09,0.09,p*1.18-0.09-u));
            """
        case .stair:
            return "float u=uv.x*0.60+floor(uv.y*8.0)*0.40/7.0; return mix(a,b,smoothstep(-aa,aa,p-u));"
        case .scan:
            return """
            float u=uv.x*0.75+fract(uv.y*72.0)*0.25;
            vec4 c=mix(a,b,smoothstep(-aa,aa,p-u));
            return vec4(c.rgb*(1.0-k*0.18*sin(uv.y*452.39)),c.a);
            """
        case .burn:
            return """
            vec2 st=uv*vec2(7.0,4.0);
            float r=(length(uv-vec2(0.22,0.42))+0.044*sin(3.0*st.y+sin(st.x*4.2))+0.019*sin(st.x*4.0-st.y*7.0));
            float d=r-(1.47*p-0.19);
            vec4 c=mix(a,b,1.0-smoothstep(-0.018,0.018,d));
            vec3 light=vec3(1.0,0.25,0.054)*exp(-abs(d)*13.0)+vec3(1.0,0.85,0.61)*exp(-abs(d)*100.0);
            return vec4(c.rgb+max(vec3(0.0),vec3(c.a)-c.rgb)*(1.0-exp(-3.0*k*light)),c.a);
            """
        case .filmRoll:
            return """
            float roll=t<0.5?4.0*t*t*t:1.0-4.0*(1.0-t)*(1.0-t)*(1.0-t);
            float seam=abs(uv.y-roll);
            float stripe=1.0-smoothstep(0.005,0.008,seam);
            return vec4(mix(a.rgb,vec3(0.035,0.020,0.010)*a.a,stripe*k),a.a);
            """
        case .leader:
            return """
            float stepFrame=floor(t*19.0);
            vec2 st=floor(uv*vec2(820.0,510.0));
            float grain=fract(sin(dot(st+stepFrame,vec2(12.81,45.13)))*813.18)-0.5;
            vec4 c=mix(a,b,smoothstep(0.35,0.65,t));
            float l=dot(c.rgb,vec3(0.29,0.60,0.11));
            float scratch=1.0-smoothstep(0.0,max(aa,0.002),abs(uv.x-0.23-0.012*sin(stepFrame)));
            vec3 col=(l*vec3(1.08,0.98,0.81)+c.a*(0.12*grain+0.18*scratch+0.068*sin(stepFrame*1.7)));
            return vec4(mix(c.rgb,max(vec3(0.0),col),k),c.a);
            """
        case .brightLuma, .darkLuma:
            let rank = kind == .brightLuma ? "1.0-l" : "l"
            return """
            float l=clamp(dot(a.rgb,vec3(0.2126,0.7152,0.0722)),0.0,1.0);
            float threshold=\(rank);
            return mix(a,b,smoothstep(-0.095,0.095,p*1.19-0.095-threshold));
            """
        default:
            return ""
        }
    }
}
