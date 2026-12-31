import Foundation
import CoreImage

/// Ordered, clip-local passes. Store stable names rather than an enum so an
/// unrecognised pass can survive a round trip without disabling the whole clip.
struct StudioPass: Codable, Hashable {
    var key: String
    var amount = 80.0
    var speed = 1.0
    var on = true
    var start = 0.0          // fraction of the visible clip
    var end = 1.0
    var fromAmount: Double?  // optional linear strength keyframe at the start
    var entry: StudioPictureFX.Item? { StudioPictureFX.index[key] }
    func value(_ position: Double) -> Double {
        let u = min(1, max(0, (position - start) / max(0.000001, end - start)))
        return ((fromAmount ?? amount) * (1-u) + amount * u) / 100
    }
}

enum StudioPictureFX {
    struct Item {
        let key: String
        let category: String
        let title: String
        let moving: Bool
    }

    private static let groups = [
        ("基础", "soft:高斯模糊 pixels:马赛克 sharpen:细节锐化 edge:智能轮廓 vignette:暗角 shift:移轴虚化 radial:径向模糊 spinblur:旋焦横拖 focus:中心聚焦"),
        ("动感", "shake:轻微抖动! quake:震动! beat:重击卡点! pulse:心跳! swing:摇晃运镜! push:渐进推镜! ghost:灵魂出窍! triple:三段放大! flash:闪白! dash:动感射线!"),
        ("光效", "bloom:梦幻辉光 haze:柔光 diffusion:奶油柔焦 leak:梦幻漏光! flare:烟花光晕! beam:舞台灯光束! rainbow:彩虹光影! prism:镭射彩光! scan:柔光扫描! sunset:日落灯!"),
        ("自然", "snow:白雪纷飞! blizzard:大雪纷飞! frost:雪花细闪! rain:下雨! sakura:樱花飘落! fireflies:夏夜萤火虫! ember:星火! fog:雾气蒸腾! ripple:水波纹! pool:波光水面!"),
        ("氛围", "gold:金粉光斑! sparkle:繁星点点! trail:流星雨! pinkstar:粉烁星芒! bubble:夏日泡泡! hearts:粉心漫舞! confetti:节日彩带! halo:光斑飘落! fountain:烟花喷泉! burst:星火炸开!"),
        ("复古", "cinema:电影氛围 film:胶片老电影! dust:颗粒噪点! scratch:放映机! sepia:怀旧泛黄 vhs:模拟录像! crt:复古电视! dv:复古取景! noir:默片银幕!"),
        ("故障", "split:色差 rgb:彩色拖影! glitch:脉冲故障! sync:信号干扰! rows:错行切片! bars:彩色光栅! neon:边缘荧光 invert:负片 redneg:橘色负片"),
        ("扭曲", "bulge:鱼眼 lens:细节放大 twirl:旋转透镜! liquify:水波湍流! glass:长虹玻璃 waves:波纹色差! tunnel:时空隧道! stretch:像素拉伸!"),
        ("分屏", "leftmirror:左右镜像 mirror:水面倒影 rows2:上下两屏 cols2:左右两屏 rows3:三联画 grid:四宫格 nine:九宫格 kaleido:万花筒!"),
        ("边框", "scope:电影宽银幕 finder:取景器! strip:胶片框! polaroid:白边相纸 round:圆角边框 contact:暗房底片 gridline:构图网格"),
        ("漫画", "comic:彩色漫画 poster:色阶海报 dots:印刷网点 pencil:铅笔素描 ink:黑白线稿 blue:蓝晒图 pop:双色丝印 speedlines:黑线冲击!")
    ]
    static let all: [Item] = groups.flatMap { group, line in
        line.split(separator:" ").map {
            let pair = $0.split(separator:":")
            let moves = pair[1].hasSuffix("!")
            return Item(key: String(pair[0]), category: group,
                        title: String(pair[1].dropLast(moves ? 1 : 0)), moving: moves)
        }
    }
    static let index = Dictionary(uniqueKeysWithValues: all.map { ($0.key, $0) })

