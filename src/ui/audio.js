/**
 * Zero-cost Web Audio API sound synthesizer.
 */

let ctx = null;

function ensureCtx() {
  if (!ctx) {
    const AC = window.AudioContext || window.webkitAudioContext;
    if (AC) ctx = new AC();
  }
  if (ctx && ctx.state === 'suspended') {
    ctx.resume().catch(() => {});
  }
  return ctx;
}

export function playMoveSound(capture = false) {
  try {
    const ac = ensureCtx();
    if (!ac) return;
    const dur = capture ? 0.12 : 0.06;
    const n = Math.floor(ac.sampleRate * dur);
    const buf = ac.createBuffer(1, n, ac.sampleRate);
    const data = buf.getChannelData(0);
    for (let k = 0; k < n; k++) {
      data[k] = (Math.random() * 2 - 1) * Math.exp(-k / (n / 6));
    }
    const src = ac.createBufferSource();
    const filter = ac.createBiquadFilter();
    filter.type = 'lowpass';
    filter.frequency.value = capture ? 3400 : 1400;
    src.buffer = buf;
    src.connect(filter).connect(ac.destination);
    src.start();
  } catch {
    // ignore audio block
  }
}

export function playTone(freq = 740, duration = 0.22, type = 'sine') {
  try {
    const ac = ensureCtx();
    if (!ac) return;
    const osc = ac.createOscillator();
    const gain = ac.createGain();
    osc.type = type;
    osc.frequency.value = freq;
    gain.gain.setValueAtTime(0.14, ac.currentTime);
    gain.gain.exponentialRampToValueAtTime(0.001, ac.currentTime + duration);
    osc.connect(gain).connect(ac.destination);
    osc.start();
    osc.stop(ac.currentTime + duration);
  } catch {
    // ignore audio block
  }
}

export const playCheckSound = () => playTone(740, 0.24, 'triangle');
export const playCardSound = () => playTone(520, 0.16, 'sine');
export const playTrapSound = () => playTone(310, 0.28, 'sawtooth');
