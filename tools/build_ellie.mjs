// ============================================================================
// Dr. Ellie (Protagonist, ~1.64m) & VR First-Person Left Arm — v4 Stylized PS2
// Stylized Hand-Painted PS2 Face (matching yellow-hoodie reference aesthetic!),
// sleek cohesive pointed bangs, tailored draped lab coat, and crystal-clear
// anatomical & garment joints (shoulders, elbows, rolled cuffs, wrists,
// articulated knuckles, pelvis, knee-cap pads, calves, ankles, combat boots).
// ============================================================================

import fs from 'fs';
import path from 'path';
import {
  PS2Model, TexCanvas, loadBGRA, clamp, lerp, smoothstep, fbm2, noise2,
  vAdd, vSub, vScale, vDot, vCross, vNorm, vLerp, rotVec, renderTexturedTurnaroundPNG,
} from './ps2_engine.mjs';

const OUT_MODELS = 'd:/slek/game-demo-slek/assets/models';
const OUT_PREV = 'C:/Users/ch02e/.gemini/antigravity/brain/30edc53f-3562-493b-b180-2334d02507cf/scratch/ps2_previews';
fs.mkdirSync(OUT_MODELS, { recursive: true });
fs.mkdirSync(OUT_PREV, { recursive: true });

// ---- Stylized Painterly PS2 Face (Edge-Preserving Bilateral Oil/PS2 Paint Filter on Artist Face!) ----
// Transforms the raw artist face into the EXACT smooth, matte, painterly stylized PS2 look
// of the yellow-hoodie girl reference: zero photo pores/wrinkles, soft planar brushwork,
// crisp winged dark lashes, stylized warm freckles, soft rose lips, subtle tired gaze!
function paintStylizedPS2Face() {
  const src = loadBGRA('ellie_face.bgra');
  const S = 512;
  const base = new TexCanvas(S, S, [206, 166, 142]);
  base.blitResized(src, 0, 0, src.w, src.h, 0, 0, S, S, { gain: 1.01, sat: 1.04 });

  // 2-pass edge-preserving bilateral painterly filter (smooths photographic skin texture & pores
  // into silky PS2 hand-painted color planes while keeping eyes, lashes, brows & lips razor-crisp!)
  let cur = new Uint8Array(base.data);
  const nxt = new Uint8Array(cur.length);
  const rad = 4, sigmaS = 2.6, sigmaR = 24.0;
  const inv2S = 1 / (2 * sigmaS * sigmaS), inv2R = 1 / (2 * sigmaR * sigmaR);
  for (let pass = 0; pass < 2; pass++) {
    for (let y = 0; y < S; y++) {
      for (let x = 0; x < S; x++) {
        const ci = (y * S + x) * 4;
        const r0 = cur[ci], g0 = cur[ci + 1], b0 = cur[ci + 2];
        // Keep eyes & brows extra crisp (smaller smoothing in eye strip)
        const inEyeBand = (y > 175 && y < 245 && x > 110 && x < 402);
        const rLocal = inEyeBand ? 2 : rad;
        const invR = inEyeBand ? (1 / (2 * 13 * 13)) : inv2R;
        let sr = 0, sg = 0, sb = 0, sw = 0;
        for (let oy = -rLocal; oy <= rLocal; oy++) {
          const py = clamp(y + oy, 0, S - 1);
          for (let ox = -rLocal; ox <= rLocal; ox++) {
            const px = clamp(x + ox, 0, S - 1);
            const ni = (py * S + px) * 4;
            const dr = cur[ni] - r0, dg = cur[ni + 1] - g0, db = cur[ni + 2] - b0;
            const w = Math.exp(-(ox * ox + oy * oy) * inv2S - (dr * dr + dg * dg + db * db) * invR);
            sr += cur[ni] * w; sg += cur[ni + 1] * w; sb += cur[ni + 2] * w; sw += w;
          }
        }
        nxt[ci] = Math.round(sr / sw);
        nxt[ci + 1] = Math.round(sg / sw);
        nxt[ci + 2] = Math.round(sb / sw);
        nxt[ci + 3] = 255;
      }
    }
    cur.set(nxt);
  }
  base.data.set(cur);

  // Subtle painterly PS2 stylization polish (soft warm blush, subtle forehead bang shadow, stylized contrast)
  base.applyRegionFX(0, 0, S, S, (u, v, r, g, b) => {
    // Gentle painterly soft-light flattening so skin looks hand-painted matte like yellow-hoodie girl!
    const bangSh = smoothstep(0.28, 0.14, v) * 0.22;
    const jawAO = smoothstep(0.62, 0.94, v) * smoothstep(0.18, 0.42, Math.abs(u - 0.5)) * 0.16;
    const sh = (1 - bangSh) * (1 - jawAO);
    // Warm subtle stylized cheek tint
    const cheek = Math.exp(-Math.pow((Math.abs(u - 0.5) - 0.20) / 0.10, 2) - Math.pow((v - 0.54) / 0.08, 2)) * 0.14;
    let nr = lerp(r * sh, 204, cheek);
    let ng = lerp(g * sh, 134, cheek);
    let nb = lerp(b * sh, 116, cheek);
    return [nr, ng, nb];
  });

  // Subtle stylized winged dark eyeliner accent & scattered painterly freckles (matching yellow-hoodie charm!)
  for (const s of [-1, 1]) {
    const cx = 256 + s * 78, cy = 216;
    // Soft darkened winged outer lash accent
    base.paintLine(cx + s * 16, cy - 11, cx + s * 36, cy - 10, 4.2, [28, 20, 18], 0.52);
    // Subtle tired lower-eye shadow
    base.paintRadial(cx, cy + 19, 32, 11, [122, 86, 80], 0.22, 1.8);
  }
  let seed = 4242;
  const rand = () => { seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0; return seed / 4294967296; };
  for (let i = 0; i < 42; i++) {
    const side = i < 12 ? 0 : (i % 2 === 0 ? 1 : -1);
    const fx = side === 0 ? lerp(234, 278, rand()) : 256 + side * lerp(38, 116, rand());
    const fy = lerp(246, 294, rand());
    const fr = lerp(1.4, 2.8, rand());
    base.paintRadial(fx, fy, fr, fr, [138, 86, 66], lerp(0.14, 0.30, rand()), 1.6);
  }
  return base;
}