    static func stack(_ passes: [StudioPass], _ input: CIImage, seconds: Double, duration: Double) -> CIImage {
        let progress = min(1, max(0, seconds / max(0.000001,duration)))
        var image = input
        for pass in passes where pass.on && progress >= pass.start && progress <= pass.end {
            let elapsed = max(0, seconds - pass.start * duration)
            image = render(pass.key, image, amount: pass.value(progress), time: elapsed * min(6,max(0.05,pass.speed)))
        }
        return image
    }

    /// All dimensions are based on the fitted image. Masks and user transforms
    /// are applied afterwards so a light leak can't escape onto a lower track.
    static func render(_ key: String, _ image: CIImage, amount level: Double, time t: Double) -> CIImage {
        let box = image.extent
        let a = max(0, min(1, level))
        guard a > 0, box.width >= 1, box.height >= 1, !box.isInfinite, !box.isNull else { return image }
        let unit = min(box.width, box.height)
        let center = CIVector(x:box.midX,y:box.midY)
        func filter(_ name: String, _ params: [String: Any] = [:]) -> CIImage {
            image.clampedToExtent().applyingFilter(name,parameters:params).cropped(to:box)
        }
        func blend(_ target: CIImage, _ f: Double) -> CIImage {
            image.applyingFilter("CIDissolveTransition",parameters:["inputTargetImage":target,"inputTime":f]).cropped(to:box)
        }
        func move(_ scale: Double, _ dx: Double = 0, _ dy: Double = 0, _ angle: Double = 0) -> CIImage {
            let mat = CGAffineTransform(translationX:box.midX + dx * unit,y:box.midY + dy * unit)
                .rotated(by:angle).scaledBy(x:scale,y:scale).translatedBy(x:-box.midX,y:-box.midY)
            return image.clampedToExtent().transformed(by:mat).cropped(to:box)
        }
        let phase = t.truncatingRemainder(dividingBy:1.0)
        switch key {
        case "soft": return filter("CIGaussianBlur",["inputRadius": unit * 0.038 * a])
        case "pixels": return filter("CIPixellate",["inputCenter":center,"inputScale":max(1,unit * 0.056 * a)])
        case "sharpen": return filter("CIUnsharpMask",["inputRadius":unit*0.003,"inputIntensity":2.2*a])
        case "edge": return blend(filter("CIEdges",["inputIntensity":3.0]),a)
        case "vignette": return filter("CIVignetteEffect",["inputCenter":center,"inputRadius":unit*0.48,"inputIntensity":a*1.6,"inputFalloff":0.6])
        case "radial": return filter("CIZoomBlur",["inputCenter":center,"inputAmount":unit*0.055*a])
        case "spinblur": return filter("CIMotionBlur",["inputAngle":0.25,"inputRadius":unit*0.046*a])
        case "shift","focus","haze","diffusion":
            let soft = filter("CIGaussianBlur",["inputRadius":unit*(key == "diffusion" ? 0.012 : 0.028)])
            if key == "haze" {
                return blend(soft.applyingFilter("CIScreenBlendMode",parameters:[kCIInputBackgroundImageKey:image]),a*0.72)
            }
            if key == "diffusion" {
                let high = soft.applyingFilter("CIColorControls",parameters:["inputBrightness":0.075,"inputContrast":0.84,"inputSaturation":1.12])
                return blend(high,a*0.46)
            }
            guard let kernel = focusKernel else { return image }
            return kernel.apply(extent:box,arguments:[image,soft,CIVector(cgRect:box),a,key == "shift" ? 0.0 : 1.0]) ?? image
        case "bloom": return filter("CIBloom",["inputRadius":unit*0.036,"inputIntensity":a*1.22])
        case "shake","quake":
            let k = a * (key == "quake" ? 0.026 : 0.007)
            return move(1+5*k,k*(sin(43*t)+sin(85*t)),k*(sin(32*t)+cos(73*t)))
        case "beat":
            let pulse = exp(-phase*7.5)
            return move(1+a*0.31*pulse,0,a*0.016*pulse*sin(74*t))
        case "pulse":
            let x = exp(-pow((phase-0.20)*19,2)) + 0.56*exp(-pow((phase-0.40)*14,2))
            return move(1+0.16*a*x)
        case "swing":
            let angle = sin(t*3.8)*0.085*a
            return move(1+abs(angle)*max(box.width,box.height)/unit,0,0,angle)
        case "push": return move(1+a*0.22*(1-cos(1.9*t)))
        case "ghost": return blend(move(1+phase*0.83,0,phase*0.08),0.62*a*(1-phase))
        case "triple": return move(1+a*0.15*floor(3*phase))
        case "flash": return blend(CIImage(color:.white).cropped(to:box).applyingFilter("CISourceInCompositing",parameters:[kCIInputBackgroundImageKey:image]),a*exp(-phase*6))
        case "sepia": return filter("CISepiaTone",["inputIntensity":a])
        case "neon": return blend(filter("CIEdges",["inputIntensity":4.8]).applyingFilter("CIBloom",parameters:["inputRadius":unit*0.011,"inputIntensity":1.5]).cropped(to:box),a)
        case "bulge","lens": return filter("CIBumpDistortion",["inputCenter":center,"inputRadius":unit*(key == "lens" ? 0.22 : 0.73),"inputScale":a*0.85])
        case "twirl": return filter("CITwirlDistortion",["inputCenter":center,"inputRadius":unit*0.62,"inputAngle":a*3.2*sin(t*2)])
        case "comic": return blend(filter("CIComicEffect"),a)
        case "poster": return blend(filter("CIColorPosterize",["inputLevels":4.0]),a)
        case "dots": return blend(filter("CIDotScreen",["inputCenter":center,"inputWidth":max(3,unit/90),"inputAngle":0.35,"inputSharpness":0.85]),a)
        case "pencil": return blend(filter("CILineOverlay",["inputEdgeIntensity":1.8,"inputThreshold":0.08]),a)
        case "ink": return blend(filter("CILineOverlay",["inputEdgeIntensity":3.0,"inputThreshold":0.18,"inputContrast":85.0]),a)
        default:
            guard let kernel = program(key) else { return image }
            let args: [Any] = [image, CIVector(cgRect:box), a, t]
            if let color = kernel as? CIColorKernel {
                return color.apply(extent:box,arguments:args) ?? image
            }
            return kernel.apply(extent:box,roiCallback:{ _,_ in box },arguments:args) ?? image
        }
    }

