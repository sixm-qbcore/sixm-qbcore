// Circular spectrum adapted for LeonidaMP. See ../LICENSE-waves.txt (LGPL-3.0-or-later).
// This analyser is a side branch. It never changes what the player hears.
function loadingWaves(canvas, logo, input, look, inheritedColours) {
  const ctx = canvas.getContext('2d');
  if (!ctx) return null;
  const number = (v, min, max) => Number.isFinite(v) ? Math.max(min, Math.min(max, v)) : 1;
  const colour = v => /^#[\da-f]{6}$/i.test(v);
  const radius = 236 * number(look.circleSize, 0.4, 2);
  const height = 104 * number(look.waveHeight, 0, 3);
  const pulse = number(look.pulse, 0, 3);
  const extent = 2 * (radius * (1 + 0.07 * pulse) + height * 1.5) + 12;
  const disc = colour(look.circleColour) ? look.circleColour : '#15162b';
  const custom = Array.isArray(look.waveColours) && look.waveColours.length === 4 && look.waveColours.every(colour);
  const palette = custom ? look.waveColours : inheritedColours;
  const cover = canvas.parentElement;
  cover.style.setProperty('--wave-size', 'min(96vmin,' + (extent / 10.8) + 'vh)');
  cover.style.setProperty('--disc', String(radius * 1.42 / extent));
  const ears = input.context.createAnalyser();
  ears.fftSize = 4096;
  ears.smoothingTimeConstant = 0.5;
  ears.minDecibels = -78;
  ears.maxDecibels = -16;
  const bins = new Uint8Array(ears.frequencyBinCount);
  const side = 64, count = 2 * (side - 1);
  const values = new Float32Array(side), peaks = new Float32Array(side).fill(0.1);
  const layers = [1.5, 1.28, 1.1, 0.86].map(reach => ({ reach, points: new Float32Array(side) }));
  const speed = [4.5, 7.5, 12, 26];
  const x = new Float32Array(count), y = new Float32Array(count);
  const cos = new Float32Array(count), sin = new Float32Array(count);
  const edges = new Uint16Array(side + 1);
  // Bin ranges and angles are independent of the music or viewport.
  for (let i = 0; i <= side; i++) {
    const hz = 42 * Math.pow(5600 / 42, Math.pow(i / side, 0.8));
    edges[i] = Math.min(bins.length - 1, Math.floor(hz * ears.fftSize / ears.context.sampleRate));
  }
  for (let k = 0; k < count; k++) {
    const angle = Math.PI / 2 - k * 2 * Math.PI / count;
    cos[k] = Math.cos(angle);
    sin[k] = Math.sin(angle);
  }
  let kick = 0, frame = 0, last = 0, running = false;
  function listen(dt) {
    ears.getByteFrequencyData(bins);
    const decay = Math.exp(-dt / 7);
    let top = 0, bass = 0;
    for (let i = 0; i < side; i++) {
      const from = edges[i], to = Math.max(from + 1, edges[i + 1]);
      let sum = 0;
      for (let j = from; j < to; j++) sum += bins[j];
      values[i] = sum / (to - from) / 255;
      peaks[i] = Math.max(0.1, values[i], peaks[i] * decay);
      top = Math.max(top, peaks[i]);
    }
    for (let i = 0; i < side; i++) {
      const v = values[i] / (0.75 * peaks[i] + 0.25 * top);
      values[i] = Math.pow(Math.max(0, v - 0.42) / 0.58, 1.7);
      if (i < 10) bass += values[i] / 10;
    }
    kick += (bass - kick) * (1 - Math.exp(-dt * (bass > kick ? 24 : 7)));
  }
  function paint(dt) {
    const size = canvas.width;
    const scale = 1 + 0.06 * pulse * kick;
    const r = radius * scale;
    ctx.setTransform(size / extent, 0, 0, size / extent, size / 2, size / 2);
    ctx.clearRect(-extent / 2, -extent / 2, extent, extent);
    for (let n = 0; n < layers.length; n++) {
      const layer = layers[n], step = 1 - Math.exp(-dt * speed[n]);
      for (let i = 0; i < side; i++) layer.points[i] += (values[i] - layer.points[i]) * step;
      for (let k = 0; k < count; k++) {
        const d = r + height * layer.reach * layer.points[Math.min(k, count - k)];
        x[k] = d * cos[k];
        y[k] = d * sin[k];
      }
      ctx.fillStyle = palette[n];
      ctx.beginPath();
      ctx.moveTo((x[count - 1] + x[0]) / 2, (y[count - 1] + y[0]) / 2);
      for (let k = 0; k < count; k++) {
        const next = (k + 1) % count;
        ctx.quadraticCurveTo(x[k], y[k], (x[k] + x[next]) / 2, (y[k] + y[next]) / 2);
      }
      ctx.fill();
    }
    ctx.fillStyle = disc;
    ctx.beginPath();
    ctx.arc(0, 0, r * 0.972, 0, 2 * Math.PI);
    ctx.fill();
    logo.style.scale = String(Math.round(scale * 10000) / 10000);
  }
  function tick(time) {
    frame = requestAnimationFrame(tick);
    if (time - last < 1000 / 30 - 1) return;
    const dt = Math.min(0.1, (time - last) * 0.001);
    last = time;
    listen(dt);
    paint(dt);
  }
  canvas.hidden = false;
  const resize = new ResizeObserver(entries => {
    const size = Math.min(1280, Math.round(entries[0].contentRect.width * devicePixelRatio));
    if (size && canvas.width !== size) canvas.width = canvas.height = size;
    paint(0);
  });
  resize.observe(canvas);
  return {
    play(on) {
      on = on && !!(height || pulse);
      if (running === on) return;
      running = on;
      if (on) {
        input.connect(ears);
        frame = requestAnimationFrame(tick);
      } else {
        cancelAnimationFrame(frame);
        input.disconnect(ears);
        kick = 0;
        for (const layer of layers) layer.points.fill(0);
        paint(0);
      }
    },
    stop() {
      this.play(false);
      resize.disconnect();
      canvas.hidden = true;
      canvas.width = canvas.height = 1;
      logo.style.scale = '';
    },
  };
}
