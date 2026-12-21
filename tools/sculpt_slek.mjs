// High-Detail SDF Clay-Sculpted 3D Models for "Slek" — Iteration 2 (Visual-Critique Overhaul)
// Fixes every flaw spotted in Iteration 1:
// 1. Dr. Ellie: Dedicated ULTRA-FINE 2.4mm resolution head sculpt (crisp eyes, lids, nose, lips, smooth cheeks, flowing hair!) merged cleanly onto sculpted body + coat + high-tech wrist cuff!
// 2. Runner S-01: Swept razor-sharp organic carapace scales (NO Lego bricks!), sharp predatory wedge skull, desaturated dark sinewy bruised flesh!
// 3. Spitter S-02: Emaciated dark-armored chest & spine (NO chubby grey belly!), curved hooked 3-petal acid jaws, massive cellular glowing acid sac tightly gripped by chitin ribs!
// 4. Brute S-03: 75% angular beveled obsidian-basalt armor plates (NO square blocks, NO pink onesie!), dark striated sinew, terrifying armored skull-visor + jagged jaws + 3 scorching cracked molten cores!

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import {
  clamp, clamp01, lerp, smoothstep, smin, smax, ssub,
  noise3, fbm3, voronoi3,
  sdCapsule, sdEllipsoid, sdRoundBox, sdArmorPlate, sdCurvedBlade, sdTorus, sdOpenCoat,
  extractSurfaceNets, mergeSculpts, exportSculptGLB, renderSculptPreviewPNG,
} from './sdf_engine.mjs';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const OUT_DIR = path.resolve(__dirname, '..', 'assets', 'models');
const PREVIEW_DIR = path.resolve('C:\\Users\\ch02e\\.gemini\\antigravity\\brain\\30edc53f-3562-493b-b180-2334d02507cf\\scratch\\sculpt_previews');
fs.mkdirSync(OUT_DIR, { recursive: true });
fs.mkdirSync(PREVIEW_DIR, { recursive: true });