    private static let focusKernel = CIColorKernel(source:"""
    kernel vec4 erFocus(__sample c, __sample b, vec4 box, float k, float radial) {
        vec2 uv = (destCoord()-box.xy)/box.zw - 0.5;
        float d = mix(abs(uv.y)*1.25, length(uv), radial);
        return mix(c,b,smoothstep(0.12,0.45,d)*k);
    }
    """)

    private static let lock=NSLock()
    nonisolated(unsafe) private static var programs: [String:CIKernel]=[:]
    private static func program(_ key:String) -> CIKernel? {
        lock.lock()
        defer { lock.unlock() }
        if let kernel=programs[key] { return kernel }
        guard let body=fragment(key) else { return nil }
            let geometry = body.contains("samplerTransform")
            let signature = geometry ? "sampler src" : "__sample c"
            let initial = geometry ? "vec4 c = sample(src, samplerTransform(src,destCoord()));" : ""
            let source = """
            kernel vec4 er_\(key)(\(signature), vec4 box, float k, float t) {
                vec2 s=box.zw;
                float w=min(s.x,s.y);
                vec2 uv=(destCoord()-box.xy)/s;
                vec2 q=(uv-0.5)*s/w;
                float r=length(q);
                float aa=1.0/w;
                \(initial)
                float l=dot(c.rgb,vec3(0.2126,0.7152,0.0722));
                vec3 rgb=c.rgb;
                \(body)
                return vec4(mix(c.rgb,rgb,k),c.a);
            }
            """
        let kernel=CIKernel.makeKernels(source:source)?.first
        programs[key]=kernel
        return kernel
    }
    static func validateKernels() -> [String] {
        all.compactMap { fragment($0.key) != nil && program($0.key) == nil ? $0.key : nil } + (focusKernel == nil ? ["focus"] : [])
    }

