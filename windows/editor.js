'use strict';
const esc = (s) =>
  String(s ?? '').replace(
    /[&<>"']/g,
    (k) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[k],
  );
const icon = (id) => `<svg aria-hidden="true"><use href="#ico-${id}"></use></svg>`;
const button = (act, img, text = '', tip = text) =>
  `<button data-act="${act}" title="${esc(tip)}">${img ? icon(img) : ''}${esc(text)}</button>`;
const id = () => crypto.randomUUID().toUpperCase(),
  track = (kind) => ({
    id: id(),
    kind,
    locked: false,
    muted: false,
    hidden: false,
    solo: false,
    gainDB: 0,
    duckDB: -12,
  });
const titleStyle = (str = '输入文字') => ({
  string: str,
  size: 110,
  fontName: 'PingFang SC',
  bold: true,
  x: 0.5,
  y: 0.5,
  color: rgba('ffffff'),
});
const newProject = () => ({
  videoTracks: [track('video'), track('video')],
  audioTracks: [track('audio')],
  width: 1920,
  height: 1080,
  settingsLocked: true,
  fps: 30,
  clips: [],
  assets: [],
});
let P = newProject(),
  cursor = 0,
  selection = null,
  tab = 'media',
  scale = 68,
  historyBack = [],
  historyNext = [],
  dirty = false,
  playing = false,
  encoding = false,
  drag = null,
  operation = null,
  ready = false,
  baseTime = 0,
  baseClock = 0,
  ticker,
  toastTimer,
  currentURL;
const pool = new Map(),
  videos = new Map(),
  screenCanvas = $('#screen'),
  files = $('#files');
const active = () => P.clips.find((c) => c.id === selection),
  tracks = () => [...P.videoTracks, ...P.audioTracks],
  trOf = (c) => tracks().find((t) => t.id === c?.trackID),
  assetOf = (c) => P.assets.find((a) => a.id === c?.assetID);
const linked = (c) => (c ? P.clips.filter((x) => x.id === c.id || (c.linkID && x.linkID === c.linkID)) : []);
const length = () => P.clips.reduce((n, c) => Math.max(n, c.start + c.duration), 0);
const frame = (t) => Math.round(t * P.fps) / P.fps,
  fmt = (n) => String(n | 0).padStart(2, '0');
function tc(t) {
  const n = Math.max(0, Math.round(t * P.fps));
  const f = Math.round(P.fps);
  return [Math.floor(n / (3600 * f)), Math.floor(n / (60 * f)) % 60, Math.floor(n / f) % 60, n % f]
    .map(fmt)
    .join(':');
}
const nameOf = (c) =>
  c.kind === 'solid' ? '纯色背景' : c.kind === 'text' ? c.text.string : assetOf(c)?.name || '素材离线';
const visual = (c) => c && ['video', 'image', 'solid'].includes(c.kind);
function say(msg) {
  $('#note').textContent = msg;
  const el = $('#toast');
  el.textContent = msg;
  el.style.display = 'block';
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => (el.style.display = 'none'), 3400);
}
function message(title, msg, action = null) {
  const box = $('#message');
  $('#heading').textContent = title;
  $('#explain').textContent = msg;
  $('#back').hidden = !action;
  $('#accept').onclick = () => {
    box.close();
    action?.();
  };
  box.showModal();
}
function mark(v = true) {
  dirty = v;
  $('#dirty').textContent = v ? '●' : '';
}
function checkpoint() {
  pause();
  historyBack.push(JSON.stringify(P));
  if (historyBack.length > 65) historyBack.shift();
  historyNext = [];
  mark();
}
function revert(reverse) {
  const from = reverse ? historyNext : historyBack;
  if (!from.length) return;
  pause();
  (reverse ? historyBack : historyNext).push(JSON.stringify(P));
  P = JSON.parse(from.pop());
  mark();
  refresh(true);
}
function update(fn) {
  checkpoint();
  fn();
  refresh();
}
function canEdit(c = active(), all = false) {
  if (!c) {
    say('请先选择时间线片段');
    return false;
  }
  if ((all ? linked(c) : [c]).some((x) => trOf(x)?.locked)) {
    say('请先解锁对应轨道');
    return false;
  }
  return true;
}
function create(kind, tr, start, duration, assetID) {
  const c = {
    id: id(),
    trackID: tr.id,
    kind,
    start,
    duration,
    assetID,
    sourceStart: 0,
    speed: 1,
    fadeIn: 0,
    fadeOut: 0,
    gainDB: 0,
    text: titleStyle(),
    color: rgba('253957'),
  };
  P.clips.push(c);
  return c;
}
function free(kind, start, duration, above = false, exclude = []) {
  const ts = kind === 'audio' ? P.audioTracks : P.videoTracks;
  let high = -1;
  const clash = (i) =>
    P.clips.some(
      (c) =>
        !exclude.includes(c.id) &&
        c.trackID === ts[i].id &&
        c.start < start + duration - 0.0001 &&
        c.start + c.duration > start + 0.0001,
    );
  if (above)
    ts.forEach((t, i) => {
      if (!t.hidden && clash(i)) high = i;
    });
  for (let i = high + 1; i < ts.length; i++) if (!ts[i].locked && !ts[i].hidden && !clash(i)) return ts[i];
  const t = track(kind);
  ts.push(t);
  return t;
}
function position(kind, at, dur, above, trId) {
  const tr = tracks().find((x) => x.kind === kind && x.id === trId && !x.locked && !x.hidden);
  if (
    tr &&
    !P.clips.some(
      (c) => c.trackID === tr.id && c.start < at + dur - 0.0001 && c.start + c.duration > at + 0.0001,
    )
  )
    return tr;
  return free(kind, at, dur, above);
}
function addAsset(a, at = null, trId = null) {
  if (importing || encoding) return;
  if (!pool.has(a.id)) {
    say('素材离线。重新导入原文件即可关联。');
    return;
  }
  const audio = a.kind === 'audio',
    dur = a.kind === 'image' ? 4 : Math.max(1 / P.fps, Math.floor(a.duration * P.fps + 0.00001) / P.fps);
  const start =
    at === null
      ? audio
        ? cursor
        : Math.max(
            0,
            ...P.clips.filter((c) => c.trackID === P.videoTracks[0].id).map((c) => c.start + c.duration),
          )
      : Math.max(0, frame(at));
  update(() => {
    const c = create(a.kind, position(audio ? 'audio' : 'video', start, dur, false, trId), start, dur, a.id);
    if (a.kind === 'video' && a.hasAudio && !pool.get(a.id)?.audioError) {
      const sound = create('audio', free('audio', start, dur), start, dur, a.id);
      sound.linkID = c.linkID = id();
    }
    selection = c.id;
    cursor = start;
  });
  showTime();
}
function addText(item, sticker = false) {
  update(() => {
    const d = sticker ? 2 : 3,
      c = create('text', free('video', cursor, d, true), cursor, d);
    c.text = titleStyle(sticker ? item.mark : '输入文字');
    c.text.size = sticker ? 134 : Math.max(42, Math.min(106, (145 * P.width) / P.height));
    if (sticker && !item.style) c.text.fontName = 'Apple Color Emoji';
    else if (item) setInk(c.text, sticker ? item.style : item.name);
    selection = c.id;
  });
  if (!sticker) $('#words')?.select();
}
function split() {
  const c =
    active() || P.clips.find((c) => c.kind !== 'audio' && c.start < cursor && c.start + c.duration > cursor);
  if (!canEdit(c, true)) return;
  const targets = linked(c).filter(
    (x) => x.start + 1 / P.fps - 0.00001 <= cursor && x.start + x.duration - 1 / P.fps + 0.00001 >= cursor,
  );
  if (!targets.length) {
    say('请把播放头放在片段内部');
    return;
  }
  update(() => {
    const link = id();
    for (const x of targets) {
      const y = structuredClone(x),
        dt = cursor - x.start;
      y.id = id();
      if (x.linkID) y.linkID = link;
      y.duration = x.duration - dt;
      y.start = cursor;
      if (['audio', 'video'].includes(x.kind)) y.sourceStart += dt * x.speed;
      x.duration = dt;
      x.fadeOut = y.fadeIn = 0;
      delete y.transitionIn;
      delete x.animationOut;
      delete y.animationIn;
      P.clips.push(y);
      if (x.id === c.id) selection = y.id;
    }
  });
}
function duplicate() {
  const c = active();
  if (!canEdit(c, true)) return;
  const list = linked(c);
  update(() => {
    const link = id();
    for (const x of list) {
      const y = structuredClone(x);
      y.id = id();
      if (y.linkID) y.linkID = link;
      y.trackID = free(trOf(x).kind, y.start, y.duration, x.kind !== 'audio').id;
      P.clips.push(y);
      if (x === c) selection = y.id;
    }
  });
}
function removeSelection() {
  const c = active();
  if (!canEdit(c, true)) return;
  const list = linked(c);
  update(() => {
    P.clips = P.clips.filter((x) => !list.includes(x));
    selection = null;
  });
}
function fit() {
  scale = clamp(($('#scroll').clientWidth - 117) / Math.max(1, length()), 1, 220);
  $('#zoom').value = scale;
  timeline();
}
function trackEdit(what, tr) {
  update(() => {
    tr[what] = !tr[what];
    if (tr.locked && active()?.trackID === tr.id) selection = null;
  });
}
function timeAt(e) {
  return clamp((e.clientX - $('#lanes').getBoundingClientRect().left - 82) / scale, 0, 86400);
}
function timeline() {
  const box = $('#lanes'),
    w = Math.max($('#scroll').clientWidth - 1, Math.ceil(82 + (length() + 2) * scale)),
    increment =
      [0.1, 0.25, 0.5, 1, 2, 5, 10, 15, 30, 60, 120, 300, 600, 1200, 3600].find(
        (d) => scale * d >= 64 && length() / d < 1800,
      ) || 3600;
  box.style.width = w + 'px';
  let ruler = '<div class="ruler"><div class="lhead">时间线</div>';
  for (let n = 0; n < ((w - 82) * 4) / (scale * increment); n++) {
    const t = (n * increment) / 4;
    ruler += `<span style="left:${82 + scale * t}px" class="tick ${n % 4 ? '' : 'big'}">${n % 4 ? '' : fmt(t / 60) + ':' + fmt(t % 60) + (t % 1 ? '.' + Math.round((t % 1) * 10) : '')}</span>`;
  }
  box.innerHTML = ruler + '</div>';
  const pick = linked(active());
  for (const tr of [...P.videoTracks].reverse().concat(P.audioTracks)) {
    const kind = tr.kind,
      video = kind === 'video',
      key = video ? 'hidden' : 'muted',
      name = (video ? 'V' : 'A') + ((video ? P.videoTracks : P.audioTracks).indexOf(tr) + 1);
    const lane = document.createElement('div');
    lane.className = 'lane ' + kind + (tr[key] ? ' muted' : '');
    lane.dataset.track = tr.id;
    lane.innerHTML = `<div class="lhead" title="${esc(tr.name || name)}"><b>${name}</b><button data-track-action="locked" title="锁定或解锁" class="${tr.locked ? 'toggled' : ''}">${icon(tr.locked ? 'lock' : 'lock-open')}</button><button data-track-action="${key}" class="${tr[key] ? 'toggled' : ''}" title="${video ? '显示或隐藏' : '静音或取消静音'}">${icon(video ? (tr.hidden ? 'eye-slash' : 'eye') : tr.muted ? 'speaker-slash' : 'speaker-high')}</button></div>`;
    for (const c of P.clips.filter((x) => x.trackID === tr.id)) {
      const tile = document.createElement('div');
      tile.className = 'clip ' + c.kind + (pick.includes(c) ? ' selected' : '');
      tile.dataset.clip = c.id;
      tile.style.left = 82 + c.start * scale + 'px';
      tile.style.width = Math.max(3, c.duration * scale) + 'px';
      tile.title = nameOf(c) + ' · ' + tc(c.duration);
      const media = pool.get(c.assetID);
      const label = (c.transitionIn ? '◩  ' : '') + (c.studioPasses?.length ? 'FX  ' : '') + nameOf(c);
      tile.innerHTML = `<div class="name">${esc(label)}</div><div class="strip"></div><div class="handle left"></div><div class="handle right"></div>`;
      if (media) {
        const bg = video ? media.thumb : media.wave;
        if (bg) tile.querySelector('.strip').style.backgroundImage = 'url("' + bg + '")';
      }
      lane.appendChild(tile);
    }
    box.appendChild(lane);
  }
  box.insertAdjacentHTML('beforeend', '<div id="head"></div>');
  readTime();
}
function showTime() {
  const scroll = $('#scroll'),
    x = cursor * scale;
  if (x > scroll.scrollLeft + scroll.clientWidth - 104 || x < scroll.scrollLeft)
    scroll.scrollLeft = Math.max(0, x - 100);
}
function readTime() {
  $('#clock').textContent = tc(cursor);
  $('#end').textContent = tc(length());
  if ($('#head')) $('#head').style.left = 82 + cursor * scale + 'px';
}
function seek(t) {
  pause();
  cursor = clamp(frame(t), 0, length());
  readTime();
  preview();
}
function sourceTime(c, t) {
  return Math.max(
    0,
    c.sourceStart + (c.freeze ? 0 : clamp(t - c.start, 0, Math.max(0, c.duration - 0.0001)) * c.speed),
  );
}
function mediaFrame(c) {
  const m = pool.get(c.assetID);
  if (!m) return;
  if (c.kind === 'image') return m.image;
  if (!videos.has(c.id)) {
    const el = document.createElement('video');
    el.src = m.url;
    el.muted = true;
    el.playsInline = true;
    el.preload = 'auto';
    el.onseeked = el.onloadeddata = () => {
      if (!playing && !encoding) preview();
    };
    videos.set(c.id, el);
  }
  return videos.get(c.id);
}
function preview() {
  if (encoding) return;
  const t = Math.max(0, Math.min(cursor, length() - 0.001)),
    visible = visibleAt(t),
    enabled = new Set(visible.map((x) => x.id));
  for (const [cid, v] of videos)
    if (!enabled.has(cid)) {
      v.pause();
      if (videos.size > 14) {
        v.removeAttribute('src');
        v.load();
        videos.delete(cid);
      }
    }
  for (const c of visible) {
    if (c.kind !== 'video') continue;
    const v = mediaFrame(c);
    if (!v || !v.readyState) continue;
    const goal = Math.min(v.duration - 0.0001, sourceTime(c, t));
    if (!v.seeking && Math.abs(v.currentTime - goal) > (playing ? 0.095 : 0.002))
      v.currentTime = Math.max(0, goal);
    if (playing && t >= c.start && t < c.start + c.duration && !c.freeze) {
      v.playbackRate = clamp(c.speed, 0.1, 8);
      if (v.paused) v.play().catch(() => {});
    } else v.pause();
  }
  compose(screenCanvas, t, (c) => {
    const v = mediaFrame(c);
    return c.kind === 'video' && v?.readyState < 2 ? null : v;
  });
}
function pause() {
  playing = false;
  cancelAnimationFrame(ticker);
  for (const v of videos.values()) v.pause();
  stopAudio();
  $('[data-act="play"]').innerHTML = icon('play');
}
async function play() {
  if (playing) {
    pause();
    return;
  }
  if (encoding || !length()) return;
  if (cursor >= length() - 0.001) cursor = 0;
  await startAudio(cursor);
  playing = true;
  baseTime = cursor;
  baseClock = performance.now();
  $('[data-act="play"]').innerHTML = icon('pause');
  const tick = () => {
    if (!playing) return;
    cursor = Math.min(length(), baseTime + (performance.now() - baseClock) / 1000);
    readTime();
    preview();
    showTime();
    if (cursor >= length()) {
      pause();
      return;
    }
    ticker = requestAnimationFrame(tick);
  };
  tick();
}
function refresh(lib = false) {
  cursor = clamp(cursor, 0, length());
  if (!active()) selection = null;
  const r = Math.min(1, 1280 / P.width, 960 / P.height),
    w = Math.round(P.width * r),
    h = Math.round(P.height * r);
  if (screenCanvas.width !== w || screenCanvas.height !== h) {
    screenCanvas.width = w;
    screenCanvas.height = h;
  }
  $('#empty').hidden = P.clips.length > 0;
  $('#frameInfo').textContent = P.width + ' × ' + P.height + '   ' + P.fps + ' fps';
  $('#stats').textContent =
    P.clips.length + ' 个片段　' + P.videoTracks.length + ' 条画面轨　' + P.audioTracks.length + ' 条音轨';
  $('[data-act="undo"]').disabled = !historyBack.length;
  $('[data-act="redo"]').disabled = !historyNext.length;
  for (const k of ['delete', 'duplicate']) $('[data-act="' + k + '"]').disabled = !active();
  timeline();
  properties();
  if (lib) library();
  preview();
}
function editStart(e) {
  if (e.button !== 0 || importing || encoding) return;
  const trButton = e.target.closest('[data-track-action]');
  const tr = tracks().find((x) => x.id === e.target.closest('.lane')?.dataset.track);
  if (trButton) {
    trackEdit(trButton.dataset.trackAction, tr);
    return;
  }
  if (e.target.closest('.lhead')) return;
  pause();
  const clipEl = e.target.closest('.clip'),
    c = P.clips.find((c) => c.id === clipEl?.dataset.clip);
  if (!c) {
    selection = null;
    properties();
    timeline();
    seek(timeAt(e));
    drag = { mode: 'scrub' };
    return;
  }
  if (tr.locked) {
    say('轨道已锁定');
    return;
  }
  selection = c.id;
  properties();
  timeline();
  if (cursor < c.start || cursor >= c.start + c.duration) seek(c.start);
  if (!canEdit(c, true)) return;
  const mode = e.target.classList.contains('handle')
    ? e.target.classList.contains('left')
      ? 'left'
      : 'right'
    : 'move';
  drag = {
    mode,
    id: c.id,
    x: e.clientX,
    clips: linked(c).map((x) => structuredClone(x)),
    original: JSON.stringify(P),
    changed: false,
  };
  e.preventDefault();
}
function editMove(e) {
  if (!drag) return;
  if (drag.mode === 'scrub') {
    seek(timeAt(e));
    return;
  }
  if (drag.mode === 'resize') {
    const h = clamp(innerHeight - e.clientY - 26, 160, innerHeight - 335);
    document.documentElement.style.setProperty('--tl', h + 'px');
    return;
  }
  const mode = drag.mode,
    change = frame((e.clientX - drag.x) / scale),
    origin = drag.clips.find((c) => c.id === drag.id),
    trId = document.elementFromPoint(e.clientX, e.clientY)?.closest('.lane')?.dataset.track;
  if (!drag.changed && Math.abs(drag.x - e.clientX) < 3 && (!trId || origin.trackID === trId)) return;
  const list = structuredClone(drag.clips);
  for (const c of list) {
    if (mode === 'move') {
      c.start += change;
      if (
        c.id === drag.id &&
        trId &&
        tracks().some((t) => t.id === trId && t.kind === trOf(c).kind && !t.locked)
      )
        c.trackID = trId;
    } else if (mode === 'left') {
      c.start += change;
      c.duration -= change;
      if (c.kind === 'audio' || c.kind === 'video') c.sourceStart += change * c.speed;
    } else c.duration += change;
    const a = assetOf(c);
    if (
      c.start < -0.00001 ||
      c.duration < 1 / P.fps - 0.00001 ||
      c.sourceStart < -0.00001 ||
      (a && a.kind !== 'image' && !c.freeze && c.sourceStart + c.duration * c.speed > a.duration + 0.003)
    )
      return;
    if (
      P.clips.some(
        (x) =>
          !list.some((y) => y.id === x.id) &&
          x.trackID === c.trackID &&
          x.start < c.start + c.duration - 0.00001 &&
          x.start + x.duration > c.start + 0.00001,
      )
    )
      return;
  }
  drag.changed = true;
  for (const c of list)
    Object.assign(
      P.clips.find((x) => x.id === c.id),
      c,
    );
  cursor = mode === 'right' ? origin.start + origin.duration + change - 1 / P.fps : active().start;
  timeline();
  preview();
}
function editEnd() {
  if (drag?.changed) {
    historyBack.push(drag.original);
    if (historyBack.length > 65) historyBack.shift();
    historyNext = [];
    mark();
    refresh();
  }
  drag = null;
}