// =========================================================================
// 1. DR. ELLIE — Hybrid Dual-Resolution Sculpt (Ultra-Fine 2.4mm Head + Sculpted Body!)
// =========================================================================
function sculptDrEllie() {
  // --- PART A: Body, Coat, Boots, Hands & High-Tech Wrist Cuff ---
  const evalBody = (px, py, pz) => {
    const ax = Math.abs(px);
    const dBootSole = sdRoundBox(ax, py, pz, 0.095, 0.018, 0.038, 0.044, 0.018, 0.105, 0.006);
    const dBootFoot = smin(
      sdCapsule(ax, py, pz, 0.095, 0.052, -0.042, 0.095, 0.045, 0.118, 0.044, 0.032),
      sdCapsule(ax, py, pz, 0.095, 0.06, -0.005, 0.095, 0.225, -0.005, 0.045, 0.048),
      0.018
    );
    const dBoot = smin(dBootSole, dBootFoot, 0.008);

    const dShin = sdCapsule(ax, py, pz, 0.095, 0.21, -0.005, 0.093, 0.45, 0.008, 0.042, 0.047);
    const dCalf = sdEllipsoid(ax, py, pz, 0.095, 0.34, -0.018, 0.046, 0.095, 0.048);
    const dThigh = sdCapsule(ax, py, pz, 0.093, 0.45, 0.008, 0.082, 0.82, 0.0, 0.050, 0.072);
    const dLeg = smin(smin(dShin, dCalf, 0.03), dThigh, 0.025);
    const dKneePad = sdArmorPlate(ax, py, pz, 0.093, 0.455, 0.052, 0.036, 0.046, 0.014, 0.2, 0.006);

    const dHolster = smin(
      sdRoundBox(px, py, pz, -0.162, 0.60, 0.01, 0.022, 0.068, 0.040, 0.008, 0.06, 0, 0.06),
      Math.min(sdTorus(px, py, pz, -0.088, 0.64, 0.0, 0.068, 0.010, 'y'), sdTorus(px, py, pz, -0.088, 0.56, 0.0, 0.064, 0.010, 'y')),
      0.008
    );

    const dPelvis = sdEllipsoid(px, py, pz, 0, 0.84, 0, 0.148, 0.115, 0.102);
    const dWaist  = sdCapsule(px, py, pz, 0, 0.86, 0, 0, 1.12, 0.004, 0.116, 0.110);
    const dChest  = sdEllipsoid(px, py, pz, 0, 1.19, 0.008, 0.145, 0.145, 0.106);
    const dBust   = sdEllipsoid(ax, py, pz, 0.060, 1.16, 0.066, 0.056, 0.054, 0.054);
    const dShoulders = sdCapsule(px, py, pz, -0.155, 1.305, -0.005, 0.155, 1.305, -0.005, 0.056, 0.056);
    const dSuit = smin(smin(smin(smin(smin(dPelvis, dWaist, 0.045), dChest, 0.05), dBust, 0.032), dShoulders, 0.042), dLeg, 0.035);
    const dBelt = smin(sdTorus(px, py, pz, 0, 0.925, 0.002, 0.118, 0.022, 'y'), sdRoundBox(px, py, pz, 0, 0.925, 0.108, 0.028, 0.022, 0.014, 0.004), 0.006);

    const dCoatShell = sdOpenCoat(px, py, pz, 0.43, 1.335, 0.242, 0.170, 0.158, 0.114, 0.014, 0.36, 0.010);
    const dCoatYoke = sdEllipsoid(px, py, pz, 0, 1.315, -0.008, 0.168, 0.048, 0.112);
    const dLapel = sdRoundBox(ax, py, pz, 0.088, 1.21, 0.105, 0.026, 0.095, 0.010, 0.005, 0.08, 0.32, -0.12);
    const dPocket = sdRoundBox(ax, py, pz, 0.140, 0.80, 0.094, 0.038, 0.050, 0.012, 0.006, 0, 0.35, 0);
    const dSleeve = smin(
      sdCapsule(ax, py, pz, 0.152, 1.302, -0.005, 0.214, 1.045, 0.012, 0.052, 0.046),
      sdTorus(ax, py, pz, 0.216, 1.045, 0.012, 0.042, 0.016, 'y'),
      0.012
    );
    const dCoat = smin(smin(smin(smin(dCoatShell, dCoatYoke, 0.024), dSleeve, 0.020), dLapel, 0.008), dPocket, 0.006);
    const dBadge = sdRoundBox(px, py, pz, 0.108, 1.185, 0.128, 0.025, 0.033, 0.006, 0.003, 0.04, 0.28, 0);
    const dCollar = smin(sdTorus(px, py, pz, 0, 1.362, 0.008, 0.086, 0.017, 'y'), sdRoundBox(px, py, pz, 0, 1.348, 0.092, 0.030, 0.015, 0.012, 0.005), 0.008);

    const dForearm = sdCapsule(ax, py, pz, 0.216, 1.050, 0.012, 0.232, 0.855, 0.024, 0.032, 0.024);
    const dPalm = sdRoundBox(ax, py, pz, 0.234, 0.812, 0.028, 0.014, 0.035, 0.031, 0.010);
    let dFingers = 9;
    for (let f = 0; f < 4; f++) {
      const fz = 0.004 + f * 0.016, fl = (f === 1 || f === 2) ? 0.066 : 0.056;
      dFingers = Math.min(dFingers, sdCapsule(ax, py, pz, 0.234, 0.778, fz, 0.224, 0.778 - fl, fz + 0.004, 0.0072, 0.0052));
    }
    const dThumb = sdCapsule(ax, py, pz, 0.228, 0.810, 0.056, 0.212, 0.762, 0.072, 0.0082, 0.0058);
    const dHand = smin(smin(dPalm, dFingers, 0.006), dThumb, 0.007);
    const dSkin = smin(dForearm, dHand, 0.006);

    // High-Tech Segmented Titanium Wrist Cuff (+X left forearm)
    const wx = 0.229, wy = 0.908, wz = 0.021;
    const dCuffBody = smin(
      Math.min(sdTorus(px, py, pz, wx, wy - 0.034, wz, 0.031, 0.012, 'y'), sdTorus(px, py, pz, wx, wy, wz, 0.032, 0.013, 'y'), sdTorus(px, py, pz, wx, wy + 0.034, wz, 0.033, 0.012, 'y')),
      sdRoundBox(px, py, pz, wx + 0.031, wy, wz + 0.004, 0.012, 0.052, 0.028, 0.005), 0.005
    );
    const dHudScreen = sdRoundBox(px, py, pz, wx + 0.043, wy, wz + 0.004, 0.004, 0.042, 0.020, 0.002);
    const dBracelet = sdTorus(px, py, pz, wx + 0.002, wy - 0.052, wz + 0.002, 0.029, 0.008, 'y');

    const dAll = Math.min(dBoot, dSuit, dKneePad, dHolster, dBelt, dCoat, dBadge, dCollar, dSkin, dCuffBody, dHudScreen, dBracelet);
    return { dAll, dBoot, dSuit, dKneePad, dHolster, dBelt, dCoat, dBadge, dCollar, dSkin, dHand, dCuffBody, dHudScreen, dBracelet };
  };

  const bodySculpt = extractSurfaceNets((x, y, z) => evalBody(x, y, z).dAll, (px, py, pz, nx, ny, nz, ao, curv) => {
    const p = evalBody(px, py, pz);
    const n = fbm3(px * 18, py * 18, pz * 18, 3);
    if (p.dHudScreen <= p.dAll + 0.0025) {
      const ly = (py - 0.908) / 0.042, lz = (pz - 0.025) / 0.020;
      if (Math.abs(ly) > 0.84 || Math.abs(lz) > 0.82 || Math.abs(ly - 0.45) < 0.16 || Math.abs(ly + 0.08) < 0.08 || Math.abs(ly + 0.52) < 0.12) return { mat: 'hud_emissive', c: [0.35, 1.0, 0.84] };
      return { mat: 'alloy', c: [0.04, 0.12, 0.12] };
    }
    if (p.dCuffBody <= p.dAll + 0.0025) {
      if (Math.abs(py - 0.908) < 0.028 && Math.abs(pz - 0.021) > 0.032) return { mat: 'hud_emissive', c: [0.32, 1.0, 0.82] };
      const wear = clamp01(curv * 0.8) * 0.18;
      return { mat: 'alloy', c: [0.24 + wear, 0.28 + wear, 0.32 + wear] };
    }
    if (p.dBracelet <= p.dAll + 0.0025) {
      const band = Math.floor((Math.atan2(pz - 0.023, px - 0.239) * 6 + py * 90) % 3 + 3) % 3;
      return { mat: 'fabric', c: [[0.80, 0.24, 0.24], [0.90, 0.72, 0.20], [0.22, 0.68, 0.60]][band] };
    }
    if (p.dBadge <= p.dAll + 0.0025) {
      if (Math.hypot(px - 0.130, py - 1.202) < 0.012) return { mat: 'fabric', c: [0.98, 0.82, 0.20] };
      if (py > 1.208) return { mat: 'suit', c: [0.18, 0.42, 0.50] };
      return { mat: 'fabric', c: [0.88, 0.86, 0.82] };
    }
    if (p.dCollar <= p.dAll + 0.0025 || p.dKneePad <= p.dAll + 0.0025) {
      const w = clamp01(curv) * 0.15;
      return { mat: 'alloy', c: [0.42 + w, 0.45 + w, 0.49 + w] };
    }
    if (p.dCoat <= p.dAll + 0.0025) {
      const dust = clamp01((0.68 - py) * 3.2 + (n - 0.45) * 0.7);
      let r = lerp(0.86 - 0.07 * n, 0.56, dust), g = lerp(0.84 - 0.07 * n, 0.34, dust), b = lerp(0.79 - 0.07 * n, 0.22, dust);
      const sp = fbm3(px * 16 + 3, py * 16 + 5, pz * 16, 3);
      if (py < 0.78 && sp > 0.60) { const bk = clamp01((sp - 0.60) * 4.5); r = lerp(r, 0.32, bk); g = lerp(g, 0.04, bk); b = lerp(b, 0.05, bk); }
      return { mat: 'fabric', c: [r, g, b] };
    }
    if (p.dBoot <= p.dAll + 0.0025 || p.dHolster <= p.dAll + 0.0025 || p.dBelt <= p.dAll + 0.0025) {
      const dust = py < 0.14 ? clamp01((0.14 - py) * 6.0) * 0.45 : 0;
      return { mat: 'leather', c: [lerp(0.26 + 0.06 * n, 0.52, dust), lerp(0.20 + 0.05 * n, 0.32, dust), lerp(0.16 + 0.04 * n, 0.20, dust)] };
    }
    if (p.dSuit <= p.dAll + 0.0025) {
      if (py > 1.05 && py < 1.34) return { mat: 'suit', c: [0.70 - 0.06 * n, 0.70 - 0.06 * n, 0.67 - 0.05 * n] };
      return { mat: 'suit', c: [0.21 + 0.05 * n, 0.24 + 0.05 * n, 0.28 + 0.05 * n] };
    }
    if (p.dHand <= p.dSkin + 0.003) {
      if (py > 0.780 && py < 0.850) { const w = Math.sin(py * 110 + pz * 90) * 0.06; return { mat: 'fabric', c: [0.78 + w - 0.10 * n, 0.73 + w - 0.12 * n, 0.64 + w - 0.10 * n] }; }
      if (py > 0.742 && py <= 0.780) return { mat: 'leather', c: [0.34, 0.35, 0.37] };
    }
    return { mat: 'skin', c: [0.84 - 0.05 * n, 0.68 - 0.05 * n, 0.60 - 0.04 * n] };
  }, { min: [-0.34, -0.02, -0.24], max: [0.34, 1.40, 0.24], preserveY: true }, 74, 126, 56, 2);

  // --- PART B: ULTRA-FINE 2.2mm SCULPTED FEMALE HEAD (Natural Almond Eyes, Tapered Lips, Sleek Hair!) ---
  const evalHead = (px, py, pz) => {
    const ax = Math.abs(px);
    const dNeck = sdCapsule(px, py, pz, 0, 1.345, -0.004, 0, 1.462, 0.008, 0.043, 0.037);
    // Natural ~8% fuller feminine head proportions (balanced 7-heads ratio!)
    const dCranium = sdEllipsoid(px, py, pz, 0, 1.560, -0.002, 0.079, 0.104, 0.095);
    const dFaceOval = sdEllipsoid(px, py, pz, 0, 1.512, 0.022, 0.068, 0.088, 0.078);
    const dChin = sdEllipsoid(px, py, pz, 0, 1.434, 0.050, 0.028, 0.024, 0.034);
    let dHead = smin(smin(smin(dCranium, dFaceOval, 0.036), dChin, 0.030), dNeck, 0.022);

    // Delicate nose bridge & refined tip
    const dNose = smin(
      sdCapsule(px, py, pz, 0, 1.546, 0.086, 0, 1.503, 0.112, 0.0068, 0.0082),
      sdEllipsoid(px, py, pz, 0, 1.500, 0.110, 0.0115, 0.008, 0.010),
      0.006
    );
    dHead = smin(dHead, dNose, 0.008);
    dHead = smin(dHead, sdCapsule(ax, py, pz, 0.009, 1.558, 0.087, 0.050, 1.559, 0.072, 0.007, 0.006), 0.010);
    dHead = smin(dHead, sdEllipsoid(ax, py, pz, 0.079, 1.522, 0.000, 0.010, 0.024, 0.015), 0.006);

    // Natural tapered female lips (fullest at center Cupid's bow, tapering smoothly to corners — NO wide bar!)
    const dLipUp = sdEllipsoid(px, py, pz, 0, 1.474, 0.088, 0.019, 0.0065, 0.012);
    const dLipLo = sdEllipsoid(px, py, pz, 0, 1.466, 0.087, 0.017, 0.0075, 0.012);
    dHead = smin(dHead, smin(dLipUp, dLipLo, 0.003), 0.009);

    // Sculpted almond eye sockets + heavy-lidded upper & lower eyelids (eliminates bug-eyed stare!)
    const dEyeRecess = sdEllipsoid(ax, py, pz, 0.030, 1.531, 0.088, 0.0185, 0.0095, 0.014);
    dHead = ssub(dEyeRecess, dHead, 0.005);
    // Upper eyelid overhanging top of iris (tired, haunting, determined look!)
    const dUpLid = sdCapsule(ax, py, pz, 0.014, 1.537, 0.087, 0.045, 1.536, 0.080, 0.0050, 0.0045);
    const dLoLid = sdCapsule(ax, py, pz, 0.016, 1.522, 0.085, 0.044, 1.523, 0.079, 0.0040, 0.0035);
    dHead = smin(dHead, Math.min(dUpLid, dLoLid), 0.003);

    // Eyeballs seated naturally 4mm deeper behind eyelids!
    const dEyes = sdEllipsoid(ax, py, pz, 0.030, 1.530, 0.079, 0.0125, 0.0125, 0.0125);

    // Smooth Sleek Dark Brown Hair Crown (ONE continuous rounded dome + graceful side-swept bangs + messy back bun — NO double horn bumps!)
    const dHairCap = sdEllipsoid(px, py, pz, 0, 1.586, -0.014, 0.086, 0.084, 0.102);
    const dHairBack = sdEllipsoid(px, py, pz, 0, 1.528, -0.050, 0.082, 0.072, 0.074);
    const dHairBun = sdEllipsoid(px, py, pz, 0, 1.515, -0.118, 0.050, 0.045, 0.048);
    // Graceful sleek bangs draping across upper temples & down beside cheeks
    const dBangSide = sdCapsule(ax, py, pz, 0.028, 1.630, 0.058, 0.078, 1.555, 0.042, 0.018, 0.016);
    const dTendril = sdCapsule(ax, py, pz, 0.080, 1.555, 0.038, 0.076, 1.460, 0.034, 0.013, 0.005);
    let dHair = smin(smin(smin(dHairCap, dHairBack, 0.025), dHairBun, 0.020), smin(dBangSide, dTendril, 0.012), 0.022);
    // Keep face opening crisp and clean
    dHair = ssub(sdEllipsoid(px, py, pz, 0, 1.518, 0.068, 0.069, 0.082, 0.062), dHair, 0.006);

    const dRadio = smin(
      sdRoundBox(px, py, pz, 0.085, 1.522, 0.002, 0.008, 0.016, 0.013, 0.003),
      sdCapsule(px, py, pz, 0.085, 1.508, 0.010, 0.038, 1.468, 0.098, 0.0030, 0.0040),
      0.004
    );
    const dAll = Math.min(dHead, dEyes, dHair, dRadio);
    return { dAll, dHead, dEyes, dHair, dRadio };
  };

  const headSculpt = extractSurfaceNets((x, y, z) => evalHead(x, y, z).dAll, (px, py, pz, nx, ny, nz, ao, curv) => {
    const p = evalHead(px, py, pz);
    const ax = Math.abs(px);
    const n = fbm3(px * 40, py * 40, pz * 40, 2);
    if (p.dRadio <= p.dAll + 0.0015) return { mat: 'alloy', c: [0.28, 0.31, 0.35] };
    if (p.dHair <= p.dAll + 0.0015) {
      const st = 0.80 + 0.25 * Math.sin(Math.atan2(px, pz) * 52 + py * 24);
      return { mat: 'hair', c: [0.20 * st, 0.12 * st, 0.085 * st] };
    }
    if (p.dEyes <= p.dAll + 0.0015) {
      const dx = ax - 0.030, dy = py - 1.530;
      const dIris = Math.hypot(dx, dy);
      if (Math.hypot(dx + 0.0024, dy - 0.0024) < 0.0020) return { mat: 'eye', c: [1, 1, 1] };
      if (dIris < 0.0032) return { mat: 'eye', c: [0.03, 0.03, 0.04] };
      if (dIris < 0.0066) return { mat: 'eye', c: [0.25, 0.15, 0.10] };
      return { mat: 'eye', c: [0.90, 0.88, 0.86] };
    }
    let r = 0.85 - 0.03 * n, g = 0.70 - 0.03 * n, b = 0.62 - 0.03 * n;
    if (pz > 0.038) {
      // Exhausted under-eye shadows
      const ue = Math.hypot((ax - 0.030) * 1.15, (py - 1.518) * 1.85);
      if (ue < 0.018) { const k = Math.pow(1 - ue / 0.018, 1.3); r -= k * 0.23; g -= k * 0.24; b -= k * 0.20; }
      // Crisp dark upper lash line hugging upper eyelid
      if (ax > 0.014 && ax < 0.045 && Math.abs(py - (1.536 - Math.pow((ax - 0.030) * 22, 2) * 0.0025)) < 0.0024) {
        r = 0.07; g = 0.05; b = 0.05;
      }
      // Natural tapered eyebrows
      const bdx = (ax - 0.031) / 0.022;
      if (Math.abs(bdx) < 1) {
        const ba = 1.555 + (1 - bdx * bdx) * 0.0045 - bdx * 0.002;
        const bt = 0.0034 * Math.sqrt(Math.max(0, 1 - bdx * bdx));
        const bd = Math.abs(py - ba);
        if (bd < bt) { const k = 1 - bd / bt; r = lerp(r, 0.16, k * 0.88); g = lerp(g, 0.10, k * 0.88); b = lerp(b, 0.08, k * 0.88); }
      }
      if (Math.hypot((ax - 0.0065) * 1.8, (py - 1.498) * 2.2) < 0.0045 && pz > 0.098) { r -= 0.24; g -= 0.24; b -= 0.22; }
      // Natural tapered muted-rose lips + clean mouth line
      const lp = Math.hypot(px * 1.15, (py - 1.470) * 2.8);
      if (lp < 0.020 && pz > 0.075) {
        const k = Math.pow(1 - lp / 0.020, 0.85);
        r = lerp(r, 0.62, k * 0.82); g = lerp(g, 0.36, k * 0.82); b = lerp(b, 0.35, k * 0.82);
        if (Math.abs(px) < 0.016 && Math.abs(py - 1.470) < 0.0016) { r *= 0.45; g *= 0.42; b *= 0.44; }
      }
    }
    return { mat: 'skin', c: [r, g, b] };
  }, { min: [-0.125, 1.345, -0.175], max: [0.125, 1.695, 0.140], preserveY: true }, 96, 132, 118, 2);

  return mergeSculpts(bodySculpt, headSculpt, true);
}

