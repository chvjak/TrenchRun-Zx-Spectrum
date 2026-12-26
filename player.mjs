import { Plus3 } from './emulator/plus3.mjs';

const FRAME_MS = 20;

// Spectrum half-rows, in the same order used by the +3 core.
const MATRIX = {
  O: [5, 0x02], P: [5, 0x01], Q: [2, 0x01], A: [1, 0x01],
  Space: [7, 0x01], Enter: [6, 0x01], M: [7, 0x04],
};

const files = name => new URL(name, import.meta.url);

async function get(name) {
  const response = await fetch(files(name));
  if (!response.ok) throw new Error(`${name}: HTTP ${response.status}`);
  return new Uint8Array(await response.arrayBuffer());
}

function display(canvas, machine) {
  // Keep the 256x192 picture plus a narrow strip of the hardware border.
  const width = 272, height = 204, stride = machine.screenWidth;
  canvas.width = width;
  canvas.height = height;
  canvas.style.imageRendering = 'pixelated';
  const context = canvas.getContext('2d', { alpha: false });
  if (!context) throw new Error('2D canvas is unavailable');
  const image = context.createImageData(width, height);
  const pixels = new Uint32Array(image.data.buffer);
  return () => {
    const frame = machine.pixels();
    for (let y = 0; y < height; y++) {
      const row = (y + 42) * stride + 40;
      pixels.set(frame.subarray(row, row + width), y * width);
    }
    context.putImageData(image, 0, 0);
  };
}

