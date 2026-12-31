import AppKit

/// The same glyph masks and plates are used at the final render resolution for
/// imported SRT titles, new text, preview cards and the timed caption track.
enum StudioLettering {
    static func underlay(_ ink: StudioInk?, _ ctx: CGContext, rect r: CGRect, pt: CGFloat,
                         text: NSAttributedString, options: NSString.DrawingOptions, outline: CGFloat) {
        guard let ink, pt > 0 else { return }
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.setLineJoin(.round)
        func stroke(_ color: RGBA, _ width: CGFloat, _ x: CGFloat, _ y: CGFloat) {
            let copy = NSMutableAttributedString(attributedString:text)
            let range = NSRange(location:0,length:copy.length)
            text.enumerateAttribute(.foregroundColor,in:range) { value,part,_ in
                let invisible = (value as? NSColor)?.alphaComponent == 0
                let c = invisible ? NSColor.clear : color.nsColor
                copy.addAttributes([.foregroundColor:c,.strokeColor:c,.strokeWidth: -200 * width / pt],range:part)
            }
            copy.draw(with:r.offsetBy(dx:x,dy:y),options:options)
        }
        let hue=ink.accent
        switch ink.mode {
        case "depth":
            for i in stride(from:6, through:1, by:-1) {
                let d=pt*0.024*CGFloat(i)
                stroke(hue,outline+pt*0.012,d*0.64,-d)
            }
        case "double": stroke(hue,outline+pt*0.058,0,-pt*0.013)
        case "offset","split":
            if ink.mode == "split" { stroke(RGBA(studio:"0EEDFF"),outline,-pt*0.068,pt*0.025) }
            stroke(hue,outline,pt*0.082,-pt*0.052)
        case "pill","bubble","bar","plate","underline":
            let s=pt*0.21
            var rect=r.insetBy(dx:-s,dy:-pt*0.035)
            let radius: CGFloat
            switch ink.mode {
            case "pill": radius=rect.height*0.48
            case "bubble": radius=pt*0.29
            case "underline":
                rect=CGRect(x:r.minX-pt*0.09,y:r.minY+pt*0.055,width:r.width+pt*0.18,height:pt*0.36)
                radius=pt*0.04
            default: radius=pt*0.043
            }
            ctx.setFillColor(hue.nsColor.withAlphaComponent(ink.mode == "plate" ? 0.84 : 0.99).cgColor)
            ctx.addPath(CGPath(roundedRect:rect,cornerWidth:radius,cornerHeight:radius,transform:nil))
            ctx.fillPath()
            if ink.mode == "bubble" {
                let x=rect.minX+rect.width*0.28
                ctx.move(to:CGPoint(x:x,y:rect.minY+2))
                ctx.addLine(to:CGPoint(x:x-pt*0.13,y:rect.minY-pt*0.24))
                ctx.addLine(to:CGPoint(x:x+pt*0.28,y:rect.minY+2))
                ctx.closePath(); ctx.fillPath()
            } else if ink.mode == "bar" {
                ctx.setFillColor(NSColor.white.cgColor)
                ctx.fill(CGRect(x:rect.minX,y:rect.minY,width:pt*0.065,height:rect.height))
            }
        default: break
        }
    }

    static func gradient(_ ink: StudioInk?, _ ctx: CGContext, rect r: CGRect, pt: CGFloat,
                         text: NSAttributedString, options: NSString.DrawingOptions, top: RGBA) {
        guard let bottom=ink?.bottom, pt > 0 else { return }
        let space=CGColorSpace(name:CGColorSpace.sRGB)!
        guard let mask=CGContext(data:nil,width:ctx.width,height:ctx.height,bitsPerComponent:8,bytesPerRow:0,
                                 space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue),
              let gradient=CGGradient(colorsSpace:space,colors:[top.nsColor.cgColor,bottom.nsColor.cgColor] as CFArray,locations:[0,1]) else { return }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current=NSGraphicsContext(cgContext:mask,flipped:false)
        text.draw(with:r,options:options)
        NSGraphicsContext.restoreGraphicsState()
        guard let bitmap=mask.makeImage() else { return }
        ctx.saveGState()
        ctx.clip(to:CGRect(x:0,y:0,width:ctx.width,height:ctx.height),mask:bitmap)
        ctx.drawLinearGradient(gradient,start:CGPoint(x:r.midX,y:r.maxY-pt*0.20),end:CGPoint(x:r.midX,y:r.minY+pt*0.18),
                               options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
        ctx.restoreGState()
    }
}