// =========================================================================
// 2. RUNNER S-01 "Tiller" — Iteration 2 (Swept Organic Carapace + Sharp Wedge Skull + Dark Sinew!)
// =========================================================================
function sculptRunner() {
  const evalParts = (px, py, pz) => {
    const ax = Math.abs(px);
    const dPelvis = sdEllipsoid(px, py, pz, 0, 0.44, -0.40, 0.112, 0.095, 0.135);
    const dWaist  = sdCapsule(px, py, pz, 0, 0.46, -0.36, 0, 0.61, 0.04, 0.088, 0.145);
    const dChest  = sdEllipsoid(px, py, pz, 0, 0.61, 0.10, 0.160, 0.138, 0.180);
    const dNeck   = sdCapsule(px, py, pz, 0, 0.61, 0.22, 0, 0.58, 0.48, 0.096, 0.072);
    let dFlesh = smin(smin(smin(dPelvis, dWaist, 0.055), dChest, 0.05), dNeck, 0.04);
    // Deep carved gaunt ribs along flanks!
    for (let i = 0; i < 4; i++) {
      const z = -0.12 + i * 0.072;
      dFlesh = smin(dFlesh, sdCapsule(ax, py, pz, 0.06, 0.67, z, 0.165, 0.57, z + 0.02, 0.015, 0.013), 0.012);
      dFlesh = ssub(sdCapsule(ax, py, pz, 0.155, 0.56, z + 0.055, 0.08, 0.48, z + 0.07, 0.014, 0.012), dFlesh, 0.010);
    }

    const dShldr = sdEllipsoid(ax, py, pz, 0.155, 0.59, 0.14, 0.078, 0.082, 0.088);
    const dUpArm = sdCapsule(ax, py, pz, 0.165, 0.58, 0.14, 0.245, 0.40, 0.06, 0.056, 0.044);
    const dLoArm = sdCapsule(ax, py, pz, 0.245, 0.40, 0.06, 0.235, 0.20, 0.34, 0.044, 0.040);
    const dThigh = sdCapsule(ax, py, pz, 0.105, 0.44, -0.38, 0.195, 0.32, -0.16, 0.082, 0.056);
    dFlesh = smin(dFlesh, smin(smin(dShldr, dUpArm, 0.024), dLoArm, 0.020), 0.030);
    dFlesh = smin(dFlesh, dThigh, 0.030);

    // --- Swept Tapered Overlapping Carapace Scales & Razor Dorsal Fins (ZERO Lego blocks!) ---
    let dCarapace = smin(
      sdArmorPlate(px, py, pz, 0, 0.57, -0.32, 0.12, 0.035, 0.11, 0.45, 0.010, -0.45, 0, 0),
      sdArmorPlate(px, py, pz, 0, 0.68, -0.12, 0.16, 0.040, 0.13, 0.45, 0.012, -0.38, 0, 0),
      0.018
    );
    dCarapace = smin(dCarapace, smin(
      sdArmorPlate(px, py, pz, 0, 0.76, 0.09, 0.20, 0.045, 0.15, 0.40, 0.014, -0.22, 0, 0),
      sdArmorPlate(px, py, pz, 0, 0.73, 0.26, 0.14, 0.038, 0.10, 0.45, 0.012, 0.12, 0, 0),
      0.018
    ), 0.018);
    // Razor swept dorsal spine blades
    for (let i = 0; i < 4; i++) {
      const z = -0.26 + i * 0.14, y = 0.61 + (i === 2 ? 0.16 : i === 1 ? 0.10 : 0.06);
      dCarapace = smin(dCarapace, sdCurvedBlade(px, py, pz, [0, y, z + 0.04], [0, y + 0.08, z - 0.04], [0, y + 0.14, z - 0.16], 0.042, 0.026, 0.006, 0.35), 0.012);
    }

    // Armored Shoulders, Forearms & Hind Legs
    const dShldrArmor = sdArmorPlate(ax, py, pz, 0.185, 0.63, 0.15, 0.08, 0.09, 0.045, 0.4, 0.010, 0.1, 0.55, -0.4);
    const dArmGuard = smin(
      sdCapsule(ax, py, pz, 0.258, 0.41, 0.04, 0.248, 0.21, 0.34, 0.042, 0.046),
      sdCurvedBlade(ax, py, pz, [0.258, 0.40, 0.05], [0.285, 0.44, -0.02], [0.310, 0.48, -0.09], 0.028, 0.018, 0.005, 0.45),
      0.010
    );
    const dHindShin = smin(
      sdCapsule(ax, py, pz, 0.195, 0.32, -0.16, 0.190, 0.15, -0.43, 0.048, 0.036),
      sdCapsule(ax, py, pz, 0.190, 0.15, -0.43, 0.190, 0.03, -0.32, 0.034, 0.030),
      0.016
    );

    // SLEEK AERODYNAMIC PREDATORY INSECTOID SKULL (Curved swept dome -> razor snout!)
    let dSkull = smin(
      sdEllipsoid(px, py, pz, 0, 0.61, 0.52, 0.095, 0.068, 0.145),
      sdCurvedBlade(px, py, pz, [0, 0.63, 0.44], [0, 0.62, 0.62], [0, 0.55, 0.80], 0.072, 0.048, 0.012, 1.05),
      0.025
    );
    // Swept cheek flares
    dSkull = smin(dSkull, sdCapsule(ax, py, pz, 0.088, 0.60, 0.48, 0.042, 0.55, 0.74, 0.032, 0.016), 0.022);
    // Aggressive split lower jaws
    const dJaw = smin(
      sdCapsule(ax, py, pz, 0.055, 0.52, 0.50, 0.078, 0.45, 0.65, 0.025, 0.018),
      sdCapsule(ax, py, pz, 0.078, 0.45, 0.65, 0.042, 0.48, 0.79, 0.018, 0.009),
      0.010
    );
    let dChitin = Math.min(smin(dCarapace, dShldrArmor, 0.015), dArmGuard, dHindShin, smin(dSkull, dJaw, 0.008));
    dChitin = ssub(sdEllipsoid(px, py, pz, 0, 0.51, 0.68, 0.048, 0.038, 0.12), dChitin, 0.008);

    let dEyes = 9;
    for (const [ex, ey, ez, er] of [[0.072, 0.612, 0.58, 0.014], [0.058, 0.592, 0.65, 0.013], [0.082, 0.586, 0.52, 0.012], [0.044, 0.572, 0.71, 0.010], [0.066, 0.630, 0.62, 0.010]]) {
      dEyes = Math.min(dEyes, Math.hypot(ax - ex, py - ey, pz - ez) - er);
    }

    let dClaws = 9;
    for (const cO of [-0.038, 0.042]) {
      dClaws = Math.min(dClaws, smin(
        sdCapsule(ax, py, pz, 0.235 + cO, 0.20, 0.35, 0.245 + cO * 1.3, 0.11, 0.48, 0.021, 0.014),
        sdCapsule(ax, py, pz, 0.245 + cO * 1.3, 0.11, 0.48, 0.235 + cO * 1.5, 0.008, 0.50, 0.014, 0.005),
        0.008
      ));
    }
    dClaws = Math.min(dClaws, sdCapsule(ax, py, pz, 0.21, 0.20, 0.34, 0.145, 0.10, 0.37, 0.014, 0.005));
    for (const tO of [-0.036, 0, 0.036]) dClaws = Math.min(dClaws, sdCapsule(ax, py, pz, 0.19 + tO * 0.5, 0.03, -0.31, 0.19 + tO, 0.008, -0.19, 0.015, 0.006));
    dClaws = Math.min(dClaws,
      sdCapsule(ax, py, pz, 0.042, 0.48, 0.77, 0.022, 0.54, 0.80, 0.009, 0.003),
      sdCapsule(ax, py, pz, 0.034, 0.56, 0.72, 0.028, 0.49, 0.76, 0.009, 0.003)
    );

    const dCollar = smin(sdTorus(px, py, pz, 0, 0.610, 0.34, 0.102, 0.022, 'z'), sdRoundBox(px, py, pz, 0, 0.485, 0.345, 0.016, 0.026, 0.012, 0.005), 0.006);
    const dAll = Math.min(smin(dFlesh, dChitin, 0.010), dEyes, dClaws, dCollar);
    return { dAll, dFlesh, dChitin, dEyes, dClaws, dCollar };
  };

  const evalShade = (px, py, pz, nx, ny, nz, ao, curv) => {
    const p = evalParts(px, py, pz);
    if (p.dEyes <= p.dAll + 0.003) return { mat: 'glow_crimson', c: [1.0, 0.22, 0.12] };
    if (p.dCollar <= p.dAll + 0.003) {
      const ang = Math.atan2(py - 0.610, px), stripe = ((ang * 4.5 + pz * 25) % 1 + 1) % 1 < 0.5;
      const g = fbm3(px * 24, py * 24, pz * 24, 2);
      if (py < 0.51) return { mat: 'rusted_iron', c: [0.36, 0.24, 0.17] };
      return stripe ? { mat: 'rusted_iron', c: [0.80 - 0.26 * g, 0.60 - 0.22 * g, 0.12] } : { mat: 'chitin', c: [0.09, 0.10, 0.12] };
    }
    if (p.dClaws <= p.dAll + 0.003) {
      const blood = py < 0.14 && pz > 0.2 ? clamp01((0.14 - py) * 9.0) : 0;
      const rg = 0.88 + 0.12 * Math.sin(px * 120 + pz * 120);
      return { mat: 'bone_claw', c: [lerp(0.58 * rg, 0.38, blood), lerp(0.52 * rg, 0.03, blood), lerp(0.42 * rg, 0.04, blood)] };
    }
    if (p.dChitin <= p.dFlesh + 0.004) {
      const v = voronoi3(px * 14, py * 14, pz * 14), crack = clamp01(1 - v.edge * 14), edge = clamp01(curv * 1.5) * 0.22;
      const b = 0.09 + edge - crack * 0.06;
      return { mat: 'chitin', c: [b, b * 1.05, b * 1.15] };
    }
    // Desaturated dark cadaver/bruised sinew flesh (NO bright pink!)
    const fb = 0.5 + 0.5 * Math.sin((px + pz) * 75 + fbm3(px * 14, py * 14, pz * 14, 3) * 6);
    const vn = clamp01(1 - voronoi3(px * 10, py * 10, pz * 10).edge * 18);
    return { mat: 'flesh_wet', c: [0.33 + 0.13 * fb - 0.10 * vn, 0.19 + 0.07 * fb - 0.06 * vn, 0.22 + 0.08 * fb - 0.04 * vn] };
  };

  return extractSurfaceNets((x, y, z) => evalParts(x, y, z).dAll, evalShade, { min: [-0.38, -0.02, -0.56], max: [0.38, 0.96, 0.88] }, 82, 98, 138, 2);
}