// ---- Build Dr. Ellie's 3 High-Res Stylized PS2 Materials ----
export function createEllieMaterials() {
  const hudSrc = loadBGRA('ellie_hud_atlas.bgra');
  const conceptSrc = loadBGRA('dr_ellie_concept.bgra');

  // --- MATERIAL 0: Stylized Hand-Painted PS2 Face & Skin (512x512, matching yellow-hoodie girl!) ---
  const faceCanvas = paintStylizedPS2Face();
  const faceMat = {
    name: 'DrEllie_Face_PS2Stylized',
    albedo: faceCanvas,
    normal: faceCanvas.deriveNormalMap(0.30), // Super clean smooth stylized shading!
    orm: faceCanvas.deriveORM((u, v) => {
      const inEye = (Math.hypot((u - 0.35) / 0.08, (v - 0.42) / 0.04) < 1) || (Math.hypot((u - 0.65) / 0.08, (v - 0.42) / 0.04) < 1);
      const inLip = Math.hypot((u - 0.5) / 0.11, (v - 0.71) / 0.04) < 1;
      return [0.96, inEye ? 0.18 : inLip ? 0.46 : 0.78, 0.0];
    }),
  };

  // --- MATERIAL 1: Hair / Titanium Cuff / Glowing OLED HUD / Bloodstained Gauze (512x512) ---
  const hudCanvas = new TexCanvas(512, 512, [40, 40, 42]);
  hudCanvas.blitResized(hudSrc, 0, 0, hudSrc.w, hudSrc.h, 0, 0, 512, 512, { gain: 1.04, sat: 1.04 });
  // Deep matte stylized dark-espresso hair in BR [256..512, 256..512] (ZERO metallic glare on bangs!)
  hudCanvas.applyRegionFX(256, 256, 256, 256, (u, v, r, g, b) => {
    const strand = Math.sin(u * Math.PI * 22 + fbm2(u * 4, v * 4, 2) * 1.4) * 0.5 + 0.5;
    const baseR = lerp(26, 46, strand) * 0.65 + r * 0.25;
    const baseG = lerp(19, 34, strand) * 0.65 + g * 0.25;
    const baseB = lerp(18, 30, strand) * 0.65 + b * 0.25;
    return [baseR, baseG, baseB];
  });
  const hudMat = {
    name: 'DrEllie_Tech_Hair_Gauze',
    albedo: hudCanvas,
    normal: hudCanvas.deriveNormalMap(1.0),
    orm: hudCanvas.deriveORM((u, v) => {
      if (u < 0.5 && v < 0.5) return [0.90, 0.32, 0.82];
      if (u >= 0.5 && v < 0.5) return [1.00, 0.16, 0.10];
      if (u < 0.5 && v >= 0.5) return [0.88, 0.88, 0.00];
      return [0.92, 0.88, 0.00]; // Matte stylized PS2 dark hair (like yellow-hoodie girl!)
    }),
    emissive: hudCanvas.deriveEmissive((u, v, r, g, b) => {
      if (v < 0.495) {
        const cyan = Math.max(0, (g * 0.65 + b * 0.65) - r * 1.15);
        if (cyan > 26) {
          const k = clamp((cyan - 26) / 105, 0, 1);
          return [r * k * 0.75, clamp(g * k * 1.35, 0, 255), clamp(b * k * 1.48, 0, 255)];
        }
      }
      return [0, 0, 0];
    }),
    emissiveFactor: [1.3, 1.5, 1.6],
  };

  // --- MATERIAL 2: Stylized PS2 Outfit Atlas (1024x1024) ---
  // Clean hand-painted cloth folds & joint creases (like the yellow hoodie's crisp baked shadows!)
  const outfit = new TexCanvas(1024, 1024, [150, 146, 138]);

  // 1) Lab Coat [0..512, 0..512] — Stylized warm bone-white cloth with painted drape creases, seam stitching & Mars/blood hem!
  outfit.applyRegionFX(0, 0, 512, 512, (u, v) => {
    const warp = fbm2(u * 5, v * 4, 3);
    // Crisp stylized PS2 painted cloth folds (soft dark crease valleys + warm lit ridges!)
    const fold = Math.sin((u * 9 + warp * 0.75) * Math.PI) * 0.5 + 0.5;
    const crease = lerp(0.84, 1.07, smoothstep(0.18, 0.82, fold)) * lerp(0.95, 1.04, fbm2(u * 16, v * 16, 3));
    let cr = 212 * crease, cg = 207 * crease, cb = 196 * crease;
    // Soft waist/collar occlusion shading
    const waistAO = Math.exp(-Math.pow((v - 0.36) / 0.07, 2)) * 0.12;
    cr *= (1 - waistAO); cg *= (1 - waistAO); cb *= (1 - waistAO);
    // Mars iron-oxide red-ochre dust & dried crimson blood climbing up the tattered lower hem (v > 0.64)
    const dn = fbm2(u * 10 + 2.3, v * 9 + 1.1, 4);
    const dust = smoothstep(0.60, 0.98, v + (dn - 0.5) * 0.22) * 0.64;
    cr = lerp(cr, 142, dust); cg = lerp(cg, 86, dust); cb = lerp(cb, 58, dust);
    const bn = fbm2(u * 14 + 8.7, v * 12 + 4.2, 4);
    const blood = smoothstep(0.66, 0.84, bn) * smoothstep(0.48, 0.92, v) * 0.82;
    cr = lerp(cr, 96, blood); cg = lerp(cg, 24, blood); cb = lerp(cb, 22, blood);
    return [cr, cg, cb];
  });
  // Crisp coat front-edge stitching & hem seam
  outfit.paintLine(14, 0, 14, 512, 3, [126, 120, 112], 0.55);
  outfit.paintLine(498, 0, 498, 512, 3, [126, 120, 112], 0.55);

  // 2) Mars Thermal Under-Suit [512..768, 0..512] (strictly v=[0..0.5] of full atlas!)
  outfit.applyRegionFX(512, 0, 256, 512, (u, v) => {
    const n = fbm2(u * 10, v * 14, 3);
    const panelLine = (Math.abs(u - 0.5) < 0.018 || Math.abs(u - 0.20) < 0.014 || Math.abs(u - 0.80) < 0.014) ? 0.72 : 1.0;
    if (v < 0.34) {
      // Light warm-stone thermal chest armor vest with stitched seam borders
      const k = lerp(0.90, 1.06, n) * panelLine * (Math.abs(v - 0.33) < 0.015 ? 0.55 : 1.0);
      return [188 * k, 184 * k, 174 * k];
    } else {
      // Tactical charcoal-slate Mars suit + articulated horizontal joint ribbing
      const rib = 0.92 + 0.08 * Math.sin(v * Math.PI * 24);
      const k = lerp(0.86, 1.08, n) * rib * panelLine;
      let cr = 46 * k, cg = 55 * k, cb = 64 * k;
      // Dust on lower shins
      const dust = smoothstep(0.84, 1.0, v) * 0.42;
      cr = lerp(cr, 122, dust); cg = lerp(cg, 78, dust); cb = lerp(cb, 56, dust);
      return [cr, cg, cb];
    }
  });

  // 3) Collapsible EVA Metallic Collar & Armored Knee-Pad Trim [768..1024, 0..256]
  outfit.blitResized(hudSrc, 16, 16, 460, 460, 768, 0, 256, 256, { gain: 0.96, sat: 0.16 });
  outfit.applyRegionFX(768, 0, 256, 256, (u, v, r, g, b) => {
    const groove = (Math.abs(v - 0.22) < 0.025 || Math.abs(v - 0.78) < 0.025) ? 0.52 : 1.0;
    return [lerp(r, 98, 0.35) * groove, lerp(g, 104, 0.35) * groove, lerp(b, 110, 0.35) * groove];
  });

  // 4) Chest ID Badge w/ Stylized Portrait + Yellow Star Sticker [768..1024, 256..512]
  outfit.fillRect(768, 256, 256, 256, 224, 222, 214);
  outfit.fillRect(768, 256, 256, 36, 44, 62, 78);
  outfit.blitResized(faceCanvas, 64, 48, 384, 416, 788, 310, 88, 108, { sat: 0.65 });
  outfit.fillRect(892, 326, 108, 12, 65, 70, 76);
  outfit.fillRect(892, 352, 92, 9, 98, 102, 108);
  outfit.fillRect(892, 374, 102, 9, 98, 102, 108);
  outfit.fillRect(788, 444, 212, 38, 42, 46, 50);
  for (let bx = 796; bx < 992; bx += 7) {
    if (((bx * 13) % 3) !== 0) outfit.fillRect(bx, 448, 3, 30, 218, 218, 214);
  }
  const scx = 974, scy = 300;
  for (let y = scy - 34; y <= scy + 34; y++) {
    for (let x = scx - 34; x <= scx + 34; x++) {
      const ang = Math.atan2(y - scy, x - scx) + Math.PI / 2;
      const rad = Math.hypot(x - scx, y - scy);
      const starR = 15 + 15 * Math.pow(0.5 + 0.5 * Math.cos(ang * 5), 1.6);
      if (rad < starR) outfit.blendPixel(x, y, 248, 212, 54, 1.0);
    }
  }

  // 5) Leather Belt, Holster (v=0.50..0.67) & STYLISH TACTICAL SNEAKERS (v=0.67..1.00)!
  // Sneaker layout inside [0..512, 690..1024]:
  //   vLocal 0.00..0.66: Dark charcoal-slate canvas/suede sneaker upper w/ crisp white tongue & criss-cross laces + stitched side panel!
  //   vLocal 0.66..0.88: Classic off-white rubber foxing midsole & toe bumper (lightly dusted with Mars ochre!)
  //   vLocal 0.88..1.00: Dark vulcanized rubber grip outsole
  outfit.applyRegionFX(0, 512, 512, 512, (u, v) => {
    const grain = fbm2(u * 20, v * 20, 4);
    if (v < 0.34) {
      const k = lerp(0.80, 1.12, grain);
      const stitch = (Math.abs(v - 0.06) < 0.012 || Math.abs(v - 0.28) < 0.012) && ((Math.floor(u * 40) % 2) === 0) ? 1.32 : 1.0;
      return [68 * k * stitch, 56 * k * stitch, 48 * k * stitch];
    } else {
      const sv = (v - 0.34) / 0.66; // 0 = sneaker ankle collar, 1 = rubber bottom sole
      const k = lerp(0.86, 1.08, grain);
      if (sv > 0.88) {
        // Dark vulcanized rubber outsole
        return [42 * k, 40 * k, 44 * k];
      } else if (sv > 0.66) {
        // Crisp off-white sneaker rubber midsole & toe-cap bumper with subtle Mars dust!
        const dust = smoothstep(0.42, 0.85, fbm2(u * 12 + 3, sv * 10, 3)) * 0.26;
        const stripe = Math.abs(sv - 0.69) < 0.014 ? 0.42 : 1.0; // classic dark foxing pinstripe!
        return [lerp(222 * k, 148, dust) * stripe, lerp(218 * k, 96, dust) * stripe, lerp(210 * k, 68, dust) * stripe];
      } else {
        // Sleek dark slate-navy canvas/suede sneaker upper with stitched side piping & white laces!
        let cr = 56 * k, cg = 62 * k, cb = 70 * k;
        // Subtle stitched suede heel/side panel line
        if (Math.abs(u - 0.28) < 0.012 || Math.abs(u - 0.72) < 0.012) { cr *= 1.35; cg *= 1.35; cb *= 1.35; }
        // White tongue & crisp criss-cross sneaker laces down front center (u ~ 0.5)!
        if (Math.abs(u - 0.5) < 0.13 && sv > 0.08 && sv < 0.60) {
          cr = 86 * k; cg = 90 * k; cb = 96 * k; // darker tongue base
          const l1 = Math.abs(Math.sin((sv * 18 + (u - 0.5) * 22) * Math.PI));
          const l2 = Math.abs(Math.sin((sv * 18 - (u - 0.5) * 22) * Math.PI));
          if (l1 > 0.88 || l2 > 0.88) { cr = 228; cg = 224; cb = 216; } // crisp white laces!
        }
        // Subtle Mars dust near lower canvas edge
        const dust = smoothstep(0.45, 0.66, sv) * 0.28;
        return [lerp(cr, 138, dust), lerp(cg, 86, dust), lerp(cb, 62, dust)];
      }
    }
  });

  // 6) Rolled Sleeves, Lapels & Elbow Cloth Folds [512..1024, 512..768]
  outfit.applyRegionFX(512, 512, 512, 256, (u, v) => {
    const warp = fbm2(u * 5 + 1.2, v * 5 + 2.4, 3);
    const fold = Math.sin((v * 5 + u * 2.5 + warp * 1.5) * Math.PI) * 0.5 + 0.5;
    // Elbow crease shadow band around v ~ 0.62
    const elbowCrease = Math.exp(-Math.pow((v - 0.62) / 0.08, 2)) * 0.16;
    const k = lerp(0.85, 1.06, fold) * (1 - elbowCrease);
    let cr = 204 * k, cg = 199 * k, cb = 189 * k;
    const grime = smoothstep(0.76, 1.0, v) * smoothstep(0.45, 0.78, warp) * 0.30;
    return [lerp(cr, 138, grime), lerp(cg, 98, grime), lerp(cb, 78, grime)];
  });

  // 7) Son's Colorful Braided Thread Bracelet [512..768, 768..1024]
  outfit.applyRegionFX(512, 768, 256, 256, (u, v) => {
    const braid = Math.sin((u * 18 + v * 6) * Math.PI);
    const band = Math.floor(((v * 4 + u * 2.5) % 1) * 4);
    const cols = [[214, 66, 60], [234, 182, 52], [48, 154, 146], [206, 114, 66]];
    const c = cols[band % 4];
    const k = lerp(0.72, 1.15, braid * 0.5 + 0.5);
    return [c[0] * k, c[1] * k, c[2] * k];
  });

  // 8) Exposed Forearm Skin (exact match to stylized face skin!) + Matte Black Radio Earpiece
  outfit.applyRegionFX(768, 768, 256, 256, (u, v) => {
    if (u > 0.72) return [34, 38, 44];
    const grain = lerp(0.96, 1.03, fbm2(u * 14, v * 14, 3));
    return [210 * grain, 169 * grain, 145 * grain];
  });

  const outfitMat = {
    name: 'DrEllie_Outfit_Coat_Gear',
    albedo: outfit,
    normal: outfit.deriveNormalMap(1.15),
    orm: outfit.deriveORM((u, v) => {
      if (u >= 0.75 && v < 0.25) return [0.90, 0.34, 0.82];
      if (u >= 0.75 && v < 0.50) return [0.96, 0.38, 0.08];
      if (u < 0.50 && v >= 0.50) return [0.88, 0.62, 0.05];
      return [0.92, 0.86, 0.02];
    }),
  };

  return { faceMat, hudMat, outfitMat };
}

