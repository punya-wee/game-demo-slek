// ============================================================================
// SLEK Ares Station Mars Security — 3D Weapons Builder (tools/build_weapons.mjs)
// Builds 4 VR-optimized, story-authentic sci-fi industrial low-poly .glb assets:
//   1. weapon_m9_pistol.glb   — M9-ARES Tactical Security Sidearm
//   2. weapon_pistol_mag.glb  — M9-ARES Spare Magazine (for two-handed VR reload)
//   3. weapon_sg12_shotgun.glb — SG-12 "BREACHER" Mars Riot Shotgun
//   4. weapon_ar47_rifle.glb  — AR-47 "HELIOS" Pulse Assault Carbine
// Coordinate Convention (Godot VR hand): -Z = Muzzle Forward, +Y = Up, Grip at (0,0,0)
// ============================================================================

import fs from 'fs';
import {
  PS2Model, TexCanvas, clamp, lerp, smoothstep, fbm2, noise2,
  vAdd, vSub, vScale, vNorm, rotVec, renderTexturedTurnaroundPNG,
} from './ps2_engine.mjs';

const OUT_MODELS = 'd:/slek/game-demo-slek/assets/models';
const OUT_PREV = 'C:/Users/ch02e/.gemini/antigravity/brain/30edc53f-3562-493b-b180-2334d02507cf/scratch/weapon_previews';
fs.mkdirSync(OUT_MODELS, { recursive: true });
fs.mkdirSync(OUT_PREV, { recursive: true });

// ---- Shared Ares Security 512x512 Industrial PBR Weapon Atlas ----
// UV Quadrants (4x2 layout of crisp material swatches):
//   [0,0..0.25,0.5]  : Dark Gunmetal Steel (barrels, rails, triggers, bolts)
//   [0.25,0..0.5,0.5]: Brushed Titanium / Ares Slate (slides, receivers)
//   [0.5,0..0.75,0.5]: Ares Ceramic White + subtle panel lines & mars dust
//   [0.75,0..1.0,0.5]: Knurled Tactical Rubber Polymer Grip (diamond grip texture)
//   [0,0.5..0.25,1.0]: Ares Security High-Vis Orange + hazard diagonal stripes
//   [0.25,0.5..0.5,1]: Glowing Cyan Tech/Energy Strip (emissive!)
//   [0.5,0.5..0.75,1]: Glowing Amber/Orange Optic Sight (emissive!)
//   [0.75,0.5..1.0,1]: Brass / Copper Shell & Contacts
const UV = {
  GUNMETAL: [0.02, 0.02, 0.23, 0.48],
  TITANIUM: [0.27, 0.02, 0.48, 0.48],
  CERAMIC:  [0.52, 0.02, 0.73, 0.48],
  GRIP:     [0.77, 0.02, 0.98, 0.48],
  ORANGE:   [0.02, 0.52, 0.23, 0.98],
  CYAN:     [0.27, 0.52, 0.48, 0.98],
  AMBER:    [0.52, 0.52, 0.73, 0.98],
  BRASS:    [0.77, 0.52, 0.98, 0.98],
};