data.motion = [
  ...Object.entries(anim).map(([id, name]) => ({ id, name, category: '入场' })),
  ...Object.entries(anim).map(([id, name]) => ({ id, name, category: '出场' })),
  ...data.loops.map((name) => ({ id: name, name, category: '循环', loop: true })),
];
const tabs = [
  ['media', '素材', 'film-strip'],
  ['ink', '花字', 'text-t'],
  ['fx', '特效', 'sparkle'],
  ['looks', '滤镜', 'swatches'],
  ['stickers', '贴纸', 'sticker'],
  ['transition', '转场', 'cards'],
  ['motion', '动画', 'repeat'],
  ['eq', '音频', 'waveform'],
];
let observer,
  hoverId,
  group = '全部',
  query = '';
function displayTab(key) {
  tab = key;
  group = '全部';
  query = '';
  library();
}
function library() {
  cancelAnimationFrame(hoverId);
  observer?.disconnect();
  $('#nav').innerHTML = tabs
    .map(
      ([key, label, img]) =>
        `<button data-tab="${key}" class="${tab === key ? 'active' : ''}">${icon(img)}${label}</button>`,
    )
    .join('');
  const lib = $('#library');
  if (tab === 'media') {
    lib.innerHTML =
      '<div class="flex"><button data-act="import" class="primary">' +
      icon('plus') +
      '导入素材</button>' +
      button('solid', 'square', '纯色') +
      '</div>';
    if (!P.assets.length) {
      lib.insertAdjacentHTML(
        'beforeend',
        `<button class="drop" data-act="import">${icon('folder-open')}拖放文件到此处</button><p class="hint">导入后点击缩略图添加到时间线，也可以拖到指定轨道。</p>`,
      );
      return;
    }
    const container = document.createElement('div');
    container.className = 'cards';
    for (const a of P.assets) {
      const card = document.createElement('button'),
        m = pool.get(a.id);
      card.className = 'card';
      card.draggable = !!m;
      card.title = m ? '点击添加 · ' + a.name : '点击重新关联 · ' + a.name;
      card.innerHTML = `<div class="cover">${!m ? '重新关联' : m.thumb ? '<img alt="" draggable="false" src="' + m.thumb + '">' : icon('waveform')}</div><span>${esc(a.name)}</span>${a.kind === 'image' ? '' : '<small class="stamp">' + tc(a.duration).slice(3, 8) + '</small>'}`;
      card.ondragstart = (e) => {
        e.dataTransfer.setData('application/editroom', a.id);
        e.dataTransfer.effectAllowed = 'copy';
      };
      card.onclick = () => {
        if (m) addAsset(a);
        else {
          files.dataset.relink = a.id;
          files.click();
        }
      };
      container.appendChild(card);
    }
    lib.appendChild(container);
    lib.insertAdjacentHTML('beforeend', '<div class="hint">单击添加　·　拖动到指定轨道</div>');
    return;
  }
  const choices = data[tab],
    groups = ['全部', ...new Set(choices.map((i) => i.category))];
  if (!gl && (tab === 'fx' || tab === 'looks')) {
    lib.innerHTML =
      '<p class="hint">当前图形驱动不支持 WebGL 2。请在启用硬件加速的 Edge 或 Chrome 中打开离线版。</p>';
    return;
  }
  lib.innerHTML = `<div class="line"><input id="search" placeholder="搜索${tabs.find((x) => x[0] === tab)[1]}" aria-label="搜索预设"><select id="group" aria-label="分类">${groups.map((g) => `<option>${esc(g)}</option>`).join('')}</select></div><div class="cards"></div><div class="hint" id="cardInfo"></div>`;
  const show = () => {
    observer?.disconnect();
    const grid = $('#library .cards');
    grid.replaceChildren();
    observer = new IntersectionObserver(
      (entries) => {
        for (const entry of entries)
          if (entry.isIntersecting) {
            const item = entry.target;
            observer.unobserve(item);
            item.paint();
          }
      },
      { root: grid, rootMargin: '80px' },
    );
    const filtered = choices.filter(
      (a) =>
        (group === '全部' || a.category === group) &&
        (a.name + a.category + (a.id || '')).toLowerCase().includes(query.toLowerCase()),
    );
    const hint = {
      ink: '选中文字换样式，或直接新建',
      fx: '选择视频或图片后点击叠加',
      looks: '点击更换滤镜',
      stickers: '点击添加到播放头',
      eq: '选择音轨或有原声的视频',
      transition: '选中接缝右侧的片段',
      motion: '选择画面片段后应用',
    }[tab];
    $('#cardInfo').textContent = filtered.length + ' 款 · ' + hint;
    for (const item of filtered) {
      const b = document.createElement('button');
      b.className = 'card';
      b.title = item.category + ' · ' + item.name;
      const canvas = newCanvas(186, 105);
      b.appendChild(canvas);
      b.insertAdjacentHTML(
        'beforeend',
        '<span>' + esc((tab === 'motion' ? item.category + ' · ' : '') + item.name) + '</span>',
      );
      const key = tab;
      b.paint = () => {
        try {
          drawThumb(canvas, key, item);
        } catch (e) {
          b.disabled = true;
          b.title = e.message;
          console.error(e);
        }
      };
      b.onclick = () => {
        if (applyPreset(key, item) !== false) {
          for (const c of grid.children) c.classList.remove('active');
          b.classList.add('active');
        }
      };
      if (item.moves || key === 'motion' || key === 'transition') {
        b.onmouseenter = () => {
          if (matchMedia('(prefers-reduced-motion:reduce)').matches || encoding) return;
          cancelAnimationFrame(hoverId);
          let start = performance.now(),
            prev = 0;
          const tick = (now) => {
            if (!b.isConnected || encoding) return;
            if (now - prev > 45) {
              drawThumb(canvas, key, item, (now - start) / 1000);
              prev = now;
            }
            hoverId = requestAnimationFrame(tick);
          };
          hoverId = requestAnimationFrame(tick);
        };
        b.onmouseleave = () => {
          cancelAnimationFrame(hoverId);
          b.paint();
        };
      }
      grid.appendChild(b);
      observer.observe(b);
    }
  };
  $('#search').value = query;
  $('#group').value = group;
  $('#search').oninput = (e) => {
    query = e.target.value.trim();
    show();
  };
  $('#group').onchange = (e) => {
    group = e.target.value;
    show();
  };
  show();
}
function applyPreset(key, it) {
  let c = active();
  const fail = (msg) => {
    say(msg);
    return false;
  };
  if (key === 'stickers') {
    addText(it, true);
    return;
  }
  if (key === 'ink' && c?.kind !== 'text') {
    addText(it);
    return;
  }
  if (key === 'eq' && c?.kind !== 'audio') c = linked(c).find((x) => x.kind === 'audio');
  if (importing || encoding || !canEdit(c)) return false;
  if (key === 'transition' && !gl && !native2D.has(it.id)) return fail('此转场需要 WebGL 2。');
  if (key === 'fx' && !visual(c)) return fail('请选择视频、图片或纯色片段');
  if (key === 'looks' && !['video', 'image'].includes(c.kind)) return fail('请选择视频或图片');
  if (['motion', 'transition'].includes(key) && c.kind === 'audio') return fail('请选择画面片段');
  const prev = P.clips.find(
    (x) => x.id !== c.id && x.trackID === c.trackID && Math.abs(x.start + x.duration - c.start) < 0.001,
  );
  if (key === 'transition' && !prev) return fail('需要两个相接的镜头。请选中右边的镜头。');
  update(() => {
    if (key === 'ink') setInk(c.text, it.name);
    if (key === 'eq') {
      c.eq = structuredClone(it.eq);
      selection = c.id;
    }
    if (key === 'looks') {
      c.grade = { ...(c.grade || {}), look: it.name, off: false, lookIntensity: 1 };
      delete c.grade.lookIsLog;
    }
    if (key === 'fx') {
      c.studioPasses ??= [];
      if (!c.studioPasses.some((x) => x.key === it.id))
        c.studioPasses.push({ key: it.id, on: true, speed: 1, amount: 85, start: 0, end: 1 });
    }
    if (key === 'motion') {
      if (it.loop) c.studioLoop = { key: it.name, period: 1.6 };
      else {
        const incoming = it.category === '入场',
          dur = Math.min(0.52, c.duration * 0.5);
        c[incoming ? 'animationIn' : 'animationOut'] = { kind: it.id, duration: dur };
        cursor = frame(c.start + (incoming ? 0.5 * dur : c.duration - 0.5 * dur));
      }
    }
    if (key === 'transition') {
      c.transitionIn = { kind: it.id, duration: Math.min(it.duration, prev.duration, c.duration) };
      cursor = c.start;
    }
  });
}
const num = (label, key, value, min, max, step = 0.01) =>
  `<label class="row"><span>${label}</span><input type="number" data-field="${key}" value="${Number((+value).toFixed(3))}" min="${min}" max="${max}" step="${step}"></label>`;