// ---- Sculpted Stylized PS2 Female Head & Sleek Cohesive Hair + Pointed Bangs ----
function addEllieHeadAndHair(model, mFace, mHud, mOutfit) {
  const headCY = 1.498;
  const headCZ = 0.010;
  const rows = 24, cols = 32;
  const grid = [], uvs = [];

  for (let r = 0; r <= rows; r++) {
    const tv = r / rows;
    const phi = tv * Math.PI;
    const row = [], uRow = [];

    for (let c = 0; c <= cols; c++) {
      const tu = c / cols;
      const theta = (tu - 0.5) * Math.PI * 2; // 0 = FRONT (+Z)
      const sinP = Math.sin(phi), cosP = Math.cos(phi);
      const sinT = Math.sin(theta), cosT = Math.cos(theta);

      // Stylized PS2 feminine head proportions (EXACT yellow-hoodie reference charm: crisp oval cheek-to-chin taper!)
      let rx = 0.076;
      let ry = 0.105;
      let rz = 0.089;

      const frontMask = smoothstep(-0.15, 0.45, cosT);
      // Clean stylized jaw taper from cheekbones into soft graceful chin!
      const jawT = smoothstep(0.55, 0.92, tv);
      rx *= lerp(1.0, 0.62, jawT * (0.45 + 0.55 * frontMask));
      const backMask = smoothstep(0.1, -0.5, cosT);
      rz *= 1.0 + 0.10 * backMask * Math.exp(-Math.pow((tv - 0.42) / 0.25, 2));

      let x = sinP * sinT * rx;
      let y = cosP * ry;
      let z = sinP * cosT * rz;

      // Soft feminine chin pad
      if (tv > 0.78 && cosT > 0.15) {
        const chinSoft = smoothstep(0.78, 0.93, tv) * (1 - smoothstep(0.93, 1.0, tv)) * smoothstep(0.15, 0.85, cosT);
        z += 0.006 * chinSoft * Math.exp(-Math.pow(sinT / 0.42, 2));
      }

      // Clean Stylized PS2 Facial Planes (subtle sculpted brow, soft sockets, delicate nose, smooth lips!)
      if (cosT > 0.22) {
        const brow = Math.exp(-Math.pow((tv - 0.375) / 0.045, 2)) * Math.exp(-Math.pow(sinT / 0.56, 2)) * frontMask;
        z += 0.0028 * brow;

        const eyeL = Math.exp(-Math.pow((tv - 0.445) / 0.050, 2) - Math.pow((sinT - 0.26) / 0.15, 2));
        const eyeR = Math.exp(-Math.pow((tv - 0.445) / 0.050, 2) - Math.pow((sinT + 0.26) / 0.15, 2));
        z -= 0.0038 * (eyeL + eyeR);

        const cheekL = Math.exp(-Math.pow((tv - 0.55) / 0.075, 2) - Math.pow((sinT - 0.46) / 0.20, 2));
        const cheekR = Math.exp(-Math.pow((tv - 0.55) / 0.075, 2) - Math.pow((sinT + 0.46) / 0.20, 2));
        z += 0.0040 * (cheekL + cheekR);

        // Delicate sculpted PS2 nose ridge & tip
        const noseSpan = smoothstep(0.41, 0.56, tv) * (1 - smoothstep(0.575, 0.625, tv));
        const noseW = lerp(0.082, 0.118, smoothstep(0.42, 0.57, tv));
        z += 0.0135 * noseSpan * Math.exp(-Math.pow(sinT / noseW, 2));
        z += 0.0042 * Math.exp(-Math.pow((tv - 0.568) / 0.028, 2) - Math.pow(sinT / 0.088, 2));

        // Clean sculpted lips
        const mouthW = Math.exp(-Math.pow(sinT / 0.20, 2));
        const upLip = Math.exp(-Math.pow((tv - 0.660) / 0.020, 2)) * mouthW;
        const loLip = Math.exp(-Math.pow((tv - 0.692) / 0.022, 2)) * mouthW;
        const lipCrease = Math.exp(-Math.pow((tv - 0.676) / 0.010, 2)) * mouthW;
        z += 0.0046 * (upLip + loLip * 0.90) - 0.0020 * lipCrease;
      }

      row.push([x, headCY + y, headCZ + z]);

      // Exact Calibrated UV Mapping onto our Stylized PS2 Face Texture!
      let uFace, vFace;
      if (cosT > -0.05) {
        uFace = clamp(0.5 + (x / 0.076) * 0.365, 0.04, 0.96);
        vFace = clamp(0.488 - (y / 0.105) * 0.485, 0.04, 0.96);
        const sideFade = smoothstep(0.18, -0.05, cosT);
        uFace = lerp(uFace, uFace < 0.5 ? 0.04 : 0.96, sideFade);
      } else {
        uFace = 0.04;
        vFace = 0.16;
      }
      uRow.push([uFace, vFace]);
    }
    grid.push(row);
    uvs.push(uRow);
  }
  model.addGrid(mFace, grid, uvs, { smooth: true, wrapU: true, refCenter: [0, headCY, headCZ] });

  // Delicate ears
  for (const s of [-1, 1]) {
    model.addEllipsoid(mFace, [s * 0.072, headCY - 0.006, headCZ - 0.006], [0.009, 0.022, 0.014], 8, 6, [0.03, 0.14, 0.10, 0.24], {
      rot: [0, s * 0.25, -s * 0.12],
    });
  }

  // Sculpted Anatomical Neck + Sternocleidomastoid Transition into Collar!
  model.addTube(mFace, [
    { p: [0, 1.325, -0.004], rx: 0.054, rz: 0.052 },
    { p: [0, 1.368,  0.002], rx: 0.041, rz: 0.041 },
    { p: [0, 1.408,  0.008], rx: 0.040, rz: 0.042 },
  ], 12, [0.03, 0.88, 0.10, 0.96]);

  // --- SLEEK COHESIVE STYLIZED PS2 HAIR (EXACT yellow-hoodie reference silhouette + Dr. Ellie low bun!) ---
  const hairUV = [0.53, 0.53, 0.97, 0.97];

  // 1) Smooth Continuous Voluminous Hair Crown & Framing Bob Shell (ZERO spiky holes at hairline!)
  const hR = 16, hC = 26;
  const hairGrid = [], hairUVs = [];
  for (let r = 0; r <= hR; r++) {
    const tr = r / hR;
    const row = [], uRow = [];
    for (let c = 0; c <= hC; c++) {
      const tc = c / hC;
      // Full closed 360° crown down to upper forehead (tr < 0.36), then sweeps smoothly down around cheeks & jaw!
      const halfSpan = lerp(Math.PI * 1.0, Math.PI * 0.62, smoothstep(0.32, 0.64, tr));
      const ang = (tc - 0.5) * 2 * halfSpan; // 0 = back (-Z), ±PI = front hairline (+Z)
      const phi = lerp(0.03, Math.PI * 0.78, tr);
      const sinP = Math.sin(phi), cosP = Math.cos(phi);
      // Smooth full silhouette curving inward softly toward jawline like the yellow-hoodie girl!
      const rx = 0.088 * lerp(1.03, 0.88, smoothstep(0.45, 1.0, tr));
      const ry = 0.114;
      const rz = 0.102 * lerp(1.02, 0.92, tr);
      const x = sinP * Math.sin(ang) * rx;
      const y = headCY + 0.011 + cosP * ry - 0.016 * tr * tr;
      const z = headCZ - 0.004 - sinP * Math.cos(ang) * rz;
      row.push([x, y, z]);
      uRow.push([lerp(hairUV[0], hairUV[2], tc), lerp(hairUV[1], hairUV[3], tr)]);
    }
    hairGrid.push(row);
    hairUVs.push(uRow);
  }
  model.addSolidShell(mHud, hairGrid, hairUVs, 0.009, { smooth: true, refCenter: [0, headCY, headCZ] });

  // 2) Messy Low Bun tucked behind nape
  model.addEllipsoid(mHud, [0.004, headCY - 0.038, headCZ - 0.100], [0.046, 0.038, 0.036], 12, 8, hairUV, {
    rot: [0.22, 0.08, 0],
  });

  // 3) 7 Crisp Stylized Pointed Forehead Bangs + Smooth Side Framing Locks (EXACT yellow-hoodie style!)
  const addHairLock = (pts, widths, thick = 0.0032) => {
    const segs = pts.length;
    const g = [], uv = [];
    for (let i = 0; i < segs; i++) {
      const t = i / (segs - 1);
      const p = pts[i];
      const w = widths[i];
      const out = vNorm([p[0], (p[1] - headCY) * 0.35, p[2] - headCZ]);
      const dir = i < segs - 1 ? vNorm(vSub(pts[i + 1], p)) : vNorm(vSub(p, pts[i - 1]));
      const side = vNorm(vCross(dir, out));
      const ridge = thick * (1 - t * 0.72);
      g.push([
        vSub(p, vScale(side, w)),
        vAdd(p, vScale(out, ridge * 0.40)),
        vAdd(p, vScale(side, w)),
      ]);
      const vv = lerp(hairUV[1], hairUV[3], t);
      uv.push([
        [hairUV[0] + 0.08, vv],
        [(hairUV[0] + hairUV[2]) * 0.5, vv],
        [hairUV[2] - 0.08, vv],
      ]);
    }
    model.addSolidShell(mHud, g, uv, (tr) => thick * (1 - tr * 0.72), { smooth: true, refCenter: [0, headCY, headCZ] });
  };

  // Clean overlapping pointed bangs sweeping seamlessly out of the smooth crown across the forehead!
  const bangSpecs = [
    // Far-left temple sweep
    { pts: [[-0.042, 1.592, 0.056], [-0.062, 1.564, 0.076], [-0.072, 1.524, 0.072]], w: [0.026, 0.020, 0.002] },
    // Mid-left pointed bang (just above left eyebrow!)
    { pts: [[-0.022, 1.598, 0.066], [-0.036, 1.572, 0.086], [-0.044, 1.544, 0.088]], w: [0.022, 0.016, 0.002] },
    // Center-left sharp bang
    { pts: [[-0.004, 1.600, 0.068], [-0.010, 1.576, 0.089], [-0.014, 1.548, 0.092]], w: [0.018, 0.013, 0.002] },
    // Center-right angled pointed bang (signature yellow-hoodie diagonal notch!)
    { pts: [[ 0.012, 1.600, 0.068], [ 0.018, 1.575, 0.089], [ 0.028, 1.546, 0.090]], w: [0.020, 0.014, 0.002] },
    // Mid-right longer swept bang
    { pts: [[ 0.030, 1.596, 0.062], [ 0.048, 1.568, 0.082], [ 0.062, 1.536, 0.078]], w: [0.024, 0.018, 0.002] },
    // Cheek-framing curved inner locks (hugging jawline cleanly!)
    { pts: [[-0.056, 1.576, 0.040], [-0.078, 1.528, 0.054], [-0.076, 1.466, 0.050], [-0.058, 1.408, 0.034]], w: [0.022, 0.020, 0.015, 0.002] },
    { pts: [[ 0.056, 1.576, 0.040], [ 0.078, 1.528, 0.054], [ 0.076, 1.466, 0.050], [ 0.058, 1.408, 0.034]], w: [0.022, 0.020, 0.015, 0.002] },
  ];
  for (const b of bangSpecs) addHairLock(b.pts, b.w);

  // Radio Comms Earpiece on Left Ear (+X)
  const radioUV = [0.94, 0.78, 0.99, 0.98];
  model.addBevelBox(mOutfit, [0.077, headCY - 0.008, headCZ - 0.006], [0.014, 0.026, 0.018], [0.1, 0.15, 0], 0.003, radioUV, { smooth: true });

  // --- HIGH-TECH BIO-RESEARCH LAB RESPIRATOR HALF-MASK (หน้ากากนิรภัยห้องวิจัยชีวภาพ) ---
  // Fits snugly over nose bridge, mouth & chin while keeping Dr. Ellie's expressive stylized PS2 eyes,
  // eyebrows, freckles & pointed bangs 100% clearly visible!
  const maskRubberUV = [0.93, 0.78, 0.99, 0.98]; // Matte dark tactical silicone-polymer
  const maskMetalUV  = [0.04, 0.04, 0.46, 0.46]; // Brushed gunmetal titanium + cyan micro-LEDs (mHud!)
  const maskLedUV    = [0.56, 0.04, 0.94, 0.16]; // Glowing cyan bio-seal indicator strip (mHud!)
  const filterBandUV = [0.76, 0.02, 0.98, 0.24]; // Brushed metallic HEPA housing (mOutfit!)

  // 1) Ergonomic Contoured Silicone-Polymer Nose & Mouth Cup (smoothly conforms to lower face!)
  const mR = 10, mC = 14;
  const maskGrid = [], maskUVs = [];
  for (let r = 0; r <= mR; r++) {
    const tr = r / mR; // 0 = upper nose-bridge seal (y ~ 1.498), 1 = under-chin seal (y ~ 1.394)
    const row = [], uRow = [];
    for (let c = 0; c <= mC; c++) {
      const tc = c / mC; // 0 = right cheek, 0.5 = nose/mouth center, 1 = left cheek
      const ang = (tc - 0.5) * Math.PI * 0.96; // spans cheek-to-cheek cleanly!
      const centerAmt = Math.cos(ang);
      // Narrower over nose bridge (tr=0), widens over cheeks (tr=0.45), tapers cleanly under chin (tr=1)!
      const wProfile = lerp(0.036, 0.068, Math.sin(tr * Math.PI * 0.78)) * lerp(1.0, 0.74, smoothstep(0.68, 1.0, tr));
      // Projects forward into a clean contoured respirator snout + airtight nose-bridge arch (zero nose poke!)
      const noseArch = (1 - smoothstep(0.0, 0.35, tr)) * Math.exp(-Math.pow((tc - 0.5) / 0.14, 2)) * 0.015;
      const snoutFwd = Math.sin(tr * Math.PI * 0.92) * 0.032 * Math.pow(Math.max(0, centerAmt), 1.4) + noseArch;
      const x = Math.sin(ang) * wProfile;
      const y = lerp(headCY + 0.004, headCY - 0.104, tr) - (1 - centerAmt) * 0.012 * (1 - tr);
      const z = headCZ + Math.cos(ang) * 0.085 + snoutFwd + 0.008;
      row.push([x, y, z]);
      uRow.push([lerp(maskRubberUV[0], maskRubberUV[2], tc), lerp(maskRubberUV[1], maskRubberUV[3], tr)]);
    }
    maskGrid.push(row); maskUVs.push(uRow);
  }
  model.addSolidShell(mOutfit, maskGrid, maskUVs, 0.007, { smooth: true, refCenter: [0, headCY - 0.05, headCZ] });

  // 2) Sculpted Gunmetal Titanium Exhalation Valve Grille on Front Snout + Cyan Air-Seal Micro-LED!
  const valvePos = [0, headCY - 0.054, headCZ + 0.118];
  model.addTube(mHud, [
    { p: [0, headCY - 0.054, headCZ + 0.104], rx: 0.025, rz: 0.024 },
    { p: [0, headCY - 0.054, headCZ + 0.122], rx: 0.023, rz: 0.022 },
    { p: [0, headCY - 0.054, headCZ + 0.127], rx: 0.019, rz: 0.018 },
  ], 10, maskMetalUV, { smooth: false });
  // Tiny glowing cyan bio-seal status LED strip right above the front valve!
  model.addBevelBox(mHud, [0, headCY - 0.024, headCZ + 0.118], [0.020, 0.0045, 0.005], [-0.28, 0, 0], 0.001, maskLedUV);

  // 3) Twin Angled Cylindrical Bio-HEPA Filter Cartridges on Left & Right Cheeks!
  for (const s of [-1, 1]) {
    const fBase = [s * 0.040, headCY - 0.058, headCZ + 0.084];
    const fMid  = [s * 0.068, headCY - 0.062, headCZ + 0.094];
    const fEnd  = [s * 0.082, headCY - 0.064, headCZ + 0.099];
    // Metallic bayonet mount collar
    model.addTube(mOutfit, [
      { p: fBase, r: 0.021 },
      { p: vLerp(fBase, fMid, 0.5), r: 0.024 },
    ], 14, filterBandUV, { smooth: true });
    // Main gunmetal HEPA bio-filter canister with cyan micro-LED rim
    model.addTube(mHud, [
      { p: vLerp(fBase, fMid, 0.45), r: 0.027 },
      { p: fMid, r: 0.028 },
      { p: fEnd, r: 0.025 },
    ], 14, maskMetalUV, { smooth: true });
    // Center filter intake cap
    model.addEllipsoid(mOutfit, fEnd, [0.008, 0.021, 0.021], 12, 8, filterBandUV, { smooth: true });

    // 4) Sleek Flexible Elastic Head Straps curving cleanly from mask cheeks back behind ears/nape!
    // Lower neck strap
    model.addTube(mOutfit, [
      { p: [s * 0.054, headCY - 0.068, headCZ + 0.056], r: 0.0045 },
      { p: [s * 0.070, headCY - 0.072, headCZ + 0.005], r: 0.0042 },
      { p: [s * 0.054, headCY - 0.078, headCZ - 0.048], r: 0.0042 },
      { p: [0,         headCY - 0.082, headCZ - 0.062], r: 0.0042 },
    ], 8, maskRubberUV, { smooth: true });
    // Upper temple strap tucking smoothly over ear into hair
    model.addTube(mOutfit, [
      { p: [s * 0.046, headCY - 0.032, headCZ + 0.068], r: 0.0042 },
      { p: [s * 0.074, headCY - 0.018, headCZ + 0.015], r: 0.0040 },
      { p: [s * 0.072, headCY - 0.002, headCZ - 0.038], r: 0.0040 },
    ], 8, maskRubberUV, { smooth: true });
  }
}