function buildAresWeaponMaterial() {
  const W = 512, H = 512;
  const c = new TexCanvas(W, H, [42, 46, 52]);

  // 1) Dark Gunmetal Steel (0..128, 0..256)
  c.applyRegionFX(0, 0, 128, 256, (u, v) => {
    const brush = fbm2(u * 6, v * 36, 3);
    const wear = smoothstep(0.68, 0.92, fbm2(u * 14 + 3, v * 14 + 1, 3)) * 22;
    const k = lerp(0.76, 1.18, brush);
    return [38 * k + wear, 42 * k + wear, 48 * k + wear * 1.05];
  });

  // 2) Brushed Titanium / Slate (128..256, 0..256)
  c.applyRegionFX(128, 0, 128, 256, (u, v) => {
    const brush = fbm2(u * 4, v * 40, 3);
    const groove = (Math.abs((v * 8) % 1 - 0.5) < 0.04) ? -18 : 0;
    const edge = smoothstep(0.76, 0.95, fbm2(u * 12, v * 12, 3)) * 24;
    const k = lerp(0.82, 1.16, brush);
    return [84 * k + groove + edge, 92 * k + groove + edge, 104 * k + groove + edge];
  });

  // 3) Ares Ceramic White Lab-Security Armor (256..384, 0..256)
  c.applyRegionFX(256, 0, 128, 256, (u, v) => {
    const n = fbm2(u * 10 + 1.3, v * 10 + 2.7, 3);
    const marsDust = smoothstep(0.62, 0.92, fbm2(u * 7 + 4.1, v * 7 + 0.9, 3)) * 0.16;
    const seam = (Math.abs(u - 0.5) < 0.015 || Math.abs(v - 0.5) < 0.012) ? -32 : 0;
    let r = lerp(210, 232, n) + seam;
    let g = lerp(214, 236, n) + seam;
    let b = lerp(220, 240, n) + seam;
    r = lerp(r, 178, marsDust); g = lerp(g, 118, marsDust); b = lerp(b, 84, marsDust);
    return [r, g, b];
  });

  // 4) Knurled Rubber Tactical Grip (384..512, 0..256)
  c.applyRegionFX(384, 0, 128, 256, (u, v) => {
    const d1 = Math.abs(((u * 16 + v * 16) % 1 + 1) % 1 - 0.5);
    const d2 = Math.abs(((u * 16 - v * 16) % 1 + 1) % 1 - 0.5);
    const diamond = smoothstep(0.08, 0.32, Math.min(d1, d2));
    const grain = fbm2(u * 24, v * 24, 2) * 12;
    const base = lerp(22, 46, diamond) + grain;
    return [base, base + 2, base + 5];
  });

  // 5) Ares Security High-Vis Orange + Subtle Hazard Stripes (0..128, 256..512)
  c.applyRegionFX(0, 256, 128, 256, (u, v) => {
    const scuff = fbm2(u * 12, v * 12, 3);
    const stripe = ((u * 4 + v * 4) % 1) < 0.14 ? 0.25 : 1.0;
    const k = lerp(0.84, 1.12, scuff) * stripe;
    return [238 * k, 108 * k, 26 * k];
  });

  // 6) Glowing Cyan Tech Strip (128..256, 256..512)
  c.applyRegionFX(128, 256, 128, 256, (u, v) => {
    const pulse = 0.88 + 0.12 * Math.sin(v * Math.PI * 12);
    return [36 * pulse, 232 * pulse, 255 * pulse];
  });

  // 7) Glowing Amber/Orange Optic Sight (256..384, 256..512)
  c.applyRegionFX(256, 256, 128, 256, (u, v) => {
    const cdist = Math.hypot(u - 0.5, v - 0.5);
    const k = lerp(1.1, 0.85, clamp(cdist, 0, 1));
    return [255 * k, 138 * k, 32 * k];
  });

  // 8) Brass / Copper Cartridge & Pins (384..512, 256..512)
  c.applyRegionFX(384, 256, 128, 256, (u, v) => {
    const k = lerp(0.82, 1.18, fbm2(u * 8, v * 20, 3));
    return [196 * k, 152 * k, 74 * k];
  });

  const normal = c.deriveNormalMap(2.0);
  const orm = c.deriveORM((u, v) => {
    if (v < 0.5) {
      if (u < 0.25) return [1.0, 0.36, 0.82]; // Gunmetal
      if (u < 0.50) return [1.0, 0.30, 0.72]; // Titanium
      if (u < 0.75) return [1.0, 0.44, 0.16]; // Ceramic white
      return [1.0, 0.84, 0.05];               // Rubber grip
    } else {
      if (u < 0.25) return [1.0, 0.42, 0.18]; // Orange painted armor
      if (u < 0.50) return [1.0, 0.18, 0.10]; // Cyan tech glass
      if (u < 0.75) return [1.0, 0.20, 0.10]; // Amber optic
      return [1.0, 0.28, 0.90];               // Brass
    }
  });
  const emissive = c.deriveEmissive((u, v, r, g, b) => {
    if (v >= 0.5 && u >= 0.25 && u < 0.50) return [r * 0.95, g * 0.98, b];     // Cyan glow
    if (v >= 0.5 && u >= 0.50 && u < 0.75) return [r, g * 0.85, b * 0.4];      // Amber optic glow
    return [0, 0, 0];
  });

  return {
    name: 'AresWeaponPBR',
    albedo: { w: W, h: H, data: c.data },
    normal,
    orm,
    emissive,
    emissiveFactor: [1.5, 1.5, 1.5],
  };
}

