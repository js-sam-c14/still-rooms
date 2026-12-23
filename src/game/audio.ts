/** Procedural Web Audio. Nothing is audible until start() from the Enter click. */

type Bus = {
  ctx: AudioContext;
  master: GainNode;
  ambience: GainNode;
  sfx: GainNode;
  breath: GainNode;
  drip: PannerNode;
  knock: PannerNode;
};

export class GameAudio {
  unlocked = false;
  private ctx: AudioContext | null = null;
  private bus: Bus | null = null;
  private started = false;
  private noise: AudioBuffer | null = null;
  private drones: OscillatorNode[] = [];
  private loops: AudioBufferSourceNode[] = [];
  private nextDrip = 0;

  /** Create the context and resume it. Must run synchronously inside a gesture. */
  unlock(): void {
    if (typeof AudioContext === "undefined") return;
    if (!this.ctx) {
      const ctx = new AudioContext({ latencyHint: "interactive" });
      this.ctx = ctx;
      const master = ctx.createGain();
      master.gain.setValueAtTime(0, ctx.currentTime);
      master.connect(ctx.destination);
      const ambience = ctx.createGain();
      ambience.gain.setValueAtTime(0.55, ctx.currentTime);
      ambience.connect(master);
      const sfx = ctx.createGain();
      sfx.gain.setValueAtTime(0.8, ctx.currentTime);
      sfx.connect(master);
      const breath = ctx.createGain();
      breath.gain.setValueAtTime(0.0001, ctx.currentTime);
      breath.connect(sfx);
      const drip = ctx.createPanner();
      drip.panningModel = "HRTF";
      drip.distanceModel = "inverse";
      drip.refDistance = 1.5;
      drip.maxDistance = 32;
      drip.rolloffFactor = 1.4;
      drip.positionX.value = 0.35;
      drip.positionY.value = 2.35;
      drip.positionZ.value = -11.5;
      drip.connect(ambience);
      const knock = ctx.createPanner();
      knock.panningModel = "HRTF";
      knock.distanceModel = "inverse";
      knock.refDistance = 1.2;
      knock.maxDistance = 18;
      knock.rolloffFactor = 1.1;
      knock.connect(sfx);
      this.bus = { ctx, master, ambience, sfx, breath, drip, knock };
      this.noise = this.makeNoise(ctx, 1.2);
      this.buildBreath(this.noise);
    }
    if (this.ctx.state !== "running") void this.ctx.resume();
    this.unlocked = true;
  }

  /** Fade the mixer in and start loops. Call synchronously from Enter, after unlock. */
  start(): void {
    this.unlock();
    const bus = this.bus;
    if (!bus) return;
    const now = bus.ctx.currentTime;
    bus.master.gain.setTargetAtTime(0.9, now, 0.06);
    if (this.started) return;
    this.started = true;
    this.startDrones();
    this.startRoomNoise();
    this.nextDrip = now + 1.4;
  }

  resume(): void {
    if (!this.unlocked || !this.ctx) return;
    if (this.ctx.state !== "running") void this.ctx.resume();
  }

  setBreath(exert: number): void {
    const bus = this.bus;
    if (!bus || !this.started) return;
    const gain = 0.012 + exert * 0.055;
    bus.breath.gain.setTargetAtTime(gain, bus.ctx.currentTime, 0.12);
  }

  updateListener(
    x: number,
    y: number,
    z: number,
    fx: number,
    fy: number,
    fz: number,
    ux: number,
    uy: number,
    uz: number,
  ): void {
    const bus = this.bus;
    if (!bus || !this.started) return;
    const t = bus.ctx.currentTime;
    const L = bus.ctx.listener;
    L.positionX.setValueAtTime(x, t);
    L.positionY.setValueAtTime(y, t);
    L.positionZ.setValueAtTime(z, t);
    L.forwardX.setValueAtTime(fx, t);
    L.forwardY.setValueAtTime(fy, t);
    L.forwardZ.setValueAtTime(fz, t);
    L.upX.setValueAtTime(ux, t);
    L.upY.setValueAtTime(uy, t);
    L.upZ.setValueAtTime(uz, t);
    if (t >= this.nextDrip) {
      this.drip();
      this.nextDrip = t + 2.6 + Math.random() * 5.4;
    }
  }

  foot(crouch: boolean): void {
    if (!this.noise) return;
    const rate = (crouch ? 0.62 : 0.9) + Math.random() * 0.35;
    const gain = (crouch ? 0.03 : 0.07) * (0.85 + Math.random() * 0.3);
    this.burst(this.noise, {
      dur: crouch ? 0.045 : 0.055,
      gain,
      rate,
      type: "lowpass",
      freq: crouch ? 420 : 1400,
      bus: "sfx",
    });
  }

  land(): void {
    if (!this.noise) return;
    this.burst(this.noise, {
      dur: 0.12,
      gain: 0.16,
      rate: 0.5 + Math.random() * 0.1,
      type: "lowpass",
      freq: 320,
      bus: "sfx",
    });
  }

  shot(): void {
    const bus = this.bus;
    if (!bus || !this.noise) return;
    this.burst(this.noise, {
      dur: 0.09,
      gain: 0.28,
      rate: 0.75 + Math.random() * 0.4,
      type: "highpass",
      freq: 700,
      bus: "sfx",
    });
    this.tone(95, 42, 0.16, 0.32, bus.sfx);
  }