// ---- Articulated High-Tech Bio-Telemetry Wrist Cuff + Woven Bracelet ----
function addHighTechWristCuff(model, mHud, mOutfit, wristCenter, armDir, outDir, scale = 1.0, flipHUD180 = false) {
  const yAx = vNorm(armDir);
  const zAx = vNorm(vSub(outDir, vScale(yAx, vDot(outDir, yAx))));
  const xAx = vNorm(vCross(yAx, zAx));
  const localToWorld = (lx, ly, lz) => vAdd(
    wristCenter,
    vAdd(vAdd(vScale(xAx, lx * scale), vScale(yAx, ly * scale)), vScale(zAx, lz * scale))
  );

  // 1) Articulated Octagonal Brushed-Titanium Cuff Band
  const tiUV = [0.02, 0.02, 0.48, 0.48];
  const cuffRings = [];
  const yStops = [-0.044, -0.038, -0.018, 0.018, 0.038, 0.044];
  const rScales = [0.96, 1.04, 1.08, 1.08, 1.04, 0.96];
  for (let i = 0; i < yStops.length; i++) {
    const ring = [];
    const rx = 0.036 * rScales[i], rz = 0.032 * rScales[i];
    for (let s = 0; s < 10; s++) {
      const ang = (s / 10) * Math.PI * 2;
      const dorsalBoost = Math.max(0, Math.cos(ang)) * 0.004;
      ring.push(localToWorld(Math.sin(ang) * rx, yStops[i], Math.cos(ang) * (rz + dorsalBoost)));
    }
    cuffRings.push(ring);
  }
  model.addLoft(mHud, cuffRings, tiUV, { smooth: false, capStart: true, capEnd: true });

  // 2) Raised Curved OLED Display ("HP 100" / ECG / "W 1/3")
  const hudUV = [0.515, 0.015, 0.985, 0.485];
  const screenGrid = [], screenUVs = [];
  const sR = 4, sC = 6, sw = 0.023, sh = 0.035;
  for (let r = 0; r <= sR; r++) {
    const tv = r / sR;
    const row = [], uRow = [];
    for (let c = 0; c <= sC; c++) {
      const tu = c / sC;
      const lx = lerp(-sw, sw, tu);
      const ly = lerp(sh, -sh, tv);
      const curveZ = 0.0405 - (lx * lx) * 8.5;
      row.push(localToWorld(lx, ly, curveZ));
      const uTex = flipHUD180 ? lerp(hudUV[2], hudUV[0], tu) : lerp(hudUV[0], hudUV[2], tu);
      const vTex = flipHUD180 ? lerp(hudUV[3], hudUV[1], tv) : lerp(hudUV[1], hudUV[3], tv);
      uRow.push([uTex, vTex]);
    }
    screenGrid.push(row); screenUVs.push(uRow);
  }
  model.addSolidShell(mHud, screenGrid, screenUVs, 0.005 * scale, {
    smooth: false,
    refCenter: wristCenter,
    backUVs: screenUVs.map(row => row.map(() => [0.25, 0.25])),
  });

  for (const s of [-1, 1]) {
    const ridgeRings = [];
    for (const ly of [-0.032, -0.026, 0.026, 0.032]) {
      const k = Math.abs(ly) > 0.028 ? 0.7 : 1.0;
      ridgeRings.push([
        localToWorld(s * 0.033, ly, 0.012),
        localToWorld(s * (0.038 + 0.004 * k), ly, 0.010),
        localToWorld(s * (0.038 + 0.004 * k), ly, -0.010),
        localToWorld(s * 0.033, ly, -0.012),
      ]);
    }
    model.addLoft(mHud, ridgeRings, tiUV, { smooth: false });
  }

  // 3) Son's Colorful Braided Thread Bracelet right below cuff!
  const brUV = [0.51, 0.76, 0.74, 0.99];
  const brRings = [-0.059, -0.054, -0.049].map((ly, idx) => {
    const k = idx === 1 ? 1.07 : 0.96;
    return Array.from({ length: 12 }, (_, s) => {
      const a = (s / 12) * Math.PI * 2;
      return localToWorld(Math.sin(a) * 0.030 * k, ly, Math.cos(a) * 0.026 * k);
    });
  });
  model.addLoft(mOutfit, brRings, brUV, { smooth: true });
  model.addTube(mOutfit, [
    { p: localToWorld(0.029, -0.054, 0.005), r: 0.0028 * scale },
    { p: localToWorld(0.043, -0.062, 0.004), r: 0.0022 * scale },
    { p: localToWorld(0.054, -0.072, 0.002), r: 0.0014 * scale },
  ], 5, brUV);
}