// Helper: add cylindrical barrel along Z from z0 to z1
function addZTube(model, mat, x, y, z0, z1, r0, r1, sides, uv) {
  model.addTube(mat, [
    { p: [x, y, z0], rx: r0, rz: r0 },
    { p: [x, y, z1], rx: r1, rz: r1 },
  ], sides, uv, { smooth: true });
}

// Helper: add Picatinny rail teeth along Z
function addPicatinnyRail(model, mat, x, y, zStart, zEnd, width, teethCount) {
  const len = Math.abs(zEnd - zStart);
  const zMid = (zStart + zEnd) * 0.5;
  model.addBevelBox(mat, [x, y, zMid], [width, 0.005, len], [0, 0, 0], 0.001, UV.GUNMETAL);
  for (let i = 0; i < teethCount; i++) {
    const t = (i + 0.5) / teethCount;
    const z = lerp(zStart, zEnd, t);
    model.addBevelBox(mat, [x, y + 0.0038, z], [width * 0.95, 0.004, (len / teethCount) * 0.56], [0, 0, 0], 0.0008, UV.GUNMETAL);
  }
}

// ============================================================================
// 1. M9-ARES TACTICAL PISTOL (weapon_m9_pistol.glb)
// ============================================================================
function buildM9Pistol() {
  const m = new PS2Model('Weapon_M9_ARES_Pistol');
  const mat = m.addMaterial(buildAresWeaponMaterial());

  // Ergonomic angled grip (+15 deg pitch so bottom tilts toward +Z)
  const gripPitch = 15 * Math.PI / 180;
  m.addBevelBox(mat, [0, -0.048, 0.018], [0.032, 0.114, 0.048], [gripPitch, 0, 0], 0.005, UV.GRIP);
  // Ceramic side grip accent plates
  m.addBevelBox(mat, [0, -0.044, 0.020], [0.0355, 0.072, 0.030], [gripPitch, 0, 0], 0.003, UV.CERAMIC);
  // Flared tactical magwell collar at grip base (aligned cleanly with +15 deg grip pitch)
  m.addBevelBox(mat, [0, -0.100, 0.004], [0.038, 0.015, 0.054], [gripPitch, 0, 0], 0.003, UV.GUNMETAL);
  // Beavertail tang at upper rear grip
  m.addBevelBox(mat, [0, 0.012, 0.046], [0.026, 0.016, 0.028], [-0.15, 0, 0], 0.003, UV.TITANIUM);

  // Trigger guard loop (front strut, bottom bar, trigger blade)
  m.addBevelBox(mat, [0, -0.026, -0.032], [0.014, 0.007, 0.056], [0, 0, 0], 0.0018, UV.GUNMETAL);
  m.addBevelBox(mat, [0, -0.006, -0.057], [0.014, 0.036, 0.008], [0.18, 0, 0], 0.0018, UV.GUNMETAL);
  m.addBevelBox(mat, [0, -0.008, -0.022], [0.007, 0.024, 0.008], [-0.32, 0, 0], 0.0015, UV.ORANGE);

  // Lower titanium frame & dust cover
  m.addBevelBox(mat, [0, 0.014, -0.052], [0.035, 0.025, 0.195], [0, 0, 0], 0.004, UV.TITANIUM);
  // Ares Orange security stripe on lower dust cover
  m.addBevelBox(mat, [0, 0.014, -0.105], [0.0368, 0.009, 0.052], [0, 0, 0], 0.0015, UV.ORANGE);
  // Under-barrel compact laser/sensor module + Picatinny rail
  addPicatinnyRail(m, mat, 0, -0.001, -0.072, -0.145, 0.020, 4);
  m.addBevelBox(mat, [0, -0.012, -0.118], [0.024, 0.019, 0.056], [0, 0, 0], 0.003, UV.GUNMETAL);
  m.addBevelBox(mat, [0, -0.012, -0.147], [0.012, 0.010, 0.006], [0, 0, 0], 0.001, UV.CYAN);

  // Upper beveled ceramic-white & titanium slide
  m.addBevelBox(mat, [0, 0.044, -0.050], [0.036, 0.036, 0.214], [0, 0, 0], 0.0055, UV.CERAMIC);
  // Dark gunmetal top slide rib & ejection port block
  m.addBevelBox(mat, [0, 0.060, -0.054], [0.022, 0.007, 0.196], [0, 0, 0], 0.002, UV.GUNMETAL);
  m.addBevelBox(mat, [0.010, 0.049, -0.035], [0.018, 0.015, 0.044], [0, 0, 0], 0.002, UV.GUNMETAL);
  // Angled slide grip serrations (rear)
  for (let i = 0; i < 4; i++) {
    const z = 0.010 + i * 0.010;
    m.addBevelBox(mat, [0, 0.044, z], [0.0385, 0.022, 0.0045], [0.16, 0, 0], 0.001, UV.GUNMETAL);
  }
  // Glowing cyan status strips along slide sides
  m.addBevelBox(mat, [0, 0.039, -0.112], [0.0378, 0.0045, 0.032], [0, 0, 0], 0.0008, UV.CYAN);

  // Heavy protruding rifled barrel + muzzle crown
  addZTube(m, mat, 0, 0.044, -0.145, -0.178, 0.0105, 0.0105, 10, UV.GUNMETAL);
  addZTube(m, mat, 0, 0.044, -0.175, -0.181, 0.0068, 0.0068, 10, UV.GRIP); // dark bore recess
  // Recoil spring guide rod below barrel
  addZTube(m, mat, 0, 0.022, -0.145, -0.162, 0.0055, 0.0055, 8, UV.BRASS);

  // High-visibility Fiber-Optic Iron Sights (Amber front + twin Cyan rear dots)
  m.addBevelBox(mat, [0, 0.067, -0.146], [0.007, 0.010, 0.014], [0, 0, 0], 0.0012, UV.GUNMETAL);
  m.addBevelBox(mat, [0, 0.070, -0.146], [0.005, 0.005, 0.009], [0, 0, 0], 0.001, UV.AMBER);
  m.addBevelBox(mat, [-0.011, 0.067, 0.044], [0.008, 0.010, 0.012], [0, 0, 0], 0.0012, UV.GUNMETAL);
  m.addBevelBox(mat, [ 0.011, 0.067, 0.044], [0.008, 0.010, 0.012], [0, 0, 0], 0.0012, UV.GUNMETAL);
  m.addBevelBox(mat, [-0.011, 0.068, 0.050], [0.004, 0.004, 0.003], [0, 0, 0], 0.0006, UV.CYAN);
  m.addBevelBox(mat, [ 0.011, 0.068, 0.050], [0.004, 0.004, 0.003], [0, 0, 0], 0.0006, UV.CYAN);

  // Rear Diegetic Ammo Screen Housing Bezel (facing player at +Z)
  m.addBevelBox(mat, [0, 0.044, 0.059], [0.036, 0.027, 0.008], [0, 0, 0], 0.002, UV.GUNMETAL);

  const outPath = `${OUT_MODELS}/weapon_m9_pistol.glb`;
  m.exportGLB(outPath);
  const st = m.getStats();
  console.log('Exported M9-ARES Pistol:', st.tris, 'tris,', st.verts, 'verts, size:', st.size.map(v => v.toFixed(3)));
  renderTexturedTurnaroundPNG(m, `${OUT_PREV}/weapon_m9_pistol.png`, { width: 960, height: 420 });
}

