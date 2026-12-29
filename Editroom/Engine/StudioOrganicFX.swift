import Foundation
import CoreImage

/// Transition masks evaluated in normalized film coordinates. Paper grain, ink rims,
/// crack faces and snow all move with the wipe, not with either shot.
enum StudioOrganicFX {
    private static let source = """
    kernel vec4 Surface(sampler a, sampler b, vec4 view, float t, float mode, float variation) {
        vec2 sz=view.zw;
        vec2 uv=(destCoord()-view.xy)/sz;
        vec2 q=(uv-.5)*sz/min(sz.x,sz.y);
        float p=t*t*(3.-2.*t);
        float k=4.*p*(1.-p);
        float seed=variation;
        vec2 w=uv+seed*vec2(0.127,0.3591);
        vec2 u=w*vec2(21.,15.)+vec2(.3*t,-.45*t);
        float h1=sin(u.x+sin(1.3*u.y))+cos(1.25*u.y+cos(.7*u.x));
        float h2=sin(2.9*u.x+cos(3.7*u.y))+cos(3.51*u.y+sin(3.3*u.x));
        float h3=cos(10.7*u.x+sin(8.7*u.y))+sin(9.6*u.y+cos(11.*u.x));
        float rough=fract(sin(dot(floor(uv*sz),vec2(14.13,76.77)))*4534.63);
        float noise=.5+.135*h1+.074*h2+.038*h3+.022*(rough-.5);
        vec4 x=sample(a,samplerTransform(a,destCoord()));
        vec4 y=sample(b,samplerTransform(b,destCoord()));
        float luma=dot(x.rgb,vec3(.21,.72,.07));
        float opacity=mix(x.a,y.a,p);
        float d=p;
        float soft=.015;
        float strength=0.;
        vec3 tint=vec3(1.);
        vec2 delta=vec2(0.);
        float r=length(q);
        float ang=atan(q.y,q.x);
        if(mode<.5){
            // A cloud bank with two independently moving lobes.
            float f=mix(uv.x,1.-uv.y,seed);
            float edge=f+.14*h1+.055*h2+.018*h3;
            d=p*1.92-.46-edge;
            soft=.14;
            strength=k*(.52+.45*noise)*smoothstep(.6,.0,abs(d));
            tint=mix(vec3(.63,.78,.98),vec3(1.),noise);
        }else if(mode<1.5){
            float spikes=pow(abs(cos(6.*ang+.4*sin(18.*ang))),6.);
            d=p*1.6-.12-r+spikes*.22+.16*(noise-.5);
            soft=.016;
            strength=k*min(1.,.4*spikes+.8*exp(-26.*abs(d)));
            tint=vec3(.66,.9,1.);
        }else if(mode<2.5){
            d=p-.5;soft=.47;
            strength=.28*k;
            tint=1.-(1.-x.rgb)*(1.-y.rgb);
        }else if(mode<3.5){
            // Torn paper with a warm ragged edge, exposed fibres and drop shadow.
            vec2 axis=vec2(uv.x,uv.y);
            if(seed==1.)axis=vec2(1.-uv.y+.17*(uv.x-.5),uv.x);
            if(seed==2.)axis=vec2(uv.y-.22*(uv.x-.5),uv.x);
            if(seed==3.)axis=vec2(abs(uv.x-.5)*2.,uv.y);
            if(seed==4.)axis=vec2(.63*uv.x+.37*uv.y,uv.y);
            float z=axis.y;
            float edge=axis.x+.018*sin(z*49.)+.015*cos(z*108.)+.011*sin(z*274.)+.015*rough;
            d=1.46*p-.23-edge;
            soft=.002;
            float lip=.019+.027*noise;
            float paper=1.-smoothstep(lip,lip+.003,abs(d+.012));
            strength=k*max(paper,.63*exp(-43.*abs(d)));
            tint=vec3(.99,.927,.79)*paper*(.82+.18*rough);
            if(seed==4.)tint=vec3(step(.36,rough))*paper;
            if(seed==0.)delta=vec2(.058*k,0.);
            if(seed==2.)delta=vec2(.015*k,.06*k);
        }else if(mode<4.5){
            // Wet ink, brush and chalk. Bristles stay oriented along the stroke.
            float pen=.75*uv.x+.25*uv.y;
            if(seed==0. || seed==2. || seed==4.) pen=r+.15*h1+.065*h2;
            if(seed==1.)pen=uv.x+.09*sin(uv.y*15.)+.04*sin(uv.y*300.);
            if(seed==3.)pen=1.-uv.y+.12*sin(uv.x*20.)+.05*cos(uv.x*195.);
            if(seed==5.)pen=uv.y*.76+abs(fract(uv.y*3.)*2.-1.-uv.x)*.24;
            if(seed==6.)pen=uv.x+.08*sin(uv.y*26.)+.045*(rough-.5);
            d=1.75*p-.35-pen-.12*(noise-.5);
            soft=seed==4.?.18:.022;
            tint=seed==2.||seed==6.?vec3(.99,.978,.94):vec3(.022,.019,.027);
            strength=k*exp(-abs(d)*(seed==6.?5.:13.))*(.67+.33*rough);
        }else if(mode<5.5){
            d=(p*1.25-.125)-uv.x;
            soft=.26;
        }else if(mode<6.5){
            // Plumes. A flat two-tone outline distinguishes the cel version.
            float veil=.46*h1+.18*h2+.08*h3;
            d=2.2*p-.62-(seed==1.?uv.y:uv.x)-.29*veil;
            soft=seed==3.?.008:.12;
            strength=k*min(1.,.66+.24*veil+.25*noise);
            tint=mix(vec3(.43,.54,.62),vec3(.87,.91,.96),noise);
            if(seed==1.)tint=vec3(1.);
            if(seed==2.)tint=vec3(.018,.024,.03);
            if(seed==3.)tint=mix(vec3(.19,.26,.39),vec3(.92,.98,1.),step(.42,noise));
            if(seed==4.){strength=.92*k*noise;soft=.48;d=p-.5;}
            if(seed==5.){d=1.6*p-r-.15*veil;strength=k*min(1.,max(0.,1.6-r+veil));}
        }else if(mode<7.5){
            float channel=luma;
            if(seed==1.)channel=1.-luma;
            if(seed==2.)channel=abs(x.r-x.b);
            if(seed==3.)channel=dot(y.rgb,vec3(.1,.72,.18));
            if(seed==4.)channel=(uv.x+1.-uv.y)*.5+.14*sin(ang*7.);
            d=1.32*p-.16-.68*channel-.32*noise;
            soft=.12;
            tint=.55+.45*cos(vec3(0.,2.,4.)+6.*noise+seed);
            strength=k*exp(-26.*abs(d))*.75;
        }else if(mode<8.5){
            float f=sin(8.*ang+13.*r-8.*t);
            delta=vec2(f,cos(f*4.))*.067*k;
            d=1.8*p-.26-r-.23*f-.19*noise;
            soft=.13;
        }else if(mode<9.5){
            // Expanding rings refract the two inputs on opposite sides of the front.
            vec2 pos=q-vec2(.24*sin(seed*4.),.2*sin(seed*7.));
            float rr=length(pos);
            if(seed==2.)rr=min(rr,length(q+vec2(.45,.2)));
            float ripple=sin(65.*rr-18.*t+seed);
            delta=pos/(.002+length(pos))*.029*k*ripple;
            d=1.85*p-.18-rr-.05*ripple;
            soft=.034;
            if(seed==3.){d=1.43*p-.21-noise;soft=.17;}
            strength=k*.52*max(ripple,0.)*exp(-7.*abs(d));
            tint=vec3(.65,.86,1.);
        }else if(mode<10.5){
            float flame=uv.y;
            if(seed==1.)flame=uv.x;
            if(seed==2.)flame=r;
            if(seed==3.)flame=1.-uv.y;
            float disturb=.25*(noise-.5)+.073*sin(uv.x*36.+t*12.+4.*noise);
            d=p*1.68-.34-flame+disturb;
            delta=vec2(.02*disturb,.023*noise)*exp(-3.*abs(d))*k;
            soft=.014;
            tint=mix(vec3(.75,.038,.003),vec3(1.,.89,.24),smoothstep(.01,.078,abs(d)));
            strength=k*exp(-10.*abs(d));
            if(seed==0.){strength*=.99;tint=vec3(1.,.26+.7*noise,.08);soft=.084;}
        }else if(mode<11.5){
            float sector=(ang+3.14159)*mix(2.7,4.3,seed);
            float band=r*mix(5.,8.,seed)+.7*sin(floor(sector)*13.);
            vec2 tile=floor(vec2(sector,band));
            float id=fract(sin(dot(tile,vec2(11.7,38.9)))*3965.);
            float edge=min(abs(fract(sector)-.5),abs(fract(band)-.5));
            d=p*1.26-.13-id;
            soft=.05;
            delta=q*(id-.3)*.47*k;
            strength=k*(.56*step(.472,.5-edge)+.2*id);
            tint=vec3(.76,.94,1.);
        }else if(mode<12.5){
            float pos=uv.y+.17*sin(uv.x*11.+2.*noise)+.09*cos(uv.x*35.);
            if(seed==1.)pos=1.-uv.x+.14*sin(uv.y*32.);
            if(seed==2.)pos=uv.y+.29*noise;
            d=1.91*p-.44-pos;
            delta=vec2(0.,.125*k*(noise-.5))*exp(-3.*abs(d));
            soft=.038;
            strength=k*exp(-18.*abs(d));
            tint=seed==2.?vec3(.95,.32,.03):vec3(.12,.05,.15);
        }else if(mode<13.5){
            float line=abs(sin(uv.x*610.+uv.y*388.+noise*5.));
            d=1.36*p-.18-(uv.x+uv.y)*.5;
            soft=.26;
            strength=k;
            tint=vec3(smoothstep(.16,.6,luma+line*.28));
        }else if(mode<14.5){
            float f=fract(uv.y*9.);
            float holes=step(.1,f)*step(f,.72)*step(.461,abs(uv.x-.5));
            d=1.58*p-.29-uv.y+.07*noise;
            soft=.005;
            strength=k*max(holes,.8*step(.44,abs(uv.x-.5)));
            tint=vec3(holes);
        }else{
            // Seeded flakes on two depth planes; petals sway, crystals spin.
            float drift=.18*sin(t*4.+seed);
            float amount=0.;
            float side=seed==0.?6.:13.+2.*seed;
            vec2 pos=q;
            if(seed==2.)pos=q*(1.8-.9*t);
            if(seed==3.)pos=vec2(q.x*cos(t*3.)+q.y*sin(t*3.),q.y*cos(t*3.)-q.x*sin(t*3.));
            pos+=vec2(drift,t*(.7+.22*seed));
            vec2 grid=pos*side;
            vec2 cell=floor(grid);
            float rnd=fract(sin(dot(cell,vec2(14.5,68.1)))*6183.);
            vec2 local=fract(grid)-.25-.5*vec2(rnd,fract(rnd*7.3));
            float flake=length(local);
            float arms=.054*cos(6.*atan(local.y,local.x)+4.*t);
            if(seed==0.)flake=length(local*vec2(1.7,.73))-.045*cos(5.*atan(local.y,local.x));
            amount=1.-smoothstep(.055,.12,flake-arms*rnd);
            if(seed==4.)amount=max(amount,.8*noise);
            if(seed==6.)amount=max(amount,.7*(1.-smoothstep(.04,.2,length(fract(pos*7.)-.5))));
            d=seed==1.?p-.5:1.6*p-.29-(seed==2.?r:1.-uv.y)-.25*(noise-.5);
            soft=seed==1.?.5:.15;
            tint=seed==0.?vec3(1.,.72,.84):vec3(.95,.975,1.);
            strength=k*amount;
        }
        if(abs(delta.x)+abs(delta.y)>0.){
            vec2 lo=view.xy+.5;
            vec2 hi=view.xy+sz-.5;
            x=sample(a,samplerTransform(a,clamp(destCoord()+delta*sz,lo,hi)));
            y=sample(b,samplerTransform(b,clamp(destCoord()-delta*sz,lo,hi)));
        }
        vec4 c=mix(x,y,smoothstep(-soft,soft,d));
        c.rgb=mix(c.rgb,tint*c.a,min(1.,max(0.,strength)));
        return c;
    }
    """
    private static let program = CIKernel(source: source)
    static func render(_ i: Int, _ a: CIImage, _ z: CIImage, _ t: Double, _ box: CGRect) -> CIImage {
        let families = [[5,139],[7],[19],[61,235,236,264,314],[74,90,92,207,304,373,450],[81],
                        [84,93,129,138,121,324],[110,111,112,390,391],[216],[294,295,296,297],
                        [315,326,327,328],[339,340],[404,405,386],[398],[385],[293,432,433,434,435,441,442]]
        guard let m = families.firstIndex(where: { $0.contains(i) }), let seed = families[m].firstIndex(of:i),
              let result = program?.apply(extent:box, roiCallback:{_,_ in box}, arguments:[a,z,CIVector(cgRect:box),t,Double(m),Double(seed)])
        else { return StudioTransitions.preview(.dissolve, from:a, to:z, progress:t, bounds:box) }
        return result
    }
}
