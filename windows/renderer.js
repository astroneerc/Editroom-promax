'use strict';
const $ = (s) => document.querySelector(s),
  $$ = (s) => Array.from(document.querySelectorAll(s));
const clamp = (x, a, b) => Math.max(a, Math.min(b, x)),
  rgba = (hex) => ({
    r: parseInt(hex.slice(0, 2), 16) / 255,
    g: parseInt(hex.slice(2, 4), 16) / 255,
    b: parseInt(hex.slice(4), 16) / 255,
    a: 1,
  });
const hex = (col) =>
  '#' +
  ['r', 'g', 'b']
    .map((k) =>
      Math.round(clamp(col?.[k] ?? 1, 0, 1) * 255)
        .toString(16)
        .padStart(2, '0'),
    )
    .join('');
const newCanvas = (w, h) => {
  const c = document.createElement('canvas');
  c.width = w;
  c.height = h;
  return c;
};
const fxMap = new Map(data.fx.map((f) => [f.id, f])),
  inks = new Map(data.ink.map((f) => [f.name, f])),
  looks = new Map(data.looks.map((f) => [f.name, f]));
const season = [
  'snow',
  'sakura',
  'leak',
  'gold',
  'prism',
  'glitch',
  'waves',
  'dust',
  'bubble',
  'confetti',
  'hearts',
  'trail',
];
const anim = {
  fade: '淡化',
  zoomIn: '放大',
  zoomOut: '缩小',
  focus: '虚焦',
  rise: '浮现',
  spring: '弹跳',
  slideLeft: '向左滑动',
  slideRight: '向右滑动',
  slideUp: '向上滑动',
  slideDown: '向下滑动',
  tilt: '旋入',
  shutter: '上下展开',
  openX: '左右展开',
  sweep: '向右擦除',
  backSweep: '向左擦除',
  spinLeft: '逆时针旋转',
  spinRight: '顺时针旋转',
  drop: '下落回弹',
  pop: '砰然放大',
  hop: '蹦跳',
  roll: '滚动',
  diagonal: '斜向飞移',
  squash: '横向弹性',
  stretch: '纵向弹性',
  flash: '曝光',
  mosaic: '像素化',
  fold: '折叠',
  fling: '甩动',
};
const canvasGL = newCanvas(2, 2);
const gl = canvasGL.getContext('webgl2', {
  preserveDrawingBuffer: true,
  antialias: false,
  premultipliedAlpha: false,
});
const shaders = new Map();
let tex;
if (gl) {
  tex = gl.createTexture();
  gl.bindTexture(gl.TEXTURE_2D, tex);
  for (const [p, v] of [
    [gl.TEXTURE_MIN_FILTER, gl.LINEAR],
    [gl.TEXTURE_MAG_FILTER, gl.LINEAR],
    [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE],
    [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE],
  ])
    gl.texParameteri(gl.TEXTURE_2D, p, v);
  gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, true);
}
function effectBody(id) {
  const raw = fxMap.get(id)?.raw;
  if (raw)
    return raw
      .replaceAll('sample(src,samplerTransform(src,box.xy+clamp(', 'getPixel(clamp(')
      .replaceAll('s-0.5)))', 's-0.5)/s)')
      .replace(/\binput\b/g, 'texInput');
  const bl = 'vec3 b=blurAt(uv,0.023);',
    edge =
      'vec3 gx=getPixel(uv+vec2(1.6,0.0)/s).rgb-getPixel(uv-vec2(1.6,0.0)/s).rgb;vec3 gy=getPixel(uv+vec2(0.0,1.6)/s).rgb-getPixel(uv-vec2(0.0,1.6)/s).rgb;float e=clamp(length(abs(gx)+abs(gy))*1.25,0.0,1.0);';
  const map = {
    soft: bl + 'rgb=b;',
    pixels: 'float m=max(1.0,w*0.04*k);rgb=getPixel((floor(uv*s/m)+0.5)*m/s).rgb;',
    sharpen: 'rgb=c.rgb+(c.rgb-blurAt(uv,0.003))*2.3;',
    edge: edge + 'rgb=vec3(e);',
    vignette: 'rgb*=1.0-0.91*smoothstep(0.21,0.68,length(uv-0.5));',
    shift: bl + 'rgb=mix(rgb,b,smoothstep(0.09,0.30,abs(uv.y-0.5)));',
    focus: bl + 'rgb=mix(rgb,b,smoothstep(0.14,0.5,r));',
    radial: 'rgb=vec3(0.0);for(int i=0;i<16;i++)rgb+=getPixel(uv-(uv-0.5)*float(i)*0.012).rgb/16.0;',
    spinblur:
      'rgb=vec3(0.0);for(int i=0;i<21;i++)rgb+=getPixel(uv+(float(i)-10.0)*vec2(0.004,0.001)).rgb/21.0;',
    shake: 'return getPixel(uv+0.008*k*vec2(sin(t*43.0)+sin(t*85.0),sin(t*32.0)+cos(t*73.0)));',
    quake: 'return getPixel(uv+0.028*k*vec2(sin(t*43.0)+sin(t*85.0),sin(t*32.0)+cos(t*73.0)));',
    beat: 'return getPixel(0.5+(uv-0.5)/(1.0+0.35*exp(-7.5*fract(t))*k));',
    pulse:
      'float x=fract(t);float v=exp(-pow(abs((x-0.20)*19.0),2.0))+0.56*exp(-pow(abs((x-0.40)*14.0),2.0));return getPixel(0.5+(uv-0.5)/(1.0+0.2*k*v));',
    swing: 'float a=k*0.085*sin(t*3.8);return getPixel(0.5+mat2(cos(a),sin(a),-sin(a),cos(a))*q*w/s);',
    push: 'return getPixel(0.5+(uv-0.5)/(1.0+0.22*k*(1.0-cos(1.9*t))));',
    ghost: 'rgb=mix(rgb,getPixel(0.5+(uv-0.5)/(1.0+0.83*fract(t))).rgb,0.64*(1.0-fract(t)));',
    triple: 'return getPixel(0.5+(uv-0.5)/(1.0+0.15*k*floor(fract(t)*3.0)));',
    flash: 'rgb=mix(rgb,vec3(1.0),exp(-6.0*fract(t)));',
    bloom: bl + 'rgb+=max(vec3(0.0),b-0.24)*0.8;',
    haze: bl + 'rgb+=(1.0-rgb)*b*0.75;',
    diffusion: bl + 'rgb=mix(rgb,0.16+b*0.84,0.44);',
    sepia: 'rgb=l*vec3(1.19,0.99,0.76);',
    neon: edge + 'rgb=(c.rgb+vec3(0.18,0.49,0.86))*e*1.56;',
    bulge: 'return getPixel(uv-(uv-0.5)*0.53*k*(1.0-smoothstep(0.0,0.75,r)));',
    lens: 'return getPixel(uv-(uv-0.5)*0.65*k*(1.0-smoothstep(0.12,0.23,r)));',
    twirl:
      'float a=3.2*k*sin(2.0*t)*(1.0-smoothstep(0.0,0.62,r));return getPixel(0.5+mat2(cos(a),sin(a),-sin(a),cos(a))*q*w/s);',
    comic: edge + 'rgb=floor(rgb*5.0+0.5)/5.0*(1.0-e);',
    poster: 'rgb=floor(rgb*3.0+0.5)/3.0;',
    dots: 'rgb=vec3(smoothstep(0.42*(1.0-l),0.46*(1.0-l)+0.04,length(fract(q*82.0)-0.5)));',
    pencil: edge + 'rgb=vec3((0.81+0.19*l)*(1.0-e*0.83));',
    ink: edge + 'rgb=vec3(1.0-step(0.195,e));',
    classic: 'rgb=texture(classicMap,(clamp(rgb,0.0,1.0)*16.0+0.5)/17.0).rgb;',
    grade:
      'rgb*=exp2(v1.x);rgb+=vec3(v1.w*0.0024,-v2.x*0.002,-v1.w*0.0024);float lum=clamp(dot(rgb,vec3(.2126,.7152,.0722)),0.0,1.0);rgb+=mix(shadowT,lightT,lum)*0.01;rgb=(rgb-0.5)*(1.0+v1.y*0.012)+0.5;rgb=mix(rgb,vec3(1.0),v2.y*0.01);rgb=mix(vec3(dot(rgb,vec3(.2126,.7152,.0722))),rgb,1.0+v1.z*0.01);',
  };
  if (!map[id]) throw Error('未知效果 ' + id);
  return map[id];
}
function shader(id) {
  if (shaders.has(id)) return shaders.get(id);
  if (!gl) throw Error('当前设备未启用 WebGL 2，无法使用该特效。');
  const p = gl.createProgram();
  const compile = (type, code) => {
    const s = gl.createShader(type);
    gl.shaderSource(s, '#version 300 es\n' + code);
    gl.compileShader(s);
    if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw Error(id + ' ' + gl.getShaderInfoLog(s));
    gl.attachShader(p, s);
    gl.deleteShader(s);
  };
  compile(
    gl.VERTEX_SHADER,
    'void main(){vec2 xy=vec2(float((gl_VertexID<<1)&2),float(gl_VertexID&2));gl_Position=vec4(xy*2.0-1.0,0.0,1.0);}',
  );
  compile(
    gl.FRAGMENT_SHADER,
    `precision highp float;
 uniform sampler2D img;uniform highp sampler3D classicMap; uniform float k,t; uniform vec2 s;
 uniform vec4 v1; uniform vec2 v2; uniform vec3 shadowT,lightT;
 out vec4 result;
 vec4 getPixel(vec2 u){return texture(img,u);}
 vec3 blurAt(vec2 u,float amt){
   vec3 a=vec3(0.0);float f=0.0;
   for(int i=0;i<26;i++){
    float n=float(i);float ang=2.399963*n;float d=sqrt(n/26.0);float weight=1.1-d;
    a+=getPixel(u+vec2(cos(ang),sin(ang))*d*amt*min(s.x,s.y)/s).rgb*weight; f+=weight;
   }
   return a/f;
 }
 vec4 processFrame(){
    vec2 uv=gl_FragCoord.xy/s;
    float w=min(s.x,s.y);vec2 q=(uv-0.5)*s/w;float r=length(q);float aa=1.0/w;
    vec4 c=getPixel(uv);float l=dot(c.rgb,vec3(.2126,.7152,.0722));vec3 rgb=c.rgb;
    ${effectBody(id)}
    return vec4(mix(c.rgb,rgb,k),c.a);
 }
 void main(){result=processFrame();}`,
  );
  gl.linkProgram(p);
  if (!gl.getProgramParameter(p, gl.LINK_STATUS)) throw Error(gl.getProgramInfoLog(p));
  shaders.set(id, p);
  return p;
}
function pass(src, id, amount, time = 0, v = null) {
  if (!amount) return src;
  const p = shader(id),
    w = src.width,
    h = src.height;
  if (canvasGL.width !== w || canvasGL.height !== h) {
    canvasGL.width = w;
    canvasGL.height = h;
  }
  gl.viewport(0, 0, w, h);
  gl.useProgram(p);
  const loc = (n) => gl.getUniformLocation(p, n);
  gl.uniform2f(loc('s'), w, h);
  gl.uniform1f(loc('t'), time);
  gl.uniform1f(loc('k'), clamp(amount, 0, 1));
  if (id === 'classic') {
    gl.activeTexture(gl.TEXTURE2);
    gl.bindTexture(gl.TEXTURE_3D, cubeTexture(v));
    gl.uniform1i(loc('classicMap'), 2);
    gl.activeTexture(gl.TEXTURE0);
  } else if (v) {
    gl.uniform4fv(loc('v1'), v.slice(0, 4));
    gl.uniform2fv(loc('v2'), v.slice(4, 6));
    gl.uniform3fv(loc('shadowT'), v.slice(6, 9));
    gl.uniform3fv(loc('lightT'), v.slice(9, 12));
  }
  gl.bindTexture(gl.TEXTURE_2D, tex);
  gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, true);
  gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, src);
  gl.drawArrays(gl.TRIANGLES, 0, 3);
  return canvasGL;
}
function setInk(s, id) {
  const item = inks.get(id);
  if (!item) {
    const base = s.studioBase;
    if (base)
      try {
        const old = JSON.parse(
          new TextDecoder().decode(Uint8Array.from(atob(base), (ch) => ch.charCodeAt(0))),
        );
        for (const k of ['color', 'bold', 'fontName', 'outline', 'shadow']) s[k] = old[k];
      } catch {}
    delete s.studioBase;
    delete s.studioInk;
    return;
  }
  if (!s.studioInk)
    s.studioBase = btoa(
      String.fromCharCode(...new TextEncoder().encode(JSON.stringify({ ...s, string: '' }))),
    );
  s.studioInk = id;
  s.fontName = item.font || 'PingFang SC';
  s.bold = !item.font.endsWith('Regular');
  s.color = rgba(item.fill);
  s.outline =
    item.edge === '-' ? undefined : { on: true, width: (s.size * item.weight) / 100, color: rgba(item.edge) };
  s.shadow = ['shadow', 'glow', 'lift'].includes(item.mode)
    ? {
        on: true,
        color: rgba(item.accent),
        opacity: 0.87,
        blur: s.size * (item.mode === 'glow' ? 0.36 : item.mode === 'lift' ? 0.02 : 0.115),
        distance: s.size * (item.mode === 'glow' ? 0 : 0.06),
      }
    : undefined;
}
function lettering(ctx, s, w, h) {
  const it = inks.get(s.studioInk),
    pt = clamp((s.size * h) / 1080, 1, h * 1.8),
    m = it?.mode,
    a = '#' + (it?.accent || '111111'),
    edge = s.outline?.on ? (s.outline.width * h) / 1080 : 0;
  const font = /Kaiti/i.test(s.fontName)
    ? 'KaiTi, STKaiti, serif'
    : /Songti/i.test(s.fontName)
      ? 'SimSun, "Songti SC", serif'
      : s.fontName === 'Apple Color Emoji'
        ? '"Segoe UI Emoji","Apple Color Emoji",sans-serif'
        : '"Microsoft YaHei UI","PingFang SC",sans-serif';
  ctx.save();
  ctx.font = (s.bold ? 'bold ' : '') + pt + 'px ' + font;
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.lineJoin = 'round';
  if (s.tracking) ctx.letterSpacing = (pt * s.tracking) / 100 + 'px';
  const lines = [];
  for (const str of s.string.split('\n')) {
    let line = '';
    for (const char of str) {
      if (line && ctx.measureText(line + char).width > w * 0.93) {
        lines.push(line);
        line = '';
      }
      line += char;
    }
    lines.push(line);
  }
  let tw = Math.max(...lines.map((x) => ctx.measureText(x).width)),
    th = lines.length * pt * 1.23;
  const draw = (fill, stroke, size = 0, x = 0, y = 0) => {
    ctx.fillStyle = fill;
    ctx.strokeStyle = stroke || fill;
    ctx.lineWidth = Math.max(0.1, size * 2);
    lines.forEach((text, i) => {
      const dy = (i - (lines.length - 1) / 2) * pt * 1.23 + y;
      if (size) ctx.strokeText(text, x, dy);
      ctx.fillText(text, x, dy);
    });
  };
  if (['pill', 'bubble', 'bar', 'plate', 'underline'].includes(m)) {
    const width = tw + pt * 0.45,
      r = m === 'pill' ? th / 2 : m === 'bubble' ? pt * 0.29 : pt * 0.04;
    ctx.fillStyle = a;
    ctx.beginPath();
    ctx.roundRect(
      -width / 2,
      m === 'underline' ? th / 2 - 0.39 * pt : -th / 2,
      width,
      m === 'underline' ? 0.36 * pt : th,
      r,
    );
    ctx.fill();
    if (m === 'bubble') {
      ctx.beginPath();
      ctx.moveTo(-width * 0.18, th / 2 - 1);
      ctx.lineTo(-width * 0.28, th / 2 + pt * 0.23);
      ctx.lineTo(-width * 0.01, th / 2 - 1);
      ctx.fill();
    }
    if (m === 'bar') {
      ctx.fillStyle = '#fff';
      ctx.fillRect(-width / 2, -th / 2, pt * 0.063, th);
    }
  }
  if (m === 'depth') for (let i = 6; i > 0; i--) draw(a, a, edge + pt * 0.01, pt * i * 0.016, pt * i * 0.024);
  if (m === 'double') draw(a, a, edge + pt * 0.06);
  if (m === 'split') draw('#07e9ff', '#07e9ff', edge, -pt * 0.065, -pt * 0.03);
  if (m === 'offset' || m === 'split') draw(a, a, edge, pt * 0.09, pt * 0.055);
  if (s.shadow?.on) {
    const rad = ((s.shadow.angle ?? 180) * Math.PI) / 180;
    ctx.shadowColor =
      hex(s.shadow.color) +
      Math.round(255 * clamp(s.shadow.opacity ?? 1, 0, 1))
        .toString(16)
        .padStart(2, '0');
    ctx.shadowBlur = Math.min(90, (s.shadow.blur * h) / 1080);
    ctx.shadowOffsetY = (-Math.cos(rad) * s.shadow.distance * h) / 1080;
    ctx.shadowOffsetX = (Math.sin(rad) * s.shadow.distance * h) / 1080;
  }
  ctx.globalAlpha *= clamp(s.color?.a ?? 1, 0, 1);
  let fill = hex(s.color);
  if (it && it.bottom !== '-') {
    const gradient = ctx.createLinearGradient(0, -th * 0.36, 0, th * 0.36);
    gradient.addColorStop(0, fill);
    gradient.addColorStop(1, '#' + it.bottom);
    fill = gradient;
  }
  draw(fill, hex(s.outline?.color), edge);
  ctx.restore();
}
function motion(g, c, time, w, h) {
  const t = time - c.start,
    span = c.duration,
    z = Math.min(w, h);
  let x = 0,
    y = 0,
    sc = 1,
    sx = 1,
    sy = 1,
    rot = 0;
  g.globalAlpha *= clamp(Math.min(c.fadeIn ? t / c.fadeIn : 1, c.fadeOut ? (span - t) / c.fadeOut : 1), 0, 1);
  if (c.studioLoop) {
    let a = (2 * Math.PI * t) / Math.max(0.1, c.studioLoop.period),
      si = Math.sin(a),
      co = Math.cos(a);
    switch (c.studioLoop.key) {
      case '呼吸':
        sc += 0.044 * (1 - co);
        break;
      case '悬浮':
        y = -0.039 * z * si;
        break;
      case '左右摇摆':
        x = 0.058 * z * si;
        break;
      case '钟摆':
        rot = -0.14 * si;
        break;
      case '蹦跳':
        y = -0.08 * z * Math.abs(Math.sin(a / 2));
        break;
      case '旋转':
        rot = a;
        break;
      case '闪烁':
        g.globalAlpha *= 0.6 + 0.4 * co;
        break;
      case '轻震':
        x = 0.01 * z * Math.sin(7 * a);
        y = -0.007 * z * Math.sin(11 * a);
        break;
      case '波浪':
        rot = -0.087 * si;
        y = -0.05 * z * Math.sin(2 * a);
        break;
      case '律动':
        sc += 0.11 * Math.pow(Math.max(0, co), 4);
        rot = 0.05 * si;
        break;
      case '心动':
        sc += 0.083 * Math.pow(Math.max(0, co), 12) + 0.048 * Math.pow(Math.max(0, Math.cos(a - 1.28)), 12);
        break;
      case '绕圈':
        x = 0.038 * z * co;
        y = -0.038 * z * si;
    }
  }
  for (const [ef, incoming] of [
    [c.animationIn, true],
    [c.animationOut, false],
  ]) {
    if (!ef?.duration) continue;
    const total = (c.animationIn?.duration || 0) + (c.animationOut?.duration || 0);
    const p = clamp((incoming ? t : span - t) / (ef.duration * (total > span ? span / total : 1)), 0, 1);
    if (p >= 1) continue;
    const v = p * p * (3 - 2 * p),
      q = 1 - v,
      travel = (incoming ? -1 : 1) * q;
    const solid = [
      'shutter',
      'openX',
      'sweep',
      'backSweep',
      'slideLeft',
      'slideRight',
      'slideUp',
      'slideDown',
      'roll',
    ];
    g.globalAlpha *= solid.includes(ef.kind)
      ? 1
      : ef.kind === 'spring'
        ? Math.min(1, 3 * p)
        : ef.kind === 'pop'
          ? Math.min(1, 2 * p)
          : ef.kind === 'drop'
            ? Math.min(1, 4 * p)
            : v;
    const crop = (a, b, c, d) => {
      g.beginPath();
      g.rect(a, b, c, d);
      g.clip();
    };
    switch (ef.kind) {
      case 'zoomIn':
        sc *= 1 + 0.34 * travel;
        break;
      case 'zoomOut':
        sc *= 1 - 0.34 * travel;
        break;
      case 'spring':
        sc *= 1 + 0.82 * (p - 1) ** 2 * (2.45 * (p - 1) + 1.45);
        break;
      case 'rise':
        y += 0.13 * q * h;
        break;
      case 'slideLeft':
        x -= travel * w;
        break;
      case 'slideRight':
        x += travel * w;
        break;
      case 'slideUp':
        y -= travel * h;
        break;
      case 'slideDown':
        y += travel * h;
        break;
      case 'tilt':
        rot -= travel * 0.33;
        sc *= 1 - 0.35 * q;
        break;
      case 'shutter':
        crop(0, (q * h) / 2, w, h * v);
        break;
      case 'openX':
        crop((q * w) / 2, 0, w * v, h);
        break;
      case 'sweep':
        crop(0, 0, w * v, h);
        break;
      case 'backSweep':
        crop(w * q, 0, w * v, h);
        break;
      case 'spinLeft':
      case 'spinRight':
        rot += (ef.kind === 'spinLeft' ? -1 : 1) * travel * 4.8;
        sc *= 0.2 + 0.8 * v;
        break;
      case 'drop':
        y -= (1 - p) ** 2 * Math.abs(Math.cos(p * 6.1)) * h;
        break;
      case 'pop':
        sc *= 1 + 1.9 * q;
        break;
      case 'hop':
        y -= 0.22 * h * Math.sin(3 * p * Math.PI) * q;
        break;
      case 'roll':
        x += travel * w;
        rot += travel * 6.28;
        break;
      case 'diagonal':
        x += travel * w;
        y -= travel * h;
        break;
      case 'squash':
        sx = Math.max(0.01, 1 - (1 - p) ** 2 * Math.cos(8 * p));
        sy = 1 + q * 0.16;
        break;
      case 'stretch':
        sy = Math.max(0.01, 1 - (1 - p) ** 2 * Math.cos(8 * p));
        sx = 1 + q * 0.16;
        break;
      case 'fold':
        sy = v;
        y -= (q * h) / 2;
        break;
      case 'fling':
        x += travel * w * 0.55;
        rot = -0.27 * travel;
        y += q * h * 0.12;
        break;
      case 'focus':
        g.filter = 'blur(' + q * z * 0.023 + 'px)';
        break;
      case 'flash':
        g.filter = 'brightness(' + (1 + q * 4) + ')';
        break;
    }
  }
  let tx = c.kind === 'text' ? c.text.x : 0.5 + (c.transform?.x || 0),
    ty = c.kind === 'text' ? c.text.y : 0.5 + (c.transform?.y || 0);
  g.translate(tx * w + x, ty * h + y);
  g.rotate(rot + ((c.transform?.studioTurns || 0) * Math.PI) / 2);
  sc *= c.transform?.scale || 1;
  g.scale(sx * sc * (c.transform?.studioFlipX ? -1 : 1), sy * sc * (c.transform?.studioFlipY ? -1 : 1));
}

