from pathlib import Path
import json,base64,re,sys,struct
root=Path(__file__).resolve().parent
source=root.parent/'Editroom'
modules=root/'node_modules'
if '--assets' in sys.argv:
    s=(source/'Model/StudioPresets.swift').read_text()
    ink,looks=re.findall('= """\n(.*?)\n"""',s,re.S)
    rows=[]
    for line in ink.splitlines():
        f=line.split()
        rows.append(dict(category=f[0], name=f[1],fill=f[2],bottom=f[3],edge=f[4],accent=f[5],mode=f[6],weight=int(f[7]),font=f[8] if len(f)>8 else ""))
    styles=[dict(category=k[0],name=k[1],values=list(map(float,k[2:]))) for k in map(str.split,looks.splitlines())]
    stickers=[]
    for cat,line in re.findall(r'\("([^"]+)","([^"]+)"\)',s.split('struct StudioSticker')[1].split('enum StudioLooks')[0]):
        for tag in line.split():
            f=tag.split(":")
            stickers.append(dict(category=cat,name=f[0],mark=f[1],style=f[2] if len(f)>2 else None))
    equalizers=[]
    for cat,name,vals in re.findall(r'\.init\("([^"]+)","([^"]+)",\.init\(([^)]+)\)\)',s):
        f=vals.split(',')
        equalizers.append(dict(category=cat,name=name,eq=dict(on=True,cutRumble=len(f)>3,bass=float(f[0]),mid=float(f[1]),treble=float(f[2]))))
    transitions=[]
    for l in (source/'Model/StudioCatalog.swift').read_text().splitlines():
        if '|' not in l:continue
        key,cat,name,t,eng=l.split('|')
        transitions.append(dict(category=cat,id=key,name=name,duration=float(t),engine=eng))
    loops=re.search(r'static let keys = (\[.*\])',(source/'Model/StudioAnimation.swift').read_text()).group(1)
    catalogue=dict(ink=rows,looks=styles,stickers=stickers,fx=json.loads((root/'shaders.json').read_text()),eq=equalizers,transition=transitions,loops=json.loads(loops))
    assert [len(i) for i in catalogue.values()]==[80,40,54,98,18,514,12]
    (root/'catalogue.json').write_text(json.dumps(catalogue,ensure_ascii=False,separators=(',',':')))
    (root/'logo.png').write_bytes((source/'Assets.xcassets/AppIcon.appiconset/icon_64x64@1x.png').read_bytes() if (source/'Assets.xcassets/AppIcon.appiconset/icon_64x64@1x.png').exists() else (source/'Assets.xcassets/AppIcon.appiconset/icon_32x32@2x.png').read_bytes())
    images=[(n,(source/f'Assets.xcassets/AppIcon.appiconset/icon_{n}x{n}@1x.png').read_bytes()) for n in [16,32,128,256]]
    ico=struct.pack('<HHH',0,1,len(images))
    offset=len(ico)+16*len(images)
    for n,bytes_ in images:
        ico+=struct.pack('<BBBBHHII',n%256,n%256,0,0,1,32,len(bytes_),offset)
        offset+=len(bytes_)
    (root/'studio.ico').write_bytes(ico+b''.join(b for n,b in images))
if '--assets' in sys.argv:sys.exit()
names='film-strip square plus folder-open floppy-disk export arrow-counter-clockwise arrow-clockwise scissors trash copy play pause skip-back skip-forward frame-corners music-notes image video text-t sparkle palette sticker swatches arrow-line-up arrow-line-down speaker-high speaker-slash waveform eye eye-slash lock lock-open film-slate caret-down sliders-horizontal magnifying-glass x check rows stack arrows-out arrows-in repeat gear dots-three arrow-right arrow-up arrow-down selection-all cursor-click link-break link download subtitles arrow-u-up-left arrow-u-up-right arrows-clockwise star star-four cards circle-half circles-three'.split()
svgs=[]
for n in names:
    p=modules/'@phosphor-icons/core/assets/regular'/f'{n}.svg'
    if not p.exists():raise FileNotFoundError(p)
    svg=p.read_text(encoding='utf-8')
    svgs.append('<symbol id="ico-'+n+'" viewBox="0 0 256 256">'+svg[svg.index('>')+1:svg.index('</svg>')]+'</symbol>')
def read(f):return (root/f).read_text(encoding='utf-8')
html=read('index.html').replace('/*STYLES*/',read('styles.css')).replace('<!--ICONS-->',''.join(svgs)).replace('LOGO_URI','data:image/png;base64,'+base64.b64encode((root/'logo.png').read_bytes()).decode())
code=[(modules/'mediabunny/dist/bundles/mediabunny.min.cjs').read_text(encoding='utf-8'), 'const data='+read('catalogue.json')+';','const ports='+read('ports.json')+';data.looks.push(...ports.classic);',read("renderer.js"),read("light-recipes.js"),read("transitions.js"),read("editor.js"),read("output.js")]
html=html.replace('<!--APP-->',''.join('<script>\n'+c.replace('</script','<\\/script')+'\n</script>\n' for c in code))
(root/'studio.html').write_bytes(html.encode('utf-8'))
print("Offline build",len(html.encode()),'bytes')
