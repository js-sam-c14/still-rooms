import * as THREE from "three";
import { GameAudio } from "./audio";
import {
  createGun,
  createPlayer,
  eyeRayOrigin,
  FIGURES,
  INTERACTS,
  lookDir,
  raycast,
  RELOAD_TIME,
  SOLIDS_CLOSED,
  SOLIDS_OPEN,
  stepPlayer,
  tickGun,
  tryFire,
  tryReload,
  type AABB,
  type Cylinder,
  type InteractVolume,
  type MoveInput,
  type StepFlags,
} from "./sim";

export type Phase = "title" | "play" | "pause";

export type GameApi = {
  enter: () => void;
  resume: () => void;
  destroy: () => void;
};

const LOOK_SENS = 0.0022;
const TOUCH_SENS = 0.0048;
const PITCH_LIM = Math.PI / 2 - 0.02;
const INTERACT_RANGE = 2.6;

const HELD_INTEREST = new Set([
  "KeyW",
  "KeyA",
  "KeyS",
  "KeyD",
  "ArrowUp",
  "ArrowLeft",
  "ArrowDown",
  "ArrowRight",
  "Space",
  "ShiftLeft",
  "ShiftRight",
  "ControlLeft",
  "ControlRight",
  "KeyC",
  "KeyE",
  "KeyR",
]);

declare global {
  interface Window {
    __controlsTest?: {
      getYaw: () => number;
      getSpeed: () => number;
      getPos: () => { x: number; y: number; z: number };
      setKeys: (codes: string[]) => void;
      getGrounded: () => boolean;
    };
  }
}

function clamp(v: number, a: number, b: number): number {
  return Math.max(a, Math.min(b, v));
}

function rayAabb(
  ox: number,
  oy: number,
  oz: number,
  dx: number,
  dy: number,
  dz: number,
  b: AABB,
): number | null {
  let tmin = 0;
  let tmax = Infinity;
  const dims: Array<[number, number, number, number]> = [
    [ox, dx, b.minX, b.maxX],
    [oy, dy, b.minY, b.maxY],
    [oz, dz, b.minZ, b.maxZ],
  ];
  for (const [o, d, mn, mx] of dims) {
    if (Math.abs(d) < 1e-8) {
      if (o < mn || o > mx) return null;
    } else {
      let t1 = (mn - o) / d;
      let t2 = (mx - o) / d;
      if (t1 > t2) {
        const s = t1;
        t1 = t2;
        t2 = s;
      }
      tmin = Math.max(tmin, t1);
      tmax = Math.min(tmax, t2);
      if (tmin > tmax) return null;
    }
  }
  if (tmax < 0) return null;
  if (tmin >= 0) return tmin;
  return null;
}

function volumesOverlap(a: AABB, b: AABB): boolean {
  return (
    a.minX < b.maxX &&
    a.maxX > b.minX &&
    a.minY < b.maxY &&
    a.maxY > b.minY &&
    a.minZ < b.maxZ &&
    a.maxZ > b.minZ
  );
}

function spreadDir(dir: { x: number; y: number; z: number }, amt: number) {
  const ax = Math.abs(dir.y) < 0.9 ? 0 : 1;
  const ay = Math.abs(dir.y) < 0.9 ? 1 : 0;
  let sx = dir.y * 0 - dir.z * ay;
  let sy = dir.z * ax - dir.x * 0;
  let sz = dir.x * ay - dir.y * ax;
  const sl = Math.hypot(sx, sy, sz) || 1;
  sx /= sl;
  sy /= sl;
  sz /= sl;
  const ux = sy * dir.z - sz * dir.y;
  const uy = sz * dir.x - sx * dir.z;
  const uz = sx * dir.y - sy * dir.x;
  const rx = (Math.random() * 2 - 1) * amt;
  const ry = (Math.random() * 2 - 1) * amt;
  const x = dir.x + sx * rx + ux * ry;
  const y = dir.y + sy * rx + uy * ry;
  const z = dir.z + sz * rx + uz * ry;
  const len = Math.hypot(x, y, z) || 1;
  return { x: x / len, y: y / len, z: z / len };
}

type Figure = {
  id: string;
  hp: number;
  group: THREE.Group;
  mats: THREE.MeshStandardMaterial[];
  noticed: boolean;
  twitch: number;
  dead: boolean;
  fall: number;
  baseX: number;
  baseZ: number;
  flash: number;
};