// ---- Anatomically Accurate Watertight 5-Fingered Bandaged Hand ----
// Verified Right-Hand-Rule frame (xAx = cross(yAx, zAx)):
//   Full-body LEFT hand (sideSign=+1):  +xAx = FRONT (+Z) -> Thumb & Index on +sideSign, Pinky on -sideSign!
//   Full-body RIGHT hand (sideSign=-1): -xAx = FRONT (+Z) -> Thumb & Index on +sideSign, Pinky on -sideSign!
//   VR 1st-Person LEFT arm (sideSign=+1): +xAx = RIGHT (+X) -> Thumb & Index on +sideSign, Pinky on -sideSign!
function addBandagedHand(model, mHud, mOutfit, wristPos, downDir, palmOut, sideSign, scale = 1.0) {
  const yAx = vNorm(downDir); // wrist -> fingertips
  const zAx = vNorm(vSub(palmOut, vScale(yAx, vDot(palmOut, yAx)))); // dorsal back-of-hand outward
  const xAx = vNorm(vCross(yAx, zAx)); // +sideSign = THUMB/INDEX side, -sideSign = PINKY side!
  const wPt = (lx, ly, lz) => vAdd(
    wristPos,
    vAdd(vAdd(vScale(xAx, lx * scale), vScale(yAx, ly * scale)), vScale(zAx, lz * scale))
  );

  const gauzeUV = [0.03, 0.53, 0.47, 0.97];
  const skinUV = [0.78, 0.78, 0.91, 0.96];

  // 1) Contoured Bandaged Palm aligned strictly to (xAx, yAx, zAx)
  const palmSlices = [
    { ly: -0.024, rx: 0.024, rz: 0.021, ox:  0.000, oz: 0.000 },
    { ly: -0.004, rx: 0.026, rz: 0.020, ox:  0.000, oz: 0.000 },
    { ly:  0.018, rx: 0.033, rz: 0.018, ox:  0.003 * sideSign, oz: 0.001 }, // Slight flare toward thumb base!
    { ly:  0.044, rx: 0.038, rz: 0.016, ox:  0.002 * sideSign, oz: 0.001 },
    { ly:  0.068, rx: 0.037, rz: 0.014, ox:  0.000, oz: 0.001 },
    { ly:  0.080, rx: 0.032, rz: 0.011, ox: -0.001 * sideSign, oz: 0.000 },
  ];
  const palmRings = palmSlices.map(sl =>
    Array.from({ length: 14 }, (_, k) => {
      const a = (k / 14) * Math.PI * 2;
      const lx = sl.ox + Math.cos(a) * sl.rx;
      const lz = sl.oz + Math.sin(a) * sl.rz * (Math.sin(a) < 0 ? 0.85 : 1.08);
      return wPt(lx, sl.ly, lz);
    })
  );
  model.addLoft(mHud, palmRings, gauzeUV, { smooth: true, capStart: true, capEnd: true });

  // 2) Integrated Thenar (Thumb-Base) Muscle Mound on the TRUE THUMB SIDE (+sideSign)!
  const thenarSlices = [
    { ly: 0.010, lx: 0.016 * sideSign, lz: -0.002, rx: 0.015, rz: 0.015 },
    { ly: 0.030, lx: 0.025 * sideSign, lz: -0.005, rx: 0.016, rz: 0.014 },
    { ly: 0.048, lx: 0.030 * sideSign, lz: -0.010, rx: 0.013, rz: 0.012 },
  ];
  const thenarRings = thenarSlices.map(sl =>
    Array.from({ length: 10 }, (_, k) => {
      const a = (k / 10) * Math.PI * 2;
      return wPt(sl.lx + Math.cos(a) * sl.rx, sl.ly, sl.lz + Math.sin(a) * sl.rz);
    })
  );
  model.addLoft(mHud, thenarRings, gauzeUV, { smooth: true, capStart: true, capEnd: true });

  // 3) 4 Gracefully Curled Fingers in TRUE ANATOMICAL ORDER:
  //    Index (+0.024, next to thumb) -> Middle (+0.008, longest!) -> Ring (-0.008) -> Pinky (-0.023, shortest!)
  const fSpecs = [
    { x:  0.024, baseY: 0.078, len: 0.062, r: 0.0078, curl: 0.95 }, // Index (front / thumb side!)
    { x:  0.008, baseY: 0.080, len: 0.072, r: 0.0081, curl: 1.08 }, // Middle (longest!)
    { x: -0.008, baseY: 0.078, len: 0.064, r: 0.0076, curl: 1.22 }, // Ring
    { x: -0.023, baseY: 0.073, len: 0.048, r: 0.0066, curl: 1.38 }, // Pinky (shortest, outer/rear side!)
  ];
  for (const f of fSpecs) {
    const fx = f.x * sideSign;
    const c = f.curl;
    model.addTube(mOutfit, [
      { p: wPt(fx,        f.baseY - 0.014,            0.000),              r: f.r * 1.10 * scale }, // Rooted deeply in palm!
      { p: wPt(fx,        f.baseY,                    0.000),              r: f.r * 1.00 * scale },
      { p: wPt(fx * 0.98, f.baseY + f.len * 0.42,    -0.007 * c),          r: f.r * 0.88 * scale },
      { p: wPt(fx * 0.95, f.baseY + f.len * 0.74,    -0.020 * c),          r: f.r * 0.76 * scale },
      { p: wPt(fx * 0.92, f.baseY + f.len * 0.96,    -0.032 * c),          r: f.r * 0.54 * scale },
    ], 8, skinUV);
  }

  // 4) Natural Opposable Thumb on the TRUE THUMB SIDE (+sideSign, rooted deeply inside thenar pad!)
  const tx = 0.030 * sideSign;
  model.addTube(mOutfit, [
    { p: wPt(tx * 0.72, 0.030, -0.006), r: 0.0115 * scale },
    { p: wPt(tx * 1.02, 0.048, -0.011), r: 0.0098 * scale },
    { p: wPt(tx * 1.12, 0.068, -0.020), r: 0.0084 * scale },
    { p: wPt(tx * 1.06, 0.086, -0.028), r: 0.0070 * scale },
    { p: wPt(tx * 0.96, 0.095, -0.033), r: 0.0054 * scale },
  ], 8, skinUV);
}

