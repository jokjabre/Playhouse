import type { SirenKind, SirenMode } from '../types';

/**
 * Procedural Web Audio synthesizer for die-cast track racing.
 * Uses a master compressor bus and a pre-allocated noise buffer for zero-allocation
 * rolling, wind, wall-scrub, siren, booster, jump, splash, and fanfare audio.
 */
export class SoundEngine {
  private ctx: AudioContext | null = null;
  private masterGain: GainNode | null = null;
  private compressor: DynamicsCompressorNode | null = null;
  private noiseBuffer: AudioBuffer | null = null;

  private rollOsc: OscillatorNode | null = null;
  private rollSubOsc: OscillatorNode | null = null;
  private rollGain: GainNode | null = null;
  private rollFilter: BiquadFilterNode | null = null;

  private windSource: AudioBufferSourceNode | null = null;
  private windFilter: BiquadFilterNode | null = null;
  private windGain: GainNode | null = null;

  private scrubSource: AudioBufferSourceNode | null = null;
  private scrubFilter: BiquadFilterNode | null = null;
  private scrubGain: GainNode | null = null;

  private sirenOsc: OscillatorNode | null = null;
  private sirenSubOsc: OscillatorNode | null = null;
  private sirenFilter: BiquadFilterNode | null = null;
  private sirenGain: GainNode | null = null;
  private sirenMode: SirenMode = 'smart';
  private sirenVolume = 0.75;
  private smartSirenTimer = 0;
  private smartSirenCooldown = 0;
  private activeSmartKind: SirenKind = 'police';
  private sirenPhase = 0;
  private mediaDest: MediaStreamAudioDestinationNode | null = null;

  private muted = false;
  private initialized = false;

  public unlock(): void {
    if (this.initialized) {
      if (this.ctx && this.ctx.state === 'suspended') {
        void this.ctx.resume();
      }
      return;
    }
    const AudioCtx =
      window.AudioContext ||
      (window as unknown as { webkitAudioContext: typeof AudioContext }).webkitAudioContext;
    if (!AudioCtx) return;

    try {
      this.ctx = new AudioCtx();
      this.initialized = true;

      // Master bus with gentle glue compressor to prevent clipping on multi-event frames
      this.compressor = this.ctx.createDynamicsCompressor();
      this.compressor.threshold.value = -14;
      this.compressor.knee.value = 12;
      this.compressor.ratio.value = 4;
      this.compressor.attack.value = 0.004;
      this.compressor.release.value = 0.14;

      this.masterGain = this.ctx.createGain();
      this.masterGain.gain.value = this.muted ? 0 : 0.85;
      this.compressor.connect(this.masterGain);
      this.masterGain.connect(this.ctx.destination);

      // Pre-allocate reusable 1.5s white noise buffer once
      const bufLen = Math.floor(this.ctx.sampleRate * 1.5);
      this.noiseBuffer = this.ctx.createBuffer(1, bufLen, this.ctx.sampleRate);
      const data = this.noiseBuffer.getChannelData(0);
      for (let i = 0; i < bufLen; i++) {
        data[i] = Math.random() * 2 - 1;
      }

      // Dual-harmonic plastic track rolling hum
      this.rollOsc = this.ctx.createOscillator();
      this.rollOsc.type = 'sawtooth';
      this.rollOsc.frequency.value = 65;

      this.rollSubOsc = this.ctx.createOscillator();
      this.rollSubOsc.type = 'triangle';
      this.rollSubOsc.frequency.value = 130;

      this.rollFilter = this.ctx.createBiquadFilter();
      this.rollFilter.type = 'bandpass';
      this.rollFilter.frequency.value = 240;
      this.rollFilter.Q.value = 1.6;

      this.rollGain = this.ctx.createGain();
      this.rollGain.gain.value = 0;

      this.rollOsc.connect(this.rollFilter);
      this.rollSubOsc.connect(this.rollFilter);
      this.rollFilter.connect(this.rollGain);
      this.rollGain.connect(this.compressor);
      this.rollOsc.start();
      this.rollSubOsc.start();

      // Continuous aerodynamic wind rush
      this.windSource = this.ctx.createBufferSource();
      this.windSource.buffer = this.noiseBuffer;
      this.windSource.loop = true;

      this.windFilter = this.ctx.createBiquadFilter();
      this.windFilter.type = 'bandpass';
      this.windFilter.frequency.value = 480;
      this.windFilter.Q.value = 0.85;

      this.windGain = this.ctx.createGain();
      this.windGain.gain.value = 0;

      this.windSource.connect(this.windFilter);
      this.windFilter.connect(this.windGain);
      this.windGain.connect(this.compressor);
      this.windSource.start();

      // Continuous ABS plastic guardrail scrub hiss
      this.scrubSource = this.ctx.createBufferSource();
      this.scrubSource.buffer = this.noiseBuffer;
      this.scrubSource.loop = true;

      this.scrubFilter = this.ctx.createBiquadFilter();
      this.scrubFilter.type = 'bandpass';
      this.scrubFilter.frequency.value = 2200;
      this.scrubFilter.Q.value = 2.4;

      this.scrubGain = this.ctx.createGain();
      this.scrubGain.gain.value = 0;

      this.scrubSource.connect(this.scrubFilter);
      this.scrubFilter.connect(this.scrubGain);
      this.scrubGain.connect(this.compressor);
      this.scrubSource.start();

      // Pre-allocated warm emergency siren bus (zero per-frame allocations)
      this.sirenOsc = this.ctx.createOscillator();
      this.sirenOsc.type = 'triangle';
      this.sirenOsc.frequency.value = 740;

      this.sirenSubOsc = this.ctx.createOscillator();
      this.sirenSubOsc.type = 'sine';
      this.sirenSubOsc.frequency.value = 370;

      this.sirenFilter = this.ctx.createBiquadFilter();
      this.sirenFilter.type = 'bandpass';
      this.sirenFilter.frequency.value = 880;
      this.sirenFilter.Q.value = 1.4;

      this.sirenGain = this.ctx.createGain();
      this.sirenGain.gain.value = 0;

      this.sirenOsc.connect(this.sirenFilter);
      this.sirenSubOsc.connect(this.sirenFilter);
      this.sirenFilter.connect(this.sirenGain);
      this.sirenGain.connect(this.compressor);
      this.sirenOsc.start();
      this.sirenSubOsc.start();
    } catch {
      this.initialized = false;
    }
  }

