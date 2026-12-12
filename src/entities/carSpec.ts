import { lerp } from "../math/vec3";
import type { CarCustomization, CarPhysicsSpec, SimPace } from "../types";
import { CHASSIS_IDS, LIVERY_IDS, PAINT_PALETTE, WHEEL_IDS, WINDOW_TINT_PALETTE } from "./carPresets";

export function paceTimeScale(pace: SimPace): number {
  if (pace === 'chill') return 0.5;
  if (pace === 'gentle') return 0.72;
  return 0.98;
}

export function speedToScaleKmh(speedUnitsPerSec: number): number {
  return Math.max(0, speedUnitsPerSec * 13.5);
}

export function computeCarPhysicsSpec(custom: CarCustomization): CarPhysicsSpec {
  let baseMass = 1.0;
  let baseDrag = 0.0062;
  let baseDownforce = 0.011;
  let baseGrip = 1.0;

  if (custom.chassis === 'twin-mill') {
    baseMass = 1.12;
    baseDrag = 0.0068;
    baseDownforce = 0.01;
    baseGrip = 0.96;
  } else if (custom.chassis === 'apex-proto') {
    baseMass = 0.94;
    baseDrag = 0.0056;
    baseDownforce = 0.015;
    baseGrip = 1.05;
  } else if (custom.chassis === 'baja-gt') {
    baseMass = 1.04;
    baseDrag = 0.0064;
    baseDownforce = 0.013;
    baseGrip = 1.1;
  }

  let wheelRoll = 0.0082;
  let wheelGrip = 1.0;
  if (custom.wheels === 'chrome-5spoke') {
    wheelRoll = 0.008;
    wheelGrip = 1.02;
  } else if (custom.wheels === 'gold-mesh') {
    wheelRoll = 0.0088;
    wheelGrip = 1.1;
  } else if (custom.wheels === 'aero-disc') {
    wheelRoll = 0.0066;
    baseDrag -= 0.0004;
    wheelGrip = 0.96;
  } else if (custom.wheels === 'redline') {
    wheelRoll = 0.0072;
    wheelGrip = 1.0;
  }

  const mass = baseMass * lerp(0.84, 1.24, custom.weightBias);
  const rollingCoeff = wheelRoll * lerp(0.75, 1.25, custom.gripBias);
  const dragCoeff = Math.max(
    0.0038,
    baseDrag + lerp(-0.0008, 0.0016, custom.downforceBias),
  );
  const downforceCoeff = baseDownforce * lerp(0.65, 1.65, custom.downforceBias);
  const lateralGrip = baseGrip * wheelGrip * lerp(0.82, 1.28, custom.gripBias);
  const boosterEfficiency = lerp(1.06, 0.95, custom.weightBias);

  return {
    mass,
    rollingCoeff,
    dragCoeff,
    downforceCoeff,
    lateralGrip,
    boosterEfficiency,
  };
}

export function randomizeCarStats(
  custom: CarCustomization,
  options?: { randomizeParts?: boolean; rng?: () => number },
): CarCustomization {
  const rng = options?.rng ?? Math.random;
  const next: CarCustomization = {
    ...custom,
    weightBias: rng(),
    gripBias: rng(),
    downforceBias: rng(),
  };
  if (options?.randomizeParts) {
    next.chassis = CHASSIS_IDS[Math.floor(rng() * CHASSIS_IDS.length) % CHASSIS_IDS.length];
    next.wheels = WHEEL_IDS[Math.floor(rng() * WHEEL_IDS.length) % WHEEL_IDS.length];
    const tint =
      WINDOW_TINT_PALETTE[Math.floor(rng() * WINDOW_TINT_PALETTE.length) % WINDOW_TINT_PALETTE.length];
    next.windowTintHex = tint.hex;
    next.hasSunroof = rng() < 0.5;
  }
  return next;
}

export function randomizeFullCar(
  custom: CarCustomization,
  rng: () => number = Math.random,
): CarCustomization {
  const paint = PAINT_PALETTE[Math.floor(rng() * PAINT_PALETTE.length) % PAINT_PALETTE.length];
  const tint =
    WINDOW_TINT_PALETTE[Math.floor(rng() * WINDOW_TINT_PALETTE.length) % WINDOW_TINT_PALETTE.length];
  return {
    ...custom,
    chassis: CHASSIS_IDS[Math.floor(rng() * CHASSIS_IDS.length) % CHASSIS_IDS.length],
    paintHex: paint.hex,
    accentHex: paint.accent,
    livery: LIVERY_IDS[Math.floor(rng() * LIVERY_IDS.length) % LIVERY_IDS.length],
    wheels: WHEEL_IDS[Math.floor(rng() * WHEEL_IDS.length) % WHEEL_IDS.length],
    windowTintHex: tint.hex,
    hasSunroof: rng() < 0.5,
    weightBias: Math.round(rng() * 20) / 20,
    gripBias: Math.round(rng() * 20) / 20,
    downforceBias: Math.round(rng() * 20) / 20,
  };
}
