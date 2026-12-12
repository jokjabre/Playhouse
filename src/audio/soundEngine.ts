/**
 * Procedural Web Audio synthesizer for die-cast HotWheels track physics.
 * Zero external audio files / zero 404s. Gracefully no-ops if audio is muted or unavailable.
 */
export class SoundEngine {
  private ctx: AudioContext | null = null;
  private rollOsc: OscillatorNode | null = null;
  private rollGain: GainNode | null = null;
  private windNoise: AudioBufferSourceNode | null = null;
  private windFilter: BiquadFilterNode | null = null;
  private windGain: GainNode | null = null;
  private muted = false;
  private unlocked = false;

  public unlock(): void {
    if (this.unlocked) {
      if (this.ctx && this.ctx.state === 'suspended') {
        void this.ctx.resume();
      }
      return;
    }
    try {
      const AudioCtx = window.AudioContext || (window as unknown as { webkitAudioContext: typeof AudioContext }).webkitAudioContext;
      if (!AudioCtx) return;
      this.ctx = new AudioCtx();
      this.unlocked = true;

      // Continuous plastic wheel rolling hum
      this.rollOsc = this.ctx.createOscillator();
      this.rollOsc.type = 'triangle';
      this.rollOsc.frequency.value = 90;

      const rollFilter = this.ctx.createBiquadFilter();
      rollFilter.type = 'lowpass';
      rollFilter.frequency.value = 420;

      this.rollGain = this.ctx.createGain();
      this.rollGain.gain.value = 0;

      this.rollOsc.connect(rollFilter);
      rollFilter.connect(this.rollGain);
      this.rollGain.connect(this.ctx.destination);
      this.rollOsc.start();

      // Filtered white noise for high-speed air rush & track rumble
      const bufSize = this.ctx.sampleRate * 2;
      const noiseBuf = this.ctx.createBuffer(1, bufSize, this.ctx.sampleRate);
      const data = noiseBuf.getChannelData(0);
      for (let i = 0; i < bufSize; i++) {
        data[i] = Math.random() * 2 - 1;
      }
      this.windNoise = this.ctx.createBufferSource();
      this.windNoise.buffer = noiseBuf;
      this.windNoise.loop = true;

      this.windFilter = this.ctx.createBiquadFilter();
      this.windFilter.type = 'bandpass';
      this.windFilter.frequency.value = 600;
      this.windFilter.Q.value = 1.4;

      this.windGain = this.ctx.createGain();
      this.windGain.gain.value = 0;

      this.windNoise.connect(this.windFilter);
      this.windFilter.connect(this.windGain);
      this.windGain.connect(this.ctx.destination);
      this.windNoise.start();
    } catch {
      // Ignore Web Audio failures in headless environments
    }
  }

  public setMuted(m: boolean): void {
    this.muted = m;
    if (m) {
      this.silenceContinuous();
    }
  }

  public isMuted(): boolean {
    return this.muted;
  }

  public silenceContinuous(): void {
    if (!this.ctx || !this.rollGain || !this.windGain) return;
    const now = this.ctx.currentTime;
    this.rollGain.gain.setTargetAtTime(0, now, 0.04);
    this.windGain.gain.setTargetAtTime(0, now, 0.04);
  }

  public updateRolling(speed: number, airborne: boolean, gForce: number, active: boolean): void {
    if (!this.ctx || !this.rollGain || !this.rollOsc || !this.windGain || !this.windFilter) return;
    const now = this.ctx.currentTime;
    if (this.muted || !active || speed < 0.8) {
      this.rollGain.gain.setTargetAtTime(0, now, 0.05);
      this.windGain.gain.setTargetAtTime(0, now, 0.05);
      return;
    }

    const normSpeed = Math.min(1, speed / 40);
    // Rolling plastic wheel whine drops out when airborne!
    const targetRollGain = airborne ? 0 : (0.025 + normSpeed * 0.055) * Math.min(1.5, 0.7 + gForce * 0.25);
    const targetRollFreq = 75 + speed * 8.2 + Math.min(4, gForce) * 14;
    this.rollOsc.frequency.setTargetAtTime(targetRollFreq, now, 0.04);
    this.rollGain.gain.setTargetAtTime(targetRollGain, now, 0.04);

    // Subtle wind whoosh increases smoothly with speed
    const targetWindGain = normSpeed * normSpeed * 0.045;
    this.windFilter.frequency.setTargetAtTime(380 + speed * 32, now, 0.05);
    this.windGain.gain.setTargetAtTime(targetWindGain, now, 0.05);
  }