  public setMuted(m: boolean): void {
    this.muted = m;
    if (this.masterGain && this.ctx) {
      this.masterGain.gain.setTargetAtTime(m ? 0 : 0.85, this.ctx.currentTime, 0.03);
    }
    if (m) {
      this.silenceContinuous();
    }
  }

  public isMuted(): boolean {
    return this.muted;
  }

  public silenceContinuous(): void {
    if (!this.ctx) return;
    const now = this.ctx.currentTime;
    this.rollGain?.gain.setTargetAtTime(0, now, 0.04);
    this.windGain?.gain.setTargetAtTime(0, now, 0.04);
    this.scrubGain?.gain.setTargetAtTime(0, now, 0.04);
    this.sirenGain?.gain.setTargetAtTime(0, now, 0.05);
    this.smartSirenTimer = 0;
  }

  public setSirenMode(mode: SirenMode): void {
    this.sirenMode = mode;
    if (mode === 'off') {
      this.smartSirenTimer = 0;
      if (this.ctx && this.sirenGain) {
        this.sirenGain.gain.setTargetAtTime(0, this.ctx.currentTime, 0.05);
      }
    }
  }

  public setSirenVolume(vol: number): void {
    this.sirenVolume = Math.max(0, Math.min(1, vol));
  }

  public triggerSmartSiren(kind: SirenKind, durationSec = 2.4, force = false): void {
    if (kind === 'none' || this.sirenMode === 'off') return;
    if (!force && (this.smartSirenCooldown > 0 || this.smartSirenTimer > 0)) return;
    this.activeSmartKind = kind;
    this.smartSirenTimer = Math.max(0.4, durationSec);
    this.smartSirenCooldown = 4.5;
  }