export async function start(canvas, status = () => {}) {
  if (!canvas || typeof canvas.addEventListener !== 'function') {
    throw new TypeError('start() needs a canvas element');
  }
  const say = text => status(String(text));
  let timer = 0;
  let dead = false;
  let paused = false;
  let muted = true;
  let machine, disk;
  let draw;
  let audio;
  const held = new Map();
  const physical = new Set();

  const setKey = (name, down) => {
    const key = MATRIX[name];
    if (key && machine) machine.setKey(key[0], key[1], down);
  };
  const press = name => {
    const count = (held.get(name) || 0) + 1;
    held.set(name, count);
    if (count === 1) setKey(name, true);
  };
  const release = name => {
    const count = (held.get(name) || 0) - 1;
    if (count > 0) held.set(name, count);
    else {
      held.delete(name);
      if (count === 0) setKey(name, false);
    }
  };

  const ensureAudio = async () => {
    if (muted) return;
    if (!audio && typeof AudioContext !== 'undefined') {
      audio = { ctx: new AudioContext(), at: 0 };
      machine?.setSampleRate(audio.ctx.sampleRate);
    }
    if (audio && audio.ctx.state === 'suspended') await audio.ctx.resume().catch(() => {});
  };
  const playFrame = () => {
    if (muted || !audio || !machine) return;
    const samples = machine.samples();
    const count = samples.length / 2;
    if (!count) return;
    const ctx = audio.ctx;
    const now = ctx.currentTime;
    if (audio.at < now) audio.at = now + 0.06;
    if (audio.at - now > 0.25) return;
    const buffer = ctx.createBuffer(2, count, ctx.sampleRate);
    const left = buffer.getChannelData(0), right = buffer.getChannelData(1);
    for (let i = 0; i < count; i++) {
      left[i] = samples[i * 2] / 32768;
      right[i] = samples[i * 2 + 1] / 32768;
    }
    const source = ctx.createBufferSource();
    source.buffer = buffer;
    source.connect(ctx.destination);
    source.start(audio.at);
    audio.at += count / ctx.sampleRate;
  };

  const keyName = event => {
    const byCode = {
      KeyO: 'O', KeyP: 'P', KeyQ: 'Q', KeyA: 'A',
      Space: 'Space', Enter: 'Enter', KeyM: 'M',
      ArrowLeft: 'O', ArrowRight: 'P', ArrowUp: 'Q', ArrowDown: 'A',
    };
    return byCode[event.code];
  };
  const onKeyDown = event => {
    const name = keyName(event);
    if (!name) return;
    event.preventDefault();
    if (event.repeat || physical.has(name)) return;
    physical.add(name);
    press(name);
    ensureAudio();
  };
  const onKeyUp = event => {
    const name = keyName(event);
    if (!name) return;
    event.preventDefault();
    if (physical.delete(name)) release(name);
  };
  const onBlur = () => {
    for (const name of physical) release(name);
    physical.clear();
  };
  canvas.tabIndex = canvas.tabIndex < 0 ? 0 : canvas.tabIndex;
  canvas.addEventListener('keydown', onKeyDown);
  canvas.addEventListener('keyup', onKeyUp);
  canvas.addEventListener('blur', onBlur);
  canvas.addEventListener('pointerdown', () => { canvas.focus({ preventScroll: true }); ensureAudio(); });

  try {
    say('Loading the emulator…');
    const [wasm, ...roms] = await Promise.all([
      get('plus3.wasm'),
      get('plus3-0.rom'), get('plus3-1.rom'), get('plus3-2.rom'), get('plus3-3.rom'),
    ]);
    disk = await get('trench-run.dsk');
    if (dead) throw new Error('player destroyed');
    machine = await Plus3.create(wasm, roms);
    machine.setDrive(0, 1, 40);
    machine.insertDisk(0, disk, { writeProtected: true });
    draw = display(canvas, machine);
    say('Booting disk');
  } catch (error) {
    say(`Could not load the emulator: ${error?.message || error}`);
    throw error;
  }

  let frames = 0;
  let last = performance.now();
  let owed = 0;
  let stage = 0, turbo = true;
  const tick = () => {
    if (dead) return;
    const now = performance.now();
    owed = paused ? 0 : Math.min(owed + (now - last) / FRAME_MS, 4);
    last = now;
    if (!paused) {
      // Only accelerate the ROM menu and the two polled disk reads.
      // Both the film and game enable IM2. The loader switches back to IM1.
      for (let extra = 0; owed >= 1 || (turbo && stage % 2 === 0 && extra < 12);) {
        if (frames === 110) machine.setKey(6, 1, true);
        if (frames === 115) machine.setKey(6, 1, false);
        machine.runFrame();
        frames++;
        if (stage === 0 && machine.im === 2) {
          stage = 1; say('Opening film');
        } else if (stage === 1 && machine.im === 1) {
          stage = 2; say('Loading game');
        } else if (stage === 2 && machine.im === 2) {
          stage = 3; say('Game ready');
        }
        if (owed >= 1) { owed--; playFrame(); }
        else extra++;
      }
      draw();
    }
    timer = setTimeout(tick, Math.max(1, FRAME_MS - (performance.now() - now)));
  };
  timer = setTimeout(tick, 0);

  return {
    fast(value) { turbo = Boolean(value); },
    pause(value) { paused = Boolean(value); return paused; },
    mute(value) {
      muted = Boolean(value);
      if (!muted) ensureAudio();
      return muted;
    },
    reset() {
      machine.powerOn();
      machine.setDrive(0, 1, 40);
      machine.insertDisk(0, disk, { writeProtected: true });
      if (audio) machine.setSampleRate(audio.ctx.sampleRate);
      frames = 0;
      owed = 0;
      stage = 0;
      held.clear();
      say('Booting disk');
      onBlur();
    },
    key(name, down) {
      if (!MATRIX[name]) return;
      if (down) { press(name); ensureAudio(); }
      else release(name);
    },
    destroy() {
      if (dead) return;
      dead = true;
      clearTimeout(timer);
      onBlur();
      canvas.removeEventListener('keydown', onKeyDown);
      canvas.removeEventListener('keyup', onKeyUp);
      canvas.removeEventListener('blur', onBlur);
      if (audio?.ctx) audio.ctx.close().catch(() => {});
    },
  };
}