// =========================================================================
// 3. SPITTER S-02 "Fermenter" — Iteration 2 (Emaciated Armored Chest + Curved Jaws + Cellular Sac!)
// =========================================================================
function sculptSpitter() {
  const evalParts = (px, py, pz) => {
    const ax = Math.abs(px);

    // Gaunt Emaciated Spine & Neck (NOT a chubby grey pear!)
    const dCore = smin(
      sdCapsule(px, py, pz, 0, 0.68, -0.02, 0, 1.18, 0.14, 0.155, 0.185),
      sdCapsule(px, py, pz, 0, 1.18, 0.18, 0, 1.14, 0.56, 0.115, 0.082),
      0.05
    );

    // Huge Multi-Lobed Glowing Cellular Acid Sac bursting out of belly, sides & back!
    let dSac = smin(
      sdEllipsoid(px, py, pz, 0, 0.96, -0.15, 0.37, 0.41, 0.41),
      sdEllipsoid(px, py, pz, 0, 0.82, 0.05, 0.26, 0.24, 0.22), // acid sac bulges under gaunt front ribs too!
      0.08
    );
    for (const [bx, by, bz, br] of [[-0.22, 1.09, -0.34, 0.14], [0.22, 1.05, -0.36, 0.15], [0.28, 0.89, -0.14, 0.13], [-0.28, 0.89, -0.14, 0.13], [0, 1.22, -0.28, 0.16], [0, 0.69, -0.08, 0.14]]) {
      dSac = smin(dSac, Math.hypot(px - bx, py - by, pz - bz) - br, 0.06);
    }
    dSac += (voronoi3(px * 9, py * 9, pz * 9).d1 - 0.35) * 0.020;

    // Heavy Angular Dark-Green Chitin Mantle, Neck Scales, Chest Sternum & Ribcage Arches!
    let dMantle = smin(
      sdArmorPlate(px, py, pz, 0, 1.30, 0.06, 0.32, 0.15, 0.28, 0.35, 0.020, -0.55, 0, 0),
      sdArmorPlate(px, py, pz, 0, 1.22, 0.34, 0.15, 0.09, 0.18, 0.45, 0.015, -0.30, 0, 0),
      0.04
    );
    // Armored gaunt front ribcage wrapping right over front of glowing sac!
    let dRibs = sdCapsule(px, py, pz, 0, 1.18, 0.22, 0, 0.78, 0.18, 0.045, 0.032); // central sternum ridge
    for (let i = 0; i < 4; i++) {
      const y = 1.20 - i * 0.10, z = 0.18 - i * 0.08;
      const r1 = sdCapsule(ax, py, pz, 0.04, y, z + 0.08, 0.34, y - 0.06, z - 0.06, 0.028, 0.026);
      const r2 = sdCapsule(ax, py, pz, 0.34, y - 0.06, z - 0.06, 0.16, y - 0.24, z - 0.16, 0.026, 0.022);
      dRibs = Math.min(dRibs, smin(r1, r2, 0.024));
    }

    // Hollowed Twin Volcanic Dorsal Gas-Vent Chimneys
    let dVents = sdCapsule(ax, py, pz, 0.12, 1.32, -0.04, 0.145, 1.58, -0.09, 0.072, 0.056);
    dVents = ssub(sdCapsule(ax, py, pz, 0.145, 1.48, -0.08, 0.150, 1.63, -0.10, 0.036, 0.040), dVents, 0.008);
    const dVentGlow = Math.hypot(ax - 0.142, py - 1.52, pz + 0.084) - 0.034;

    // CURVED HOOKED 3-PETAL ACID MANDIBLES (Organic predatory hooks, NOT straight cones!)
    const dHeadCrest = sdArmorPlate(px, py, pz, 0, 1.17, 0.56, 0.115, 0.075, 0.14, 0.55, 0.012, 0.15, 0, 0);
    const dJawTop = sdCurvedBlade(px, py, pz, [0, 1.16, 0.58], [0, 1.21, 0.72], [0, 1.14, 0.84], 0.048, 0.030, 0.008, 0.55);
    const dJawBot = sdCurvedBlade(ax, py, pz, [0.052, 1.07, 0.58], [0.105, 0.99, 0.72], [0.075, 1.01, 0.83], 0.036, 0.024, 0.007, 0.65);
    const dThroatGlow = sdEllipsoid(px, py, pz, 0, 1.09, 0.62, 0.056, 0.050, 0.060);
    let dEyes = 9;
    for (const [ex, ey, ez, er] of [[0.092, 1.165, 0.55, 0.018], [0.098, 1.135, 0.49, 0.015], [0.080, 1.178, 0.61, 0.014]]) {
      dEyes = Math.min(dEyes, Math.hypot(ax - ex, py - ey, pz - ez) - er);
    }

    // Spider Arms & Armored Balanced Bipedal Legs
    const dArm = smin(
      sdCapsule(ax, py, pz, 0.24, 1.16, 0.16, 0.36, 0.88, 0.26, 0.044, 0.028),
      sdCapsule(ax, py, pz, 0.36, 0.88, 0.26, 0.34, 0.62, 0.39, 0.028, 0.020),
      0.018
    );
    let dClaws = 9;
    for (const f of [-0.026, 0, 0.026]) dClaws = Math.min(dClaws, sdCapsule(ax, py, pz, 0.34 + f, 0.62, 0.39, 0.33 + f * 1.3, 0.51, 0.43, 0.011, 0.004));

    const dLegUpper = sdCapsule(ax, py, pz, 0.22, 0.70, -0.04, 0.27, 0.47, 0.14, 0.096, 0.072);
    const dLegArmor = sdArmorPlate(ax, py, pz, 0.26, 0.58, 0.08, 0.08, 0.14, 0.06, 0.35, 0.012, 0.4, 0.3, 0);
    const dLegLower = smin(
      sdCapsule(ax, py, pz, 0.27, 0.47, 0.14, 0.26, 0.21, -0.08, 0.072, 0.054),
      sdCapsule(ax, py, pz, 0.26, 0.21, -0.08, 0.26, 0.032, 0.04, 0.052, 0.046),
      0.024
    );
    for (const ang of [-0.45, 0, 0.45]) dClaws = Math.min(dClaws, sdCapsule(ax, py, pz, 0.26, 0.038, 0.04, 0.26 + Math.sin(ang) * 0.16, 0.010, 0.04 + Math.cos(ang) * 0.18, 0.026, 0.008));

    const dValve = smin(sdCapsule(px, py, pz, 0.31, 0.94, -0.24, 0.44, 0.94, -0.27, 0.044, 0.026), sdTorus(px, py, pz, 0.45, 0.94, -0.27, 0.072, 0.014, 'x'), 0.008);
    const dHose = smin(sdCapsule(px, py, pz, 0.40, 0.91, -0.26, 0.47, 0.76, -0.28, 0.018, 0.016), sdCapsule(px, py, pz, 0.47, 0.76, -0.28, 0.42, 0.56, -0.22, 0.016, 0.015), 0.016);

    const dChitin = smin(smin(smin(dMantle, dRibs, 0.018), dVents, 0.020), smin(smin(dHeadCrest, Math.min(dJawTop, dJawBot), 0.012), smin(dLegArmor, dLegLower, 0.02), 0.015), 0.014);
    const dFlesh = smin(smin(dCore, dArm, 0.024), dLegUpper, 0.030);
    const dGlow = Math.min(dSac, dVentGlow, dThroatGlow, dEyes);
    const dAll = Math.min(smin(smin(dFlesh, dChitin, 0.012), dSac, 0.012), dVentGlow, dThroatGlow, dEyes, dClaws, dValve, dHose);
    return { dAll, dFlesh, dChitin, dGlow, dClaws, dValve, dHose };
  };

  const evalShade = (px, py, pz, nx, ny, nz, ao, curv) => {
    const p = evalParts(px, py, pz);
    if (p.dGlow <= p.dAll + 0.003) {
      const v = voronoi3(px * 10, py * 10, pz * 10), cell = clamp01(1 - v.d1 * 1.3), vein = clamp01(1 - v.edge * 12);
      return { mat: 'glow_acid', c: [lerp(0.26, 0.88, cell) * (1 - vein * 0.6), lerp(0.74, 1.0, cell) * (1 - vein * 0.35), lerp(0.05, 0.42, cell) * (1 - vein * 0.6)] };
    }
    if (p.dValve <= p.dAll + 0.003) { const rs = fbm3(px * 25, py * 25, pz * 25, 3); return { mat: 'rusted_iron', c: [lerp(0.26, 0.54, rs), lerp(0.25, 0.23, rs), lerp(0.26, 0.12, rs)] }; }
    if (p.dHose <= p.dAll + 0.003) return { mat: 'chitin', c: [0.13, 0.15, 0.14] };
    if (p.dClaws <= p.dAll + 0.003) return { mat: 'bone_claw', c: [0.58, 0.53, 0.43] };
    if (p.dChitin <= p.dFlesh + 0.004) {
      const v = voronoi3(px * 12, py * 12, pz * 12), cr = clamp01(1 - v.edge * 14), ew = clamp01(curv * 1.4) * 0.20;
      return { mat: 'chitin', c: [0.09 + ew - cr * 0.06, 0.15 + ew - cr * 0.07, 0.11 + ew - cr * 0.06] };
    }
    const fb = 0.5 + 0.5 * Math.sin(py * 65 + fbm3(px * 12, py * 12, pz * 12, 2) * 5);
    return { mat: 'flesh_wet', c: [0.28 + 0.10 * fb, 0.36 + 0.12 * fb, 0.30 + 0.09 * fb] };
  };

  return extractSurfaceNets((x, y, z) => evalParts(x, y, z).dAll, evalShade, { min: [-0.54, -0.02, -0.62], max: [0.58, 1.66, 0.90] }, 86, 124, 114, 2);
}