const slider = (label, key, value, min, max, step = 1) =>
  `<label class="row"><span>${label}</span><input aria-label="${label}" type="range" data-field="${key}" value="${Number(value)}" min="${min}" max="${max}" step="${step}"><output>${Number((+value).toFixed(2))}</output></label>`;
const section = (title, content) => `<div class="block"><h3>${title}</h3>${content}</div>`;
const choose = (title, key, options, value) =>
  `<label class="row"><span>${title}</span><select data-field="${key}">${options.map((x) => `<option ${x == value ? 'selected' : ''}>${esc(x)}</option>`).join('')}</select></label>`;
function properties() {
  const c = active(),
    ins = $('#inspector');
  $('#propName').textContent = c ? nameOf(c) : '工程设置';
  if (!c) {
    const dimensions = P.width + ' × ' + P.height;
    ins.innerHTML =
      section(
        '画面',
        choose(
          '分辨率',
          'resolution',
          [
            ...new Set([
              dimensions,
              '1920 × 1080',
              '1080 × 1920',
              '1080 × 1080',
              '1280 × 720',
              '720 × 1280',
              '3840 × 2160',
            ]),
          ],
          dimensions,
        ) +
          choose('帧率', 'fps', [...new Set([P.fps, 24, 25, 30, 50, 60])], P.fps) +
          `<div class="row"><span>时长</span><b class="mono">${tc(length())}</b></div>`,
      ) +
      section(
        '快捷操作',
        `<div class="row">播放与暂停 <b>空格</b></div><div class="row">逐帧移动<b>← →</b></div><div class="row">分割片段 <b>Ctrl B</b></div><div class="row">撤销 <b>Ctrl Z</b></div><div class="row">保存副本 <b>Ctrl S</b></div>`,
      ) +
      section(
        'Windows 预览版',
        `<span class="dim">0.1　·　离线编辑</span>${button('demo', 'film-slate', '打开示例工程')}${button('help', null, '兼容性与使用说明')}`,
      );
    return;
  }
  let html = '';
  if (c.kind === 'text') {
    html += section(
      c.text.studioInk ? '花字 · ' + esc(c.text.studioInk) : '文字',
      `<textarea id="words" data-field="words" aria-label="文字" rows="2">${esc(c.text.string)}</textarea>` +
        slider('字号', 'text.size', c.text.size, 12, 480) +
        `<label class="row"><span>字色</span><input data-field="textColor" type="color" value="${hex(c.text.color)}"></label>` +
        slider('水平', 'text.x', c.text.x, 0, 1, 0.005) +
        slider('垂直', 'text.y', c.text.y, 0, 1, 0.005) +
        (c.text.studioInk ? button('noInk', 'arrow-counter-clockwise', '移除花字') : '') +
        (P.clips.some((x) => x !== c && x.kind === 'text' && x.trackID === c.trackID)
          ? button('matchInk', 'rows', '样式应用到同轨文字')
          : '') +
        button('saveSRT', 'subtitles', '导出本轨 SRT'),
    );
  }
  if (c.kind === 'solid')
    html += section(
      '填充',
      `<input type="color" data-field="color" value="${hex(c.color)}">` +
        slider('不透明度', 'color.a', c.color.a ?? 1, 0, 1, 0.01),
    );
  if (c.kind === 'audio') {
    html += section(
      '声音',
      slider('音量 dB', 'gainDB', c.gainDB, -60, 12, 0.5) +
        (c.eq
          ? slider('低音', 'eq.bass', c.eq.bass, -12, 12, 0.5) +
            slider('中音', 'eq.mid', c.eq.mid, -12, 12, 0.5) +
            slider('高音', 'eq.treble', c.eq.treble, -12, 12, 0.5) +
            button('clearEQ', 'trash', '移除均衡器')
          : ''),
    );
  }
  if (visual(c)) {
    const f = c.transform || {};
    html += section(
      '画面',
      slider('缩放', 'transform.scale', f.scale ?? 1, 0.1, 4, 0.01) +
        slider('水平', 'transform.x', f.x ?? 0, -1, 1, 0.005) +
        slider('垂直', 'transform.y', f.y ?? 0, -1, 1, 0.005) +
        '<div class="line">' +
        button('fill', null, f.studioFill ? '适应' : '填满') +
        button('rotate', null, '旋转') +
        button('flip', null, '镜像') +
        button('reset', 'arrow-counter-clockwise', '', '重置') +
        '</div>',
    );
    if (c.grade?.look)
      html += section(
        '滤镜 · ' + esc(c.grade.look.split('/').pop()),
        slider('强度', 'grade.lookIntensity', c.grade.lookIntensity ?? 1, 0, 1, 0.01) +
          button('noLook', 'trash', '移除滤镜'),
      );
    (c.studioPasses || []).forEach((f, i) => {
      const prefix = 'studioPasses.' + i + '.';
      html += section(
        `<div class="line"><b>${esc(fxMap.get(f.key)?.name || f.key)}</b>${button('toggleFX-' + i, f.on ? 'eye' : 'eye-slash', '', '开关') + button('upFX-' + i, 'arrow-up', '', '上移') + button('downFX-' + i, 'arrow-down', '', '下移') + button('delFX-' + i, 'trash', '', '删除')}</div>`,
        slider('强度', prefix + 'amount', f.amount, 0, 100) +
          (fxMap.get(f.key)?.moves ? slider('速度', prefix + 'speed', f.speed, 0.1, 4, 0.1) : '') +
          slider('起点', prefix + 'start', f.start, 0, Math.max(0, f.end - 0.01), 0.01) +
          slider('终点', prefix + 'end', f.end, Math.min(1, f.start + 0.01), 1, 0.01) +
          (f.fromAmount == null
            ? button('fadeFX-' + i, null, '设置起始强度')
            : slider('起始强度', prefix + 'fromAmount', f.fromAmount, 0, 100) +
              button('fadeFX-' + i, null, '取消强度变化')),
      );
    });
  }
  for (const [field, title] of [
    ['animationIn', '入场'],
    ['animationOut', '出场'],
    ['studioLoop', '循环'],
    ['transitionIn', '转场'],
  ]) {
    const a = c[field];
    if (!a) continue;
    const loop = field === 'studioLoop',
      key = loop ? 'period' : 'duration';
    html += section(
      title +
        ' · ' +
        esc(loop ? a.key : anim[a.kind] || data.transition.find((x) => x.id === a.kind)?.name || '叠化预览'),
      slider(
        loop ? '周期（秒）' : '时长（秒）',
        field + '.' + key,
        a[key],
        0.04,
        loop ? 8 : Math.min(c.duration, 6),
        0.01,
      ) + button('clear-' + field, 'trash', '移除' + title),
    );
  }
  html += section(
    '片段',
    num('开始 (秒)', 'start', c.start, 0, 86400) +
      num('时长 (秒)', 'duration', c.duration, 1 / P.fps, 86400) +
      (['video', 'audio'].includes(c.kind) ? num('速度', 'speed', c.speed, 0.1, 8, 0.05) : '') +
      slider('淡入', 'fadeIn', c.fadeIn, 0, c.duration, 0.01) +
      slider('淡出', 'fadeOut', c.fadeOut, 0, c.duration, 0.01) +
      (c.linkID ? button('unlink', 'link-break', '分离音视频') : ''),
  );
  if (['video', 'image'].includes(c.kind))
    html += section(
      '调色',
      slider('曝光', 'grade.exposure', c.grade?.exposure ?? 0, -2, 2, 0.01) +
        slider('对比度', 'grade.contrast', c.grade?.contrast ?? 0, -50, 50) +
        slider('饱和度', 'grade.saturation', c.grade?.saturation ?? 0, -100, 100) +
        slider('色温', 'grade.temperature', c.grade?.temperature ?? 0, -50, 50),
    );
  ins.innerHTML = html;
}
function changeField(el) {
  const c = active(),
    key = el.dataset.field;
  if (!key || encoding || importing) return;
  if (el.type === 'number' && (!el.value || !Number.isFinite(+el.value))) return;
  const v =
    el.type === 'color'
      ? rgba(el.value.slice(1))
      : el.tagName === 'SELECT' || key === 'words'
        ? el.value
        : clamp(+el.value, +el.min, +el.max);
  if (!c) {
    update(() => {
      if (key === 'fps') P.fps = Number(v);
      if (key === 'resolution') [P.width, P.height] = v.split(' × ').map(Number);
    });
    return;
  }
  if (!canEdit(c, ['start', 'duration', 'speed'].includes(key))) return;
  if (['start', 'duration', 'speed'].includes(key)) {
    const list = linked(c).map((x) => ({ ...x }));
    for (const x of list) {
      if (key === 'speed') {
        x.duration = (x.duration * x.speed) / v;
        x.speed = v;
      } else x[key] = frame(v);
      if (
        x.duration < 1 / P.fps - 0.00001 ||
        (['audio', 'video'].includes(x.kind) &&
          !x.freeze &&
          x.sourceStart + x.duration * x.speed > assetOf(x).duration + 0.002) ||
        P.clips.some(
          (o) =>
            o.id !== x.id &&
            o.trackID === x.trackID &&
            o.start < x.start + x.duration - 0.0001 &&
            o.start + o.duration > x.start + 0.0001,
        )
      ) {
        say('时长超出素材或与邻近片段重叠');
        properties();
        return;
      }
    }
    update(() => {
      for (const x of list)
        Object.assign(
          P.clips.find((o) => o.id === x.id),
          x,
        );
      cursor = c.start;
    });
    return;
  }
  if (operation !== el) {
    checkpoint();
    operation = el;
  }
  if (el.type === 'range') el.nextElementSibling.textContent = Number(v.toFixed(3));
  if (key === 'text.size' && c.text.size > 0) {
    const factor = v / c.text.size;
    if (c.text.outline) c.text.outline.width *= factor;
    if (c.text.shadow) {
      c.text.shadow.distance *= factor;
      c.text.shadow.blur *= factor;
    }
  }
  if (key === 'words') {
    c.text.string = v;
    $('#propName').textContent = v;
    timeline();
  } else if (key === 'textColor') c.text.color = v;
  else if (key === 'color') c.color = { ...v, a: c.color?.a ?? 1 };
  else {
    const parts = key.split('.');
    let obj = c;
    for (const k of parts.slice(0, -1)) {
      if (!obj[k]) obj[k] = k === 'transform' ? { scale: 1, x: 0, y: 0 } : {};
      obj = obj[k];
    }
    obj[parts.at(-1)] = v;
  }
  preview();
  $('[data-act="undo"]').disabled = false;
  $('[data-act="redo"]').disabled = true;
}
function inspectorAction(k) {
  const c = active();
  if (!canEdit(c, k === 'unlink')) return;
  if (k === 'saveSRT') {
    const stamp = (t) => {
      const v = Math.round(t * 1000);
      return (
        [fmt(v / 3600000), fmt((v / 60000) % 60), fmt((v / 1000) % 60)].join(':') +
        ',' +
        String(v % 1000).padStart(3, '0')
      );
    };
    const text = P.clips
      .filter((x) => x.kind === 'text' && x.trackID === c.trackID && x.text.string.trim())
      .sort((a, b) => a.start - b.start)
      .map((x, i) =>
        [
          i + 1,
          stamp(x.start) + ' --> ' + stamp(x.start + x.duration),
          x.text.string.trim().replace(/\r?\n/g, '\r\n'),
        ].join('\r\n'),
      )
      .join('\r\n\r\n');
    if (!text) {
      say('本轨没有可导出的文字');
      return;
    }
    saveBlob(new Blob(['\ufeff', text, '\r\n'], { type: 'text/plain;charset=utf-8' }), basename() + '.srt');
    return;
  }
  const [op, n] = k.split('-'),
    i = Number(n),
    fx = c.studioPasses;
  update(() => {
    switch (op) {
      case 'matchInk': {
        let count = 0;
        for (const x of P.clips) {
          if (x === c || x.kind !== 'text' || x.trackID !== c.trackID) continue;
          const { string, x: horizontal, y: vertical } = x.text;
          if (c.text.studioInk) setInk(x.text, c.text.studioInk);
          const base = x.text.studioBase;
          x.text = {
            ...structuredClone(c.text),
            x: horizontal,
            y: vertical,
            string,
            studioBase: c.text.studioInk ? base : undefined,
          };
          count++;
        }
        say('已同步同轨 ' + count + ' 条文字样式，保留原位置和时长。');
        break;
      }
      case 'noInk':
        setInk(c.text, null);
        break;
      case 'clearEQ':
        delete c.eq;
        break;
      case 'noLook':
        delete c.grade.look;
        delete c.grade.lookIsLog;
        break;
      case 'clear':
        delete c[n];
        break;
      case 'unlink':
        linked(c).forEach((x) => delete x.linkID);
        break;
      case 'toggleFX':
        fx[i].on = !fx[i].on;
        break;
      case 'delFX':
        fx.splice(i, 1);
        break;
      case 'upFX':
        if (i > 0) fx.splice(i - 1, 0, fx.splice(i, 1)[0]);
        break;
      case 'downFX':
        if (i < fx.length - 1) fx.splice(i + 1, 0, fx.splice(i, 1)[0]);
        break;
      case 'fadeFX':
        if (fx[i].fromAmount == null) fx[i].fromAmount = 0;
        else delete fx[i].fromAmount;
        break;
      case 'reset':
        delete c.transform;
        break;
      case 'fill':
      case 'rotate':
      case 'flip': {
        const t = (c.transform ??= { scale: 1, x: 0, y: 0 });
        if (op === 'fill') t.studioFill = !t.studioFill;
        if (op === 'rotate') t.studioTurns = ((t.studioTurns || 0) + 1) % 4;
        if (op === 'flip') t.studioFlipX = !t.studioFlipX;
      }
    }
  });
}