const scratch = newCanvas(2, 2),
  scratchCtx = scratch.getContext('2d', { willReadFrequently: false });
function scene(ctx, w, h, c, src, t) {
  ctx.save();
  motion(ctx, c, t, w, h);
  if (c.kind === 'text') {
    const progress = Math.max(
      0,
      c.animationIn?.kind === 'mosaic' ? 1 - (t - c.start) / c.animationIn.duration : 0,
      c.animationOut?.kind === 'mosaic' ? 1 - (c.start + c.duration - t) / c.animationOut.duration : 0,
    );
    if (progress > 0 && gl) {
      if (scratch.width !== w || scratch.height !== h) {
        scratch.width = w;
        scratch.height = h;
      }
      scratchCtx.clearRect(0, 0, w, h);
      scratchCtx.save();
      scratchCtx.translate(w / 2, h / 2);
      lettering(scratchCtx, c.text, w, h);
      scratchCtx.restore();
      ctx.drawImage(pass(scratch, 'pixels', progress), -w / 2, -h / 2, w, h);
    } else lettering(ctx, c.text, w, h);
    ctx.restore();
    return;
  }
  if (c.kind !== 'solid' && !src) {
    ctx.restore();
    return;
  }
  const iw = src?.videoWidth || src?.naturalWidth || src?.width || w,
    ih = src?.videoHeight || src?.naturalHeight || src?.height || h;
  const rotated = (c.transform?.studioTurns || 0) % 2;
  const factor = (c.transform?.studioFill ? Math.max : Math.min)(
    w / (rotated ? ih : iw),
    h / (rotated ? iw : ih),
  );
  const dw = Math.max(1, Math.round(iw * factor)),
    dh = Math.max(1, Math.round(ih * factor));
  if (scratch.width !== dw || scratch.height !== dh) {
    scratch.width = dw;
    scratch.height = dh;
  }
  const g = scratchCtx;
  g.clearRect(0, 0, dw, dh);
  if (c.kind === 'solid') {
    ctx.globalAlpha *= clamp(c.color?.a ?? 1, 0, 1);
    g.fillStyle = hex(c.color);
    g.fillRect(0, 0, dw, dh);
  } else g.drawImage(src, 0, 0, dw, dh);
  let frame = scratch;
  const time = clamp(t - c.start, 0, c.duration),
    progress = time / c.duration;
  if (gl) {
    for (const f of c.studioPasses || []) {
      const a = f.start ?? 0,
        b = f.end ?? 1;
      if (f.on === false || !fxMap.has(f.key) || progress < a || progress > b) continue;
      const initial = f.fromAmount ?? f.amount;
      const value = initial + ((f.amount - initial) * (progress - a)) / Math.max(0.00001, b - a);
      frame = pass(frame, f.key, value / 100, (time - a * c.duration) * (f.speed ?? 1));
    }
    if (c.grade && !c.grade.off) {
      const gr = c.grade,
        item = looks.get(gr.look);
      if (item)
        frame = pass(
          frame,
          item.cube ? 'classic' : 'grade',
          gr.lookIntensity ?? 1,
          0,
          item.cube ? item.name : item.values,
        );
      if (gr.exposure || gr.contrast || gr.saturation || gr.temperature || gr.tint)
        frame = pass(frame, 'grade', 1, 0, [
          gr.exposure || 0,
          gr.contrast || 0,
          gr.saturation || 0,
          gr.temperature || 0,
          gr.tint || 0,
          0,
          0,
          0,
          0,
          0,
          0,
          0,
        ]);
    }
    for (const [ef, pos] of [
      [c.animationIn, time],
      [c.animationOut, c.duration - time],
    ])
      if (ef?.kind === 'mosaic' && pos < ef.duration) frame = pass(frame, 'pixels', 1 - pos / ef.duration);
  }
  ctx.drawImage(frame, -dw / 2, -dh / 2, dw, dh);
  ctx.restore();
}
const layers = [newCanvas(2, 2), newCanvas(2, 2), newCanvas(2, 2)];
function transition(ctx, a, b, w, h, kind, v) {
  if (v <= 0 || v >= 1) {
    ctx.drawImage(v <= 0 ? a : b, 0, 0);
    return;
  }
  if (gl && engines.has(kind) && !native2D.has(kind) && !kind.startsWith('season')) {
    ctx.drawImage(studioPair(kind, a, b, w, h, v), 0, 0);
    return;
  }
  const p = v * v * (3 - 2 * v);
  const z = layers[2];
  if (z.width !== w || z.height !== h) {
    z.width = w;
    z.height = h;
  }
  const g = z.getContext('2d');
  g.clearRect(0, 0, w, h);
  g.save();
  if (kind === 'dipToBlack' || kind === 'dipToWhite') {
    g.fillStyle = kind === 'dipToBlack' ? '#000' : '#fff';
    g.fillRect(0, 0, w, h);
    g.globalAlpha = Math.abs(1 - 2 * v);
    g.drawImage(v < 0.5 ? a : b, 0, 0);
  } else if (kind.startsWith('slide')) {
    let dx = kind === 'slideLeft' ? -w : kind === 'slideRight' ? w : 0,
      dy = kind === 'slideUp' ? -h : kind === 'slideDown' ? h : 0;
    g.drawImage(a, Math.round(dx * p), Math.round(dy * p));
    g.drawImage(b, Math.round(dx * (p - 1)), Math.round(dy * (p - 1)));
  } else if (['wipe', 'iris', 'diamond', 'split', 'letterbox'].includes(kind)) {
    g.drawImage(a, 0, 0);
    g.beginPath();
    if (kind === 'iris') g.arc(w / 2, h / 2, (p * Math.hypot(w, h)) / 2, 0, Math.PI * 2);
    if (kind === 'diamond') {
      g.moveTo(w / 2 - w * p, h / 2);
      g.lineTo(w / 2, h / 2 - h * p);
      g.lineTo(w / 2 + w * p, h / 2);
      g.lineTo(w / 2, h / 2 + h * p);
      g.closePath();
    }
    if (kind === 'split') g.rect((w * (1 - p)) / 2, 0, w * p, h);
    if (kind === 'wipe') g.rect(0, 0, w * p, h);
    if (kind === 'letterbox') g.rect(0, (h * (1 - p)) / 2, w, h * p);
    g.clip();
    g.clearRect(0, 0, w, h);
    g.drawImage(b, 0, 0);
  } else {
    const alpha = kind === 'dissolve' ? v : p;
    g.globalAlpha = 1 - alpha;
    g.drawImage(a, 0, 0);
    g.globalCompositeOperation = 'lighter';
    g.globalAlpha = alpha;
    g.drawImage(b, 0, 0);
  }
  g.restore();
  const fx = kind.startsWith('season') ? season[Number(kind.slice(6))] : null;
  ctx.drawImage(gl && fx ? pass(z, fx, 4 * p * (1 - p), v * 1.4) : z, 0, 0);
}
function compose(canvas, t, get) {
  const w = canvas.width,
    h = canvas.height,
    ctx = canvas.getContext('2d');
  ctx.fillStyle = '#000';
  ctx.fillRect(0, 0, w, h);
  for (const tr of P.videoTracks) {
    if (tr.hidden) continue;
    const clips = P.clips
      .filter((c) => c.trackID === tr.id && !c.studioHidden)
      .sort((a, b) => a.start - b.start);
    let inPair = false;
    for (let i = 1; i < clips.length; i++) {
      const a = clips[i - 1],
        b = clips[i],
        ef = b.transitionIn;
      if (!ef || Math.abs(a.start + a.duration - b.start) > 0.001) continue;
      const dur = Math.min(a.duration, b.duration, ef.duration),
        v = (t - b.start) / dur + 0.5;
      if (!(v >= 0 && v < 1)) continue;
      [a, b].forEach((c, j) => {
        const img = layers[j];
        if (img.width !== w || img.height !== h) {
          img.width = w;
          img.height = h;
        }
        const g = img.getContext('2d');
        g.clearRect(0, 0, w, h);
        scene(g, w, h, c, get(c), clamp(t, c.start, c.start + c.duration - 0.0001));
      });
      transition(ctx, layers[0], layers[1], w, h, ef.kind, v);
      inPair = true;
      break;
    }
    if (!inPair)
      for (const c of clips)
        if (t >= c.start - 1e-7 && t < c.start + c.duration - 1e-7) scene(ctx, w, h, c, get(c), t);
  }
}
function visibleAt(t) {
  const bag = new Set();
  for (const tr of P.videoTracks) {
    if (tr.hidden) continue;
    const cs = P.clips
      .filter((c) => c.trackID === tr.id && !c.studioHidden)
      .sort((a, b) => a.start - b.start);
    cs.forEach((c, i) => {
      if (t >= c.start - 1e-7 && t < c.start + c.duration - 1e-7) bag.add(c);
      const prev = cs[i - 1];
      if (
        prev &&
        c.transitionIn &&
        Math.abs(prev.start + prev.duration - c.start) < 0.001 &&
        Math.abs(c.start - t) <= c.transitionIn.duration / 2
      ) {
        bag.add(prev);
        bag.add(c);
      }
    });
  }
  return [...bag];
}
function samplePicture() {
  const c = newCanvas(320, 180),
    g = c.getContext('2d'),
    sky = g.createLinearGradient(20, 0, 15, 144);
  sky.addColorStop(0, '#274974');
  sky.addColorStop(0.53, '#ed9679');
  sky.addColorStop(0.84, '#ffcf83');
  sky.addColorStop(1, '#f3a981');
  g.fillStyle = sky;
  g.fillRect(0, 0, 320, 180);
  g.fillStyle = '#fff4c4';
  g.beginPath();
  g.arc(197, 82, 37, 0, Math.PI * 2);
  g.fill();
  for (let i = 0; i < 4; i++) {
    g.beginPath();
    g.moveTo(0, 180);
    for (let x = 0; x <= 320; x += 2)
      g.lineTo(
        x,
        99 +
          18 * i +
          14 * Math.sin(x * 0.016 + i) +
          10 * Math.cos(x * 0.039 + i * 2) +
          5 * Math.sin(x * 0.084) +
          Math.sin(x * 0.51),
      );
    g.lineTo(320, 180);
    g.fillStyle = ['#a2606b', '#6f526b', '#3d4764', '#1b2e45'][i];
    g.fill();
  }
  return c;
}
const sample = samplePicture();
function drawThumb(canvas, type, it, t = null) {
  // Choose a visible poster frame, including for clips that slide off screen.
  if (t === null) t = type !== 'motion' ? 0.36 : it.loop ? 0.23 : it.category === '出场' ? 0.31 : 0.52;
  const x = canvas.getContext('2d'),
    w = canvas.width,
    h = canvas.height;
  x.clearRect(0, 0, w, h);
  if (type === 'ink' || type === 'stickers') {
    const s = titleStyle(type === 'ink' ? '花字' : it.mark);
    s.size = s.string.length >= 4 ? 300 : 440;
    if (type === 'ink' || it.style) setInk(s, it.style || it.name);
    else s.fontName = 'Apple Color Emoji';
    x.save();
    x.translate(w / 2, h / 2);
    lettering(x, s, w, h);
    x.restore();
  } else if (type === 'eq') {
    for (let i = 0; i < 23; i++) {
      const height =
        36 + Math.sin(i * 5) * 11 + [it.eq.bass, it.eq.mid, it.eq.treble][Math.floor(i / 8)] * 2.3;
      x.fillStyle = '#80d8b8';
      x.fillRect(15 + i * 7, (h - height) / 2, 4, height);
    }
  } else if (type === 'transition') {
    const b = newCanvas(w, h),
      g = b.getContext('2d');
    g.fillStyle = '#237f87';
    g.fillRect(0, 0, w, h);
    g.fillStyle = '#b6f1d8';
    g.beginPath();
    g.arc(w / 3, h / 2, h * 0.28, 0, Math.PI * 2);
    g.fill();
    const a = newCanvas(w, h);
    a.getContext('2d').drawImage(sample, 0, 0, w, h);
    transition(x, a, b, w, h, it.id, t % 1);
  } else if (type === 'motion') {
    const c = { kind: 'text', text: titleStyle('Aa'), duration: 3, start: 0 };
    c.text.size = 540;
    c.text.color = rgba('ffa571');
    if (it.loop) c.studioLoop = { key: it.name, period: 1.1 };
    else c[it.category === '入场' ? 'animationIn' : 'animationOut'] = { kind: it.id, duration: 0.8 };
    scene(x, w, h, c, null, it.category === '出场' ? 2.18 + (t % 0.82) : t % 1.18);
  } else {
    const img =
      type === 'fx'
        ? pass(sample, it.id, 0.9, t)
        : pass(sample, it.cube ? 'classic' : 'grade', 1, 0, it.cube ? it.name : it.values);
    x.drawImage(img, 0, 0, w, h);
  }
}
