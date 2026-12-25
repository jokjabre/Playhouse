import type { CarCustomization, CarPhysicsSpec, ChassisId } from '../types';
import {
  ACCENT_PALETTE,
  CHASSIS_CATALOG,
  LIVERY_IDS,
  PAINT_PALETTE,
  resolveEmergencyGear,
  WHEEL_IDS,
} from './carPresets';

export const BASE_ROLLING_COEFF = 0.0082;

/**
 * Computes car physics strictly from `SCENE_CATALOG.chassis[].physics`.
 * Wheels are 100% cosmetic and per-car bias sliders are removed.
 */
export function computeCarPhysicsSpec(
  car: Pick<CarCustomization, 'chassis'> | { chassis: ChassisId },
): CarPhysicsSpec {
  const meta = CHASSIS_CATALOG.find((c) => c.id === car.chassis) ?? CHASSIS_CATALOG[0];
  return {
    mass: meta.physics.mass,
    rollingCoeff: BASE_ROLLING_COEFF,
    dragCoeff: meta.physics.drag,
    downforceCoeff: meta.physics.downforce,
    lateralGrip: meta.physics.grip,
  };
}

export function speedToScaleKmh(speedMps: number): number {
  return Math.round(speedMps * 7.2);
}

function pickFrom<T>(items: readonly T[], rng: () => number): T {
  const r = Math.max(0, Math.min(0.9999999, Number.isFinite(rng()) ? rng() : 0));
  return items[Math.floor(r * items.length)] ?? items[0];
}

export function rollConcreteCarLook(
  base: CarCustomization,
  rng: () => number = Math.random,
): CarCustomization {
  const chassisMeta = pickFrom(CHASSIS_CATALOG, rng);
  const paint = pickFrom(PAINT_PALETTE, rng);
  const accent = pickFrom(ACCENT_PALETTE, rng);
  const isEmergency = chassisMeta.tags.includes('emergency');
  const livery = isEmergency ? chassisMeta.defaultSlot.livery : pickFrom(LIVERY_IDS, rng);
  const wheels = pickFrom(WHEEL_IDS, rng);
  const gear = resolveEmergencyGear(isEmergency ? chassisMeta.defaultSlot.emergencyGear : 'none');

  return {
    name: base.name || chassisMeta.defaultSlot.name || chassisMeta.name,
    chassis: chassisMeta.id,
    paintHex: paint.hex,
    accentHex: accent.hex,
    livery,
    wheels,
    emergencyGear: gear.id,
    lightbar: gear.lightbar,
    sirenKind: gear.sirenKind,
  };
}

export const randomizeFullCar = rollConcreteCarLook;