// ============================================================================
// 2. M9-ARES SPARE MAGAZINE (weapon_pistol_mag.glb)
// ============================================================================
function buildPistolMag() {
  const m = new PS2Model('Weapon_M9_Magazine');
  const mat = m.addMaterial(buildAresWeaponMaterial());

  const magPitch = 14 * Math.PI / 180;
  // Main metallic magazine column
  m.addBevelBox(mat, [0, 0.0, 0.0], [0.024, 0.100, 0.036], [magPitch, 0, 0], 0.003, UV.GUNMETAL);
  // Glowing cyan energy/ammo witness strip along both sides
  m.addBevelBox(mat, [0, 0.004, 0.0], [0.0265, 0.068, 0.010], [magPitch, 0, 0], 0.0012, UV.CYAN);
  // Heavy rubberized bumper baseplate with Ares Orange lip (aligned flush with +14 deg mag pitch)
  m.addBevelBox(mat, [0, -0.050, -0.0125], [0.030, 0.014, 0.044], [magPitch, 0, 0], 0.0028, UV.GRIP);
  m.addBevelBox(mat, [0, -0.043, -0.0108], [0.031, 0.005, 0.045], [magPitch, 0, 0], 0.001, UV.ORANGE);
  // Top visible brass cartridge sitting in feed lips
  addZTube(m, mat, 0, 0.052, 0.022, -0.002, 0.0055, 0.0045, 8, UV.BRASS);

  const outPath = `${OUT_MODELS}/weapon_pistol_mag.glb`;
  m.exportGLB(outPath);
  const st = m.getStats();
  console.log('Exported M9 Magazine:', st.tris, 'tris,', st.verts, 'verts');
  renderTexturedTurnaroundPNG(m, `${OUT_PREV}/weapon_pistol_mag.png`, { width: 720, height: 360 });
}