// ============================================================================
// BUILD REDESIGNED FULL-BODY DR. ELLIE (dr_ellie.glb)
// ============================================================================
export function buildDrEllie() {
  const model = new PS2Model('Dr_Ellie');
  const { faceMat, hudMat, outfitMat } = createEllieMaterials();
  const mFace = model.addMaterial(faceMat);
  const mHud = model.addMaterial(hudMat);
  const mOutfit = model.addMaterial(outfitMat);

  // 1) Stylized PS2 Head, Hand-Painted Face, Sleek Cohesive Hair + Pointed Bangs & Radio Mic
  model.setPart('head');
  addEllieHeadAndHair(model, mFace, mHud, mOutfit);

  // 2) Clean Neckline Transition (EVA neck collar removed per user request — sleek lab respirator mask stands out cleanly!)
  model.setPart('torso');
  const evaUV = [0.76, 0.02, 0.99, 0.24];
  // Slim dark thermal suit turtleneck rim right at collarbone base (y = 1.326..1.344)
  const suitCollar = [1.324, 1.335, 1.344].map((y, idx) => {
    const r = idx === 2 ? 0.050 : 0.056;
    return Array.from({ length: 20 }, (_, s) => {
      const a = (s / 20) * Math.PI * 2;
      return [Math.sin(a) * r, y, Math.cos(a) * r + 0.002];
    });
  });
  model.addLoft(mOutfit, suitCollar, [0.54, 0.24, 0.72, 0.34], { smooth: true });

  // 3) Smooth Sculpted Anatomical Torso (22-sided smooth Mars Thermal Under-Suit!)
  const suitUV = [0.51, 0.01, 0.74, 0.48];
  const torsoSpec = [
    { y: 0.795, rx: 0.056, rz: 0.062, z: -0.006 },
    { y: 0.865, rx: 0.132, rz: 0.088, z: -0.006 },
    { y: 0.925, rx: 0.142, rz: 0.092, z: -0.004 },
    { y: 1.015, rx: 0.106, rz: 0.076, z: -0.001 },
    { y: 1.100, rx: 0.118, rz: 0.084, z:  0.003 },
    { y: 1.195, rx: 0.124, rz: 0.098, z:  0.010, bust: true },
    { y: 1.280, rx: 0.112, rz: 0.078, z:  0.000 },
    { y: 1.342, rx: 0.068, rz: 0.060, z: -0.002 },
  ];
  const torsoRings = torsoSpec.map(ts =>
    Array.from({ length: 22 }, (_, s) => {
      const a = (s / 22) * Math.PI * 2;
      let px = Math.sin(a) * ts.rx;
      let pz = Math.cos(a) * ts.rz + ts.z;
      if (ts.bust && Math.cos(a) > 0.2) {
        const bL = Math.exp(-Math.pow((Math.sin(a) - 0.42) / 0.36, 2));
        const bR = Math.exp(-Math.pow((Math.sin(a) + 0.42) / 0.36, 2));
        pz += 0.018 * (bL + bR) * Math.cos(a);
      }
      return [px, ts.y, pz];
    })
  );
  model.addLoft(mOutfit, torsoRings, suitUV, { smooth: true, vFlip: true });

  // Smooth Tactical Utility Belt + Buckle + Fitted Thigh Holster (-X)
  const beltUV = [0.02, 0.52, 0.48, 0.66];
  const beltRings = [0.972, 0.990, 1.010].map((y, i) => {
    const k = i === 1 ? 1.05 : 0.99;
    return Array.from({ length: 22 }, (_, s) => {
      const a = (s / 22) * Math.PI * 2;
      return [Math.sin(a) * 0.118 * k, y, Math.cos(a) * 0.084 * k - 0.001];
    });
  });
  model.addLoft(mOutfit, beltRings, beltUV, { smooth: true });
  model.addBevelBox(mOutfit, [0, 0.991, 0.089], [0.044, 0.032, 0.015], [0, 0, 0], 0.005, evaUV, { smooth: true });
  model.setPart('leg_R');
  model.addBevelBox(mOutfit, [-0.142, 0.775, 0.014], [0.034, 0.128, 0.064], [0.06, 0, -0.05], 0.008, beltUV, { smooth: true });
  for (const sy of [0.805, 0.738]) {
    const strap = [sy - 0.011, sy + 0.011].map(y =>
      Array.from({ length: 16 }, (_, s) => {
        const a = (s / 16) * Math.PI * 2;
        return [-0.080 + Math.sin(a) * 0.068, y, Math.cos(a) * 0.072];
      })
    );
    model.addLoft(mOutfit, strap, beltUV, { smooth: true });
  }

  // 4) BUTTER-SMOOTH HIGH-SUBDIVISION TAILORED LAB COAT WITH NATURAL A-LINE FLARE & FRONT WALKING OPENING!
  model.setPart('coat');
  const coatR = 22, coatC = 28;
  const coatGrid = [], coatUVs = [];
  const coatProfile = (tr) => {
    const shSlope = smoothstep(0.0, 0.055, tr);
    const chestEase = Math.exp(-Math.pow((tr - 0.18) / 0.12, 2));
    // Sleek tailored anatomical waist (y~1.05m) with streamlined A-line ease over hips & thighs (NOT bell-shaped!)
    const waistCin = Math.exp(-Math.pow((tr - 0.36) / 0.095, 2));
    const hipCurve = smoothstep(0.36, 0.58, tr);
    const skirtFlare = smoothstep(0.42, 1.0, tr);
    const rx = lerp(0.136, 0.160, shSlope) * lerp(1.0, 0.90, waistCin) + hipCurve * 0.022 + skirtFlare * 0.044;
    const rz = lerp(0.100, 0.118, shSlope) * lerp(1.0, 0.92, waistCin) + chestEase * 0.020 + hipCurve * 0.018 + skirtFlare * 0.032;
    const zOff = chestEase * 0.009 - 0.003;
    const openHalfAngle = lerp(0.40, 0.84, skirtFlare);
    return { rx, rz, zOff, openHalfAngle, skirtFlare };
  };
  for (let r = 0; r <= coatR; r++) {
    const tr = r / coatR;
    const { rx, rz, zOff, openHalfAngle, skirtFlare } = coatProfile(tr);
    const row = [], uRow = [];

    for (let c = 0; c <= coatC; c++) {
      const tc = c / coatC;
      // Realistic open-front lab coat lapel drape opening gracefully from waist down so front knees move freely!
      const ang = lerp(openHalfAngle, Math.PI * 2 - openHalfAngle, tc);
      const foldAmp = lerp(0.001, 0.010, skirtFlare);
      const fold = Math.sin(tc * Math.PI * 8 + tr * 1.1) * foldAmp;
      const sideAmt = Math.abs(Math.sin(ang));
      const shoulderDrop = (1 - smoothstep(0.0, 0.14, tr)) * Math.pow(sideAmt, 1.3) * 0.025;
      const tatter = tr > 0.90 ? Math.sin(tc * Math.PI * 19) * 0.015 * smoothstep(0.90, 1.0, tr) : 0;
      const baseY = lerp(1.334, 0.545, tr) - shoulderDrop;
      row.push([Math.sin(ang) * (rx + fold), baseY + tatter, Math.cos(ang) * (rz + fold) + zOff]);
      uRow.push([lerp(0.01, 0.49, tc), lerp(0.01, 0.49, tr)]);
    }
    coatGrid.push(row); coatUVs.push(uRow);
  }
  model.addSolidShell(mOutfit, coatGrid, coatUVs, 0.008, {
    smooth: true,
    refCenter: [0, 0.95, 0],
    backUVs: coatUVs.map(row => row.map(([u, v]) => [lerp(0.52, 0.98, u * 2), lerp(0.52, 0.74, v * 2)])),
  });

  // Smooth Curved V-Notched Lapels, Exterior Side Pocket Flaps & Chest ID Badge (computed flush on outer coat surface!)
  const coatSurfPt = (yTarget, ang, outPad = 0.007) => {
    const tr = clamp((1.334 - yTarget) / (1.334 - 0.545), 0, 1);
    const { rx, rz, zOff } = coatProfile(tr);
    return [Math.sin(ang) * (rx + outPad), yTarget, Math.cos(ang) * (rz + outPad) + zOff];
  };
  for (const s of [-1, 1]) {
    const lGrid = [
      [coatSurfPt(1.320, s * 0.44, 0.006), coatSurfPt(1.306, s * 0.66, 0.006)],
      [coatSurfPt(1.218, s * 0.44, 0.007), coatSurfPt(1.210, s * 0.78, 0.007)],
      [coatSurfPt(1.095, s * 0.44, 0.006), coatSurfPt(1.090, s * 0.56, 0.006)],
    ];
    const lUV = [
      [[0.55, 0.54], [0.70, 0.54]],
      [[0.55, 0.64], [0.70, 0.64]],
      [[0.55, 0.73], [0.70, 0.73]],
    ];
    model.addSolidShell(mOutfit, lGrid, lUV, 0.005, { smooth: true, refCenter: [0, 1.2, 0] });
    const pAng = s * 1.06;
    const pPos = coatSurfPt(0.795, pAng, 0.004);
    const pProf = coatProfile(clamp((1.334 - 0.795) / (1.334 - 0.545), 0, 1));
    // Tangent yaw strictly hugging the coat ellipse contour (ZERO protruding pocket corners!)
    const pYaw = Math.atan2(pProf.rx * Math.cos(pAng), -pProf.rz * Math.sin(pAng)) + (s > 0 ? Math.PI * 0.5 : -Math.PI * 0.5);
    model.addBevelBox(mOutfit, pPos, [0.052, 0.013, 0.006], [0.02, pYaw, 0.0], 0.003, [0.54, 0.54, 0.76, 0.62], { smooth: true });
  }
  const badgePos = coatSurfPt(1.202, 0.66, 0.008);
  model.addBevelBox(mOutfit, badgePos, [0.042, 0.054, 0.006], [-0.06, 0.44, 0], 0.002, [0.76, 0.26, 0.99, 0.49], {
    frontUV: [0.755, 0.255, 0.995, 0.495],
  });

  // 5) SMOOTH ANATOMICAL LEGS (18-sided smooth!) + MOLDED SMOOTH KNEE PADS + HIGH-TOP SNEAKERS!
  const pantUV = [0.51, 0.22, 0.74, 0.49];
  const snkUpperUV = [0.02, 0.68, 0.48, 0.88];
  const snkSoleUV  = [0.02, 0.90, 0.48, 0.96];
  const snkTreadUV = [0.02, 0.96, 0.48, 0.995];
  for (const s of [-1, 1]) {
    model.setPart(s === 1 ? 'leg_L' : 'leg_R');
    model.addTube(mOutfit, [
      { p: [s * 0.076, 0.905, -0.005], rx: 0.072, rz: 0.076 },
      { p: [s * 0.082, 0.730,  0.004], rx: 0.061, rz: 0.065 },
      { p: [s * 0.085, 0.545,  0.007], rx: 0.048, rz: 0.052 },
      { p: [s * 0.086, 0.490,  0.010], rx: 0.044, rz: 0.047 },
      { p: [s * 0.087, 0.440,  0.002], rx: 0.043, rz: 0.046 },
      { p: [s * 0.088, 0.345, -0.010], rx: 0.047, rz: 0.052 },
      { p: [s * 0.089, 0.145, -0.008], rx: 0.034, rz: 0.036 },
    ], 18, pantUV, { smooth: true });

    // Smooth Contoured Tactical Knee-Cap Pad + Smooth Straps
    model.addEllipsoid(mOutfit, [s * 0.086, 0.494, 0.048], [0.034, 0.044, 0.016], 12, 8, evaUV, { smooth: true });
    for (const ky of [0.520, 0.468]) {
      const kStrap = [ky - 0.007, ky + 0.007].map(y =>
        Array.from({ length: 16 }, (_, k) => {
          const a = (k / 16) * Math.PI * 2;
          return [s * 0.086 + Math.sin(a) * 0.048, y, Math.cos(a) * 0.050 + 0.006];
        })
      );
      model.addLoft(mOutfit, kStrap, beltUV, { smooth: true });
    }

    // Smooth High-Top Sneaker (16-sided smooth canvas & rubber midsole!)
    const fx = s * 0.089;
    model.addTube(mOutfit, [
      { p: [fx, 0.142, -0.008], rx: 0.038, rz: 0.042 },
      { p: [fx, 0.105, -0.006], rx: 0.040, rz: 0.046 },
      { p: [fx, 0.062, -0.002], rx: 0.043, rz: 0.052 },
    ], 16, snkUpperUV, { smooth: true });
    model.addTube(mOutfit, [
      { p: [fx, 0.052, -0.052], rx: 0.039, rz: 0.036 },
      { p: [fx, 0.054,  0.006], rx: 0.043, rz: 0.038 },
      { p: [fx, 0.044,  0.074], rx: 0.044, rz: 0.028 },
      { p: [fx, 0.034,  0.128], rx: 0.038, rz: 0.019 },
      { p: [fx, 0.026,  0.148], rx: 0.026, rz: 0.011 },
    ], 16, snkUpperUV, { smooth: true });
    model.addEllipsoid(mOutfit, [fx, 0.031, 0.126], [0.040, 0.020, 0.032], 14, 10, snkSoleUV, { smooth: true });
    model.addTube(mOutfit, [
      { p: [fx, 0.019, -0.056], rx: 0.042, rz: 0.013 },
      { p: [fx, 0.019,  0.010], rx: 0.045, rz: 0.013 },
      { p: [fx, 0.019,  0.086], rx: 0.047, rz: 0.013 },
      { p: [fx, 0.020,  0.146], rx: 0.036, rz: 0.012 },
    ], 16, snkSoleUV, { smooth: true });
    model.addTube(mOutfit, [
      { p: [fx, 0.006, -0.054], rx: 0.041, rz: 0.006 },
      { p: [fx, 0.006,  0.010], rx: 0.044, rz: 0.006 },
      { p: [fx, 0.006,  0.086], rx: 0.046, rz: 0.006 },
      { p: [fx, 0.007,  0.142], rx: 0.034, rz: 0.006 },
    ], 16, snkTreadUV, { smooth: true });
  }

  // 6) BUTTER-SMOOTH NATURAL TAILORED SLEEVES FLOWING SEAMLESSLY FROM COAT SHOULDERS (ZERO BUMPS, ZERO NOTCHES!)
  const sleeveUV = [0.52, 0.52, 0.98, 0.74];
  const armSkinUV = [0.78, 0.78, 0.91, 0.96];
  for (const s of [-1, 1]) {
    model.setPart(s === 1 ? 'arm_L' : 'arm_R');
    const inP  = [s * 0.106, 1.290, -0.006]; // Smoothly rooted INSIDE upper coat shoulder slope!
    const midS = [s * 0.146, 1.274, -0.007]; // Seamless trapezius-to-deltoid curve!
    const shP  = [s * 0.172, 1.246, -0.009]; // Natural rounded feminine deltoid
    const biP  = [s * 0.198, 1.170, -0.012];
    const elP  = [s * 0.222, 1.072, -0.016];
    const cfP  = [s * 0.238, 1.012,  0.008];
    const wrP  = [s * 0.262, 0.838,  0.054];

    // Single smooth 16-sided sleeve curving effortlessly out of the coat shoulder -> elbow -> rolled cuff!
    model.addTube(mOutfit, [
      { p: inP,  rx: 0.042, rz: 0.048 },
      { p: midS, rx: 0.045, rz: 0.051 },
      { p: shP,  rx: 0.046, rz: 0.049 },
      { p: biP,  rx: 0.043, rz: 0.045 },
      { p: elP,  rx: 0.040, rz: 0.042 },
      { p: vLerp(elP, cfP, 0.65), rx: 0.047, rz: 0.049 },
      { p: cfP,  rx: 0.051, rz: 0.052 },
      { p: vAdd(cfP, [s * 0.004, -0.022, 0.008]), rx: 0.045, rz: 0.046 },
    ], 16, sleeveUV, { smooth: true });

    // Smooth 14-sided Anatomical Exposed Forearm tapering cleanly into slim wrist
    model.addTube(mOutfit, [
      { p: cfP, rx: 0.036, rz: 0.036 },
      { p: vLerp(cfP, wrP, 0.28), rx: 0.037, rz: 0.035 },
      { p: vLerp(cfP, wrP, 0.68), rx: 0.029, rz: 0.027 },
      { p: wrP, rx: 0.024, rz: 0.021 },
    ], 14, armSkinUV, { smooth: true });

    if (s === 1) {
      const cuffPos = vLerp(cfP, wrP, 0.72);
      const armUpDir = vNorm(vSub(cfP, wrP));
      const dorsalOut = vNorm([0.82, 0.0, 0.56]);
      addHighTechWristCuff(model, mHud, mOutfit, cuffPos, armUpDir, dorsalOut, 1.0, false);
    }

    const handDown = vNorm(vSub(wrP, cfP));
    const handOut = vNorm([s * 0.94, 0, 0.34]);
    addBandagedHand(model, mHud, mOutfit, wrP, handDown, handOut, s, 1.0);
  }

  model.ground(true);
  const glbPath = path.join(OUT_MODELS, 'dr_ellie.glb');
  const stats = model.exportGLB(glbPath);
  const prevPath = path.join(OUT_PREV, 'dr_ellie_ps2.png');
  renderTexturedTurnaroundPNG(model, prevPath, {
    views: [
      { yaw: 0.0,   pitch: 0.03, target: [0, 0.81, 0], dist: 2.68, fov: 36 },
      { yaw: 0.52,  pitch: 0.07, target: [0, 0.81, 0], dist: 2.68, fov: 36 },
      { yaw: -0.14, pitch: 0.03, target: [0, 1.500, 0.01], dist: 0.55, fov: 30 },
    ],
  });
  console.log(`Built dr_ellie.glb: ${stats.tris} tris, ${stats.verts} verts, height=${stats.size[1].toFixed(3)}m`);
  return { model, stats, prevPath };
}

