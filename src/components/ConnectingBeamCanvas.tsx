import { useEffect, useRef } from "react";

interface ConnectingBeamCanvasProps {
  audioLevel: number;
  isSpeaking: boolean;
  height?: number;
  isDarkMode: boolean;
}

/**
 * 60fps fluid aerosol waveform visualizer matching `DynamicNotchConnectingBeamView.swift`.
 */
export function ConnectingBeamCanvas({
  audioLevel,
  isSpeaking,
  height = 24,
  isDarkMode,
}: ConnectingBeamCanvasProps) {
  const canvasRef = useRef<HTMLCanvasElement | null>(null);
  const stateRef = useRef({ audioLevel, isSpeaking, isDarkMode });
  stateRef.current = { audioLevel, isSpeaking, isDarkMode };

  useEffect(() => {
    const canvas = canvasRef.current;
    if (!canvas) return;
    const ctx = canvas.getContext("2d");
    if (!ctx) return;

    let rafId = 0;
    const startTime = performance.now();

    const envelope = (relX: number) =>
      Math.pow(Math.max(0, Math.sin(relX * Math.PI)), 0.44);

    const draw = (now: number) => {
      const { audioLevel: lvlRaw, isSpeaking: speaking, isDarkMode: dark } =
        stateRef.current;

      const dpr = Math.min(window.devicePixelRatio || 1, 2);
      const width = canvas.clientWidth || 160;
      const cssH = canvas.clientHeight || height;
      const targetW = Math.round(width * dpr);
      const targetH = Math.round(cssH * dpr);

      if (canvas.width !== targetW || canvas.height !== targetH) {
        canvas.width = targetW;
        canvas.height = targetH;
      }

      ctx.save();
      ctx.scale(dpr, dpr);
      ctx.clearRect(0, 0, width, cssH);

      const time = (now - startTime) / 1000;
      const midY = cssH / 2;
      const level = Math.max(0.08, Math.min(1.0, lvlRaw * 3.2));
      const waveAmp = speaking
        ? Math.max(6.0, cssH * 0.52 * level)
        : 4.0 + Math.sin(time * 2.2) * 1.4;

      const step = 2.0;
      const topA: Array<[number, number]> = [];
      const botA: Array<[number, number]> = [];
      const ctrA: Array<[number, number]> = [];
      const topB: Array<[number, number]> = [];
      const botB: Array<[number, number]> = [];

      for (let x = 0; x <= width; x += step) {
        const relX = x / width;
        const env = envelope(relX);
        const p1 = x / 26 + time * 3.2;
        const p2 = x / 40 - time * 2.4;
        const p3 = x / 56 + time * 1.6;
        const q1 = x / 32 - time * 2.8;
        const q2 = x / 48 + time * 2.1;

        topA.push([
          x,
          midY - (Math.sin(p1) * 0.62 + Math.cos(p2) * 0.38) * waveAmp * env,
        ]);
        botA.push([
          x,
          midY +
            (Math.sin(p2 * 0.95) * 0.58 + Math.cos(p3) * 0.42) *
              (waveAmp * 0.95) *
              env,
        ]);
        ctrA.push([
          x,
          midY +
            (Math.sin(p3) * 0.52 + Math.cos(p1) * 0.48) *
              (waveAmp * 0.72) *
              env,
        ]);
        topB.push([
          x,
          midY -
            (Math.sin(q1) * 0.55 + Math.cos(q2) * 0.45) *
              (waveAmp * 0.75) *
              env,
        ]);
        botB.push([
          x,
          midY +
            (Math.sin(q2) * 0.5 + Math.cos(q1) * 0.5) *
              (waveAmp * 0.7) *
              env,
        ]);
      }

      const gradPrimary = ctx.createLinearGradient(0, midY, width, midY);
      const gradSecondary = ctx.createLinearGradient(0, midY, width, midY);

      if (dark) {
        gradPrimary.addColorStop(0.0, "rgba(255,255,255,0)");
        gradPrimary.addColorStop(0.05, "rgba(255,255,255,0.85)");
        gradPrimary.addColorStop(0.2, "rgba(255,255,255,1)");
        gradPrimary.addColorStop(0.52, "rgba(115,217,255,0.95)");
        gradPrimary.addColorStop(0.82, "rgba(255,232,208,0.95)");
        gradPrimary.addColorStop(0.95, "rgba(255,232,208,0.5)");
        gradPrimary.addColorStop(1.0, "rgba(255,232,208,0)");

        gradSecondary.addColorStop(0.0, "rgba(128,217,255,0)");
        gradSecondary.addColorStop(0.12, "rgba(128,217,255,0.6)");
        gradSecondary.addColorStop(0.5, "rgba(102,230,217,0.75)");
        gradSecondary.addColorStop(0.88, "rgba(255,232,208,0.65)");
        gradSecondary.addColorStop(1.0, "rgba(255,232,208,0)");
      } else {
        gradPrimary.addColorStop(0.0, "rgba(38,41,51,0)");
        gradPrimary.addColorStop(0.05, "rgba(38,41,51,0.85)");
        gradPrimary.addColorStop(0.2, "rgba(38,41,51,1)");
        gradPrimary.addColorStop(0.52, "rgba(199,122,51,0.95)");
        gradPrimary.addColorStop(0.82, "rgba(115,66,31,0.95)");
        gradPrimary.addColorStop(0.95, "rgba(115,66,31,0.5)");
        gradPrimary.addColorStop(1.0, "rgba(115,66,31,0)");

        gradSecondary.addColorStop(0.0, "rgba(56,56,71,0)");
        gradSecondary.addColorStop(0.12, "rgba(56,56,71,0.6)");
        gradSecondary.addColorStop(0.5, "rgba(217,140,64,0.7)");
        gradSecondary.addColorStop(0.88, "rgba(115,66,31,0.6)");
        gradSecondary.addColorStop(1.0, "rgba(115,66,31,0)");
      }

      // Pass 1: Volumetric Fluid Ribbon A
      ctx.save();
      ctx.filter = "blur(5px)";
      ctx.beginPath();
      topA.forEach(([x, y], idx) => (idx === 0 ? ctx.moveTo(x, y) : ctx.lineTo(x, y)));
      for (let i = botA.length - 1; i >= 0; i--) {
        ctx.lineTo(botA[i][0], botA[i][1]);
      }
      ctx.closePath();
      ctx.fillStyle = gradPrimary;
      ctx.fill();
      ctx.restore();

      // Pass 2: Counter-Current Fluid Ribbon B
      ctx.save();
      ctx.filter = "blur(3px)";
      ctx.beginPath();
      topB.forEach(([x, y], idx) => (idx === 0 ? ctx.moveTo(x, y) : ctx.lineTo(x, y)));
      for (let i = botB.length - 1; i >= 0; i--) {
        ctx.lineTo(botB[i][0], botB[i][1]);
      }
      ctx.closePath();
      ctx.fillStyle = gradSecondary;
      ctx.fill();
      ctx.restore();

      // Pass 3: Soft Surface Currents & Core Streamline
      ctx.save();
      ctx.filter = "blur(1px)";
      ctx.strokeStyle = gradPrimary;
      for (const [pts, lw] of [
        [topA, 1.4],
        [botA, 1.3],
        [ctrA, 1.4],
      ] as const) {
        ctx.beginPath();
        pts.forEach(([x, y], idx) => (idx === 0 ? ctx.moveTo(x, y) : ctx.lineTo(x, y)));
        ctx.lineWidth = lw;
        ctx.stroke();
      }
      ctx.restore();

      // Pass 4: 108 Atomized Aerosol Micro-Particles
      const particleCount = 108;
      for (let i = 0; i < particleCount; i++) {
        const fraction = i / particleCount;
        const speed = 16 + (i % 13) * 3.8;
        const pX = (width * fraction + time * speed) % width;
        const relX = pX / width;
        const env = envelope(relX);
        const spraySpread = (speaking ? 12.0 * level : 5.8) * env;
        const spray = Math.sin(time * 3.4 + i * 2.1) * spraySpread;
        const p1 = pX / 26 + time * 3.2;
        const p3 = pX / 56 + time * 1.6;
        const waveCenterY =
          midY + (Math.sin(p3) * 0.52 + Math.cos(p1) * 0.48) * (waveAmp * 0.72) * env;
        const pY = waveCenterY + spray;

        const twinkle = 0.5 + 0.5 * Math.abs(Math.sin(time * 3.2 + i * 1.9));
        const alpha = (speaking ? 0.9 : 0.48) * env * twinkle;

        if (dark) {
          ctx.fillStyle =
            relX < 0.32
              ? `rgba(255,255,255,${alpha})`
              : relX < 0.68
                ? `rgba(140,224,255,${alpha})`
                : `rgba(255,232,208,${alpha})`;
        } else {
          ctx.fillStyle =
            relX < 0.32
              ? `rgba(38,41,51,${alpha})`
              : relX < 0.68
                ? `rgba(199,122,51,${alpha})`
                : `rgba(115,66,31,${alpha})`;
        }

        ctx.beginPath();
        ctx.arc(pX, pY, 0.75, 0, Math.PI * 2);
        ctx.fill();
      }

      ctx.restore();
      rafId = requestAnimationFrame(draw);
    };

    rafId = requestAnimationFrame(draw);
    return () => cancelAnimationFrame(rafId);
  }, [height]);

  return (
    <canvas
      ref={canvasRef}
      style={{ width: "100%", height: `${height}px`, display: "block" }}
    />
  );
}
