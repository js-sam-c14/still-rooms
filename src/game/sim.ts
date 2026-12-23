/** Pure player, collision, and hitscan. No rendering. */

export type AABB = {
  id: string;
  minX: number;
  maxX: number;
  minY: number;
  maxY: number;
  minZ: number;
  maxZ: number;
};

export type Cylinder = {
  id: string;
  x: number;
  z: number;
  r: number;
  minY: number;
  maxY: number;
};

export type PlayerState = {
  x: number;
  y: number;
  z: number;
  vx: number;
  vy: number;
  vz: number;
  yaw: number;
  pitch: number;
  grounded: boolean;
  crouching: boolean;
  bob: number;
  bobAmp: number;
  breath: number;
  eye: number;
  land: number;
  coyote: number;
};

export type MoveInput = {
  w: boolean;
  a: boolean;
  s: boolean;
  d: boolean;
  sprint: boolean;
  crouch: boolean;
  jump: boolean;
};

export type StepFlags = {
  foot: boolean;
  landed: boolean;
  sprinting: boolean;
  moving: boolean;
  speed: number;
  bobX: number;
  bobY: number;
  breathY: number;
};

export const RADIUS = 0.32;
export const HEIGHT_STAND = 1.74;
export const HEIGHT_CROUCH = 1.16;
export const EYE_STAND = 1.58;
export const EYE_CROUCH = 1.02;
export const WALK = 2.15;
export const SPRINT = 4.15;
export const CROUCH_SPEED = 1.15;

export const MAG_SIZE = 8;
export const RESERVE_START = 24;
export const FIRE_COOLDOWN = 0.28;
export const RELOAD_TIME = 1.45;

const GRAVITY = 16;
const JUMP_V = 4.35;

export function createPlayer(): PlayerState {
  return {
    x: 0, y: 0, z: 5.2, vx: 0, vy: 0, vz: 0, yaw: 0, pitch: 0,
    grounded: true, crouching: false, bob: 0, bobAmp: 0, breath: 0,
    eye: EYE_STAND, land: 0, coyote: 0,
  };
}

export function forwardOf(yaw: number): { x: number; z: number } {
  return { x: -Math.sin(yaw), z: -Math.cos(yaw) };
}

export function rightOf(yaw: number): { x: number; z: number } {
  return { x: Math.cos(yaw), z: -Math.sin(yaw) };
}

export function wishDir(yaw: number, input: MoveInput): { x: number; z: number } {
  const f = forwardOf(yaw);
  const r = rightOf(yaw);
  let x = 0;
  let z = 0;
  if (input.w) { x += f.x; z += f.z; }
  if (input.s) { x -= f.x; z -= f.z; }
  if (input.d) { x += r.x; z += r.z; }
  if (input.a) { x -= r.x; z -= r.z; }
  const len = Math.hypot(x, z);
  if (len < 1e-6) return { x: 0, z: 0 };
  return { x: x / len, z: z / len };
}

function clamp(v: number, a: number, b: number): number {
  return Math.max(a, Math.min(b, v));
}

function overlapsY(y: number, height: number, box: AABB): boolean {
  const head = y + height;
  return head > box.minY + 0.001 && y < box.maxY - 0.001;
}

export function resolveCircle(p: PlayerState, height: number, solids: readonly AABB[]): void {
  for (let iter = 0; iter < 4; iter++) {
    for (const b of solids) {
      if (!overlapsY(p.y, height, b)) continue;
      const cx = clamp(p.x, b.minX, b.maxX);
      const cz = clamp(p.z, b.minZ, b.maxZ);
      let dx = p.x - cx;
      let dz = p.z - cz;
      const d2 = dx * dx + dz * dz;
      if (d2 >= RADIUS * RADIUS) continue;
      if (d2 < 1e-10) {
        const left = p.x - b.minX;
        const right = b.maxX - p.x;
        const south = p.z - b.minZ;
        const north = b.maxZ - p.z;
        const m = Math.min(left, right, south, north);
        if (m === left) p.x = b.minX - RADIUS;
        else if (m === right) p.x = b.maxX + RADIUS;
        else if (m === south) p.z = b.minZ - RADIUS;
        else p.z = b.maxZ + RADIUS;
      } else {
        const d = Math.sqrt(d2);
        const push = (RADIUS - d) / d;
        p.x += dx * push;
        p.z += dz * push;
      }
    }
  }
}

