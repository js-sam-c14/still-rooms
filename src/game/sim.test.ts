import assert from "node:assert/strict";
import { test } from "node:test";
import {
  createGun,
  createPlayer,
  FIRE_COOLDOWN,
  lookDir,
  MAG_SIZE,
  raycast,
  RELOAD_TIME,
  RESERVE_START,
  SOLIDS_CLOSED,
  SOLIDS_OPEN,
  FIGURES,
  stepPlayer,
  tickGun,
  tryFire,
  tryReload,
  type MoveInput,
} from "./sim.ts";

const still: MoveInput = {
  w: false,
  a: false,
  s: false,
  d: false,
  sprint: false,
  crouch: false,
  jump: false,
};

function hold(patch: Partial<MoveInput>): MoveInput {
  return { ...still, ...patch };
}

test("W at yaw 0 walks toward -Z without drifting in X", () => {
  const p = createPlayer();
  const steps = Math.round(0.6 * 60);
  for (let i = 0; i < steps; i++) stepPlayer(p, hold({ w: true }), 1 / 60, SOLIDS_CLOSED);
  assert.ok(p.z < 5.2, `z should decrease, got ${p.z}`);
  assert.ok(Math.abs(p.x) < 0.02, `x should stay ~0, got ${p.x}`);
  const speed = Math.hypot(p.vx, p.vz);
  assert.ok(speed > 1, `speed ${speed}`);
});

test("A strafes left (x decreases) and D strafes right (x increases)", () => {
  const left = createPlayer();
  for (let i = 0; i < 40; i++) stepPlayer(left, hold({ a: true }), 1 / 60, []);
  assert.ok(left.x < -0.3, `A should decrease x, got ${left.x}`);

  const right = createPlayer();
  for (let i = 0; i < 40; i++) stepPlayer(right, hold({ d: true }), 1 / 60, []);
  assert.ok(right.x > 0.3, `D should increase x, got ${right.x}`);
});

test("pitch does not turn wish into flight", () => {
  const p = createPlayer();
  p.pitch = 1.2;
  let maxVy = 0;
  for (let i = 0; i < 60; i++) {
    stepPlayer(p, hold({ w: true }), 1 / 60, []);
    if (p.vy > maxVy) maxVy = p.vy;
  }
  assert.ok(maxVy < 0.2, `wish added vy ${maxVy}`);
  assert.ok(p.y < 0.05, `left the ground y=${p.y}`);
  assert.ok(p.z < 4.5, `should still walk forward, z=${p.z}`);
});

test("south wall and closed door block; open door lets you through", () => {
  const south = createPlayer();
  for (let i = 0; i < 360; i++) stepPlayer(south, hold({ s: true }), 1 / 60, SOLIDS_CLOSED);
  assert.ok(south.z < 8.05, `passed south wall z=${south.z}`);
  assert.ok(south.z > 7.5, `did not reach south wall z=${south.z}`);

  const blocked = createPlayer();
  for (let i = 0; i < 420; i++) stepPlayer(blocked, hold({ w: true }), 1 / 60, SOLIDS_CLOSED);
  assert.ok(blocked.z > -1.0, `walked through closed door z=${blocked.z}`);
  assert.ok(blocked.z < 1, `never reached the door z=${blocked.z}`);

  const open = createPlayer();
  for (let i = 0; i < 300; i++) stepPlayer(open, hold({ w: true }), 1 / 60, SOLIDS_OPEN);
  assert.ok(open.z < -2, `open hall should pass z < -2, got ${open.z}`);
});

test("forward ray from the spawn hits the door before a figure", () => {
  const dir = lookDir(0, 0);
  const hit = raycast(0, 1.2, 5, dir.x, dir.y, dir.z, 80, SOLIDS_CLOSED, FIGURES);
  assert.ok(hit, "expected a hit");
  assert.equal(hit.kind, "wall");
  assert.equal(hit.id, "door");
  assert.ok(hit.t > 0, `t should be the real distance, got ${hit.t}`);
});

test("pistol mag, cooldown, empty, and reload", () => {
  const g = createGun();
  assert.equal(tryFire(g), "unarmed");
  g.owned = true;
  assert.equal(tryFire(g), "shot");
  assert.equal(g.mag, MAG_SIZE - 1);
  assert.equal(tryFire(g), "wait");
  for (let i = 0; i < MAG_SIZE - 1; i++) {
    tickGun(g, FIRE_COOLDOWN);
    assert.equal(tryFire(g), "shot");
  }
  assert.equal(g.mag, 0);
  tickGun(g, FIRE_COOLDOWN);
  assert.equal(tryFire(g), "empty");
  assert.equal(tryReload(g), true);
  assert.equal(tryFire(g), "reloading");
  tickGun(g, RELOAD_TIME * 0.5);
  assert.ok(g.mag < MAG_SIZE, "reload should not finish early");
  tickGun(g, RELOAD_TIME);
  assert.equal(g.mag, MAG_SIZE);
  assert.equal(g.reserve, RESERVE_START - MAG_SIZE);
});