  public updateSiren(
    dt: number,
    active: boolean,
    dominantKind: SirenKind,
    carSpeed = 20,
  ): void {
    this.smartSirenCooldown = Math.max(0, this.smartSirenCooldown - dt);
    this.smartSirenTimer = Math.max(0, this.smartSirenTimer - dt);

    if (!this.ctx || !this.sirenOsc || !this.sirenSubOsc || !this.sirenFilter || !this.sirenGain) {
      return;
    }

    const now = this.ctx.currentTime;
    const shouldPlay =
      !this.muted &&
      active &&
      this.sirenMode !== 'off' &&
      ((this.sirenMode === 'continuous' && dominantKind !== 'none') ||
        (this.sirenMode === 'smart' && this.smartSirenTimer > 0));

    if (!shouldPlay) {
      this.sirenGain.gain.setTargetAtTime(0, now, 0.06);
      return;
    }

    const activeKind =
      this.sirenMode === 'continuous'
        ? dominantKind
        : this.activeSmartKind !== 'none'
          ? this.activeSmartKind
          : dominantKind;
    if (activeKind === 'none') {
      this.sirenGain.gain.setTargetAtTime(0, now, 0.06);
      return;
    }

    this.sirenPhase += dt;
    const doppler = 0.96 + Math.min(0.09, Math.max(0, carSpeed / 320));
    let freq = 870 + Math.sin(this.sirenPhase * 3.8) * 250;
    if (activeKind === 'fire') {
      freq = 565 + Math.sin(this.sirenPhase * 2.4) * 155;
    } else if (activeKind === 'ambulance') {
      freq = Math.sin(this.sirenPhase * 4.2) >= 0 ? 880 : 660;
    }

    const targetFreq = freq * doppler;
    const smoothTime = activeKind === 'ambulance' ? 0.018 : 0.04;
    this.sirenOsc.frequency.setTargetAtTime(targetFreq, now, smoothTime);
    this.sirenSubOsc.frequency.setTargetAtTime(targetFreq * 0.5, now, smoothTime);
    this.sirenFilter.frequency.setTargetAtTime(targetFreq * 1.12, now, 0.05);

    const maxGain = 0.085 * this.sirenVolume;
    const fadeTail =
      this.sirenMode === 'smart' ? Math.min(1, this.smartSirenTimer / 0.35) : 1;
    this.sirenGain.gain.setTargetAtTime(maxGain * fadeTail, now, 0.05);
  }

  public getMasterAudioStream(): MediaStream | null {
    if (!this.ctx || !this.masterGain) return null;
    if (!this.mediaDest) {
      this.mediaDest = this.ctx.createMediaStreamDestination();
      this.masterGain.connect(this.mediaDest);
    }
    return this.mediaDest.stream;
  }

  public updateRolling(
    speed: number,
    airborne: boolean,
    gForce: number,
    active: boolean,
    wallScrub = 0,
  ): void {
    if (
      !this.ctx ||
      !this.rollOsc ||
      !this.rollSubOsc ||
      !this.rollGain ||
      !this.rollFilter ||
      !this.windFilter ||
      !this.windGain ||
      !this.scrubFilter ||
      !this.scrubGain
    ) {
      return;
    }

    const now = this.ctx.currentTime;
    if (this.muted || !active || speed < 1.5) {
      this.rollGain.gain.setTargetAtTime(0, now, 0.05);
      this.windGain.gain.setTargetAtTime(0, now, 0.05);
      this.scrubGain.gain.setTargetAtTime(0, now, 0.04);
      return;
    }

    const speedRatio = Math.min(1.5, speed / 48);
    const baseFreq = 52 + speedRatio * 105;
    this.rollOsc.frequency.setTargetAtTime(baseFreq, now, 0.04);
    this.rollSubOsc.frequency.setTargetAtTime(baseFreq * 1.98, now, 0.04);

    const filterFreq = airborne
      ? 140 + speedRatio * 140
      : 190 + speedRatio * 680 + Math.min(280, gForce * 65);
    this.rollFilter.frequency.setTargetAtTime(filterFreq, now, 0.05);

    const rollAmp = airborne ? 0.01 : Math.min(0.11, 0.02 + speedRatio * 0.07);
    this.rollGain.gain.setTargetAtTime(rollAmp, now, 0.04);

    // Aerodynamic wind rush increases smoothly with speed & airborne height
    const windAmp = Math.min(0.085, Math.max(0, speedRatio - 0.25) * (airborne ? 0.075 : 0.045));
    this.windFilter.frequency.setTargetAtTime(360 + speedRatio * 1100, now, 0.06);
    this.windGain.gain.setTargetAtTime(windAmp, now, 0.06);

    // Plastic rail wall-scrub hiss
    const clampedScrub = Math.max(0, Math.min(1, wallScrub));
    const scrubAmp = clampedScrub > 0.05 && !airborne ? clampedScrub * 0.08 : 0;
    this.scrubFilter.frequency.setTargetAtTime(1600 + speedRatio * 1400, now, 0.04);
    this.scrubGain.gain.setTargetAtTime(scrubAmp, now, 0.03);
  }