  public playBoosterBlast(): void {
    if (this.muted || !this.ctx) return;
    const now = this.ctx.currentTime;
    const osc = this.ctx.createOscillator();
    const gain = this.ctx.createGain();
    osc.type = 'sawtooth';
    osc.frequency.setValueAtTime(220, now);
    osc.frequency.exponentialRampToValueAtTime(760, now + 0.16);
    osc.frequency.exponentialRampToValueAtTime(340, now + 0.34);

    gain.gain.setValueAtTime(0.001, now);
    gain.gain.linearRampToValueAtTime(0.1, now + 0.03);
    gain.gain.exponentialRampToValueAtTime(0.001, now + 0.35);

    const filter = this.ctx.createBiquadFilter();
    filter.type = 'lowpass';
    filter.frequency.value = 1800;

    osc.connect(filter);
    filter.connect(gain);
    gain.connect(this.ctx.destination);
    osc.start(now);
    osc.stop(now + 0.36);
  }

  public playLandingThump(intensity: number): void {
    if (this.muted || !this.ctx) return;
    const now = this.ctx.currentTime;
    const osc = this.ctx.createOscillator();
    const gain = this.ctx.createGain();
    osc.type = 'sine';
    osc.frequency.setValueAtTime(145, now);
    osc.frequency.exponentialRampToValueAtTime(48, now + 0.12);

    const amp = Math.min(0.16, 0.04 + intensity * 0.12);
    gain.gain.setValueAtTime(amp, now);
    gain.gain.exponentialRampToValueAtTime(0.001, now + 0.14);

    osc.connect(gain);
    gain.connect(this.ctx.destination);
    osc.start(now);
    osc.stop(now + 0.15);
  }

  public playCountdownBeep(isGo: boolean): void {
    if (this.muted || !this.ctx) return;
    const now = this.ctx.currentTime;
    const osc = this.ctx.createOscillator();
    const gain = this.ctx.createGain();
    osc.type = 'triangle';
    osc.frequency.setValueAtTime(isGo ? 880 : 440, now);
    gain.gain.setValueAtTime(0.09, now);
    gain.gain.exponentialRampToValueAtTime(0.001, now + (isGo ? 0.32 : 0.14));
    osc.connect(gain);
    gain.connect(this.ctx.destination);
    osc.start(now);
    osc.stop(now + (isGo ? 0.34 : 0.16));
  }

  public playFinishFanfare(won: boolean): void {
    if (this.muted || !this.ctx) return;
    const notes = won ? [523.25, 659.25, 783.99, 1046.5] : [440, 523.25, 659.25];
    const now = this.ctx.currentTime;
    notes.forEach((freq, idx) => {
      if (!this.ctx) return;
      const osc = this.ctx.createOscillator();
      const gain = this.ctx.createGain();
      osc.type = 'triangle';
      const t0 = now + idx * 0.09;
      osc.frequency.setValueAtTime(freq, t0);
      gain.gain.setValueAtTime(0.08, t0);
      gain.gain.exponentialRampToValueAtTime(0.001, t0 + 0.38);
      osc.connect(gain);
      gain.connect(this.ctx.destination);
      osc.start(t0);
      osc.stop(t0 + 0.4);
    });
  }

  public playWaterSplash(): void {
    if (this.muted || !this.ctx) return;
    const now = this.ctx.currentTime;

    // 1. Crisp filtered splash burst (white noise through sweeping bandpass)
    const dur = 0.55;
    const bufSize = Math.floor(this.ctx.sampleRate * dur);
    const noiseBuf = this.ctx.createBuffer(1, bufSize, this.ctx.sampleRate);
    const data = noiseBuf.getChannelData(0);
    for (let i = 0; i < bufSize; i++) {
      data[i] = (Math.random() * 2 - 1) * Math.exp(-i / (bufSize * 0.32));
    }
    const noise = this.ctx.createBufferSource();
    noise.buffer = noiseBuf;

    const filter = this.ctx.createBiquadFilter();
    filter.type = 'bandpass';
    filter.frequency.setValueAtTime(1450, now);
    filter.frequency.exponentialRampToValueAtTime(340, now + dur);
    filter.Q.value = 0.9;

    const nGain = this.ctx.createGain();
    nGain.gain.setValueAtTime(0.18, now);
    nGain.gain.exponentialRampToValueAtTime(0.001, now + dur);

    noise.connect(filter);
    filter.connect(nGain);
    nGain.connect(this.ctx.destination);
    noise.start(now);

    // 2. Playful bubbly water plop tones!
    [220, 340, 480].forEach((baseFreq, i) => {
      if (!this.ctx) return;
      const osc = this.ctx.createOscillator();
      const gain = this.ctx.createGain();
      osc.type = 'sine';
      const t0 = now + i * 0.075;
      osc.frequency.setValueAtTime(baseFreq, t0);
      osc.frequency.exponentialRampToValueAtTime(baseFreq * 1.9, t0 + 0.12);
      gain.gain.setValueAtTime(0.06, t0);
      gain.gain.exponentialRampToValueAtTime(0.001, t0 + 0.14);
      osc.connect(gain);
      gain.connect(this.ctx.destination);
      osc.start(t0);
      osc.stop(t0 + 0.15);
    });
  }

  public dispose(): void {
    try {
      this.rollOsc?.stop();
      this.windNoise?.stop();
      void this.ctx?.close();
    } catch {
      // ignore
    }
    this.ctx = null;
  }
}