export function stepPlayer(p: PlayerState, input: MoveInput, dt: number, solids: readonly AABB[]): StepFlags {
  const wasGrounded = p.grounded;
  p.crouching = input.crouch;
  const height = p.crouching ? HEIGHT_CROUCH : HEIGHT_STAND;
  const eyeTarget = p.crouching ? EYE_CROUCH : EYE_STAND;
  p.eye += (eyeTarget - p.eye) * (1 - Math.exp(-10 * dt));

  const wish = wishDir(p.yaw, input);
  const hasWish = wish.x !== 0 || wish.z !== 0;
  const sprinting = input.sprint && !p.crouching && hasWish && p.grounded;
  const max = p.crouching ? CROUCH_SPEED : sprinting ? SPRINT : WALK;
  const tx = wish.x * max;
  const tz = wish.z * max;
  const rate = p.grounded ? (hasWish ? 10 : 16) : 2.1;
  const blend = 1 - Math.exp(-rate * dt);
  p.vx += (tx - p.vx) * blend;
  p.vz += (tz - p.vz) * blend;

  if (input.jump && (p.grounded || p.coyote > 0) && p.vy <= 0.15) {
    p.vy = JUMP_V;
    p.grounded = false;
    p.coyote = 0;
  }

  p.vy -= GRAVITY * dt;
  p.y += p.vy * dt;
  let landed = false;
  if (p.y <= 0) {
    landed = !wasGrounded && p.vy < -2.4;
    p.y = 0;
    p.vy = 0;
    p.grounded = true;
    p.coyote = 0;
    if (landed) p.land = 0.055;
  } else {
    p.grounded = false;
    if (wasGrounded && p.vy <= 0) p.coyote = 0.1;
    else p.coyote = Math.max(0, p.coyote - dt);
  }
  p.land *= Math.exp(-9 * dt);

  p.x += p.vx * dt;
  p.z += p.vz * dt;
  resolveCircle(p, height, solids);

  const speed = Math.hypot(p.vx, p.vz);
  const moving = p.grounded && speed > 0.4;
  const freq = (p.crouching ? 1.25 : sprinting ? 2.05 : 1.62) * Math.max(0.55, speed / WALK);
  let foot = false;
  if (moving) {
    const before = p.bob;
    p.bob += dt * freq;
    if (Math.floor(before * 2) !== Math.floor(p.bob * 2)) foot = true;
  }
  const amp = moving ? (p.crouching ? 0.012 : sprinting ? 0.05 : 0.034) : 0;
  p.bobAmp += (amp - p.bobAmp) * (1 - Math.exp(-8 * dt));
  const bobY = Math.sin(p.bob * Math.PI * 2) * p.bobAmp;
  const bobX = Math.cos(p.bob * Math.PI) * p.bobAmp * 0.5;

  const breathRate = sprinting ? 0.7 : moving ? 0.34 : 0.2;
  p.breath += dt * breathRate;
  const breathY = Math.sin(p.breath * Math.PI * 2) * (sprinting ? 0.016 : moving ? 0.008 : 0.012);

  return { foot, landed, sprinting, moving, speed, bobX, bobY, breathY };
}

export function bodyHeight(crouching: boolean): number {
  return crouching ? HEIGHT_CROUCH : HEIGHT_STAND;
}

function rayAABB(ox: number, oy: number, oz: number, dx: number, dy: number, dz: number, b: AABB): number | null {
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
      if (t1 > t2) { const s = t1; t1 = t2; t2 = s; }
      tmin = Math.max(tmin, t1);
      tmax = Math.min(tmax, t2);
      if (tmin > tmax) return null;
    }
  }
  if (tmax < 0) return null;
  if (tmin >= 0) return tmin;
  return null;
}

function rayCylinder(ox: number, oy: number, oz: number, dx: number, dy: number, dz: number, c: Cylinder): number | null {
  const a = dx * dx + dz * dz;
  const fx = ox - c.x;
  const fz = oz - c.z;
  if (a < 1e-8) {
    if (fx * fx + fz * fz > c.r * c.r) return null;
    if (oy >= c.minY && oy <= c.maxY) return 0;
    return null;
  }
  const b = 2 * (fx * dx + fz * dz);
  const cc = fx * fx + fz * fz - c.r * c.r;
  const disc = b * b - 4 * a * cc;
  if (disc < 0) return null;
  const s = Math.sqrt(disc);
  const t0 = (-b - s) / (2 * a);
  const t1 = (-b + s) / (2 * a);
  const t = t0 >= 0 ? t0 : t1 >= 0 ? t1 : null;
  if (t === null) return null;
  const y = oy + dy * t;
  if (y < c.minY || y > c.maxY) return null;
  return t;
}

export type RayHit = { t: number; kind: "wall"; id: string } | { t: number; kind: "body"; id: string };

export function raycast(ox: number, oy: number, oz: number, dx: number, dy: number, dz: number, maxDist: number, solids: readonly AABB[], bodies: readonly Cylinder[]): RayHit | null {
  let best: RayHit | null = null;
  const consider = (t: number | null, hit: RayHit) => {
    if (t === null || t < 0 || t > maxDist) return;
    if (!best || t < best.t) best = { ...hit, t };
  };
  for (const b of solids) consider(rayAABB(ox, oy, oz, dx, dy, dz, b), { t: 0, kind: "wall", id: b.id });
  for (const c of bodies) consider(rayCylinder(ox, oy, oz, dx, dy, dz, c), { t: 0, kind: "body", id: c.id });
  return best;
}