  empty(): void {
    if (!this.noise) return;
    this.burst(this.noise, {
      dur: 0.03,
      gain: 0.07,
      rate: 1.6,
      type: "highpass",
      freq: 2200,
      bus: "sfx",
    });
  }

  interact(): void {
    const bus = this.bus;
    if (!bus) return;
    this.tone(740, 540, 0.045, 0.05, bus.sfx);
  }

  reloadClick(): void {
    const bus = this.bus;
    if (!bus || !this.noise) return;
    this.tone(980, 700, 0.04, 0.06, bus.sfx);
    this.burst(this.noise, {
      dur: 0.025,
      gain: 0.05,
      rate: 1.2,
      type: "bandpass",
      freq: 1600,
      bus: "sfx",
    });
  }

  knockAt(x: number, y: number, z: number): void {
    const bus = this.bus;
    if (!bus) return;
    const t = bus.ctx.currentTime;
    bus.knock.positionX.setValueAtTime(x, t);
    bus.knock.positionY.setValueAtTime(y, t);
    bus.knock.positionZ.setValueAtTime(z, t);
    this.tone(160, 70, 0.14, 0.05, bus.knock);
  }

  dispose(): void {
    for (const o of this.drones) {
      try {
        o.stop();
        o.disconnect();
      } catch {
        /* already stopped */
      }
    }
    for (const s of this.loops) {
      try {
        s.stop();
        s.disconnect();
      } catch {
        /* already stopped */
      }
    }
    this.drones = [];
    this.loops = [];
    const ctx = this.ctx;
    this.ctx = null;
    this.bus = null;
    this.started = false;
    this.unlocked = false;
    if (ctx) void ctx.close();
  }

  private buildBreath(noise: AudioBuffer): void {
    const bus = this.bus;
    if (!bus) return;
    const src = bus.ctx.createBufferSource();
    src.buffer = noise;
    src.loop = true;
    const filter = bus.ctx.createBiquadFilter();
    filter.type = "bandpass";
    filter.frequency.value = 480;
    filter.Q.value = 0.7;
    src.connect(filter);
    filter.connect(bus.breath);
    src.start();
    this.loops.push(src);
  }

  private startDrones(): void {
    const bus = this.bus;
    if (!bus) return;
    for (const freq of [55, 82]) {
      const osc = bus.ctx.createOscillator();
      osc.type = "sine";
      osc.frequency.value = freq;
      const g = bus.ctx.createGain();
      g.gain.setValueAtTime(0.0001, bus.ctx.currentTime);
      g.gain.setTargetAtTime(0.03, bus.ctx.currentTime, 0.4);
      osc.connect(g);
      g.connect(bus.ambience);
      osc.start();
      this.drones.push(osc);
    }
  }

  private startRoomNoise(): void {
    const bus = this.bus;
    if (!bus || !this.noise) return;
    const src = bus.ctx.createBufferSource();
    src.buffer = this.noise;
    src.loop = true;
    const filter = bus.ctx.createBiquadFilter();
    filter.type = "lowpass";
    filter.frequency.value = 240;
    const g = bus.ctx.createGain();
    g.gain.value = 0.045;
    src.connect(filter);
    filter.connect(g);
    g.connect(bus.ambience);
    src.start();
    this.loops.push(src);
  }

  private drip(): void {
    const bus = this.bus;
    if (!bus) return;
    this.tone(1680 + Math.random() * 400, 420, 0.09, 0.025, bus.drip);
  }

  private tone(from: number, to: number, dur: number, gain: number, dest: AudioNode): void {
    const bus = this.bus;
    if (!bus) return;
    const ctx = bus.ctx;
    const osc = ctx.createOscillator();
    osc.type = "sine";
    const g = ctx.createGain();
    const now = ctx.currentTime;
    osc.frequency.setValueAtTime(from, now);
    osc.frequency.exponentialRampToValueAtTime(Math.max(30, to), now + dur);
    g.gain.setValueAtTime(gain, now);
    g.gain.exponentialRampToValueAtTime(0.0001, now + dur);
    osc.connect(g);
    g.connect(dest);
    osc.onended = () => {
      osc.disconnect();
      g.disconnect();
    };
    osc.start(now);
    osc.stop(now + dur + 0.02);
  }

  private burst(
    buffer: AudioBuffer,
    opts: {
      dur: number;
      gain: number;
      rate: number;
      type: BiquadFilterType;
      freq: number;
      bus: "sfx";
    },
  ): void {
    const bus = this.bus;
    if (!bus) return;
    const ctx = bus.ctx;
    const src = ctx.createBufferSource();
    src.buffer = buffer;
    src.playbackRate.value = opts.rate;
    const filter = ctx.createBiquadFilter();
    filter.type = opts.type;
    filter.frequency.value = opts.freq;
    const g = ctx.createGain();
    const now = ctx.currentTime;
    g.gain.setValueAtTime(opts.gain, now);
    g.gain.exponentialRampToValueAtTime(0.0001, now + opts.dur);
    src.connect(filter);
    filter.connect(g);
    g.connect(bus.sfx);
    src.onended = () => {
      src.disconnect();
      filter.disconnect();
      g.disconnect();
    };
    src.start(now);
    src.stop(now + opts.dur + 0.02);
  }

  private makeNoise(ctx: AudioContext, seconds: number): AudioBuffer {
    const len = Math.floor(ctx.sampleRate * seconds);
    const buf = ctx.createBuffer(1, len, ctx.sampleRate);
    const data = buf.getChannelData(0);
    for (let i = 0; i < len; i++) data[i] = Math.random() * 2 - 1;
    return buf;
  }
}
