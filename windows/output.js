'use strict';
let audioCtx = null,
  playingNodes = [],
  cancelled = false;
function audioEngine() {
  return (audioCtx ??= new AudioContext());
}
function stopAudio() {
  for (const node of playingNodes) {
    try {
      node.stop();
    } catch {}
  }
  playingNodes = [];
}
function sounds() {
  const solo = P.audioTracks.some((t) => t.solo);
  return P.clips.filter(
    (c) =>
      c.kind === 'audio' && !c.studioMuted && !c.studioHidden && !trOf(c)?.muted && (!solo || trOf(c)?.solo),
  );
}
function schedule(ctx, offset, live) {
  for (const c of sounds()) {
    const a = pool.get(c.assetID)?.buffer;
    if (!a || c.start + c.duration <= offset) continue;
    const src = ctx.createBufferSource(),
      gain = ctx.createGain(),
      tr = trOf(c);
    const level = Math.pow(10, clamp(c.gainDB + (tr?.gainDB || 0), -90, 24) / 20);
    src.buffer = a;
    src.playbackRate.value = c.speed;
    let prev = src;
    if (c.eq?.on) {
      for (const [type, hz, amount] of [
        ['highpass', 80, c.eq.cutRumble ? 1 : 0],
        ['lowshelf', 150, c.eq.bass],
        ['peaking', 1000, c.eq.mid],
        ['highshelf', 5000, c.eq.treble],
      ]) {
        if (!amount) continue;
        const f = ctx.createBiquadFilter();
        f.type = type;
        f.frequency.value = hz;
        f.gain.value = amount;
        f.Q.value = 0.71;
        prev.connect(f);
        prev = f;
      }
    }
    prev.connect(gain);
    gain.connect(ctx.destination);
    const skip = Math.max(0, offset - c.start),
      when = ctx.currentTime + Math.max(0, c.start - offset),
      end = when + c.duration - skip;
    const vol = (t) =>
      level *
      clamp(Math.min(1, c.fadeIn ? t / c.fadeIn : 1, c.fadeOut ? (c.duration - t) / c.fadeOut : 1), 0, 1);
    gain.gain.setValueAtTime(vol(skip), when);
    const pts = [c.fadeIn, c.duration - c.fadeOut, c.duration];
    if (c.fadeIn + c.fadeOut > c.duration) pts.push((c.fadeIn * c.duration) / (c.fadeIn + c.fadeOut));
    for (const t of pts.sort((x, y) => x - y))
      if (t > skip && t <= c.duration) gain.gain.linearRampToValueAtTime(vol(t), when + t - skip);
    src.start(when, Math.max(0, c.sourceStart + skip * c.speed));
    src.stop(end);
    if (live) playingNodes.push(src);
  }
}
async function startAudio(offset) {
  if (!sounds().length) return;
  const ctx = audioEngine();
  await ctx.resume();
  stopAudio();
  schedule(ctx, offset, true);
}
function openExport() {
  pause();
  if (!P.clips.length) {
    say('时间线为空');
    return;
  }
  const missing = P.clips.filter((c) => c.assetID && !pool.has(c.assetID));
  if (missing.length) {
    message(
      '还有素材未关联',
      '请先导入原文件。\n' + [...new Set(missing.map(nameOf))].slice(0, 10).join('\n'),
    );
    return;
  }
  if (
    !gl &&
    P.clips.some(
      (c) =>
        c.studioPasses?.length ||
        c.grade ||
        (c.transitionIn && !native2D.has(c.transitionIn.kind)) ||
        c.animationIn?.kind === 'mosaic' ||
        c.animationOut?.kind === 'mosaic',
    )
  ) {
    message('无法完整渲染', '当前设备未启用 WebGL 2，请启用硬件加速后导出。');
    return;
  }
  $('#exportSummary').textContent = basename() + '　·　' + tc(length()) + '　·　' + P.fps + ' fps';
  $('#progress').value = 0;
  $('#exportInfo').textContent = '导出到下载目录或系统选择的位置。';
  $('#includeAudio').disabled = !sounds().length;
  $('#includeAudio').checked = !!sounds().length;
  $('#output').showModal();
}
function cancelRender() {
  if (!encoding) {
    $('#output').close();
    return;
  }
  cancelled = true;
  $('#exportInfo').textContent = '正在停止…';
}
function checkCancelled() {
  if (cancelled) throw Error('已取消导出');
}
async function renderMovie() {
  if (encoding) return;
  pause();
  encoding = true;
  cancelled = false;
  const info = $('#exportInfo'),
    progress = $('#progress'),
    cancel = $('[data-act="cancel"]');
  progress.value = 0;
  cancel.textContent = '停止';
  $('[data-act="render"]').disabled = true;
  const choice = $('#type').value,
    short = +$('#size').value,
    ratio = short ? short / Math.min(P.width, P.height) : 1;
  const width = Math.max(2, 2 * Math.round((P.width * ratio) / 2)),
    height = Math.max(2, 2 * Math.round((P.height * ratio) / 2)),
    fps = P.fps;
  const frames = Math.ceil(length() * fps - 1e-6),
    seconds = frames / fps,
    withSound = $('#includeAudio').checked;
  let out,
    finished = false;
  const readers = new Map();
  try {
    if (typeof VideoEncoder === 'undefined')
      throw Error('此运行环境未提供视频编码。请在桌面版 Edge 或 Chrome 中打开离线 HTML。');
    if (withSound && sounds().some((c) => !pool.get(c.assetID)?.buffer))
      throw Error('有音轨无法解码。请换用 WAV 或取消勾选「包含音频」。');
    if (width * height > 16777216) throw Error('输出尺寸过大，请降低分辨率。');
    info.textContent = '正在检查当前设备的编码能力…';
    const bitrate = clamp(Math.round(width * height * fps * 0.17), 1000000, 42000000);
    const canMP4 =
      choice !== 'webm' &&
      (await B.canEncodeVideo('avc', { width, height, bitrate })) &&
      (!withSound ||
        (await B.canEncodeAudio('aac', { numberOfChannels: 2, sampleRate: 48000, bitrate: 160000 })));
    if (!canMP4 && choice === 'mp4') throw Error('当前设备不支持该 MP4 编码设置，请选 WebM 或降低分辨率。');
    const format = canMP4 ? 'mp4' : 'webm',
      codec = canMP4 ? 'avc' : (await B.canEncodeVideo('vp9', { width, height, bitrate })) ? 'vp9' : 'vp8';
    const canvas = newCanvas(width, height),
      target = new B.BufferTarget();
    out = new B.Output({
      format: canMP4 ? new B.Mp4OutputFormat({ fastStart: 'in-memory' }) : new B.WebMOutputFormat(),
      target,
    });
    const src = new B.CanvasSource(canvas, { codec, bitrate });
    out.addVideoTrack(src, { frameRate: fps });
    let audio, mix;
    if (withSound) {
      const ctx = new OfflineAudioContext(2, Math.ceil(seconds * 48000), 48000);
      schedule(ctx, 0, false);
      info.textContent = '正在混合音轨…';
      mix = await ctx.startRendering();
      audio = new B.AudioBufferSource({ codec: canMP4 ? 'aac' : 'opus', bitrate: 160000 });
      out.addAudioTrack(audio);
    }
    checkCancelled();
    await out.start();
    if (audio) {
      await audio.add(mix);
      audio.close();
    }
    const plan = Array.from({ length: frames }, (_, i) =>
      visibleAt(i / fps).filter((c) => c.kind === 'video'),
    );
    const times = new Map();
    plan.forEach((list, i) =>
      list.forEach((c) => {
        const m = pool.get(c.assetID);
        if (!times.has(c.id)) times.set(c.id, []);
        times
          .get(c.id)
          .push(Math.max(m.first, Math.min(assetOf(c).duration - 0.00001, sourceTime(c, i / fps))));
      }),
    );
    for (const [cid, ts] of times) {
      const c = P.clips.find((x) => x.id === cid),
        m = pool.get(c.assetID);
      readers.set(cid, new B.CanvasSink(m.video, { poolSize: 2 }).canvasesAtTimestamps(ts));
    }
    for (let i = 0; i < frames; i++) {
      checkCancelled();
      const stamp = i / fps,
        images = new Map();
      for (const c of plan[i]) {
        const val = await readers.get(c.id).next();
        let image = val.value?.canvas;
        if (!image) {
          const m = pool.get(c.assetID);
          image = (await m.sink.getCanvas(Math.max(m.first, sourceTime(c, stamp) - 1 / fps)))?.canvas;
        }
        if (!image) throw Error('无法读取 ' + nameOf(c) + ' 的源画面。');
        images.set(c.id, image);
      }
      compose(canvas, stamp, (c) => (c.kind === 'image' ? pool.get(c.assetID)?.image : images.get(c.id)));
      await src.add(stamp, 1 / fps);
      if (i % 5 === 0 || i === frames - 1) {
        progress.value = (i + 1) / frames;
        info.textContent =
          format.toUpperCase() +
          ' · ' +
          width +
          ' × ' +
          height +
          '　' +
          Math.floor(progress.value * 100) +
          '%　' +
          (i + 1) +
          ' / ' +
          frames +
          ' 帧';
        await new Promise((r) => setTimeout(r, 0));
      }
    }
    checkCancelled();
    src.close();
    await out.finalize();
    finished = true;
    checkCancelled();
    const blob = new Blob([target.buffer], { type: 'video/' + format });
    if (!blob.size) throw Error('编码器没有生成数据。');
    saveBlob(blob, basename() + '.' + format);
    info.textContent = `已完成 ${format.toUpperCase()} 编码 · ${(blob.size / 1048576).toFixed(2)} MB，请查看下载目录。`;
  } catch (e) {
    info.textContent = cancelled ? '已停止导出。' : '导出失败。' + e.message;
    if (!cancelled) console.error(e);
    if (out && !finished)
      try {
        await out.cancel();
      } catch {}
  } finally {
    for (const it of readers.values())
      try {
        await it.return();
      } catch {}
    encoding = false;
    cancel.textContent = '关闭';
    $('[data-act="render"]').disabled = false;
    preview();
  }
}
$('#output').addEventListener('cancel', (e) => {
  if (encoding) {
    e.preventDefault();
    cancelRender();
  }
});
boot();