export type GunState = { owned: boolean; mag: number; reserve: number; cooldown: number; reload: number };

export function createGun(): GunState {
  return { owned: false, mag: MAG_SIZE, reserve: RESERVE_START, cooldown: 0, reload: 0 };
}

export function tickGun(g: GunState, dt: number): void {
  g.cooldown = Math.max(0, g.cooldown - dt);
  if (g.reload > 0) {
    g.reload -= dt;
    if (g.reload <= 0) {
      g.reload = 0;
      const need = MAG_SIZE - g.mag;
      const take = Math.min(need, g.reserve);
      g.mag += take;
      g.reserve -= take;
    }
  }
}

export type ShotResult = "shot" | "empty" | "wait" | "unarmed" | "reloading";

export function tryFire(g: GunState): ShotResult {
  if (!g.owned) return "unarmed";
  if (g.reload > 0) return "reloading";
  if (g.cooldown > 0) return "wait";
  if (g.mag <= 0) return "empty";
  g.mag -= 1;
  g.cooldown = FIRE_COOLDOWN;
  return "shot";
}

export function tryReload(g: GunState): boolean {
  if (!g.owned) return false;
  if (g.reload > 0) return false;
  if (g.mag >= MAG_SIZE) return false;
  if (g.reserve <= 0) return false;
  g.reload = RELOAD_TIME;
  g.cooldown = 0;
  return true;
}

const H = 3.05;
function box(id: string, minX: number, maxX: number, minZ: number, maxZ: number, minY = 0, maxY = H): AABB {
  return { id, minX, maxX, minY, maxY, minZ, maxZ };
}

export const SOLIDS_CLOSED: readonly AABB[] = [
  box("south", -5.1, 5.1, 8.2, 8.7),
  box("west", -5.1, -4.6, -1.5, 8.7),
  box("east", 4.6, 5.1, -1.5, 8.7),
  box("north-l", -5.1, -1.05, -1.5, -1.05),
  box("north-r", 1.05, 5.1, -1.5, -1.05),
  box("door", -1.05, 1.05, -1.42, -1.12, 0, 2.55),
  box("hall-w", -1.85, -1.35, -14.2, -1.05),
  box("hall-e", 1.35, 1.85, -14.2, -1.05),
  box("far-s-l", -6.5, -1.35, -14.55, -14.05),
  box("far-s-r", 1.35, 6.5, -14.55, -14.05),
  box("far-w", -6.5, -6.0, -22.5, -14.05),
  box("far-e", 6.0, 6.5, -22.5, -14.05),
  box("far-n", -6.5, 6.5, -22.5, -22.0),
  box("crate", 1.7, 2.9, 3.1, 4.3, 0, 0.86),
];

export const SOLIDS_OPEN: readonly AABB[] = SOLIDS_CLOSED.filter((b) => b.id !== "door");

export const FIGURES: readonly Cylinder[] = [
  { id: "left", x: -1.7, z: -18.2, r: 0.38, minY: 0, maxY: 1.78 },
  { id: "right", x: 2.15, z: -20.4, r: 0.38, minY: 0, maxY: 1.78 },
];

export type InteractKind = "gun" | "door" | "note" | "lamp";
export type InteractVolume = AABB & { kind: InteractKind; label: string };

export const INTERACTS: readonly InteractVolume[] = [
  { ...box("gun", 1.85, 2.75, 3.25, 4.15, 0.7, 1.35), kind: "gun", label: "Take the pistol" },
  { ...box("door", -1.05, 1.05, -1.55, -1.0, 0.2, 2.3), kind: "door", label: "Open the door" },
  { ...box("note", -4.85, -4.45, 1.6, 2.7, 1.05, 1.75), kind: "note", label: "Read the note" },
  { ...box("lamp", 4.35, 4.75, 0.7, 1.6, 1.15, 1.7), kind: "lamp", label: "Flick the lamp" },
];

export const NOTE_TEXT = "The lights stay on if someone is still walking. You have been walking for a while.";

export function eyeRayOrigin(p: PlayerState, bobX: number, bobY: number, breathY: number): { x: number; y: number; z: number } {
  const r = rightOf(p.yaw);
  return { x: p.x + r.x * bobX, y: p.y + p.eye + bobY + breathY - p.land, z: p.z + r.z * bobX };
}

export function lookDir(yaw: number, pitch: number): { x: number; y: number; z: number } {
  const cp = Math.cos(pitch);
  const f = forwardOf(yaw);
  return { x: f.x * cp, y: Math.sin(pitch), z: f.z * cp };
}