// =========================================================================
// 4. BRUTE S-03 "Excavator" — Iteration 2 (75% Angular Basalt Armor + Dark Sinew + Fierce Skull + Molten Cores!)
// =========================================================================
function sculptBrute() {
  const evalParts = (px, py, pz) => {
    const ax = Math.abs(px);

    // Broad V-Tapered Muscular Core (Dark Striated Sinew beneath Heavy Armor!)
    const dHips  = sdEllipsoid(px, py, pz, 0, 1.06, -0.04, 0.34, 0.22, 0.27);
    const dWaist = sdCapsule(px, py, pz, 0, 1.08, -0.03, 0, 1.68, 0.02, 0.28, 0.44);
    const dChest = sdEllipsoid(px, py, pz, 0, 1.90, 0.04, 0.58, 0.36, 0.36);
    const dTrap  = sdEllipsoid(px, py, pz, 0, 2.24, -0.04, 0.46, 0.22, 0.30);
    let dFlesh = smin(smin(smin(dHips, dWaist, 0.09), dChest, 0.10), dTrap, 0.09);

    // Carve deep chest cavity for the 3 blazing molten cores!
    const dCav = smin(sdEllipsoid(px, py, pz, 0, 1.70, 0.34, 0.15, 0.16, 0.13), sdEllipsoid(ax, py, pz, 0.23, 1.89, 0.33, 0.14, 0.12, 0.12), 0.04);
    dFlesh = ssub(dCav, dFlesh, 0.022);

    // 3 Scorching Cracked Molten-Amber Weak-Point Cores!
    let dCores = Math.min(sdEllipsoid(px, py, pz, 0, 1.70, 0.34, 0.135, 0.145, 0.105), sdEllipsoid(ax, py, pz, 0.23, 1.89, 0.33, 0.128, 0.112, 0.095));
    dCores += (voronoi3(px * 11, py * 11, pz * 11).d1 - 0.35) * 0.018;

    // --- 75% ANGULAR FACETED OBSIDIAN-BASALT ARMOR PLATES (ZERO Square Lego Blocks!) ---
    // Towering Dorsal Carapace & Dramatic Fanned Blade Crown (~2.92m!)
    let dCarapace = smin(
      sdArmorPlate(px, py, pz, 0, 2.26, -0.14, 0.56, 0.26, 0.24, 0.30, 0.025, -0.50, 0, 0),
      sdArmorPlate(px, py, pz, 0, 1.88, -0.28, 0.46, 0.30, 0.18, 0.35, 0.022, -0.20, 0, 0),
      0.06
    );
    for (const [p0, p1, p2, r0, r1] of [
      [[0, 2.34, -0.06], [0, 2.66, -0.14], [0, 2.94, -0.28], 0.115, 0.070],
      [[0, 2.20, -0.22], [0, 2.52, -0.34], [0, 2.78, -0.50], 0.100, 0.060],
      [[0.22, 2.30, -0.10], [0.34, 2.60, -0.18], [0.46, 2.82, -0.30], 0.088, 0.052],
      [[-0.22, 2.30, -0.10], [-0.34, 2.60, -0.18], [-0.46, 2.82, -0.30], 0.088, 0.052],
      [[0.40, 2.22, -0.12], [0.54, 2.46, -0.20], [0.66, 2.62, -0.32], 0.072, 0.042],
      [[-0.40, 2.22, -0.12], [-0.54, 2.46, -0.20], [-0.66, 2.62, -0.32], 0.072, 0.042],
    ]) {
      dCarapace = smin(dCarapace, sdCurvedBlade(px, py, pz, p0, p1, p2, r0, r1, 0.012, 0.45), 0.028);
    }

    // Swept Tapered Angular Shoulder Pauldrons (NOT cubes!)
    const dPauldron = sdArmorPlate(ax, py, pz, 0.56, 2.12, 0.02, 0.26, 0.22, 0.20, 0.45, 0.024, 0.18, 0.35, -0.55);

    // Armored Chest, Ribcage, Abs & Pelvis Plates covering torso (NO pink onesie!)
    let dTorsoArmor = smin(
      sdArmorPlate(px, py, pz, 0, 1.38, 0.18, 0.26, 0.18, 0.12, 0.35, 0.020, 0.08, 0, 0), // armored abs plate
      sdArmorPlate(px, py, pz, 0, 1.08, 0.16, 0.30, 0.16, 0.14, 0.40, 0.022, 0.18, 0, 0), // armored pelvic codpiece/belt
      0.03
    );
    // Heavy angular armored rib-claws wrapping tightly around the 3 glowing cores!
    for (let i = 0; i < 4; i++) {
      const y = 1.48 + i * 0.135;
      dTorsoArmor = smin(dTorsoArmor, smin(
        sdCapsule(ax, py, pz, 0.48, y + 0.06, 0.10, 0.30, y + 0.02, 0.36, 0.054, 0.042),
        sdCapsule(ax, py, pz, 0.30, y + 0.02, 0.36, 0.13, y - 0.02, 0.40, 0.042, 0.026),
        0.022
      ), 0.02);
    }

    // TERRIFYING HORNED ARMORED SKULL-VISOR HEAD (Crisp, menacing, well-proportioned!)
    let dHead = smin(
      sdArmorPlate(px, py, pz, 0, 2.24, 0.24, 0.19, 0.17, 0.22, 0.42, 0.020, 0.22, 0, 0),
      sdEllipsoid(px, py, pz, 0, 2.15, 0.22, 0.17, 0.18, 0.20),
      0.035
    );
    // Carve dark menacing mouth slit only in lower front (preserve fierce overhanging armored brow!)
    dHead = ssub(sdEllipsoid(px, py, pz, 0, 2.02, 0.42, 0.115, 0.085, 0.11), dHead, 0.015);
    // Lower armored chin/jawbone framing teeth
    dHead = smin(dHead, sdCapsule(ax, py, pz, 0.11, 2.04, 0.32, 0.03, 1.92, 0.42, 0.034, 0.026), 0.015);

    let dEyes = 9;
    for (const [ex, ey, ez, er] of [[0.064, 2.18, 0.435, 0.020], [0.102, 2.15, 0.415, 0.016], [0.038, 2.14, 0.440, 0.015], [0.084, 2.11, 0.422, 0.014]]) {
      dEyes = Math.min(dEyes, Math.hypot(ax - ex, py - ey, pz - ez) - er);
    }

    // Cheek Mandibles + Dense Fangs
    let dClaws = sdCurvedBlade(ax, py, pz, [0.14, 2.06, 0.34], [0.19, 1.97, 0.44], [0.11, 1.92, 0.49], 0.036, 0.024, 0.008, 0.65);
    for (let t = 0; t < 4; t++) {
      const tx = 0.020 + t * 0.024;
      dClaws = Math.min(dClaws,
        sdCapsule(ax, py, pz, tx, 2.07, 0.42, tx, 1.99, 0.44, 0.011, 0.004),
        sdCapsule(ax, py, pz, tx, 1.93, 0.41, tx, 2.00, 0.43, 0.010, 0.004)
      );
    }

    // Colossal Asymmetrical Right Excavator Arm (-X) with Tapered Jagged Gauntlet (NO Square Block!)
    const dRightArmFlesh = smin(
      sdCapsule(px, py, pz, -0.54, 2.00, 0.04, -0.82, 1.56, 0.07, 0.19, 0.16),
      sdCapsule(px, py, pz, -0.82, 1.56, 0.07, -0.92, 0.96, 0.20, 0.16, 0.18),
      0.06
    );
    const dRightGauntlet = smin(
      sdArmorPlate(px, py, pz, -0.92, 1.24, 0.20, 0.18, 0.34, 0.18, 0.38, 0.024, 0.16, -0.25, 0.15),
      sdCurvedBlade(px, py, pz, [-0.94, 1.48, 0.14], [-1.06, 1.64, 0.08], [-1.18, 1.82, -0.02], 0.068, 0.042, 0.010, 0.45),
      0.025
    );
    // Massive curved crushing bone-talon claws (thick curved hooks, NOT vertical sticks!)
    for (const cz of [-0.095, 0, 0.095]) {
      dClaws = Math.min(dClaws, smin(
        sdCapsule(px, py, pz, -0.94, 0.80, 0.24 + cz, -1.02, 0.56, 0.36 + cz * 1.15, 0.056, 0.040),
        sdCapsule(px, py, pz, -1.02, 0.56, 0.36 + cz * 1.15, -0.78, 0.36, 0.30 + cz * 1.1, 0.040, 0.012),
        0.018
      ));
    }

    const dLeftArmFlesh = smin(
      sdCapsule(px, py, pz, 0.54, 2.00, 0.04, 0.80, 1.56, 0.08, 0.155, 0.128),
      sdCapsule(px, py, pz, 0.80, 1.56, 0.08, 0.92, 1.00, 0.24, 0.125, 0.115),
      0.05
    );
    const dLeftGauntlet = sdArmorPlate(px, py, pz, 0.90, 1.28, 0.20, 0.13, 0.28, 0.14, 0.40, 0.020, 0.20, 0.25, -0.15);
    for (const cz of [-0.06, 0.055]) {
      dClaws = Math.min(dClaws, smin(
        sdCapsule(px, py, pz, 0.93, 0.95, 0.26 + cz, 0.97, 0.72, 0.36 + cz, 0.034, 0.024),
        sdCapsule(px, py, pz, 0.97, 0.72, 0.36 + cz, 0.82, 0.52, 0.34 + cz, 0.024, 0.009),
        0.013
      ));
    }

    const dSubArm = smin(
      sdCapsule(ax, py, pz, 0.32, 1.52, 0.08, 0.52, 1.36, 0.20, 0.056, 0.038),
      sdCapsule(ax, py, pz, 0.52, 1.36, 0.20, 0.49, 1.12, 0.32, 0.038, 0.026),
      0.022
    );
    for (const f of [-0.022, 0.022]) dClaws = Math.min(dClaws, sdCapsule(ax, py, pz, 0.48 + f, 1.12, 0.30, 0.46 + f, 1.00, 0.34, 0.013, 0.005));

    // Heavy Armored Digitigrade Legs (Armored Thighs + Shins!)
    const dLegThigh = sdCapsule(ax, py, pz, 0.24, 1.04, -0.02, 0.36, 0.66, 0.14, 0.180, 0.145);
    const dThighArmor = sdArmorPlate(ax, py, pz, 0.33, 0.88, 0.11, 0.15, 0.22, 0.12, 0.35, 0.022, 0.25, 0.35, 0);
    const dLegLower = smin(
      sdCapsule(ax, py, pz, 0.36, 0.66, 0.14, 0.36, 0.32, -0.08, 0.135, 0.110),
      sdCapsule(ax, py, pz, 0.36, 0.32, -0.08, 0.36, 0.055, 0.08, 0.110, 0.105),
      0.04
    );
    for (const ang of [-0.42, 0, 0.42]) dClaws = Math.min(dClaws, sdCapsule(ax, py, pz, 0.36, 0.07, 0.08, 0.36 + Math.sin(ang) * 0.20, 0.015, 0.08 + Math.cos(ang) * 0.24, 0.048, 0.016));

    // Rusted Containment Bolts + Wrist Shackle + Heavy Dragging Chains
    let dMetal = smin(
      sdCapsule(ax, py, pz, 0.56, 2.24, -0.02, 0.72, 2.42, -0.06, 0.034, 0.034),
      sdRoundBox(ax, py, pz, 0.73, 2.43, -0.06, 0.052, 0.026, 0.052, 0.008, 0, 0, -0.72),
      0.008
    );
    dMetal = Math.min(dMetal, sdTorus(px, py, pz, -0.92, 0.98, 0.20, 0.205, 0.042, 'y'));
    const chain = [[-1.11, 0.90, 0.18], [-1.12, 0.72, 0.16], [-1.11, 0.54, 0.14], [-1.10, 0.36, 0.11], [-1.11, 0.20, 0.08], [-1.15, 0.07, 0.03], [-1.30, 0.045, -0.07], [-1.48, 0.045, -0.12]];
    for (let i = 0; i < chain.length; i++) {
      const [cx, cy, cz] = chain[i];
      dMetal = Math.min(dMetal, sdTorus(px, py, pz, cx, cy, cz, 0.058, 0.020, i >= 6 ? 'y' : (i % 2 === 0 ? 'x' : 'z')));
    }

    dFlesh = smin(smin(smin(smin(dFlesh, dRightArmFlesh, 0.07), dLeftArmFlesh, 0.06), dSubArm, 0.03), dLegThigh, 0.07);
    const dChitin = smin(
      smin(smin(dCarapace, dPauldron, 0.035), smin(dTorsoArmor, dHead, 0.025), 0.035),
      Math.min(dRightGauntlet, dLeftGauntlet, smin(dThighArmor, dLegLower, 0.03)),
      0.025
    );
    const dGlow = Math.min(dCores, dEyes);
    const dAll = Math.min(smin(dFlesh, dChitin, 0.018), dGlow, dClaws, dMetal);
    return { dAll, dFlesh, dChitin, dGlow, dClaws, dMetal };
  };

  const evalShade = (px, py, pz, nx, ny, nz, ao, curv) => {
    const p = evalParts(px, py, pz);
    if (p.dGlow <= p.dAll + 0.004) {
      const v = voronoi3(px * 12, py * 12, pz * 12), heat = clamp01(1 - v.d1 * 1.15), crust = clamp01(1 - v.edge * 13);
      return { mat: 'glow_amber', c: [lerp(0.95, 1.0, heat) * (1 - crust * 0.45), lerp(0.36, 0.96, heat) * (1 - crust * 0.65), lerp(0.04, 0.68, heat * heat) * (1 - crust * 0.8)] };
    }
    if (p.dMetal <= p.dAll + 0.004) {
      const rust = fbm3(px * 16, py * 16, pz * 16, 3);
      return { mat: 'rusted_iron', c: [lerp(0.24, 0.54, rust), lerp(0.24, 0.22, rust), lerp(0.26, 0.11, rust)] };
    }
    if (p.dClaws <= p.dAll + 0.004) { const rg = 0.88 + 0.14 * Math.sin(py * 60 + pz * 60); return { mat: 'bone_claw', c: [0.58 * rg, 0.52 * rg, 0.42 * rg] }; }
    if (p.dChitin <= p.dFlesh + 0.005) {
      const v = voronoi3(px * 7, py * 7, pz * 7), crack = clamp01(1 - v.edge * 14), wear = clamp01(curv * 1.6) * 0.25;
      const b = 0.09 + wear - crack * 0.06;
      return { mat: 'chitin', c: [b, b * 1.04, b * 1.12] };
    }
    // Deep Dark Desaturated Bruised Crimson-Charcoal Sinew (NO bright pink!)
    const fb = 0.5 + 0.5 * Math.sin((px * 52 + py * 28) + fbm3(px * 10, py * 10, pz * 10, 3) * 6);
    const vn = clamp01(1 - voronoi3(px * 8, py * 8, pz * 8).edge * 18);
    return { mat: 'flesh_wet', c: [0.27 + 0.13 * fb - 0.10 * vn, 0.13 + 0.06 * fb - 0.05 * vn, 0.16 + 0.07 * fb - 0.04 * vn] };
  };

  return extractSurfaceNets((x, y, z) => evalParts(x, y, z).dAll, evalShade, { min: [-1.62, -0.02, -0.76], max: [1.14, 3.04, 0.64] }, 118, 132, 72, 2);
}