    private static func fragment(_ key: String) -> String? {
        let noise = "fract(sin(dot(floor(q*w),vec2(12.9898,78.233))+floor(t*24.0))*43758.54)"
        let shade = "1.0-0.58*smoothstep(0.30,0.79,length(uv-0.5))"
        switch key {
        case "cinema": return "rgb=(c.rgb*vec3(1.06,1.015,0.91)+vec3(-0.026,0.012,0.037)*c.a)*(\(shade));"
        case "dust": return "rgb+=vec3((\(noise)-0.5)*0.38*c.a);"
        case "film","scratch","noir":
            let tint = key == "film" ? "mix(c.rgb,vec3(1.13,0.94,0.72)*l,0.72)" : (key == "noir" ? "vec3(l)" : "c.rgb")
            return """
            float frame=floor(t*19.0);
            float x=uv.x+0.002*sin(q.y*10.0+frame);
            float a=abs(fract(x*4.0+floor(frame*0.1)*0.812)-0.5);
            float line=(1.0-smoothstep(0.0,max(0.006,3.0*aa),a))*step(0.1,sin(frame*2.1));
            rgb=\(tint)*(\(shade))*(0.96+0.065*sin(7.2*frame));
            rgb+=(0.24*(\(noise)-0.5)+0.46*line+0.026)*c.a;
            """
        case "crt","vhs","bars","dv":
            let tint = key == "crt" ? "mix(c.rgb,vec3(0.32,1.16,0.69)*l,0.52)" : "c.rgb"
            let lines = key == "dv" ? "0.955+0.045*cos(uv.y*w*1.8)" : "0.81+0.19*cos(uv.y*min(1200.0,w*2.2))"
            let extra = key == "bars" ? "rgb*=0.90+0.36*cos(uv.x*w*1.8+vec3(0.0,2.094,4.189)+t);" :
                (key == "vhs" ? "rgb+=(0.5+sin(uv.y*198.0))*0.28*exp(-65.0*abs(uv.y-fract(t*0.47)))*c.a;" :
                (key == "dv" ? "rgb=mix(rgb,vec3(1.0,0.1,0.03)*c.a,(1.0-smoothstep(0.011,0.016,length((uv-vec2(0.09,0.87))*s/w)))*step(0.0,sin(t*5.0)));" : ""))
            return """
            rgb=\(tint)*(\(lines))*(\(shade))+(0.12*(\(noise)-0.5))*c.a;
            \(extra)
            """
        case "invert": return "rgb=vec3(c.a)-c.rgb;"
        case "redneg": return "rgb=(vec3(c.a)-c.rgb)*vec3(1.3,0.42,0.12)+vec3(0.16,0.02,0.0)*c.a;"
        case "pop": return "rgb=mix(vec3(0.22,0.025,0.31),vec3(1.0,0.59,0.24),smoothstep(0.37,0.45,l))*c.a;"
        case "blue": return "rgb=mix(vec3(0.01,0.05,0.24),vec3(0.95,0.96,0.89),smoothstep(0.08,0.92,l))*c.a;"
        case "leak","flare","sunset","scan","rainbow","prism","beam","fog":
            let layer: String
            switch key {
            case "leak": layer="light=vec3(1.0,0.24,0.04)*exp(-4.7*abs(uv.x-0.16-0.17*sin(t*1.9+uv.y)))+vec3(0.48,0.16,0.5)*pow(uv.x,5.0);"
            case "flare": layer="light=vec3(1.0,0.67,0.3)*(0.02/(d*d+0.018)+0.4*exp(-120.0*abs(d-0.26))+0.48*exp(-70.0*abs(v.y)));"
            case "sunset": layer="light=vec3(1.0,0.29,0.045)*(1.0-smoothstep(0.18,0.46,d))*0.82;"
            case "scan": layer="light=vec3(0.71,0.87,1.0)*exp(-15.0*abs(q.x+q.y*0.27-2.8*fract(t*0.42)+1.4));"
            case "rainbow": layer="light=(0.52+0.48*cos(d*36.0+vec3(0.0,2.1,4.2)))*exp(-14.0*abs(d-0.36));"
            case "prism": layer="light=(0.56+0.45*cos(22.0*(q.y+q.x*0.43)+t+vec3(0.0,2.1,4.2)))*0.64*(0.4+0.6*abs(sin(q.x*8.0+t)));"
            case "beam": layer="float x=(q.x+0.21*sin(t*1.8))/(1.12-uv.y);light=vec3(0.97,0.71,0.38)*pow(0.5+0.5*cos(x*16.0+t),9.0)*uv.y;"
            default: layer="light=vec3(0.8,0.9,1.0)*(0.38+0.11*sin(q.x*9.0+t+sin(q.y*10.0-t)))*(1.0-smoothstep(0.0,0.9,uv.y));"
            }
            return """
            vec2 v=q-vec2(0.23*cos(t),0.21+0.06*sin(t*2.1));
            float d=length(v);
            vec3 light=vec3(0.0);
            \(layer)
            rgb+=(c.a-c.rgb)*light;
            """
        case "dash","speedlines":
            let color = key == "dash" ? "vec3(c.a)" : "vec3(0.0)"
            return """
            float angle=atan(q.y,q.x+0.00001);
            float x=sin(floor(angle*42.0)*979.1);
            float edge=smoothstep(0.20,0.58,r+0.13*sin(t*6.0+x*3.0));
            rgb=mix(rgb,\(color),edge*pow(abs(x),8.0));
            """
        case "pool":
            return """
            float wave=sin(q.y*42.0+t*2.3+cos(q.x*22.0-t))+sin(q.x*38.0+t+cos(q.y*18.0+t));
            rgb+=vec3(0.31,0.61,0.82)*pow(1.0-abs(wave)*0.5,8.0)*c.a;
            """
        case "snow","blizzard","frost","rain","sakura","fireflies","ember","gold","sparkle","trail","pinkstar","bubble","hearts","confetti","halo","fountain","burst":
            return particles(key)
        case "scope","finder","strip","polaroid","round","contact","gridline":
            return border(key)
        case "split","rgb","glitch","sync","rows","liquify","glass","ripple","waves","tunnel","stretch","leftmirror","mirror","rows2","cols2","rows3","grid","nine","kaleido":
            return distort(key)
        default: return nil
        }
    }