  public playBoosterBlast(): void {
    if (this.muted || !this.ctx || !this.compressor) return;
    const now = this.ctx.currentTime;

    // Electric turbine whine sweep
    const osc = this.ctx.createOscillator();
    const gain = this.ctx.createGain();
    osc.type = 'sawtooth';
    osc.frequency.setValueAtTime(190, now);
    osc.frequency.exponentialRampToValueAtTime(860, now + 0.16);
    osc.frequency.exponentialRampToValueAtTime(420, now + 0.34);

    gain.gain.setValueAtTime(0.001, now);
    gain.gain.linearRampToValueAtTime(0.14, now + 0.03);
    gain.gain.exponentialRampToValueAtTime(0.001, now + 0.36);

    osc.connect(gain);
    gain.connect(this.compressor);
    osc.start(now);
    osc.stop(now + 0.38);

    // Sub-punch kick for booster impact
    const sub = this.ctx.createOscillator();
    const subGain = this.ctx.createGain();
    sub.type = 'sine';
    sub.frequency.setValueAtTime(135, now);
    sub.frequency.exponentialRampToValueAtTime(48, now + 0.18);
    subGain.gain.setValueAtTime(0.18, now);
    subGain.gain.exponentialRampToValueAtTime(0.001, now + 0.2);
    sub.connect(subGain);
    subGain.connect(this.compressor);
    sub.start(now);
    sub.stop(now + 0.22);

    // Crisp air burst from pre-allocated noise buffer
    if (this.noiseBuffer) {
      const noise = this.ctx.createBufferSource();
      noise.buffer = this.noiseBuffer;
      const filter = this.ctx.createBiquadFilter();
      filter.type = 'bandpass';
      filter.frequency.setValueAtTime(1200, now);
      filter.frequency.exponentialRampToValueAtTime(2800, now + 0.22);
      const nGain = this.ctx.createGain();
      nGain.gain.setValueAtTime(0.12, now);
      nGain.gain.exponentialRampToValueAtTime(0.001, now + 0.26);
      noise.connect(filter);
      filter.connect(nGain);
      nGain.connect(this.compressor);
      noise.start(now);
      noise.stop(now + 0.28);
    }
  }

  public playJumpWhoosh(): void {
    if (this.muted || !this.ctx || !this.compressor || !this.noiseBuffer) return;
    const now = this.ctx.currentTime;

    const src = this.ctx.createBufferSource();
    src.buffer = this.noiseBuffer;
    const filter = this.ctx.createBiquadFilter();
    filter.type = 'bandpass';
    filter.Q.value = 1.8;
    filter.frequency.setValueAtTime(420, now);
    filter.frequency.exponentialRampToValueAtTime(1950, now + 0.22);

    const gain = this.ctx.createGain();
    gain.gain.setValueAtTime(0.001, now);
    gain.gain.linearRampToValueAtTime(0.13, now + 0.05);
    gain.gain.exponentialRampToValueAtTime(0.001, now + 0.28);

    src.connect(filter);
    filter.connect(gain);
    gain.connect(this.compressor);
    src.start(now);
    src.stop(now + 0.3);
  }

