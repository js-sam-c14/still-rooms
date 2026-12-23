import { createFileRoute } from "@tanstack/react-router";
import { memo, useEffect, useRef, useState, type RefObject } from "react";
import type { GameApi, Phase } from "@/game/engine";
import { NOTE_TEXT } from "@/game/sim";

export const Route = createFileRoute("/")({ component: Home });

function Home() {
  const rootRef = useRef<HTMLDivElement>(null);
  const canvasRef = useRef<HTMLCanvasElement>(null);
  const hudRef = useRef<HTMLDivElement>(null);
  const apiRef = useRef<GameApi | null>(null);
  const [ready, setReady] = useState(false);
  const [phase, setPhase] = useState<Phase>("title");

  useEffect(() => {
    const root = rootRef.current;
    const canvas = canvasRef.current;
    const hud = hudRef.current;
    if (!root || !canvas || !hud) return;
    let dead = false;
    let api: GameApi | null = null;
    void import("@/game/engine").then(({ mountGame }) => {
      if (dead) return;
      api = mountGame({
        canvas,
        hud,
        root,
        onPhase: (next) => setPhase(next),
      });
      apiRef.current = api;
      root.dataset.ready = "true";
      setReady(true);
    });
    return () => {
      dead = true;
      api?.destroy();
      apiRef.current = null;
      if (root) root.dataset.ready = "false";
    };
  }, []);

  return (
    <div ref={rootRef} className="game-root relative h-dvh w-full overflow-hidden bg-bg text-fg">
      <canvas ref={canvasRef} className="absolute inset-0 h-full w-full" />
      <Vhs />
      <Hud hudRef={hudRef} />
      <div className={phase === "play" ? "touch-ui is-live" : "touch-ui"} data-touch>
        <div className="stick" data-stick>
          <div className="stick-knob" data-knob />
        </div>
        <div className="look" data-look />
        <div className="touch-actions">
          <button type="button" className="touch-btn" data-crouch>
            Crouch
          </button>
          <button type="button" className="touch-btn" data-use>
            Use
          </button>
          <button type="button" className="touch-btn" data-fire>
            Fire
          </button>
        </div>
      </div>
      {phase === "title" ? (
        <Title
          ready={ready}
          onEnter={() => {
            apiRef.current?.enter();
          }}
        />
      ) : null}
      {phase === "pause" ? (
        <Pause
          onResume={() => {
            apiRef.current?.resume();
          }}
        />
      ) : null}
    </div>
  );
}

const Hud = memo(function Hud({ hudRef }: { hudRef: RefObject<HTMLDivElement | null> }) {
  return (
    <div ref={hudRef} className="hud pointer-events-none absolute inset-0 z-20" data-live="0">
      <div className="crosshair" data-crosshair data-armed="0">
        <span className="dot" />
        <span className="arm n" />
        <span className="arm s" />
        <span className="arm e" />
        <span className="arm w" />
      </div>
      <div className="hitmark" data-hit />
      <p className="prompt" data-prompt />
      <p className="ammo" data-ammo data-show="0" />
      <aside className="note-panel" data-note data-open="0">
        <p className="font-mono text-xs tracking-widest text-muted">NOTE</p>
        <p className="mt-3 text-base leading-relaxed">{NOTE_TEXT}</p>
        <p className="mt-4 font-mono text-xs text-muted">E</p>
      </aside>
    </div>
  );
});

function Title({ ready, onEnter }: { ready: boolean; onEnter: () => void }) {
  return (
    <div className="absolute inset-0 z-40 flex items-end p-5 sm:items-center sm:p-12">
      <div className="w-full max-w-md border border-line bg-glass px-6 py-7 sm:px-8">
        <p className="font-mono text-xs tracking-widest text-muted">SYSTEMS</p>
        <h1 className="mt-3 font-serif text-5xl leading-none text-fg sm:text-6xl">Still Rooms</h1>
        <p className="mt-4 max-w-sm text-base leading-relaxed text-fg">
          Empty halls. Your breath. A pistol, if you take it.
        </p>
        <button
          type="button"
          className="mt-6 min-h-11 border border-line bg-bg px-6 font-mono text-sm text-fg disabled:opacity-40"
          disabled={!ready}
          onClick={onEnter}
        >
          Enter
        </button>
        <ul className="mt-6 flex flex-wrap gap-x-4 gap-y-1 font-mono text-xs text-muted">
          <li>WASD</li>
          <li>Shift run</li>
          <li>Ctrl crouch</li>
          <li>Space hop</li>
          <li>mouse look</li>
          <li>E use</li>
          <li>click fire</li>
          <li>R reload</li>
        </ul>
        <p className="mt-5 font-mono text-xs text-muted">Headphones. The hall is mostly breath and distance.</p>
      </div>
    </div>
  );
}

function Pause({ onResume }: { onResume: () => void }) {
  return (
    <div className="absolute inset-0 z-40 flex items-center justify-center p-6">
      <div className="border border-line bg-glass px-8 py-7 text-center">
        <p className="font-mono text-xs tracking-widest text-muted">PAUSED</p>
        <button
          type="button"
          className="mt-5 min-h-11 border border-line bg-bg px-6 font-mono text-sm text-fg"
          onClick={onResume}
        >
          Resume
        </button>
      </div>
    </div>
  );
}

function Vhs() {
  const grainRef = useRef<HTMLCanvasElement>(null);
  useEffect(() => {
    const canvas = grainRef.current;
    if (!canvas) return;
    const ctx = canvas.getContext("2d");
    if (!ctx) return;
    const w = 160;
    const h = 90;
    canvas.width = w;
    canvas.height = h;
    const img = ctx.createImageData(w, h);
    const reduced = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    let raf = 0;
    let acc = 0;
    let last = performance.now();
    const paint = () => {
      const data = img.data;
      for (let i = 0; i < data.length; i += 4) {
        const n = 180 + Math.random() * 70;
        data[i] = n;
        data[i + 1] = n;
        data[i + 2] = n;
        data[i + 3] = 36;
      }
      ctx.putImageData(img, 0, 0);
    };
    const loop = (now: number) => {
      acc += now - last;
      last = now;
      if (acc > 80) {
        acc = 0;
        paint();
      }
      raf = requestAnimationFrame(loop);
    };
    paint();
    if (!reduced) raf = requestAnimationFrame(loop);
    return () => cancelAnimationFrame(raf);
  }, []);
  return (
    <>
      <div className="vhs-vignette absolute inset-0 z-10" />
      <div className="vhs-scan absolute inset-0 z-10" />
      <canvas ref={grainRef} className="grain absolute inset-0 z-10 h-full w-full" aria-hidden />
    </>
  );
}
