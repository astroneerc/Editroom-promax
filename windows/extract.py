"""Regenerate Windows assets from the Swift sources in this repository on macOS.
The release includes these generated inputs. Normal Windows builds only run pack.py.
"""
import json,re,tempfile,subprocess,os
from pathlib import Path
root=Path(__file__).resolve().parent
src=root.parent/'Editroom'
os.chdir(root)
swift_env=os.environ.copy()
if 'DEVELOPER_DIR' not in swift_env and Path('/Applications/Xcode.app/Contents/Developer').is_dir():
    swift_env['DEVELOPER_DIR']='/Applications/Xcode.app/Contents/Developer'
swift_env.pop('SDKROOT',None)
sdk=subprocess.check_output(['xcrun','--sdk','macosx','--show-sdk-path'],env=swift_env,text=True).strip()
def swift(file):
    return subprocess.check_output(['xcrun','--sdk','macosx','swift','-sdk',sdk,
        '-module-cache-path',str(root.parent/'build'/'PresetModuleCache'),str(file)],env=swift_env)


read=lambda name:(src/'Engine'/('Studio'+name+'.swift')).read_text()
motion=read('MotionFX')
graphic=read('GraphicFX')
light=read('LightFX')
organic=read('OrganicFX')
base=read('Transitions')
color=(src/'Model/ColorGrade.swift').read_text()
catalogue=[s.split('|') for s in (src/'Model/StudioCatalog.swift').read_text().splitlines() if '|' in s]
baseNames=[x[0] for x in catalogue if x[4]=='Base']
source='''import Foundation
enum TransitionKind: String, CaseIterable {
 case '''+','.join(baseNames)+'''
}
enum Motion {
 static let compiled: [String] = {
'''+motion[motion.index('        let src = Stage'):motion.index('        let kernels = CIKernel')]+'''
    return src
 }()
'''+motion[motion.index('    private enum Stage'):motion.index('    static func render')]+motion[motion.index('    private static func fragment'):]+'''
enum Graphic {
 static let compiled: [String] = {
'''+graphic[graphic.index('        let functions = '):graphic.index('        let all = CIKernel')]+'''
   return [helpers] + functions
 }()
'''+graphic[graphic.index('    private static let helpers'):]+'''
enum Light {
 static let compiled: String = {
'''+light[light.index('        let fragments = '):light.index('        let compiled = CIKernel')]+'''
   return source
 }()
'''+light[light.index('    private static func bodies'):]+'''
enum Base {
 static let compiled: [String] = {
'''+base[base.index('        let groups = '):base.index('        let kernels = CIKernel')].replace('.filter { $0.details.engine == "Base" }','')+'''
   return groups
 }()
'''+base[base.index('    private static func fragment'):]+color[color.index('struct GradeRecipe'):color.index('final class CubeLUT')].replace(' + StudioLooks.all.map { ($0.name, $0.recipe) }','')+'''
var classic = [[String:String]]()
for (name,look) in BuiltInLook.all {
 var pixels = Data()
 for b in 0...16 {
   for g in 0...16 {
     for r in 0...16 {
        let c = look.apply((Double(r)/16,Double(g)/16,Double(b)/16))
        for v in [c.0,c.1,c.2,1.0] {
          pixels.append(UInt8((max(0,min(1,v))*255).rounded()))
        }
     }
   }
 }
 classic.append(["name":name,"category":"经典","cube":pixels.base64EncodedString()])
}
let out:[String:Any]=["motion":Motion.compiled,"graphic":Graphic.compiled,"light":Light.compiled,"base":Base.compiled,"classic":classic]
FileHandle.standardOutput.write(try! JSONSerialization.data(withJSONObject:out,options:.sortedKeys))
'''
with tempfile.TemporaryDirectory() as tmp:
    file=Path(tmp)/'main.swift'
    file.write_text(source)
    result=json.loads(swift(file))