  public playLandingThump(intensity = 1): void {
    if (this.muted || !this.ctx || !this.compressor) return;
    const now = this.ctx.currentTime;
    const clamped = Math.min(1.5, Math.max(0.3, intensity));

    // Hollow ABS plastic track clack
    const osc = this.ctx.createOscillator();
    const gain = this.ctx.createGain();
    osc.type = 'triangle';
    osc.frequency.setValueAtTime(165, now);
    osc.frequency.exponentialRampToValueAtTime(46, now + 0.14);

    gain.gain.setValueAtTime(0.2 * clamped, now);
    gain.gain.exponentialRampToValueAtTime(0.001, now + 0.16);

    osc.connect(gain);
    gain.connect(this.compressor);
    osc.start(now);
    osc.stop(now + 0.17);

    // Subtle chassis rattle transient
    if (this.noiseBuffer) {
      const noise = this.ctx.createBufferSource();
      noise.buffer = this.noiseBuffer;
      const filter = this.ctx.createBiquadFilter();
      filter.type = 'highpass';
      filter.frequency.value = 950;
      const nGain = this.ctx.createGain();
      nGain.gain.setValueAtTime(0.07 * clamped, now);
      nGain.gain.exponentialRampToValueAtTime(0.001, now + 0.08);
      noise.connect(filter);
      filter.connect(nGain);
      nGain.connect(this.compressor);
      noise.start(now);
      noise.stop(now + 0.09);
    }
  }

  public playCountdownBeep(isGo: boolean): void {
    if (this.muted || !this.ctx || !this.compressor) return;
    const now = this.ctx.currentTime;
    const osc = this.ctx.createOscillator();
    const gain = this.ctx.createGain();
    osc.type = isGo ? 'triangle' : 'sine';
    osc.frequency.setValueAtTime(isGo ? 880 : 440, now);

    const dur = isGo ? 0.32 : 0.16;
    gain.gain.setValueAtTime(0.15, now);
    gain.gain.exponentialRampToValueAtTime(0.001, now + dur);

    osc.connect(gain);
    gain.connect(this.compressor);
    osc.start(now);
    osc.stop(now + dur + 0.02);
  }

  public playFinishFanfare(won: boolean): void {
    if (this.muted || !this.ctx || !this.compressor) return;
    const now = this.ctx.currentTime;
    const notes = won ? [523.25, 659.25, 783.99, 1046.5] : [440, 523.25, 659.25];
    notes.forEach((freq, i) => {
      if (!this.ctx || !this.compressor) return;
      const t = now + i * 0.085;
      const osc = this.ctx.createOscillator();
      const gain = this.ctx.createGain();
      osc.type = 'triangle';
      osc.frequency.setValueAtTime(freq, t);
      gain.gain.setValueAtTime(0.13, t);
      gain.gain.exponentialRampToValueAtTime(0.001, t + 0.34);
      osc.connect(gain);
      gain.connect(this.compressor);
      osc.start(t);
      osc.stop(t + 0.36);
    });
  }

  public playWaterSplash(): void {
    if (this.muted || !this.ctx || !this.compressor) return;
    const now = this.ctx.currentTime;

    if (this.noiseBuffer) {
      const noise = this.ctx.createBufferSource();
      noise.buffer = this.noiseBuffer;

      const filter = this.ctx.createBiquadFilter();
      filter.type = 'bandpass';
      filter.frequency.setValueAtTime(1150, now);
      filter.frequency.exponentialRampToValueAtTime(300, now + 0.55);
      filter.Q.value = 1.05;

      const gain = this.ctx.createGain();
      gain.gain.setValueAtTime(0.24, now);
      gain.gain.exponentialRampToValueAtTime(0.001, now + 0.62);

      noise.connect(filter);
      filter.connect(gain);
      gain.connect(this.compressor);
      noise.start(now);
      noise.stop(now + 0.64);
    }

    // Low water plunge thud
    const sub = this.ctx.createOscillator();
    const subGain = this.ctx.createGain();
    sub.type = 'sine';
    sub.frequency.setValueAtTime(150, now);
    sub.frequency.exponentialRampToValueAtTime(52, now + 0.24);
    subGain.gain.setValueAtTime(0.18, now);
    subGain.gain.exponentialRampToValueAtTime(0.001, now + 0.26);
    sub.connect(subGain);
    subGain.connect(this.compressor);
    sub.start(now);
    sub.stop(now + 0.28);
  }

  public dispose(): void {
    try {
      this.rollOsc?.stop();
      this.rollSubOsc?.stop();
      this.windSource?.stop();
      this.scrubSource?.stop();
      this.sirenOsc?.stop();
      this.sirenSubOsc?.stop();
      void this.ctx?.close();
    } catch {
      // ignore close errors
    }
    this.mediaDest = null;
    this.ctx = null;
    this.initialized = false;
  }
}