    /// Two parallax layers, with repeatable seeds per cell. The same media
    /// time produces the same flakes in a thumbnail, while scrubbing and on export.
    private static func particles(_ key: String) -> String {
        var drift="vec2(0.035*sin(t*1.7+h*3.0),0.21*t)"
        var color="vec3(1.0)"
        var shape="1.0-smoothstep(0.012,0.056+0.035*j,d)"
        var density=10.0
        switch key {
        case "blizzard": density=19; drift="vec2(0.31*t,0.66*t)"
        case "frost","pinkstar","sparkle":
            density=key == "frost" ? 9 : 6
            if key == "sparkle" { drift="vec2(0.0)" }
            if key == "pinkstar" { color="vec3(1.0,0.46,0.72)" }
            shape="(1.0-smoothstep(0.0,0.23,d))*(1.0-smoothstep(0.0,0.052,min(abs(f.x),abs(f.y))))*(0.5+0.5*sin(5.0*t+j*48.0))"
        case "rain","trail":
            density=key == "rain" ? 16 : 4
            drift=key == "rain" ? "vec2(0.13*t,1.31*t)" : "vec2(0.58*t,0.58*t)"
            let coeff=key == "rain" ? "0.1" : "1.0"
            shape="(1.0-smoothstep(0.008,0.028,abs(f.x-f.y*\(coeff))))*(1.0-smoothstep(0.0,0.32,d))"
            color=key == "rain" ? "vec3(0.37,0.54,0.72)" : "vec3(0.94,0.72,0.38)"
        case "gold","fireflies","ember","halo":
            density=key == "halo" ? 3 : 8
            if key != "halo" { drift="vec2(0.063*sin(1.7*t+h*3.5),-t*\(key == "ember" ? "0.42" : "0.11"))" }
            color=["gold":"vec3(1.0,0.68,0.17)","ember":"vec3(1.0,0.21,0.028)","fireflies":"vec3(0.79,1.0,0.25)"][key] ?? "vec3(1.0,0.75,0.58)"
            shape=key == "halo" ? "0.55*(1.0-smoothstep(0.11,0.22,d))" : "(exp(-d*17.0)+0.36*exp(-d*5.0))*(0.72+0.28*sin(t*3.0+j*18.0))"
        case "confetti","sakura":
            color=key == "sakura" ? "vec3(1.0,0.50+j*0.26,0.78)" : "0.55+0.45*cos(j*18.0+vec3(0.0,2.1,4.2))"
            density=6
            shape=key == "confetti" ? "(1.0-smoothstep(0.052,0.066,abs(f.x+0.4*f.y*sin(t*4.0+j*12.0))))*(1.0-smoothstep(0.08,0.1,abs(f.y)))" :
                "1.0-smoothstep(0.076,0.10,length(vec2(f.x+f.y*sin(j*9.0+t*3.0),f.y*0.63)))"
        case "hearts":
            density=4; drift="vec2(0.033*sin(t+h*1.2),-t*0.12)"
            shape="1.0-smoothstep(0.13,0.15,length(vec2(f.x,f.y-0.68*sqrt(abs(f.x)*0.13)+0.042)))"
            color="vec3(1.0,0.23,0.48)"
        case "bubble":
            density=3; drift="vec2(0.017*cos(3.0*t+h),-0.18*t)"
            color="vec3(0.54+j*0.36,0.81,1.0)"
            shape="exp(-95.0*abs(d-0.16))+0.8*exp(-50.0*length(f-vec2(-0.074,0.083)))"
        case "burst","fountain":
            let origin = key == "burst" ? "vec2(0.2*cos(n*41.0),0.11*sin(n*23.0))" : "vec2(0.0,-0.42)"
            let beam = key == "burst" ? "1.0" : "smoothstep(0.64,0.99,v.y/max(0.001,d))"
            return """
            float n=floor(t*0.82);
            float p=fract(t*0.82);
            vec2 v=q-\(origin)+vec2(0.0,0.38*p*p);
            float d=length(v);
            float a=atan(v.y,v.x+0.00001)*11.459156+n*8.0;
            float seed=fract(sin(floor(a)*371.7+n*12.0)*1234.0);
            float end=(0.44+seed*0.59)*p;
            float line=(fract(a)-0.5)*max(0.005,d)*0.086;
            float dist=length(vec2(line,(d-end)*0.43));
            float tail=smoothstep(end-0.18,end,d)*(1.0-smoothstep(end,end+0.01,d))*exp(-abs(line)*510.0);
            float f=\(beam)*(0.9*tail+1.45*exp(-165.0*dist))*(1.0-p*p);
            rgb+=vec3(1.0,0.52+seed*0.33,0.20)*f*c.a;
            """
        default: break
        }
        let layers = (0...1).map { n -> String in
            let count=density*(n == 0 ? 1.0 : 1.67)
            return """
            h=\(n).0;
            x=(q+\(drift)*\(n == 0 ? "1.0" : "0.65"))*\(count)+h*17.0;
            cell=floor(x);
            j=fract(sin(dot(cell,vec2(71.53,19.71)))*9352.74);
            f=fract(x)-0.5-0.51*(vec2(j,fract(j*42.0))-0.5);
            d=length(f);
            power=\(shape);
            rgb=mix(rgb,\(color)*c.a,power*\(n == 0 ? "0.92" : "0.56"));
            """
        }.joined(separator:"\n")
        return """
        float h=0.0; float j=0.0; float d=0.0; float power=0.0;
        vec2 cell=vec2(0.0); vec2 x=vec2(0.0); vec2 f=vec2(0.0);
        \(layers)
        """
    }

