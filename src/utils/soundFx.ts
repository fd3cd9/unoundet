class SoundFX {
  private ctx: AudioContext | null = null;
  public muted = false;

  private getContext(): AudioContext | null {
    if (this.muted || typeof window === 'undefined') return null;
    if (!this.ctx) {
      const AudioCtx = window.AudioContext || (window as unknown as { webkitAudioContext: typeof AudioContext }).webkitAudioContext;
      if (AudioCtx) {
        this.ctx = new AudioCtx();
      }
    }
    if (this.ctx && this.ctx.state === 'suspended') {
      this.ctx.resume().catch(() => {});
    }
    return this.ctx;
  }

  private tone(freq: number, duration: number, type: OscillatorType = 'triangle', gainPeak = 0.08, delay = 0) {
    const ctx = this.getContext();
    if (!ctx) return;
    const now = ctx.currentTime + delay;
    const osc = ctx.createOscillator();
    const gain = ctx.createGain();
    osc.type = type;
    osc.frequency.setValueAtTime(freq, now);
    gain.gain.setValueAtTime(0.001, now);
    gain.gain.exponentialRampToValueAtTime(gainPeak, now + 0.015);
    gain.gain.exponentialRampToValueAtTime(0.001, now + duration);
    osc.connect(gain);
    gain.connect(ctx.destination);
    osc.start(now);
    osc.stop(now + duration);
  }

  playCard() {
    this.tone(440, 0.09, 'triangle', 0.07);
    this.tone(587.33, 0.08, 'sine', 0.05, 0.04);
  }

  drawCard() {
    this.tone(330, 0.08, 'sine', 0.06);
  }

  unoCall() {
    this.tone(523.25, 0.12, 'triangle', 0.09, 0);
    this.tone(659.25, 0.12, 'triangle', 0.09, 0.08);
    this.tone(783.99, 0.18, 'triangle', 0.1, 0.16);
  }

  penalty() {
    this.tone(240, 0.15, 'sawtooth', 0.04, 0);
    this.tone(196, 0.2, 'sawtooth', 0.04, 0.1);
  }

  victory() {
    this.tone(523.25, 0.15, 'triangle', 0.09, 0);
    this.tone(659.25, 0.15, 'triangle', 0.09, 0.1);
    this.tone(783.99, 0.15, 'triangle', 0.09, 0.2);
    this.tone(1046.5, 0.35, 'triangle', 0.1, 0.3);
  }
}

export const soundFx = new SoundFX();
