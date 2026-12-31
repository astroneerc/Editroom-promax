'use strict';
// The Studio vector transitions use bottom-left, pixel-space coordinates.
// Keep the same convention here. The two input textures carry premultiplied RGBA.
const pairShaders = new Map(),
  classicCubes = new Map(),
  branchBuffers = [];
const secondTex = gl?.createTexture();
const engines = new Map(data.transition.map((x) => [x.id, x.engine]));
const native2D = new Set([
  'dissolve',
  'dipToBlack',
  'dipToWhite',
  'smoothDissolve',
  'slideLeft',
  'slideRight',
  'slideUp',
  'slideDown',
  'wipe',
  'iris',
  'diamond',
  'split',
  'letterbox',
]);
function cubeTexture(name) {
  if (classicCubes.has(name)) return classicCubes.get(name);
  const cube = gl.createTexture();
  gl.bindTexture(gl.TEXTURE_3D, cube);
  const bytes = Uint8Array.from(atob(looks.get(name).cube), (c) => c.charCodeAt(0));
  gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, false);
  gl.texImage3D(gl.TEXTURE_3D, 0, gl.RGBA, 17, 17, 17, 0, gl.RGBA, gl.UNSIGNED_BYTE, bytes);
  for (const [param, value] of [
    [gl.TEXTURE_MIN_FILTER, gl.LINEAR],
    [gl.TEXTURE_MAG_FILTER, gl.LINEAR],
    [gl.TEXTURE_WRAP_R, gl.CLAMP_TO_EDGE],
    [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE],
    [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE],
  ])
    gl.texParameteri(gl.TEXTURE_3D, param, value);
  gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, true);
  classicCubes.set(name, cube);
  return cube;
}
const extras = {
  plain: 'return mix(readA(xy),readB(xy),options.x);',
  shiftAB: `vec2 d=options.xy;vec2 moving=uv-d*options.z;
   vec2 next=moving+d;bool after=any(lessThan(moving,vec2(0.0)))||any(greaterThan(moving,vec2(1.0)));
   return after?readB(next*screenSize):readA(moving*screenSize);`,
  move: `float an=-options.y;vec2 size=screenSize;
   float scale=options.x*(abs(cos(an))+abs(sin(an))*max(size.y/size.x,size.x/size.y));
   vec2 at=(uv-0.5-options.zw)*size;at=mat2(cos(an),sin(an),-sin(an),cos(an))*at/scale+size*0.5;
   return readA(at);`,
  card: `bool cover=options.y>0.0;float edge=cover?1.0-options.x:options.x;
   vec2 at=xy-vec2(edge*screenSize.x,0.0);
   if(cover)return uv.x<edge?readA(xy):readB(at);
   return uv.x<edge?readB(xy):readA(at);`,
  block: `float side=max(1.0,round(options.x*min(screenSize.x,screenSize.y)));return readA((floor(xy/side)+0.5)*side);`,
  bloomCore: `vec4 f=readA(xy);vec4 g=readB(xy);return vec4(f.rgb+f.a*options.x*0.32+options.x*options.x*max(g.rgb-0.25*g.a,vec3(0.0)),f.a);`,
  blurCore: `float radius=options.x*min(screenSize.x,screenSize.y);
   vec4 sum=vec4(0.0);float wt=0.0;
   for(int j=0;j<25;j++){
    float f=float(j),u=f/24.0,v=2.0*u-1.0;float weight=1.0;
    vec2 dir=vec2(cos(2.399963*f),sin(2.399963*f));vec2 pos;
    if(options.y<0.5){pos=xy+dir*sqrt(u)*radius*1.8;weight=1.08-u;}
    else if(options.y<1.5){pos=xy+v*radius*vec2(cos(options.z),sin(options.z));weight=1.1-abs(v);}
    else if(options.y<2.5){pos=xy+(options.zw*screenSize-xy)*u*options.x;}
    else if(options.y<3.5){pos=xy+dir*radius*(0.67+0.33*u);}
    else{float z=v*options.x;pos=mat2(cos(z),sin(z),-sin(z),cos(z))*(xy-0.5*screenSize)+0.5*screenSize;}
    sum+=readA(pos)*weight;wt+=weight;
   }
   return sum/wt;`,
};
function pairProgram(key) {
  if (pairShaders.has(key)) return pairShaders.get(key);
  const body = Object.hasOwn(extras, key)
    ? 'vec2 xy=gl_FragCoord.xy;vec2 uv=xy/screenSize;\n' + extras[key]
    : ports.transitions[key];
  if (!body) throw Error('没有找到转场 ' + key);
  const src = `precision highp float;
 uniform sampler2D imgA,imgB;
 uniform vec2 screenSize;uniform float time;
 uniform vec4 options;uniform vec3 tone;out vec4 outputColor;
 vec4 readA(vec2 at){return texture(imgA,at/screenSize);}
 vec4 readB(vec2 at){return texture(imgB,at/screenSize);}
 ${key.startsWith('ERGraphic') ? ports.helpers : ''}
 vec4 processPair(){
 ${body}
 }
 void main(){
   vec4 px=processPair();
   outputColor=vec4(px.rgb/max(.00001,px.a),px.a);
 }`;
  const program = gl.createProgram();
  for (const [type, code] of [
    [
      gl.VERTEX_SHADER,
      'void main(){vec2 xy=vec2(float((gl_VertexID<<1)&2),float(gl_VertexID&2));gl_Position=vec4(xy*2.0-1.0,0.0,1.0);}',
    ],
    [gl.FRAGMENT_SHADER, src],
  ]) {
    const s = gl.createShader(type);
    gl.shaderSource(s, '#version 300 es\n' + code);
    gl.compileShader(s);
    if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw Error(key + ' ' + gl.getShaderInfoLog(s));
    gl.attachShader(program, s);
    gl.deleteShader(s);
  }
  gl.linkProgram(program);
  if (!gl.getProgramParameter(program, gl.LINK_STATUS))
    throw Error(key + ' ' + gl.getProgramInfoLog(program));
  pairShaders.set(key, program);
  return program;
}
function renderPair(key, a, b, w, h, t, params, color) {
  const program = pairProgram(key);
  if (canvasGL.width !== w || canvasGL.height !== h) {
    canvasGL.width = w;
    canvasGL.height = h;
  }
  gl.viewport(0, 0, w, h);
  gl.useProgram(program);
  const loc = (name) => gl.getUniformLocation(program, name);
  gl.uniform2f(loc('screenSize'), w, h);
  gl.uniform1f(loc('time'), t);
  gl.uniform4f(loc('options'), params[0] ?? 0, params[1] ?? 0, params[2] ?? 0, params[3] ?? 0);
  gl.uniform3f(loc('tone'), ((color >> 16) & 255) / 255, ((color >> 8) & 255) / 255, (color & 255) / 255);
  gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, true);
  gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, true);
  try {
    for (const [im, slot, tx, unit] of [
      [a, 0, tex, 'imgA'],
      [b, 1, secondTex, 'imgB'],
    ]) {
      if (slot === 1 && a === b) {
        gl.uniform1i(loc(unit), 0);
        continue;
      }
      gl.activeTexture(gl.TEXTURE0 + slot);
      gl.bindTexture(gl.TEXTURE_2D, tx);
      if (slot === 1)
        for (const [k, v] of [
          [gl.TEXTURE_MIN_FILTER, gl.LINEAR],
          [gl.TEXTURE_MAG_FILTER, gl.LINEAR],
          [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE],
          [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE],
        ])
          gl.texParameteri(gl.TEXTURE_2D, k, v);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, im);
      gl.uniform1i(loc(unit), slot);
    }
    gl.drawArrays(gl.TRIANGLES, 0, 3);
  } finally {
    gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, false);
    gl.activeTexture(gl.TEXTURE0);
  }
  return canvasGL;
}