// ============================================================================
// 3. SG-12 "BREACHER" MARS RIOT SHOTGUN (weapon_sg12_shotgun.glb)
// ============================================================================
function buildSG12Shotgun() {
  const m = new PS2Model('Weapon_SG12_Breacher_Shotgun');
  const mat = m.addMaterial(buildAresWeaponMaterial());

  const gripPitch = 18 * Math.PI / 180;
  // Pistol grip + trigger guard
  m.addBevelBox(mat, [0, -0.052, 0.022], [0.036, 0.118, 0.048], [gripPitch, 0, 0], 0.005, UV.GRIP);
  m.addBevelBox(mat, [0, -0.026, -0.030], [0.016, 0.008, 0.056], [0, 0, 0], 0.002, UV.GUNMETAL);
  m.addBevelBox(mat, [0, -0.008, -0.056], [0.016, 0.034, 0.008], [0.16, 0, 0], 0.002, UV.GUNMETAL);
  m.addBevelBox(mat, [0, -0.008, -0.020], [0.008, 0.024, 0.009], [-0.30, 0, 0], 0.0015, UV.ORANGE);

  // Heavy Armored Receiver (Ceramic white upper + Titanium lower)
  m.addBevelBox(mat, [0, 0.044, -0.068], [0.052, 0.072, 0.235], [0, 0, 0], 0.007, UV.CERAMIC);
  m.addBevelBox(mat, [0, 0.012, -0.072], [0.048, 0.028, 0.210], [0, 0, 0], 0.004, UV.TITANIUM);
  // Ejection port & charging bolt (right side)
  m.addBevelBox(mat, [0.019, 0.050, -0.082], [0.018, 0.024, 0.072], [0, 0, 0], 0.002, UV.GUNMETAL);
  // Ares Orange Breach warning panels on receiver flanks
  m.addBevelBox(mat, [0, 0.044, -0.145], [0.0545, 0.024, 0.048], [0, 0, 0], 0.002, UV.ORANGE);
  // Side shell-saddle holder with 4 visible brass-base red/orange shotgun shells on left side
  m.addBevelBox(mat, [-0.030, 0.038, -0.068], [0.010, 0.036, 0.105], [0, 0, 0], 0.002, UV.GUNMETAL);
  for (let i = 0; i < 4; i++) {
    const z = -0.104 + i * 0.024;
    m.addTube(mat, [{ p: [-0.036, 0.020, z], rx: 0.0075, rz: 0.0075 }, { p: [-0.036, 0.052, z], rx: 0.0075, rz: 0.0075 }], 8, UV.ORANGE);
    m.addTube(mat, [{ p: [-0.036, 0.052, z], rx: 0.0078, rz: 0.0078 }, { p: [-0.036, 0.064, z], rx: 0.0078, rz: 0.0078 }], 8, UV.BRASS);
  }

  // Heavy Upper Barrel + Breacher Muzzle Brake
  addZTube(m, mat, 0, 0.062, -0.175, -0.505, 0.016, 0.0155, 12, UV.GUNMETAL);
  addZTube(m, mat, 0, 0.062, -0.500, -0.535, 0.021, 0.019, 10, UV.TITANIUM); // toothed breacher choke
  // Parallel Under-Barrel Tubular Magazine
  addZTube(m, mat, 0, 0.026, -0.175, -0.475, 0.0145, 0.0145, 10, UV.TITANIUM);
  // Barrel clamp collar connecting upper barrel & mag tube
  m.addBevelBox(mat, [0, 0.044, -0.445], [0.036, 0.062, 0.026], [0, 0, 0], 0.003, UV.GUNMETAL);
  // Perforated Heat Shield over upper barrel
  m.addBevelBox(mat, [0, 0.072, -0.310], [0.036, 0.020, 0.240], [0, 0, 0], 0.004, UV.GUNMETAL);

  // Heavy Ribbed Pump-Action Forend (around mag tube)
  m.addBevelBox(mat, [0, 0.022, -0.315], [0.052, 0.046, 0.165], [0, 0, 0], 0.008, UV.GRIP);
  for (let i = 0; i < 6; i++) {
    const z = -0.250 - i * 0.025;
    m.addBevelBox(mat, [0, 0.022, z], [0.055, 0.040, 0.009], [0, 0, 0], 0.002, UV.GUNMETAL);
  }
  m.addBevelBox(mat, [0, 0.022, -0.388], [0.054, 0.012, 0.016], [0, 0, 0], 0.002, UV.ORANGE);

  // Compact Tactical Buttstock (+Z behind receiver)
  m.addBevelBox(mat, [0, 0.042, 0.120], [0.038, 0.038, 0.165], [0, 0, 0], 0.005, UV.TITANIUM);
  m.addBevelBox(mat, [0, 0.002, 0.125], [0.026, 0.022, 0.145], [0.24, 0, 0], 0.004, UV.GUNMETAL);
  m.addBevelBox(mat, [0, 0.012, 0.205], [0.042, 0.118, 0.024], [0, 0, 0], 0.005, UV.GRIP); // rubber buttpad

  // Top Picatinny Rail + Ghost-Ring Sight + Cyan Rear Ammo Bezel
  addPicatinnyRail(m, mat, 0, 0.083, 0.025, -0.175, 0.024, 9);
  // Front high-vis amber blade sight
  m.addBevelBox(mat, [0, 0.088, -0.450], [0.010, 0.018, 0.018], [0, 0, 0], 0.002, UV.GUNMETAL);
  m.addBevelBox(mat, [0, 0.095, -0.450], [0.006, 0.007, 0.012], [0, 0, 0], 0.001, UV.AMBER);
  // Rear ghost-ring sight guard
  m.addBevelBox(mat, [-0.014, 0.095, 0.015], [0.006, 0.022, 0.014], [0, 0, 0], 0.001, UV.GUNMETAL);
  m.addBevelBox(mat, [ 0.014, 0.095, 0.015], [0.006, 0.022, 0.014], [0, 0, 0], 0.001, UV.GUNMETAL);
  m.addBevelBox(mat, [0, 0.105, 0.015], [0.034, 0.005, 0.014], [0, 0, 0], 0.001, UV.GUNMETAL);
  m.addBevelBox(mat, [0, 0.072, 0.056], [0.044, 0.028, 0.012], [-0.30, 0, 0], 0.002, UV.GUNMETAL); // ammo screen mount
  m.addBevelBox(mat, [0, 0.054, -0.145], [0.055, 0.005, 0.046], [0, 0, 0], 0.001, UV.CYAN);

  const outPath = `${OUT_MODELS}/weapon_sg12_shotgun.glb`;
  m.exportGLB(outPath);
  const st = m.getStats();
  console.log('Exported SG-12 Breacher Shotgun:', st.tris, 'tris,', st.verts, 'verts, size:', st.size.map(v => v.toFixed(3)));
  renderTexturedTurnaroundPNG(m, `${OUT_PREV}/weapon_sg12_shotgun.png`, { width: 960, height: 420 });
}