export function mountGame(opts: {
  canvas: HTMLCanvasElement;
  hud: HTMLElement;
  root: HTMLElement;
  onPhase: (phase: Phase) => void;
}): GameApi {
  const { canvas, hud, root, onPhase } = opts;
  const player = createPlayer();
  const gun = createGun();
  const audio = new GameAudio();
  const held = new Set<string>();
  let probeOverride = false;
  let playing = false;
  let paused = false;
  let hadLock = false;
  let destroyed = false;
  let doorOpen = false;
  let lampBright = false;
  let noteOpen = false;
  let solids: readonly AABB[] = SOLIDS_CLOSED;
  let bodies: Cylinder[] = FIGURES.map((f) => ({ ...f }));
  let fireHeld = false;
  let fireQueued = false;
  let useTouch = false;
  let prevKeys = new Set<string>();
  let touchCrouch = false;
  let stick = { w: false, a: false, s: false, d: false };
  let recoilPitch = 0;
  let recoilZ = 0;
  let flashFrames = 0;
  let swayX = 0;
  let swayY = 0;
  let swayTargetX = 0;
  let swayTargetY = 0;
  let roll = 0;
  let doorAnim = 0;
  let wasReloading = false;
  let hitUntil = 0;
  let clock = 0;
  const flags: StepFlags = {
    foot: false,
    landed: false,
    sprinting: false,
    moving: false,
    speed: 0,
    bobX: 0,
    bobY: 0,
    breathY: 0,
  };

  const geos = new Set<THREE.BufferGeometry>();
  const mats = new Set<THREE.Material>();

  const renderer = new THREE.WebGLRenderer({
    canvas,
    antialias: true,
    alpha: false,
    powerPreference: "high-performance",
    failIfMajorPerformanceCaveat: false,
    preserveDrawingBuffer: true,
  });
  renderer.outputColorSpace = THREE.SRGBColorSpace;
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure = 0.7;
  renderer.autoClear = false;
  renderer.setClearColor(0x07080a, 1);

  const scene = new THREE.Scene();
  scene.background = new THREE.Color(0x07080a);
  scene.fog = new THREE.FogExp2(0x07080a, 0.042);

  const camera = new THREE.PerspectiveCamera(78, 1, 0.06, 70);
  camera.rotation.order = "YXZ";

  const viewScene = new THREE.Scene();
  const viewCamera = new THREE.PerspectiveCamera(50, 1, 0.04, 6);
  viewScene.add(viewCamera);
  viewScene.add(new THREE.AmbientLight(0xd5d8e0, 1.6));
  const viewKey = new THREE.DirectionalLight(0xeef2f8, 6.5);
  viewKey.position.set(0.5, 0.9, 0.4);
  viewScene.add(viewKey);
  const viewFill = new THREE.DirectionalLight(0xc6b49a, 0.55);
  viewFill.position.set(-0.8, 0.1, -0.3);
  viewScene.add(viewFill);

  const wallMat = trackMat(new THREE.MeshStandardMaterial({ color: 0x6f6c67, roughness: 0.92, metalness: 0.02 }));
  const wallAlt = trackMat(new THREE.MeshStandardMaterial({ color: 0x62605b, roughness: 0.9, metalness: 0.03 }));
  const floorMat = trackMat(new THREE.MeshStandardMaterial({ color: 0x4a4844, roughness: 0.96, metalness: 0.01 }));
  const ceilMat = trackMat(new THREE.MeshStandardMaterial({ color: 0x3a3835, roughness: 0.94, metalness: 0.02 }));
  const doorMat = trackMat(new THREE.MeshStandardMaterial({ color: 0x6a5e52, roughness: 0.78, metalness: 0.05 }));
  const crateMat = trackMat(new THREE.MeshStandardMaterial({ color: 0x5c4636, roughness: 0.84, metalness: 0.04 }));
  const paperMat = trackMat(new THREE.MeshStandardMaterial({ color: 0xd9d3c4, roughness: 0.7, metalness: 0 }));
  const lampMat = trackMat(
    new THREE.MeshStandardMaterial({
      color: 0xc8b48a,
      roughness: 0.45,
      metalness: 0.15,
      emissive: 0xc9b48a,
      emissiveIntensity: 0.15,
    }),
  );

  const floor = new THREE.Mesh(trackGeo(new THREE.BoxGeometry(13.4, 0.08, 31.6)), floorMat);
  floor.position.set(0, -0.04, -6.9);
  scene.add(floor);
  const ceil = new THREE.Mesh(trackGeo(new THREE.BoxGeometry(13.4, 0.08, 31.6)), ceilMat);
  ceil.position.set(0, 3.09, -6.9);
  scene.add(ceil);

  let doorMesh: THREE.Mesh | null = null;
  let doorBaseY = 0;
  for (const b of SOLIDS_CLOSED) {
    const sx = b.maxX - b.minX;
    const sy = b.maxY - b.minY;
    const sz = b.maxZ - b.minZ;
    const mat = b.id === "door" ? doorMat : b.id === "crate" ? crateMat : b.id.includes("hall") || b.id.startsWith("far") ? wallAlt : wallMat;
    const mesh = new THREE.Mesh(trackGeo(new THREE.BoxGeometry(sx, sy, sz)), mat);
    mesh.position.set((b.minX + b.maxX) / 2, (b.minY + b.maxY) / 2, (b.minZ + b.maxZ) / 2);
    scene.add(mesh);
    if (b.id === "door") {
      doorMesh = mesh;
      doorBaseY = mesh.position.y;
    }
  }

  const note = new THREE.Mesh(trackGeo(new THREE.BoxGeometry(0.02, 0.28, 0.2)), paperMat);
  note.position.set(-4.58, 1.4, 2.15);
  scene.add(note);

  const lamp = new THREE.Group();
  const lampBase = new THREE.Mesh(trackGeo(new THREE.BoxGeometry(0.16, 0.08, 0.16)), wallAlt);
  const lampStem = new THREE.Mesh(trackGeo(new THREE.BoxGeometry(0.04, 0.28, 0.04)), wallAlt);
  lampStem.position.y = 0.16;
  const lampShade = new THREE.Mesh(trackGeo(new THREE.BoxGeometry(0.22, 0.12, 0.22)), lampMat);
  lampShade.position.y = 0.32;
  lamp.add(lampBase, lampStem, lampShade);
  lamp.position.set(4.48, 1.22, 1.15);
  scene.add(lamp);

  scene.add(new THREE.HemisphereLight(0xb7c4d6, 0x3a342e, 2.4));
  scene.add(new THREE.AmbientLight(0x9aa3b0, 0.55));

  const startLight = new THREE.PointLight(0xd5e0f0, 46, 22, 2);
  startLight.position.set(0.2, 2.45, 3.4);
  scene.add(startLight);
  const hallLight = new THREE.PointLight(0xc5d4e6, 62, 20, 2);
  hallLight.position.set(0, 2.5, -7.6);
  scene.add(hallLight);
  const farLight = new THREE.PointLight(0xd0d8e8, 58, 22, 2);
  farLight.position.set(0.2, 2.4, -18.2);
  scene.add(farLight);
  const muzzleLight = new THREE.PointLight(0xffc27a, 0, 6, 2);
  scene.add(muzzleLight);

  const figures: Figure[] = FIGURES.map((f) => makeFigure(f.id, f.x, f.z));

  const worldGun = buildPistol(false);
  worldGun.position.set(2.3, 0.98, 3.7);
  worldGun.rotation.set(0.05, 0.9, 0.18);
  scene.add(worldGun);

  const viewGun = buildPistol(true);
  const flash = viewGun.userData.flash as THREE.Mesh;
  viewCamera.add(viewGun);
  viewGun.position.set(0.26, -0.26, -0.52);

  const promptEl = hud.querySelector<HTMLElement>("[data-prompt]");
  const ammoEl = hud.querySelector<HTMLElement>("[data-ammo]");
  const noteEl = hud.querySelector<HTMLElement>("[data-note]");
  const crossEl = hud.querySelector<HTMLElement>("[data-crosshair]");
  const hitEl = hud.querySelector<HTMLElement>("[data-hit]");
  const knob = root.querySelector<HTMLElement>("[data-knob]");

  function trackGeo<T extends THREE.BufferGeometry>(g: T): T {
    geos.add(g);
    return g;
  }
  function trackMat<T extends THREE.Material>(m: T): T {
    mats.add(m);
    return m;
  }

  function buildPistol(view: boolean): THREE.Group {
    const group = new THREE.Group();
    const metal = trackMat(
      new THREE.MeshStandardMaterial({
        color: view ? 0x454952 : 0x2e3238,
        roughness: 0.42,
        metalness: 0.74,
      }),
    );
    const dark = trackMat(
      new THREE.MeshStandardMaterial({ color: 0x16181c, roughness: 0.55, metalness: 0.45 }),
    );
    const grip = trackMat(
      new THREE.MeshStandardMaterial({ color: 0x3a332c, roughness: 0.72, metalness: 0.08 }),
    );
    const slide = new THREE.Mesh(trackGeo(new THREE.BoxGeometry(0.055, 0.07, 0.22)), metal);
    slide.position.set(0, 0.02, -0.02);
    const barrelGeo = trackGeo(new THREE.CylinderGeometry(0.012, 0.012, 0.12, 8));
    barrelGeo.rotateX(-Math.PI / 2);
    const barrel = new THREE.Mesh(barrelGeo, dark);
    barrel.position.set(0, 0.025, -0.16);
    const gripMesh = new THREE.Mesh(trackGeo(new THREE.BoxGeometry(0.046, 0.11, 0.05)), grip);
    gripMesh.position.set(0, -0.07, 0.055);
    gripMesh.rotation.x = 0.28;
    const mag = new THREE.Mesh(trackGeo(new THREE.BoxGeometry(0.034, 0.07, 0.03)), dark);
    mag.position.set(0, -0.06, 0.03);
    const guard = new THREE.Mesh(trackGeo(new THREE.BoxGeometry(0.04, 0.035, 0.012)), metal);
    guard.position.set(0, -0.03, 0.01);
    const sight = new THREE.Mesh(trackGeo(new THREE.BoxGeometry(0.012, 0.02, 0.02)), dark);
    sight.position.set(0, 0.062, 0.06);
    const front = new THREE.Mesh(trackGeo(new THREE.BoxGeometry(0.008, 0.014, 0.008)), dark);
    front.position.set(0, 0.058, -0.11);
    const flashMat = trackMat(
      new THREE.MeshBasicMaterial({
        color: 0xffc56a,
        transparent: true,
        opacity: 0.95,
        depthTest: false,
      }),
    );
    const flashMesh = new THREE.Mesh(trackGeo(new THREE.SphereGeometry(0.035, 8, 6)), flashMat);
    flashMesh.position.set(0, 0.025, -0.23);
    flashMesh.visible = false;
    group.add(slide, barrel, gripMesh, mag, guard, sight, front, flashMesh);
    group.userData.flash = flashMesh;
    return group;
  }

  function makeFigure(id: string, x: number, z: number): Figure {
    const group = new THREE.Group();
    const body = trackMat(new THREE.MeshStandardMaterial({ color: 0x2a2c31, roughness: 0.78, metalness: 0.04 }));
    const limb = trackMat(new THREE.MeshStandardMaterial({ color: 0x222428, roughness: 0.82, metalness: 0.04 }));
    const head = trackMat(new THREE.MeshStandardMaterial({ color: 0xd9d0c2, roughness: 0.52, metalness: 0.02 }));
    const add = (sx: number, sy: number, sz: number, mat: THREE.MeshStandardMaterial, px: number, py: number, pz: number) => {
      const mesh = new THREE.Mesh(trackGeo(new THREE.BoxGeometry(sx, sy, sz)), mat);
      mesh.position.set(px, py, pz);
      group.add(mesh);
    };
    add(0.16, 0.46, 0.16, limb, -0.1, 0.23, 0);
    add(0.16, 0.46, 0.16, limb, 0.1, 0.23, 0);
    add(0.4, 0.28, 0.2, body, 0, 0.58, 0);
    add(0.46, 0.42, 0.22, body, 0, 0.92, 0);
    add(0.12, 0.46, 0.12, limb, -0.3, 1.02, 0);
    add(0.12, 0.46, 0.12, limb, 0.3, 1.02, 0);
    add(0.1, 0.08, 0.1, head, 0, 1.18, 0);
    add(0.22, 0.26, 0.2, head, 0, 1.38, 0);
    group.position.set(x, 0, z);
    scene.add(group);
    return {
      id,
      hp: 3,
      group,
      mats: [body, limb, head],
      noticed: false,
      twitch: 0,
      dead: false,
      fall: 0,
      baseX: x,
      baseZ: z,
      flash: 0,
    };
  }

  function resize() {
    const w = canvas.clientWidth || window.innerWidth;
    const h = canvas.clientHeight || window.innerHeight;
    const pr = Math.min(window.devicePixelRatio || 1, 1.75);
    renderer.setPixelRatio(pr);
    renderer.setSize(w, h, false);
    camera.aspect = w / Math.max(1, h);
    camera.updateProjectionMatrix();
    viewCamera.aspect = camera.aspect;
    viewCamera.updateProjectionMatrix();
  }

  function requestLock() {
    const el = canvas as HTMLCanvasElement & {
      requestPointerLock: (options?: { unadjustedMovement?: boolean }) => Promise<void> | void;
    };
    try {
      const ret = el.requestPointerLock({ unadjustedMovement: true });
      if (ret && typeof (ret as Promise<void>).catch === "function") {
        void (ret as Promise<void>).catch(() => {
          try {
            canvas.requestPointerLock();
          } catch {
            /* lock unsupported — keyboard still plays */
          }
        });
      }
    } catch {
      try {
        canvas.requestPointerLock();
      } catch {
        /* still play */
      }
    }
  }

  function effectiveKeys(): Set<string> {
    if (probeOverride) return held;
    const keys = new Set(held);
    if (stick.w) keys.add("KeyW");
    if (stick.a) keys.add("KeyA");
    if (stick.s) keys.add("KeyS");
    if (stick.d) keys.add("KeyD");
    if (touchCrouch) keys.add("KeyC");
    return keys;
  }

  function inputFrom(keys: Set<string>, jump: boolean): MoveInput {
    return {
      w: keys.has("KeyW") || keys.has("ArrowUp"),
      a: keys.has("KeyA") || keys.has("ArrowLeft"),
      s: keys.has("KeyS") || keys.has("ArrowDown"),
      d: keys.has("KeyD") || keys.has("ArrowRight"),
      sprint: keys.has("ShiftLeft") || keys.has("ShiftRight"),
      crouch: keys.has("ControlLeft") || keys.has("ControlRight") || keys.has("KeyC"),
      jump,
    };
  }

  function nearestInteract(ox: number, oy: number, oz: number, dx: number, dy: number, dz: number): InteractVolume | null {
    let best: { t: number; v: InteractVolume } | null = null;
    for (const v of INTERACTS) {
      const t = rayAabb(ox, oy, oz, dx, dy, dz, v);
      if (t === null || t < 0 || t > INTERACT_RANGE) continue;
      let blocked = false;
      for (const s of solids) {
        const ts = rayAabb(ox, oy, oz, dx, dy, dz, s);
        if (ts === null || ts < 0) continue;
        if (ts + 0.02 < t && !volumesOverlap(s, v)) {
          blocked = true;
          break;
        }
      }
      if (blocked) continue;
      if (!best || t < best.t) best = { t, v };
    }
    return best?.v ?? null;
  }

  function promptFor(v: InteractVolume | null): string {
    if (!v) return "";
    if (v.kind === "gun" && gun.owned) return "";
    if (v.kind === "door" && doorOpen) return "";
    if (noteOpen) return "";
    return v.label;
  }

  function currentLook() {
    return lookDir(player.yaw, player.pitch);
  }

  function currentEye() {
    return eyeRayOrigin(player, flags.bobX, flags.bobY, flags.breathY);
  }

  function doInteract() {
    if (noteOpen) {
      noteOpen = false;
      audio.interact();
      return;
    }
    const o = currentEye();
    const d = currentLook();
    const hit = nearestInteract(o.x, o.y, o.z, d.x, d.y, d.z);
    if (!hit) return;
    if (hit.kind === "gun" && !gun.owned) {
      gun.owned = true;
      worldGun.visible = false;
      audio.interact();
    } else if (hit.kind === "door" && !doorOpen) {
      doorOpen = true;
      solids = SOLIDS_OPEN;
      audio.interact();
    } else if (hit.kind === "note") {
      noteOpen = true;
      audio.interact();
    } else if (hit.kind === "lamp") {
      lampBright = !lampBright;
      audio.interact();
    }
  }

  function damageFigure(id: string) {
    const fig = figures.find((f) => f.id === id && !f.dead);
    if (!fig) return;
    fig.hp -= 1;
    fig.flash = 0.12;
    for (const m of fig.mats) {
      m.emissive.setHex(0xd8c8b0);
      m.emissiveIntensity = 0.9;
    }
    hitUntil = performance.now() + 120;
    if (fig.hp <= 0) {
      fig.dead = true;
      bodies = bodies.filter((b) => b.id !== id);
    }
  }

  function doShot() {
    const result = tryFire(gun);
    if (result === "shot") {
      audio.shot();
      const o = currentEye();
      const aim = spreadDir(currentLook(), 0.01);
      const hit = raycast(o.x, o.y, o.z, aim.x, aim.y, aim.z, 80, solids, bodies);
      if (hit?.kind === "body") damageFigure(hit.id);
      recoilPitch += 0.045;
      recoilZ = 0.1;
      flashFrames = 2;
      muzzleLight.position.set(o.x, o.y, o.z);
      muzzleLight.intensity = 6;
    } else if (result === "empty") {
      audio.empty();
    }
  }

  function noticeFigures() {
    const o = currentEye();
    const d = currentLook();
    for (const fig of figures) {
      if (fig.noticed || fig.dead) continue;
      const hit = raycast(o.x, o.y, o.z, d.x, d.y, d.z, 9, solids, bodies);
      if (hit && hit.kind === "body" && hit.id === fig.id) {
        fig.noticed = true;
        fig.twitch = 0.45;
        audio.knockAt(fig.baseX, 1.4, fig.baseZ);
      }
    }
  }

  function applyCamera() {
    const eye = currentEye();
    camera.position.set(eye.x, eye.y, eye.z);
    camera.rotation.y = player.yaw;
    camera.rotation.x = -(player.pitch + recoilPitch);
    camera.rotation.z = roll;
    camera.updateMatrixWorld();
  }

  function sim(dt: number) {
    const keys = effectiveKeys();
    const jump = keys.has("Space") && !prevKeys.has("Space");
    const use = (keys.has("KeyE") && !prevKeys.has("KeyE")) || useTouch;
    useTouch = false;
    const reload = keys.has("KeyR") && !prevKeys.has("KeyR");
    prevKeys = new Set(keys);
    const step = stepPlayer(player, inputFrom(keys, jump), dt, solids);
    Object.assign(flags, step);
    tickGun(gun, dt);
    if (fireQueued) {
      fireQueued = false;
      doShot();
    }
    if (reload && tryReload(gun)) audio.reloadClick();
    if (use) doInteract();
    if (wasReloading && gun.reload <= 0 && gun.owned) audio.reloadClick();
    wasReloading = gun.reload > 0;
    if (step.foot) audio.foot(player.crouching);
    if (step.landed) audio.land();
    const exert = step.sprinting ? 1 : step.moving ? 0.35 : 0.08;
    audio.setBreath(player.crouching ? exert * 0.45 : exert);
    noticeFigures();
  }

  function cosmetics(dt: number) {
    clock += dt;
    recoilPitch *= Math.exp(-8 * dt);
    recoilZ *= Math.exp(-10 * dt);
    swayTargetX += (0 - swayTargetX) * (1 - Math.exp(-4 * dt));
    swayTargetY += (0 - swayTargetY) * (1 - Math.exp(-4 * dt));
    swayX += (swayTargetX - swayX) * (1 - Math.exp(-10 * dt));
    swayY += (swayTargetY - swayY) * (1 - Math.exp(-10 * dt));
    const rightX = Math.cos(player.yaw);
    const rightZ = -Math.sin(player.yaw);
    const lateral = player.vx * rightX + player.vz * rightZ;
    const rollTarget = clamp(-lateral * 0.012, -0.05, 0.05);
    roll += (rollTarget - roll) * (1 - Math.exp(-8 * dt));

    const doorTarget = doorOpen ? 1 : 0;
    doorAnim += (doorTarget - doorAnim) * (1 - Math.exp(-5 * dt));
    if (doorMesh) doorMesh.position.y = doorBaseY + doorAnim * 2.4;

    startLight.intensity = lampBright ? 110 : 46;
    lampMat.emissiveIntensity = lampBright ? 0.85 : 0.12;
    const dip = Math.sin(clock * 9.1) > 0.93 ? 0.35 : 1;
    hallLight.intensity = (58 + Math.sin(clock * 17.0) * 4 + Math.sin(clock * 2.3) * 2.2) * dip;

    for (const fig of figures) {
      if (fig.flash > 0) {
        fig.flash -= dt;
        if (fig.flash <= 0) {
          for (const m of fig.mats) m.emissiveIntensity = 0;
        }
      }
      if (fig.twitch > 0) {
        fig.twitch = Math.max(0, fig.twitch - dt);
        const k = fig.twitch / 0.45;
        fig.group.position.x = fig.baseX + Math.sin(clock * 46) * 0.035 * k;
      } else if (!fig.dead) {
        fig.group.position.x = fig.baseX;
      }
      if (fig.dead) {
        fig.fall = Math.min(1, fig.fall + dt * 1.7);
        fig.group.rotation.z = fig.fall * 1.25;
        fig.group.position.y = fig.fall * 0.05;
      }
    }

    const reloadDip = gun.reload > 0 ? Math.sin((1 - gun.reload / RELOAD_TIME) * Math.PI) : 0;
    viewGun.position.set(0.26 + swayX + flags.bobX * 1.4, -0.26 + swayY + flags.bobY * 1.6 + flags.breathY, -0.52 + recoilZ);
    viewGun.rotation.set(recoilPitch * 1.4 + reloadDip * 0.45, swayX * 0.4, -swayX * 0.6);
    flash.visible = flashFrames > 0;
    if (muzzleLight.intensity > 0) muzzleLight.intensity = flashFrames > 0 ? 6 : 0;
  }

  function render() {
    applyCamera();
    if (flashFrames > 0) flashFrames -= 1;
    else muzzleLight.intensity = 0;
    renderer.clear();
    renderer.render(scene, camera);
    if (gun.owned) {
      renderer.clearDepth();
      renderer.render(viewScene, viewCamera);
    }
  }

  function hudSync() {
    hud.dataset.live = playing && !paused ? "1" : "0";
    if (!(playing && !paused)) return;
    const o = currentEye();
    const d = currentLook();
    const label = promptFor(nearestInteract(o.x, o.y, o.z, d.x, d.y, d.z));
    if (promptEl && promptEl.textContent !== label) promptEl.textContent = label;
    if (ammoEl) {
      const text = gun.owned ? `${gun.mag} | ${gun.reserve}` : "";
      if (ammoEl.textContent !== text) ammoEl.textContent = text;
      ammoEl.dataset.show = gun.owned ? "1" : "0";
    }
    if (crossEl) crossEl.dataset.armed = gun.owned ? "1" : "0";
    if (noteEl) noteEl.dataset.open = noteOpen ? "1" : "0";
    if (hitEl) hitEl.classList.toggle("on", performance.now() < hitUntil);
    if (crossEl) crossEl.classList.toggle("is-hit", performance.now() < hitUntil);
  }

  const _fwd = new THREE.Vector3();
  function listenerSyncFast() {
    if (!playing || !audio.unlocked) return;
    camera.updateMatrixWorld();
    camera.getWorldDirection(_fwd);
    const e = camera.matrixWorld.elements;
    audio.updateListener(
      camera.position.x,
      camera.position.y,
      camera.position.z,
      _fwd.x,
      _fwd.y,
      _fwd.z,
      e[4] ?? 0,
      e[5] ?? 1,
      e[6] ?? 0,
    );
  }

  let last = performance.now();
  let raf = 0;
  function frame(now: number) {
    if (destroyed) return;
    raf = requestAnimationFrame(frame);
    const dt = Math.min(0.05, Math.max(0, (now - last) / 1000));
    last = now;
    if (playing && !paused) sim(dt);
    else prevKeys = new Set(effectiveKeys());
    cosmetics(dt);
    hudSync();
    listenerSyncFast();
    render();
  }

  function onKeyDown(e: KeyboardEvent) {
    if (HELD_INTEREST.has(e.code)) e.preventDefault();
    if (!audio.unlocked) audio.unlock();
    if (e.repeat) return;
    if (probeOverride) return;
    held.add(e.code);
  }
  function onKeyUp(e: KeyboardEvent) {
    if (probeOverride) return;
    held.delete(e.code);
  }
  function clearHeld() {
    if (!probeOverride) held.clear();
  }
  function onVisibility() {
    if (document.hidden) clearHeld();
    else audio.resume();
  }
  function onBlur() {
    clearHeld();
  }
  function onMouseMove(e: MouseEvent) {
    if (document.pointerLockElement !== canvas) return;
    if (!playing || paused) return;
    player.yaw -= e.movementX * LOOK_SENS;
    player.pitch -= e.movementY * LOOK_SENS;
    player.pitch = clamp(player.pitch, -PITCH_LIM, PITCH_LIM);
    swayTargetX = clamp(swayTargetX - e.movementX * 0.0016, -0.08, 0.08);
    swayTargetY = clamp(swayTargetY + e.movementY * 0.0012, -0.06, 0.06);
  }
  function onPointerDown(e: PointerEvent) {
    if (!audio.unlocked) audio.unlock();
    if (e.button !== 0) return;
    const target = e.target as HTMLElement | null;
    if (target?.closest("button, [data-nofire], [data-touch]")) return;
    if (!playing || paused) return;
    if (fireHeld) return;
    fireHeld = true;
    fireQueued = true;
  }
  function onPointerUp(e: PointerEvent) {
    if (e.button === 0) fireHeld = false;
  }
  function onLockChange() {
    const locked = document.pointerLockElement === canvas;
    if (locked) {
      hadLock = true;
      if (paused) {
        paused = false;
        onPhase("play");
      }
    } else if (hadLock && playing) {
      paused = true;
      onPhase("pause");
    }
  }
  function onContext(e: Event) {
    e.preventDefault();
  }

  const stickEl = root.querySelector<HTMLElement>("[data-stick]");
  const lookEl = root.querySelector<HTMLElement>("[data-look]");
  const fireBtn = root.querySelector<HTMLElement>("[data-fire]");
  const useBtn = root.querySelector<HTMLElement>("[data-use]");
  const crouchBtn = root.querySelector<HTMLElement>("[data-crouch]");

  let stickId: number | null = null;
  let stickOrigin = { x: 0, y: 0 };
  let lookId: number | null = null;
  let lookLast = { x: 0, y: 0 };

  function onStickDown(e: PointerEvent) {
    if (probeOverride) return;
    stickId = e.pointerId;
    stickOrigin = { x: e.clientX, y: e.clientY };
    stickEl?.setPointerCapture(e.pointerId);
    e.preventDefault();
  }
  function onStickMove(e: PointerEvent) {
    if (e.pointerId !== stickId || probeOverride) return;
    const dx = e.clientX - stickOrigin.x;
    const dy = e.clientY - stickOrigin.y;
    const dead = 14;
    stick.a = dx < -dead;
    stick.d = dx > dead;
    stick.w = dy < -dead;
    stick.s = dy > dead;
    const mag = Math.min(36, Math.hypot(dx, dy));
    const ang = Math.atan2(dy, dx);
    if (knob) {
      knob.style.transform = `translate(${Math.cos(ang) * mag}px, ${Math.sin(ang) * mag}px)`;
    }
  }
  function onStickUp(e: PointerEvent) {
    if (e.pointerId !== stickId) return;
    stickId = null;
    stick = { w: false, a: false, s: false, d: false };
    if (knob) knob.style.transform = "translate(0px, 0px)";
  }
  function onLookDown(e: PointerEvent) {
    if ((e.target as HTMLElement | null)?.closest("button")) return;
    lookId = e.pointerId;
    lookLast = { x: e.clientX, y: e.clientY };
    lookEl?.setPointerCapture(e.pointerId);
  }
  function onLookMove(e: PointerEvent) {
    if (e.pointerId !== lookId || !playing || paused) return;
    const dx = e.clientX - lookLast.x;
    const dy = e.clientY - lookLast.y;
    lookLast = { x: e.clientX, y: e.clientY };
    player.yaw -= dx * TOUCH_SENS;
    player.pitch -= dy * TOUCH_SENS;
    player.pitch = clamp(player.pitch, -PITCH_LIM, PITCH_LIM);
    swayTargetX = clamp(swayTargetX - dx * 0.002, -0.08, 0.08);
    swayTargetY = clamp(swayTargetY + dy * 0.0015, -0.06, 0.06);
  }
  function onLookUp(e: PointerEvent) {
    if (e.pointerId === lookId) lookId = null;
  }
  function onFirePointer(e: PointerEvent) {
    e.preventDefault();
    e.stopPropagation();
    if (!playing || paused) return;
    if (e.type === "pointerdown") {
      if (fireHeld) return;
      fireHeld = true;
      fireQueued = true;
    } else {
      fireHeld = false;
    }
  }
  function onUsePointer(e: PointerEvent) {
    e.preventDefault();
    e.stopPropagation();
    if (e.type === "pointerdown" && playing && !paused && !probeOverride) useTouch = true;
  }
  function onCrouchPointer(e: PointerEvent) {
    e.preventDefault();
    e.stopPropagation();
    touchCrouch = e.type === "pointerdown";
  }

  window.addEventListener("keydown", onKeyDown);
  window.addEventListener("keyup", onKeyUp);
  window.addEventListener("blur", onBlur);
  document.addEventListener("visibilitychange", onVisibility);
  window.addEventListener("mousemove", onMouseMove);
  window.addEventListener("pointerdown", onPointerDown);
  window.addEventListener("pointerup", onPointerUp);
  document.addEventListener("pointerlockchange", onLockChange);
  canvas.addEventListener("contextmenu", onContext);
  stickEl?.addEventListener("pointerdown", onStickDown);
  stickEl?.addEventListener("pointermove", onStickMove);
  stickEl?.addEventListener("pointerup", onStickUp);
  stickEl?.addEventListener("pointercancel", onStickUp);
  lookEl?.addEventListener("pointerdown", onLookDown);
  lookEl?.addEventListener("pointermove", onLookMove);
  lookEl?.addEventListener("pointerup", onLookUp);
  lookEl?.addEventListener("pointercancel", onLookUp);
  fireBtn?.addEventListener("pointerdown", onFirePointer);
  fireBtn?.addEventListener("pointerup", onFirePointer);
  fireBtn?.addEventListener("pointercancel", onFirePointer);
  useBtn?.addEventListener("pointerdown", onUsePointer);
  useBtn?.addEventListener("pointerup", onUsePointer);
  useBtn?.addEventListener("pointercancel", onUsePointer);
  crouchBtn?.addEventListener("pointerdown", onCrouchPointer);
  crouchBtn?.addEventListener("pointerup", onCrouchPointer);
  crouchBtn?.addEventListener("pointercancel", onCrouchPointer);

  const ro = new ResizeObserver(() => resize());
  ro.observe(canvas);
  resize();

  window.__controlsTest = {
    getYaw: () => player.yaw,
    getSpeed: () => Math.hypot(player.vx, player.vz),
    getPos: () => ({ x: player.x, y: player.y, z: player.z }),
    getGrounded: () => player.grounded,
    setKeys: (codes: string[]) => {
      probeOverride = true;
      held.clear();
      for (const code of codes) held.add(code);
    },
  };

  raf = requestAnimationFrame(frame);
  applyCamera();
  render();

  return {
    enter() {
      audio.unlock();
      audio.start();
      playing = true;
      paused = false;
      requestLock();
      onPhase("play");
    },
    resume() {
      audio.resume();
      playing = true;
      paused = false;
      requestLock();
      onPhase("play");
    },
    destroy() {
      destroyed = true;
      cancelAnimationFrame(raf);
      ro.disconnect();
      window.removeEventListener("keydown", onKeyDown);
      window.removeEventListener("keyup", onKeyUp);
      window.removeEventListener("blur", onBlur);
      document.removeEventListener("visibilitychange", onVisibility);
      window.removeEventListener("mousemove", onMouseMove);
      window.removeEventListener("pointerdown", onPointerDown);
      window.removeEventListener("pointerup", onPointerUp);
      document.removeEventListener("pointerlockchange", onLockChange);
      canvas.removeEventListener("contextmenu", onContext);
      stickEl?.removeEventListener("pointerdown", onStickDown);
      stickEl?.removeEventListener("pointermove", onStickMove);
      stickEl?.removeEventListener("pointerup", onStickUp);
      stickEl?.removeEventListener("pointercancel", onStickUp);
      lookEl?.removeEventListener("pointerdown", onLookDown);
      lookEl?.removeEventListener("pointermove", onLookMove);
      lookEl?.removeEventListener("pointerup", onLookUp);
      lookEl?.removeEventListener("pointercancel", onLookUp);
      fireBtn?.removeEventListener("pointerdown", onFirePointer);
      fireBtn?.removeEventListener("pointerup", onFirePointer);
      fireBtn?.removeEventListener("pointercancel", onFirePointer);
      useBtn?.removeEventListener("pointerdown", onUsePointer);
      useBtn?.removeEventListener("pointerup", onUsePointer);
      useBtn?.removeEventListener("pointercancel", onUsePointer);
      crouchBtn?.removeEventListener("pointerdown", onCrouchPointer);
      crouchBtn?.removeEventListener("pointerup", onCrouchPointer);
      crouchBtn?.removeEventListener("pointercancel", onCrouchPointer);
      for (const g of geos) g.dispose();
      for (const m of mats) m.dispose();
      renderer.dispose();
      audio.dispose();
      delete window.__controlsTest;
    },
  };
}