// Recipes construct a short evaluation tree. A reusable surface is needed only
// where both branches depend on earlier passes. Originals remain read-only.
function studioPair(id, a, z, w, h, t) {
  const q = t * t * (3 - 2 * t),
    k = 4 * q * (1 - q),
    pulse = k * k,
    jitter = Math.sin(45 * t) * Math.cos(t * 22) * pulse,
    bump = Math.exp(-70 * (t - 0.5) ** 2);
  const smooth = (x, lo, hi) => {
    const u = clamp((x - lo) / (hi - lo), 0, 1);
    return u * u * (3 - 2 * u);
  };
  const op = (key, x, y, args = [], color = 0xffffff) => ({ key, x, y, args, color });
  const run = (key, x, y, u = 0, v = 0, m = 0, n = 0, tint = 0xffffff) => op(key, x, y, [u, v, m, n], tint);
  const mix = (x, y, p) => (p <= 0 ? x : p >= 1 ? y : op('plain', x, y, [p]));
  const zoom = (x, s, angle = 0, dx = 0, dy = 0) => op('move', x, x, [s, angle, dx, dy]);
  const blur = (x, r, angle) =>
    r < 0.0001 ? x : op('blurCore', x, x, [r, angle == null ? 0 : 1, angle || 0]);
  const radial = (x, r, cx = 0.5, cy = 0.5) => op('blurCore', x, x, [r, 2, cx, cy]);
  const spinBlur = (x, r) => op('blurCore', x, x, [r, 4]);
  const whip = (x, y, r) => blur(op('shiftAB', a, z, [x, y, q]), r * pulse, Math.atan2(y, x));
  const flash = (x, p, c) => run('lfFlash', x, x, p, 0, 0, 0, c);
  const leak = (x, u, v, m, n, c) => run('lfLight', x, x, u, v, m, n, c);
  const particles = (x, u, v, m, n, c) => run('lfParticles', x, x, u, v, m, n, c);
  const emulsion = (x, c, u, v, m, n = 0) => run('lfFilm', x, x, u, v, m, n, c);
  const shake = (x, v) =>
    zoom(x, 1 + 1.8 * v * pulse, jitter * v * 0.4, jitter * v, Math.cos(t * 65) * v * pulse * 0.7);
  const fx = (x, u, v, m, n) => run('lfRGB', x, x, u, v, m, n);
  const mid = mix(a, z, smooth(t, 0.37, 0.63)),
    cut = t < 0.5 ? a : z;
  function tree() {
    const engine = engines.get(id);
    if (engine === 'Light')
      return lightRecipe(+id.slice(6), {
        a,
        z,
        q,
        k,
        pulse,
        mid,
        cut,
        jitter,
        bump,
        t,
        run,
        mix,
        smooth,
        blur,
        zoom,
        radial,
        whip,
        flash,
        leak,
        particles,
        emulsion,
        shake,
        spinBlur,
        fx,
      });
    const route = ports.route[id];
    if (route) {
      const first = op(route[0], a, z, route[1]);
      if (engine !== 'Motion') return first;
      const n = route[1][0],
        peak = (4 * t * (1 - t)) ** 5;
      if ([58, 60, 62, 151, 208, 229, 230, 260, 265, 266, 270, 337, 363, 364, 365].includes(n))
        return radial(first, (n === 62 ? 0.16 : n === 270 ? 0.095 : 0.039) * peak);
      if ([22, 24, 27, 33, 165, 234, 290, 393, 420, 451].includes(n))
        return blur(first, (n === 420 ? 0.087 : 0.021) * peak, [22, 24, 165].includes(n) ? Math.PI / 2 : 0);
      return first;
    }
    const fast = t < 0.5 ? 4 * t ** 3 : 1 - 4 * (1 - t) ** 3,
      blend = smooth(t, 0.31, 0.69),
      m = mix(a, z, blend),
      unit = Math.min(w, h);
    switch (id) {
      case 'coverLeft':
      case 'pullRight':
        return op('card', a, z, [q, id === 'coverLeft' ? 1 : 0]);
      case 'whipPan':
      case 'whipTilt': {
        const x = id === 'whipPan';
        return blur(
          op('shiftAB', a, z, [x ? -1 : 0, x ? 0 : 1, fast]),
          ((0.076 * (x ? w : h)) / unit) * pulse,
          x ? 0 : Math.PI / 2,
        );
      }
      case 'zoomIn':
        return radial(mix(zoom(a, 1 + 1.6 * fast), z, blend), 0.035 * pulse);
      case 'zoomOut':
        return radial(mix(a, zoom(z, 2.6 - 1.6 * fast), blend), 0.035 * pulse);
      case 'spin':
      case 'spinBack': {
        const angle = (id === 'spin' ? -1 : 1) * Math.PI * 0.49;
        return blur(mix(zoom(a, 1, angle * fast), zoom(z, 1, angle * (fast - 1)), blend), 0.004 * pulse);
      }
      case 'defocus':
        return blur(m, 0.045 * pulse);
      case 'bokeh':
        return mix(m, op('blurCore', m, m, [0.037, 3]), k);
      case 'streakBlur':
        return blur(mix(a, z, q), ((0.087 * w) / unit) * pulse, 0);
      case 'radialBlur':
        return radial(m, 0.19 * k, 0.36, 0.57);
      case 'pixelate':
        return op('block', m, m, [0.071 * pulse]);
      case 'bloom':
        return op('bloomCore', m, blur(m, 0.05), [k]);
      case 'tiltShift':
        return op('Studio_tiltShift', m, blur(m, 0.047));
      case 'filmRoll': {
        const roll = blur(op('shiftAB', a, z, [0, 1, fast]), ((0.034 * h) / unit) * k, Math.PI / 2);
        return op('Studio_filmRoll', roll, roll);
      }
      default:
        return op('Studio_' + id, a, z);
    }
  }
  function calc(node, level = 0) {
    if (node === a || node === z) return node;
    const { key, x, y, args, color } = node;
    let one = calc(x, level),
      two = one;
    if (y !== x) {
      if (one === canvasGL && y !== a && y !== z) {
        const cache = (branchBuffers[level] ??= newCanvas(w, h));
        if (cache.width !== w || cache.height !== h) {
          cache.width = w;
          cache.height = h;
        }
        const g = cache.getContext('2d');
        g.clearRect(0, 0, w, h);
        g.drawImage(one, 0, 0);
        one = cache;
      }
      two = calc(y, level + 1);
    }
    return renderPair(key, one, two, w, h, t, args, color);
  }
  return calc(tree());
}