// ============================================================================
// 4. AR-47 "HELIOS" PULSE ASSAULT CARBINE (weapon_ar47_rifle.glb)
// ============================================================================
function buildAR47Rifle() {
  const m = new PS2Model('Weapon_AR47_Helios_Rifle');
  const mat = m.addMaterial(buildAresWeaponMaterial());

  const gripPitch = 19 * Math.PI / 180;
  // Angled rifle pistol grip + trigger guard
  m.addBevelBox(mat, [0, -0.052, 0.020], [0.034, 0.114, 0.046], [gripPitch, 0, 0], 0.005, UV.GRIP);
  m.addBevelBox(mat, [0, -0.026, -0.032], [0.014, 0.007, 0.056], [0, 0, 0], 0.0018, UV.GUNMETAL);
  m.addBevelBox(mat, [0, -0.008, -0.056], [0.014, 0.034, 0.008], [0.16, 0, 0], 0.0018, UV.GUNMETAL);
  m.addBevelBox(mat, [0, -0.008, -0.020], [0.007, 0.022, 0.008], [-0.28, 0, 0], 0.0015, UV.ORANGE);

  // Sculpted Sci-Fi Upper & Lower Receiver (Ceramic white top shell + Titanium lower)
  m.addBevelBox(mat, [0, 0.052, -0.090], [0.048, 0.056, 0.285], [0, 0, 0], 0.007, UV.CERAMIC);
  m.addBevelBox(mat, [0, 0.015, -0.088], [0.044, 0.032, 0.230], [0, 0, 0], 0.005, UV.TITANIUM);
  // Magwell housing & sleek continuous curved 30-round magazine (forward of trigger)
  m.addBevelBox(mat, [0, -0.015, -0.132], [0.040, 0.048, 0.068], [0, 0, 0], 0.004, UV.GUNMETAL);
  m.addBevelBox(mat, [0, -0.078, -0.137], [0.028, 0.095, 0.054], [0.10, 0, 0], 0.004, UV.GUNMETAL);
  m.addBevelBox(mat, [0, -0.148, -0.150], [0.027, 0.072, 0.052], [0.24, 0, 0], 0.004, UV.GUNMETAL);
  // Glowing cyan bullet-counter strip on magazine side
  m.addBevelBox(mat, [0, -0.084, -0.138], [0.031, 0.065, 0.011], [0.10, 0, 0], 0.001, UV.CYAN);
  m.addBevelBox(mat, [0, -0.181, -0.160], [0.032, 0.012, 0.058], [0.24, 0, 0], 0.002, UV.ORANGE);

  // Vented Handguard Shroud + Cooling Fins + Ares Stripes
  m.addBevelBox(mat, [0, 0.042, -0.315], [0.046, 0.058, 0.195], [0, 0, 0], 0.006, UV.TITANIUM);
  m.addBevelBox(mat, [0, 0.062, -0.315], [0.042, 0.022, 0.185], [0, 0, 0], 0.004, UV.CERAMIC);
  // Lateral cooling vent slots + cyan pulse rails
  for (let i = 0; i < 4; i++) {
    const z = -0.250 - i * 0.040;
    m.addBevelBox(mat, [0, 0.042, z], [0.049, 0.018, 0.016], [0, 0, 0], 0.002, UV.GUNMETAL);
  }
  m.addBevelBox(mat, [0, 0.024, -0.315], [0.049, 0.006, 0.150], [0, 0, 0], 0.001, UV.CYAN);
  m.addBevelBox(mat, [0, 0.052, -0.198], [0.051, 0.022, 0.032], [0, 0, 0], 0.002, UV.ORANGE);

  // Angled Foregrip under handguard
  m.addBevelBox(mat, [0, -0.004, -0.310], [0.030, 0.044, 0.058], [-0.35, 0, 0], 0.004, UV.GRIP);

  // Precision Rifled Barrel + Slotted Muzzle Brake
  addZTube(m, mat, 0, 0.048, -0.405, -0.525, 0.0115, 0.011, 10, UV.GUNMETAL);
  m.addBevelBox(mat, [0, 0.048, -0.542], [0.024, 0.026, 0.048], [0, 0, 0], 0.004, UV.GUNMETAL); // muzzle brake
  m.addBevelBox(mat, [0, 0.048, -0.542], [0.026, 0.010, 0.012], [0, 0, 0], 0.001, UV.ORANGE);

  // Collapsible Sci-Fi Buttstock (+Z)
  m.addBevelBox(mat, [0, 0.046, 0.132], [0.036, 0.036, 0.185], [0, 0, 0], 0.005, UV.TITANIUM);
  m.addBevelBox(mat, [0, 0.062, 0.148], [0.040, 0.020, 0.130], [0, 0, 0], 0.005, UV.CERAMIC); // cheek rest
  m.addBevelBox(mat, [0, 0.002, 0.145], [0.024, 0.022, 0.145], [0.22, 0, 0], 0.004, UV.GUNMETAL);
  m.addBevelBox(mat, [0, 0.012, 0.228], [0.040, 0.122, 0.022], [0, 0, 0], 0.005, UV.GRIP); // rubber buttpad

  // Full-length Top Picatinny Rail + Holographic Reflex Sight Hood
  addPicatinnyRail(m, mat, 0, 0.082, 0.042, -0.395, 0.022, 16);
  // Holo-Sight Base & Hood Frame (open center so player sees right through it in VR!)
  m.addBevelBox(mat, [0, 0.092, -0.075], [0.036, 0.016, 0.088], [0, 0, 0], 0.002, UV.GUNMETAL);
  m.addBevelBox(mat, [-0.017, 0.114, -0.075], [0.006, 0.034, 0.072], [0, 0, 0], 0.0015, UV.TITANIUM);
  m.addBevelBox(mat, [ 0.017, 0.114, -0.075], [0.006, 0.034, 0.072], [0, 0, 0], 0.0015, UV.TITANIUM);
  m.addBevelBox(mat, [0, 0.130, -0.075], [0.040, 0.006, 0.072], [0, 0, 0], 0.0015, UV.CERAMIC);
  // Floating glowing cyan holographic center reticle dot!
  m.addBevelBox(mat, [0, 0.114, -0.075], [0.0035, 0.0035, 0.002], [0, 0, 0], 0.0005, UV.CYAN);
  // Rear Ammo Display Bezel
  m.addBevelBox(mat, [0, 0.068, 0.056], [0.044, 0.028, 0.012], [-0.28, 0, 0], 0.002, UV.GUNMETAL);

  const outPath = `${OUT_MODELS}/weapon_ar47_rifle.glb`;
  m.exportGLB(outPath);
  const st = m.getStats();
  console.log('Exported AR-47 Helios Rifle:', st.tris, 'tris,', st.verts, 'verts, size:', st.size.map(v => v.toFixed(3)));
  renderTexturedTurnaroundPNG(m, `${OUT_PREV}/weapon_ar47_rifle.png`, { width: 960, height: 420 });
}

buildM9Pistol();
buildPistolMag();
buildSG12Shotgun();
buildAR47Rifle();
console.log('ALL 4 ARES STATION WEAPONS GENERATED SUCCESSFULLY!');