    private static func border(_ key: String) -> String {
        let prefix = """
        vec2 e=min(uv,1.0-uv)*s/w;
        float d=min(e.x,e.y);
        """
        switch key {
        case "scope": return prefix + "rgb*=smoothstep(0.107,0.107+aa,min(uv.y,1.0-uv.y));"
        case "finder": return prefix + """
        float line=1.0-smoothstep(0.002,0.002+aa,abs(d-0.048));
        float crosshair=1.0-smoothstep(0.0016,0.0016+aa,min(abs(q.x),abs(q.y)));
        rgb=mix(rgb,vec3(c.a),max(line*step(max(e.x,e.y),0.15),crosshair*step(r,0.031)));
        rgb=mix(rgb,vec3(1.0,0.06,0.02)*c.a,step(length((uv-vec2(0.9,0.89))*s/w),0.013)*step(0.0,sin(t*6.28)));
        """
        case "strip": return prefix + """
        float slot=step(abs(fract(q.x*14.0+t*2.0)-0.5),0.29)*step(abs(e.y-0.04),0.015);
        rgb=mix(vec3(0.03+0.81*slot)*c.a,rgb,step(0.083,e.y));
        """
        case "polaroid": return prefix + "rgb=mix(vec3(0.99,0.96,0.88)*c.a,rgb,step(0.032,min(d,uv.y*0.23)));"
        case "round": return prefix + "rgb*=1.0-smoothstep(0.087,0.087+aa,length(max(vec2(0.108)-e,vec2(0.0))));"
        case "contact": return prefix + "rgb=mix(vec3(0.086,0.042,0.018)*c.a,rgb,step(0.045,d));rgb+=vec3(0.83,0.28,0.036)*step(abs(d-0.028),0.0025)*c.a;"
        default: return prefix + "vec2 m=abs(uv-0.5);rgb=mix(rgb,vec3(c.a),0.73*step(min(abs(m.x-0.1667),abs(m.y-0.1667)),max(aa,0.0017)));"
        }
    }