// ============================================================================
// BUILD VR FIRST-PERSON LEFT ARM (dr_ellie_vr_left_arm.glb)
// ============================================================================
export function buildDrEllieVRArm() {
  const model = new PS2Model('Dr_Ellie_VR_Left_Arm');
  const { hudMat, outfitMat } = createEllieMaterials();
  const mHud = model.addMaterial(hudMat);
  const mOutfit = model.addMaterial(outfitMat);

  const sleeveUV = [0.52, 0.52, 0.98, 0.74];
  const armSkinUV = [0.78, 0.78, 0.91, 0.96];

  // Sculpted double-fold rolled lab coat sleeve cuff
  model.addTube(mOutfit, [
    { p: [0, 0, 0.33], rx: 0.056, rz: 0.056 },
    { p: [0, 0, 0.25], rx: 0.059, rz: 0.059 },
    { p: [0, 0, 0.21], rx: 0.054, rz: 0.054 },
    { p: [0, 0, 0.18], rx: 0.047, rz: 0.047 },
  ], 14, sleeveUV);

  // Anatomical forearm with brachioradialis taper into wrist joint
  model.addTube(mOutfit, [
    { p: [0, 0, 0.20], rx: 0.041, rz: 0.039 },
    { p: [0, 0, 0.11], rx: 0.038, rz: 0.035 },
    { p: [0, 0, 0.02], rx: 0.031, rz: 0.028 },
    { p: [0, 0, -0.05], rx: 0.026, rz: 0.022 },
  ], 12, armSkinUV);

  // High-Tech Titanium Wrist Cuff + RIGHT-SIDE-UP Glowing "HP 100" / ECG / "W 1/3" OLED HUD!
  addHighTechWristCuff(model, mHud, mOutfit, [0, 0, 0.025], [0, 0, 1], [0.22, 0.97, 0], 1.12, true);

  // Articulated 5-fingered bandaged left hand with clear wrist & knuckle joints!
  addBandagedHand(model, mHud, mOutfit, [0, 0, -0.045], [0, 0, -1], [0.15, 0.98, 0], 1, 1.05);

  model.ground(false);
  const glbPath = path.join(OUT_MODELS, 'dr_ellie_vr_left_arm.glb');
  const stats = model.exportGLB(glbPath);
  const prevPath = path.join(OUT_PREV, 'dr_ellie_vr_arm_ps2.png');
  renderTexturedTurnaroundPNG(model, prevPath, {
    views: [
      { yaw: 0.45, pitch: 0.55, target: stats.center, dist: 0.65, fov: 36 },
      { yaw: -0.55, pitch: 0.65, target: stats.center, dist: 0.62, fov: 36 },
      { yaw: 0.15, pitch: 0.95, target: [stats.center[0], stats.center[1] + 0.01, stats.center[2] + 0.02], dist: 0.34, fov: 32 },
    ],
  });
  console.log(`Built dr_ellie_vr_left_arm.glb: ${stats.tris} tris, ${stats.verts} verts`);
  return { model, stats, prevPath };
}

if (process.argv[1] && import.meta.url === `file:///${process.argv[1].replace(/\\/g, '/')}`) {
  buildDrEllie();
  buildDrEllieVRArm();
}