// =========================================================================
// Run Iteration 2 Sculpting + Export GLBs + Render Multi-Angle Previews!
// =========================================================================
const tasks = [
  {
    name: 'Dr_Ellie', file: 'dr_ellie.glb', fn: sculptDrEllie, preview: 'preview_dr_ellie_v3.png',
    views: [
      { yaw: 0.0, pitch: -0.04, dist: 2.35, target: [0, 0.88, 0] },
      { yaw: 0.55, pitch: -0.08, dist: 2.35, target: [0, 0.88, 0] },
      { yaw: 0.14, pitch: -0.02, dist: 0.44, target: [0, 1.53, 0.03] },
    ],
  },
  {
    name: 'Runner_S01', file: 'runner_s01.glb', fn: sculptRunner, preview: 'preview_runner_v3.png',
    views: [
      { yaw: 0.55, pitch: -0.18, dist: 1.95, target: [0, 0.44, 0.14] },
      { yaw: 1.48, pitch: -0.06, dist: 2.05, target: [0, 0.44, 0.12] },
      { yaw: 0.18, pitch: -0.10, dist: 0.88, target: [0, 0.56, 0.58] },
    ],
  },
  {
    name: 'Spitter_S02', file: 'spitter_s02.glb', fn: sculptSpitter, preview: 'preview_spitter_v3.png',
    views: [
      { yaw: 0.60, pitch: -0.14, dist: 2.65, target: [0, 0.86, 0.08] },
      { yaw: 1.52, pitch: -0.06, dist: 2.75, target: [0, 0.86, 0.08] },
      { yaw: -0.75, pitch: -0.12, dist: 2.55, target: [0, 0.88, 0.0] },
    ],
  },
  {
    name: 'Brute_S03', file: 'brute_s03.glb', fn: sculptBrute, preview: 'preview_brute_v3.png',
    views: [
      { yaw: 0.22, pitch: -0.08, dist: 4.25, target: [-0.15, 1.45, 0] },
      { yaw: 1.35, pitch: -0.06, dist: 4.30, target: [0, 1.45, 0] },
      { yaw: 0.12, pitch: -0.05, dist: 1.75, target: [0, 2.00, 0.25] },
    ],
  },
];

const report = [];
for (const t of tasks) {
  const t0 = Date.now();
  const sculpt = t.fn();
  const glb = exportSculptGLB(t.name, sculpt);
  fs.writeFileSync(path.join(OUT_DIR, t.file), glb);
  renderSculptPreviewPNG(sculpt, path.join(PREVIEW_DIR, t.preview), t.views, 960, 420);
  report.push({ file: t.file, ms: Date.now() - t0, kb: +(glb.length / 1024).toFixed(1), ...sculpt.stats });
}
console.log(JSON.stringify(report, null, 2));