    private static func distort(_ key: String) -> String {
        func read(_ v: String) -> String {
            "sample(src,samplerTransform(src,box.xy+clamp((\(v))*s,vec2(0.5),s-0.5)))"
        }
        let rhs: String
        switch key {
        case "split","rgb","waves":
            let dx = key == "split" ? "0.012" : (key == "rgb" ? "0.041*cos(4.0*t)" : "0.026*sin(q.y*31.0+5.0*t)")
            return "vec2 dir=vec2(\(dx),0.0); rgb=vec3(\(read("uv+dir")).r,c.g,\(read("uv-dir")).b);"
        case "glitch": rhs="uv+vec2(0.12*sin(floor(uv.y*19.0)*12.3+floor(t*14.0))*step(0.5,cos(21.0*uv.y+floor(t*13.0))),0.0)"
        case "sync": rhs="fract(uv+vec2(0.066*sin(uv.y*117.0+t)*exp(-47.0*abs(uv.y-fract(t))),0.09*sin(t*1.8)))"
        case "rows": rhs="fract(uv+vec2(0.1*sin(floor(uv.y*9.0)*3.0+t*2.7),0.0))"
        case "liquify": rhs="uv+vec2(0.021*sin(q.y*39.0+t*3.8+sin(q.x*28.0)),0.019*cos(q.x*21.0+t*4.2))"
        case "glass": rhs="uv+vec2(0.021*sin(6.28318*fract(q.x*23.0)),0.0)"
        case "ripple": rhs="uv+q*(0.024*sin(r*57.0-t*7.0)/max(0.06,r))*w/s"
        case "tunnel": rhs="0.5+q*(0.36+0.37*cos(t*2.9-12.0*r))*w/s"
        case "stretch": rhs="vec2(min(uv.x,0.55+0.21*sin(t*2.7)),uv.y)"
        case "leftmirror": rhs="vec2(min(uv.x,1.0-uv.x),uv.y)"
        case "mirror": rhs="vec2(uv.x,0.5+abs(uv.y-0.5))"
        case "rows2": rhs="vec2(uv.x,0.25+0.5*fract(uv.y*2.0))"
        case "cols2": rhs="vec2(0.25+0.5*fract(uv.x*2.0),uv.y)"
        case "rows3": rhs="vec2(uv.x,0.3333+0.3333*fract(uv.y*3.0))"
        case "nine": rhs="fract(uv*3.0)"
        case "grid": rhs="fract(uv*2.0)"
        default:
            return """
            float angle=abs(fract(atan(q.y,q.x+0.00001)*0.954929+t*0.23)-0.5)*1.0472;
            vec2 loc=0.5+r*vec2(cos(angle),sin(angle))*w/s;
            vec4 mapped=\(read("loc")); return mix(c,mapped,k);
            """
        }
        return "vec2 loc=\(rhs); vec4 mapped=\(read("loc")); return mix(c,mapped,k);"
    }
}