parts=result['base']+result['motion']+result['graphic'][1:]+re.split(r'\n(?=kernel vec4 )',result['light'])+[organic.split('"""')[1].strip()]
entries={}
helpers=result['graphic'][0]
for kernel in parts:
    name,params,body=re.match(r'kernel vec4 (\w+)\((.*?)\)\s*\{(.*)\}\s*$',kernel.strip(),re.S).groups()
    assert 'kernel vec4' not in body
    args=[p.strip().split() for p in params.split(',')]
    intro='vec4 '+args[2][1]+'=vec4(0.0,0.0,screenSize);float t=time;\n'
    if args[0][0]=='__sample':intro+='vec4 a=readA(gl_FragCoord.xy),b=readB(gl_FragCoord.xy);\n'
    if name.startswith('lf'):intro+='vec4 opt=options;vec3 ink=tone;\n'
    if name.startswith('Motion_'):intro+='float n=options.x;\n'
    if name=='Surface':intro+='float mode=options.x,variation=options.y;\n'
    for j,letter in enumerate('AB'):
        arg=args[j][1]
        body=re.sub(r'sample\('+arg+r',\s*samplerTransform\('+arg+r',',r'read'+letter+'((',body)
    body=body.replace('destCoord()','gl_FragCoord.xy')
    assert 'sample(' not in body and 'samplerTransform' not in body,name
    entries[name]=intro+'\n'.join(l.strip() for l in body.splitlines() if l.strip() and not l.strip().startswith('//'))
families=json.loads(re.search(r'let families = (\[\[.*?\]\])',organic,re.S).group(1))
motions={int(n):'Motion_'+v for line,v in re.findall(r'case ([\d,]+): \.(\w+)',motion) for n in line.split(',')}
organics={n:[idx,seed] for idx,row in enumerate(families) for seed,n in enumerate(row)}
recipes={int(n):line.replace('.pi','Math.PI') for n,line in re.findall(r'case (\d+): return ([^\n]+)',light)}
extra={}
for id_,category,name,t,eng in catalogue:
    if not id_.startswith('studio'):continue
    idx=int(id_[6:])
    if eng=='Organic':extra[id_]=['Surface',organics[idx]]
    if eng=='Graphic':extra[id_]=['ERGraphic'+str(idx),[]]
    if eng=='Motion':extra[id_]=[motions[idx],[idx]]
    if eng=='Light':assert idx in recipes
    else:assert extra[id_][0] in entries
out=dict(classic=result['classic'],transitions=entries,helpers=helpers,route=extra)
# Avoid rewriting the shipped pack when only Swift dictionary order varies.
out=json.loads(json.dumps(out))
target=Path('ports.json')
if not target.exists() or json.loads(target.read_text()) != out:
    target.write_text(json.dumps(out,ensure_ascii=False,separators=(',',':')))
Path('light-recipes.js').write_text("""// Derived from the StudioLightFX.render recipes in the Mac version.
function lightRecipe(id, ctx) {
 const {q,k,pulse,mid,cut,jitter,bump,t,a,z,run,mix,smooth,blur,zoom,radial,whip,flash,leak,particles,emulsion,shake,spinBlur,fx}=ctx;
 const {min,abs,sin,exp,pow}=Math,strobe=(1+sin(t*32+.6))*.5;
 switch(id){
""" + ''.join(f'  case {n}: return {expr};\n' for n,expr in recipes.items())+"""  default: throw Error("未识别的光影转场");
 }
}
""")
print('Programs',len(entries),'routes',len(extra),'light recipes',len(recipes),'base',set(baseNames)-{n[7:] for n in entries if n.startswith('Studio_')})


# Read the private fragment expressions in the same Swift translation unit.
picture=read('PictureFX')+r"""
extension StudioPictureFX {
    static func emitPresetTable() throws {
        let list: [[String:Any]] = all.map {
            ["id":$0.key, "name":$0.title, "category":$0.category, "moves":$0.moving, "raw":fragment($0.key) ?? ""]
        }
        let bytes=try JSONSerialization.data(withJSONObject:list,options:.sortedKeys)
        FileHandle.standardOutput.write(bytes)
    }
}
try StudioPictureFX.emitPresetTable()
"""
with tempfile.TemporaryDirectory() as tmp:
    file=Path(tmp)/'main.swift'
    file.write_text(picture)
    raw=swift(file)
    assert len(json.loads(raw))==98
    Path('shaders.json').write_bytes(raw)