const B = Mediabunny;
function waveOf(buf) {
  const canvas = newCanvas(360, 38),
    ctx = canvas.getContext('2d'),
    samples = buf.getChannelData(0),
    stride = Math.max(1, Math.floor(samples.length / 360));
  ctx.fillStyle = '#7ce7c1';
  for (let i = 0; i < 360; i++) {
    let hi = 0;
    for (let j = 0; j < stride; j += Math.max(1, Math.floor(stride / 72)))
      hi = Math.max(hi, Math.abs(samples[i * stride + j] || 0));
    const n = Math.max(0.75, Math.min(18, hi * 26));
    ctx.fillRect(i, 19 - n, 1, 2 * n);
  }
  return canvas.toDataURL();
}
async function readMedia(file) {
  const url = URL.createObjectURL(file),
    m = { url, file };
  try {
    const a = {
      id: id(),
      path: file.name,
      relativePath: file.name,
      name: file.name,
      width: 0,
      height: 0,
      duration: 0,
      fps: 0,
      hasAudio: false,
    };
    let pic;
    if (file.type.startsWith('image/') || /\.(png|jpg|webp|jpeg|avif|bmp)$/i.test(file.name)) {
      const image = new Image();
      image.src = url;
      await image.decode();
      a.kind = 'image';
      a.width = image.naturalWidth;
      a.height = image.naturalHeight;
      pic = m.image = image;
    } else {
      const input = (m.input = new B.Input({ source: new B.BlobSource(file), formats: B.ALL_FORMATS }));
      const [video, audio] = await Promise.all([input.getPrimaryVideoTrack(), input.getPrimaryAudioTrack()]);
      if (!video && !audio) throw Error('没有可用的音视频流');
      a.kind = video ? 'video' : 'audio';
      a.duration = await input.computeDuration();
      a.hasAudio = !!audio;
      if (!Number.isFinite(a.duration) || a.duration <= 0) throw Error('文件时长无效');
      if (video) {
        if (!(await video.canDecode())) throw Error('当前设备无法解码该视频，请先转为 H.264 MP4');
        a.width = await video.getDisplayWidth();
        a.height = await video.getDisplayHeight();
        a.fps = P.fps;
        m.video = video;
        m.first = await video.getFirstTimestamp();
        m.sink = new B.CanvasSink(video, { poolSize: 2 });
        const shot = await m.sink.getCanvas(Math.max(m.first, Math.min(0.2, a.duration * 0.45)));
        pic = shot?.canvas;
      }
      if (audio) {
        try {
          m.buffer = await audioEngine().decodeAudioData(await file.arrayBuffer());
          m.wave = waveOf(m.buffer);
        } catch (err) {
          if (!video) throw Error('无法解码音频，请转为 WAV 再导入');
          m.audioError = true;
          say('无法解码原声，请导入单独的音轨。');
        }
      }
    }
    if (pic) {
      const thumb = newCanvas(230, 130),
        g = thumb.getContext('2d'),
        ratio = Math.min(230 / a.width, 130 / a.height);
      g.drawImage(
        pic,
        (230 - a.width * ratio) / 2,
        (130 - a.height * ratio) / 2,
        a.width * ratio,
        a.height * ratio,
      );
      m.thumb = thumb.toDataURL('image/jpeg', 0.78);
    }
    return { a, m };
  } catch (e) {
    m.input?.dispose();
    URL.revokeObjectURL(url);
    throw e;
  }
}
function parseSRT(text) {
  const list = [],
    stamp = (s) =>
      s
        .replace(',', '.')
        .split(':')
        .reduce((v, x) => v * 60 + Number(x), 0);
  for (const part of text
    .replace(/^\ufeff/, '')
    .replace(/\r/g, '')
    .split(/\n\s*\n/)) {
    const m = part.match(/([\d:]+[,.]\d+)\s*-->\s*([\d:]+[,.]\d+)[^\n]*\n([\s\S]+)/);
    if (!m) continue;
    const a = stamp(m[1]),
      b = stamp(m[2]);
    if (a >= 0 && b > a && b < 86400 && m[3].trim()) list.push([a, b, m[3].trim()]);
  }
  if (!list.length) throw Error('没有识别到有效的 SRT 时间码');
  update(() => {
    const lanes = [];
    for (const [a, b, s] of list.sort((x, y) => x[0] - y[0])) {
      let lane = lanes.find((x) => x.end <= a);
      if (!lane) {
        const tr = track('video');
        tr.name = '字幕';
        P.videoTracks.push(tr);
        lane = { tr };
        lanes.push(lane);
      }
      lane.end = b;
      const c = create('text', lane.tr, a, b - a);
      c.text.string = s;
      c.text.size = P.width < P.height ? 38 : 58;
      c.text.y = 0.86 - lanes.indexOf(lane) * 0.1;
      setInk(c.text, '白字黑边');
      selection ??= c.id;
    }
  });
  say('已导入 ' + list.length + ' 条可编辑字幕');
}
let importing = false;
async function importFiles(list, bind) {
  if (importing || encoding) return;
  importing = true;
  pause();
  let success = 0,
    errors = [];
  try {
    for (const f of [...list]) {
      try {
        if (f.name.toLowerCase().endsWith('.srt')) {
          if (bind) throw Error('请选择对应的原始媒体文件');
          parseSRT(await f.text());
          continue;
        }
        $('#note').textContent = '正在读取 ' + f.name;
        const { a, m } = await readMedia(f);
        const missing = P.assets.filter(
          (x) =>
            !pool.has(x.id) &&
            x.kind === a.kind &&
            (x.name === a.name || x.path?.split(/[\\/]/).at(-1) === a.name),
        );
        if (!bind && missing.length > 1) {
          URL.revokeObjectURL(m.url);
          m.input?.dispose();
          throw Error('有多条同名素材，请点击左栏对应条目单独关联');
        }
        let old = bind ? P.assets.find((x) => x.id === bind) : missing[0];
        if (old && old.kind !== a.kind) {
          URL.revokeObjectURL(m.url);
          m.input?.dispose();
          throw Error('与原素材类型不符');
        }
        if (
          old &&
          old.kind !== 'image' &&
          P.clips.some(
            (c) => c.assetID === old.id && c.sourceStart + c.duration * c.speed > a.duration + 0.08,
          )
        ) {
          URL.revokeObjectURL(m.url);
          m.input?.dispose();
          throw Error('该文件短于原工程使用的范围');
        }
        if (old) {
          const uid = old.id;
          Object.assign(old, a, { id: uid });
          delete old.bookmark;
          delete old.playablePath;
          pool.set(uid, m);
          bind = null;
          mark();
        } else {
          checkpoint();
          P.assets.push(a);
          pool.set(a.id, m);
        }
        success++;
      } catch (e) {
        errors.push(f.name + ' · ' + e.message);
      }
    }
    displayTab('media');
    refresh();
    if (errors.length) message('部分文件未能导入', errors.join('\n'));
    else if (success && [...pool.values()].some((m) => m.audioError))
      say('部分原声无法解码，请另行导入 WAV 音轨并移除无法解码的声音片段。');
    else if (success)
      say(
        '已载入 ' +
          success +
          ' 个文件' +
          (P.assets.some((a) => !pool.has(a.id)) ? '，仍有素材需要关联' : '。点击缩略图添加到时间线。'),
      );
  } finally {
    importing = false;
  }
}
function saveBlob(blob, name) {
  const a = document.createElement('a'),
    u = URL.createObjectURL(blob);
  a.href = u;
  a.download = name;
  document.body.appendChild(a);
  a.click();
  a.remove();
  setTimeout(() => URL.revokeObjectURL(u), 120000);
}
const basename = () =>
  ($('#project').value.trim() || '剪辑工程')
    .replace(/[<>:"/\\|?*\u0000-\u001f]/g, '_')
    .replace(/[ .]+$/, '') || '剪辑工程';
function save() {
  const output = structuredClone(P);
  for (const a of output.assets) {
    delete a.bookmark;
    delete a.playablePath;
    a.path =
      String(a.path || a.name)
        .split(/[\\/]/)
        .at(-1) || a.name;
    a.relativePath = a.path;
  }
  delete output.magicHistory;
  delete output.exportDir;
  delete output.folders;
  saveBlob(
    new Blob([JSON.stringify({ version: 1, project: output })], { type: 'application/json' }),
    basename() + '.roomstudio',
  );
  mark(false);
  say('已请求下载工程副本，请保留原素材。');
}
function reset(p, name, select = null) {
  pause();
  for (const v of videos.values()) {
    v.removeAttribute('src');
    v.load();
  }
  videos.clear();
  for (const [, m] of pool) {
    m.input?.dispose();
    URL.revokeObjectURL(m.url);
  }
  pool.clear();
  P = p;
  cursor = 0;
  selection = select;
  historyBack = [];
  historyNext = [];
  operation = null;
  mark(false);
  $('#project').value = name;
  displayTab('media');
  refresh();
  fit();
}
function exchange(fn) {
  if (dirty) message('离开当前工程？', '未保存的更改将丢失。要保留当前剪辑，请先点取消并保存工程。', fn);
  else fn();
}
async function openFile(f) {
  try {
    const doc = JSON.parse(await f.text()),
      p = doc.project;
    if (
      !p ||
      ![p.assets, p.clips, p.videoTracks, p.audioTracks].every(Array.isArray) ||
      !p.videoTracks.length ||
      ![p.width, p.height, p.fps].every(Number.isFinite) ||
      p.width < 1 ||
      p.height < 1 ||
      p.width > 8192 ||
      p.height > 8192 ||
      p.fps < 1 ||
      p.fps > 240
    )
      throw Error('请使用 Editroom Studio 工程');
    const ids = new Set(),
      idValid = (i) =>
        typeof i === 'string' && /^[\da-f]{8}-[\da-f]{4}-[\da-f]{4}-[\da-f]{4}-[\da-f]{12}$/i.test(i);
    for (const x of p.videoTracks.concat(p.audioTracks, p.assets, p.clips)) {
      if (!idValid(x.id) || ids.has(x.id)) throw Error('工程标识重复或无效');
      ids.add(x.id);
    }
    for (const a of p.assets)
      if (typeof a.name !== 'string' || (a.path != null && typeof a.path !== 'string'))
        throw Error('素材数据无效');
    for (const c of p.clips) {
      if (
        !['video', 'image', 'audio', 'solid', 'text'].includes(c.kind) ||
        ![c.start, c.duration, c.speed, c.sourceStart].every(Number.isFinite) ||
        c.start < 0 ||
        c.duration <= 0 ||
        c.start + c.duration > 86400 ||
        c.speed <= 0 ||
        !p.videoTracks.concat(p.audioTracks).some((t) => t.id === c.trackID)
      )
        throw Error('有片段时间或轨道无效');
      if (
        (c.kind === 'solid' && !c.color) ||
        (c.transitionIn && typeof c.transitionIn.kind !== 'string') ||
        (c.grade?.look && typeof c.grade.look !== 'string')
      )
        throw Error('画面参数无效');
      if (
        c.kind === 'text' &&
        (typeof c.text?.string !== 'string' ||
          !Number.isFinite(c.text.size) ||
          !Number.isFinite(c.text.x) ||
          !Number.isFinite(c.text.y))
      )
        throw Error('文字片段无效');
      if (
        (c.assetID && !p.assets.some((a) => a.id === c.assetID)) ||
        (['video', 'audio', 'image'].includes(c.kind) && !c.assetID)
      )
        throw Error('素材引用无效');
      if (
        c.studioPasses &&
        (!Array.isArray(c.studioPasses) || c.studioPasses.some((x) => !x || typeof x.key !== 'string'))
      )
        throw Error('特效数据无效');
    }
    exchange(() => {
      reset(p, f.name.replace(/\.(roomstudio|room|json)$/i, ''));
      const msg = [];
      if (p.assets.length)
        msg.push('请点「导入素材」，可一次选择全部原文件，按文件名和类型匹配。同名文件请逐个关联。');
      if (
        p.captions ||
        p.hdr ||
        p.clips.some(
          (c) =>
            c.reversedFrom ||
            c.dropShadow ||
            c.hueSaturation ||
            c.levels ||
            c.grain ||
            c.transform?.zoom ||
            c.transform?.xMove ||
            c.transform?.yMove ||
            c.mask ||
            c.ramp ||
            c.greenScreen ||
            c.reversed ||
            c.blend ||
            c.voiceIsolation ||
            (c.transitionIn && !data.transition.some((x) => x.id === c.transitionIn.kind)) ||
            (c.grade?.look && !looks.has(c.grade.look)),
        )
      )
        msg.push(
          '含本版暂不支持的 Mac 功能。复杂变速、蒙版、自动字幕等可能不显示，未支持的转场用叠化预览。请保留原工程。',
        );
      if (msg.length) message('已读取工程', msg.join('\n\n'));
    });
  } catch (e) {
    message('无法打开工程', e.message);
  }
}
function demo() {
  exchange(() => {
    reset(newProject(), '山海之间');
    P.width = 1280;
    P.height = 720;
    P.fps = 24;
    const a = create('solid', P.videoTracks[0], 0, 2.5);
    a.color = rgba('142749');
    a.studioPasses = [
      { key: 'leak', amount: 68, on: true, speed: 0.7, start: 0, end: 1 },
      { key: 'sparkle', amount: 93, speed: 1, on: true, start: 0, end: 1 },
    ];
    const b = create('solid', P.videoTracks[0], 2.5, 2.5);
    b.color = rgba('216269');
    b.studioPasses = [{ key: 'gold', amount: 85, on: true, speed: 1, start: 0, end: 1 }];
    b.transitionIn = { kind: 'season2', duration: 0.84 };
    const c = create('text', P.videoTracks[1], 0, 5);
    c.text = titleStyle('山海之间');
    c.text.size = 188;
    setInk(c.text, '金色片名');
    c.studioLoop = { key: '悬浮', period: 3.5 };
    c.fadeOut = 0.45;
    selection = c.id;
    cursor = 0.7;
    displayTab('ink');
    refresh();
    fit();
  });
}
const actions = {
  new: () => exchange(() => reset(newProject(), '未命名工程')),
  open: () => $('#load').click(),
  save,
  export: () => openExport(),
  render: () => renderMovie(),
  cancel: () => cancelRender(),
  dismiss: () => $('#message').close(),
  demo,
  import: () => {
    delete files.dataset.relink;
    files.click();
  },
  text: () => addText(),
  solid: () =>
    update(() => {
      const c = create('solid', free('video', cursor, 3), cursor, 3);
      selection = c.id;
    }),
  undo: () => revert(false),
  redo: () => revert(true),
  prev: () => seek(cursor - 1 / P.fps),
  next: () => seek(cursor + 1 / P.fps),
  addV: () => update(() => P.videoTracks.push(track('video'))),
  addA: () => update(() => P.audioTracks.push(track('audio'))),
  split,
  delete: removeSelection,
  duplicate,
  play,
  fit,
  settings: () => {
    selection = null;
    properties();
    timeline();
  },
  full: () =>
    document.fullscreenElement
      ? document.exitFullscreen()
      : $('#monitor')
          .requestFullscreen()
          .catch(() => say('当前窗口不支持全屏')),
  help: () =>
    message(
      'Editroom Studio · Windows 0.1',
      '导入后点缩略图或拖到轨道。拖动片段两端裁边，双击中央预览可切换全屏。选择片段，再点左侧预设。\n\n工程只记录剪辑信息。跨设备请复制原素材并重新导入。可读取基础 Mac 工程。自动字幕、复杂变速、HDR、蒙版、AI 和插件暂不支持。请保留原稿。',
    ),
};
function boot() {
  for (const b of $$('[data-icon]')) b.insertAdjacentHTML('afterbegin', icon(b.dataset.icon));
  $('.film').innerHTML = icon('film-slate');
  document.addEventListener('click', (e) => {
    const b = e.target.closest('button');
    if (!b) return;
    if (b.dataset.tab) {
      displayTab(b.dataset.tab);
      return;
    }
    const k = b.dataset.act;
    if (!k) return;
    if (encoding && k !== 'cancel') return;
    if (importing) {
      say('请等待素材导入完成');
      return;
    }
    if (Object.hasOwn(actions, k)) actions[k]();
    else inspectorAction(k);
  });
  files.onchange = () => {
    const f = [...files.files];
    files.value = '';
    importFiles(f, files.dataset.relink);
  };
  $('#load').onchange = (e) => {
    const f = e.target.files[0];
    if (f) openFile(f);
    e.target.value = '';
  };
  $('#project').oninput = () => mark();
  $('#inspector').oninput = (e) => {
    if (e.target.type !== 'number') changeField(e.target);
  };
  $('#inspector').onchange = (e) => {
    if (e.target.type === 'number') changeField(e.target);
    operation = null;
    if (e.target.dataset.field?.startsWith('studioPasses')) properties();
  };
  $('#zoom').oninput = (e) => {
    scale = +e.target.value;
    timeline();
    showTime();
  };
  $('#resize').onpointerdown = () => (drag = { mode: 'resize' });
  $('#lanes').onpointerdown = editStart;
  window.addEventListener('pointermove', editMove);
  window.addEventListener('pointerup', editEnd);
  window.addEventListener('pointercancel', editEnd);
  $('#screen').ondblclick = actions.full;
  document.addEventListener('dragover', (e) => {
    e.preventDefault();
    if (e.dataTransfer.types.includes('Files')) document.body.classList.add('dragging');
  });
  window.addEventListener('dragleave', (e) => {
    if (!e.relatedTarget) document.body.classList.remove('dragging');
  });
  document.addEventListener('drop', (e) => {
    e.preventDefault();
    document.body.classList.remove('dragging');
    if (encoding || importing || $('dialog[open]')) return;
    const f = [...e.dataTransfer.files],
      uid = e.dataTransfer.getData('application/editroom');
    if (uid) {
      const a = P.assets.find((x) => x.id === uid);
      if (a && e.target.closest('#lanes')) addAsset(a, timeAt(e), e.target.closest('.lane')?.dataset.track);
    } else if (f.length === 1 && /\.(roomstudio|room|json)$/i.test(f[0].name)) openFile(f[0]);
    else if (f.length) importFiles(f);
  });
  document.addEventListener('keydown', (e) => {
    if (encoding || importing || $('dialog[open]') || e.isComposing) return;
    const mod = e.ctrlKey || e.metaKey,
      key = e.key.toLowerCase();
    if (mod && ['s', 'o'].includes(key)) {
      e.preventDefault();
      actions[key === 's' ? 'save' : 'open']();
      return;
    }
    if (/INPUT|TEXTAREA|SELECT/.test(e.target.tagName)) return;
    let a = mod
      ? { z: e.shiftKey ? 'redo' : 'undo', y: 'redo', b: 'split', d: 'duplicate', e: 'export' }[key]
      : { ' ': 'play', delete: 'delete', backspace: 'delete', arrowleft: 'prev', arrowright: 'next' }[key];
    if (a) {
      e.preventDefault();
      actions[a]();
    }
  });
  window.addEventListener('resize', () => {
    if (!drag) timeline();
  });
  window.addEventListener('beforeunload', (e) => {
    if (dirty || encoding) {
      e.preventDefault();
      e.returnValue = true;
    }
  });
  window.addEventListener('unhandledrejection', (e) => say(e.reason?.message || '操作失败，请重试'));
  pause();
  library();
  refresh();
  ready = true;
}
