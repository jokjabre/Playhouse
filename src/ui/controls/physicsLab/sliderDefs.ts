import { speedToScaleKmh } from '../../../entities';
import type { PhysicsConfig, PhysicsSectionId } from '../../../types';

export function summarizeSectionValues(
  section: PhysicsSectionId,
  values: Partial<PhysicsConfig>,
): string {
  if (section === 'speed') {
    const parts: string[] = [];
    if (values.gravity !== undefined) parts.push(`G ${values.gravity.toFixed(1)}`);
    if (values.boosterStrength !== undefined)
      parts.push(`Boost ${Math.round(values.boosterStrength * 100)}%`);
    if (values.rubberBanding !== undefined)
      parts.push(`RB ${Math.round(values.rubberBanding * 100)}%`);
    return parts.join(' · ') || 'Speed settings';
  }
  if (section === 'physics') {
    const parts: string[] = [];
    if (values.carWeight !== undefined) parts.push(`Wt ${values.carWeight.toFixed(2)}×`);
    if (values.bounceRestitution !== undefined)
      parts.push(`Bounce ${Math.round(values.bounceRestitution * 100)}%`);
    if (values.angularDamping !== undefined) parts.push(`Damp ${values.angularDamping.toFixed(2)}`);
    return parts.join(' · ') || 'Physics settings';
  }
  if (section === 'grip') {
    const parts: string[] = [];
    if (values.flipPrevention !== undefined)
      parts.push(`Flip ${Math.round(values.flipPrevention * 100)}%`);
    if (values.sideSlideScale !== undefined)
      parts.push(`Slide ${Math.round(values.sideSlideScale * 100)}%`);
    if (values.downforce !== undefined) parts.push(`Aero ${values.downforce.toFixed(2)}×`);
    return parts.join(' · ') || 'Grip settings';
  }
  if (section === 'track') {
    const parts: string[] = [];
    if (values.trackLanes !== undefined) parts.push(`${Math.round(values.trackLanes)} Lanes`);
    if (values.railHeight !== undefined) parts.push(`Rail ${values.railHeight.toFixed(2)}`);
    if (values.preventFallOffTrack) parts.push('No Fall-Off');
    if (
      values.transparentTrack !== undefined ||
      values.transparentLoops !== undefined ||
      values.transparentRails !== undefined
    ) {
      parts.push(
        values.transparentTrack || values.transparentLoops || values.transparentRails
          ? 'Clear Plastic'
          : 'Solid Plastic',
      );
    }
    return parts.join(' · ') || 'Track settings';
  }
  if (section === 'visuals') {
    const parts: string[] = [];
    if (values.visualExposure !== undefined)
      parts.push(`Bright ${Math.round(values.visualExposure * 100)}%`);
    if (values.visualReflection !== undefined)
      parts.push(`Refl ${Math.round(values.visualReflection * 100)}%`);
    if (values.visualTrackColor !== undefined) parts.push(`Track ${values.visualTrackColor}`);
    return parts.join(' · ') || 'Visual settings';
  }
  const x = values.cameraSide ?? 0;
  const y = values.cameraHeight ?? 7;
  const z = values.cameraBack ?? 4.4;
  const xTxt = Math.abs(x) < 0.05 ? 'Center' : x > 0 ? `R ${x.toFixed(1)}` : `L ${Math.abs(x).toFixed(1)}`;
  const zTxt = Math.abs(z) < 0.05 ? 'Side' : z > 0 ? `Back ${z.toFixed(1)}` : `Front ${Math.abs(z).toFixed(1)}`;
  return `X ${xTxt} · Y ${y.toFixed(1)}m · Z ${zTxt}`;
}

export type NumericPhysicsKey = {
  [K in keyof PhysicsConfig]: PhysicsConfig[K] extends number ? K : never;
}[keyof PhysicsConfig];

export interface SliderRowDef {
  key: NumericPhysicsKey;
  label: string;
  hint: string;
  min: number;
  max: number;
  step: number;
  format: (v: number) => string;
}

export const SPEED_SLIDERS: SliderRowDef[] = [
  {
    key: 'gravity',
    label: 'Gravity',
    hint: 'Downhill pull & jump fall speed',
    min: 6,
    max: 32,
    step: 0.5,
    format: (v) => `${v.toFixed(1)} m/s²`,
  },
  {
    key: 'boosterStrength',
    label: 'Booster Power',
    hint: 'Motorized flywheel launch speed',
    min: 0.5,
    max: 1.6,
    step: 0.05,
    format: (v) => `${Math.round(v * 100)}%`,
  },
  {
    key: 'minCarSpeed',
    label: 'Minimum Car Speed',
    hint: 'Triggers catch-up burst below this speed',
    min: 0,
    max: 18,
    step: 0.5,
    format: (v) => (v <= 0.1 ? 'Off' : `${Math.round(speedToScaleKmh(v))} km/h`),
  },
  {
    key: 'rubberBanding',
    label: 'Rubber-Banding',
    hint: '0% = none at all, 100% = cars stay clustered',
    min: 0,
    max: 1,
    step: 0.05,
    format: (v) => (v <= 0.01 ? 'Off (0%)' : v >= 0.99 ? 'Clustered (100%)' : `${Math.round(v * 100)}%`),
  },
  {
    key: 'simSpeed',
    label: 'Simulation Speed',
    hint: 'Slow-mo to real-time playback',
    min: 0.35,
    max: 1.4,
    step: 0.05,
    format: (v) => `${v.toFixed(2)}×`,
  },
];

export const PHYSICS_SLIDERS: SliderRowDef[] = [
  {
    key: 'carWeight',
    label: 'Car Weight',
    hint: 'Die-cast mass & inertia',
    min: 0.5,
    max: 2.0,
    step: 0.05,
    format: (v) => `${v.toFixed(2)}×`,
  },
  {
    key: 'rollingResistance',
    label: 'Rolling Friction',
    hint: 'Axle & wheel drag on plastic track',
    min: 0.1,
    max: 2.5,
    step: 0.05,
    format: (v) => `${v.toFixed(2)}×`,
  },
  {
    key: 'airDrag',
    label: 'Momentum / Air Drag',
    hint: 'High-speed aerodynamic resistance',
    min: 0.1,
    max: 2.5,
    step: 0.05,
    format: (v) => `${v.toFixed(2)}×`,
  },
  {
    key: 'bounceRestitution',
    label: 'Landing Bounce',
    hint: 'Elastic rebound off deck & rails',
    min: 0.05,
    max: 0.85,
    step: 0.02,
    format: (v) => `${Math.round(v * 100)}%`,
  },
  {
    key: 'angularDamping',
    label: 'Rotation Damping',
    hint: 'Pitch, roll & tumble stabilization',
    min: 0.1,
    max: 2.5,
    step: 0.05,
    format: (v) => `${v.toFixed(2)}`,
  },
];

export const GRIP_SLIDERS: SliderRowDef[] = [
  {
    key: 'flipPrevention',
    label: 'Flip Prevention',
    hint: '0% = off, higher % = faster leveling onto wheels',
    min: 0,
    max: 1,
    step: 0.05,
    format: (v) => (v <= 0.01 ? 'Off (0%)' : v >= 0.99 ? 'Max Speed (100%)' : `${Math.round(v * 100)}%`),
  },
  {
    key: 'sideSlideScale',
    label: 'Angled Track Sliding',
    hint: '0% = zero sideways slide, 100% = real-life',
    min: 0,
    max: 1,
    step: 0.05,
    format: (v) => (v <= 0.01 ? 'None' : v >= 0.99 ? 'Real-Life' : `${Math.round(v * 100)}%`),
  },
  {
    key: 'edgeAvoidance',
    label: 'Edge & Open-Lane Steer',
    hint: 'Gently steers off outer edges into free lanes',
    min: 0,
    max: 1.5,
    step: 0.05,
    format: (v) => (v <= 0.01 ? 'Off' : `${v.toFixed(2)}×`),
  },
  {
    key: 'lateralDamping',
    label: 'Lateral Damping',
    hint: 'Sideways slide calming force',
    min: 0.2,
    max: 3.0,
    step: 0.05,
    format: (v) => `${v.toFixed(2)}`,
  },
  {
    key: 'downforce',
    label: 'Aero Downforce',
    hint: 'Speed-based track push-down',
    min: 0,
    max: 2.5,
    step: 0.05,
    format: (v) => `${v.toFixed(2)}×`,
  },
  {
    key: 'crestGrip',
    label: 'Crest Adhesion',
    hint: '0 = pure real-life zero glue',
    min: 0,
    max: 25,
    step: 0.5,
    format: (v) => `${v.toFixed(1)}`,
  },
];

export const TRACK_SLIDERS: SliderRowDef[] = [
  {
    key: 'trackLanes',
    label: 'Track Width (Lanes)',
    hint: '1 = single-file chute, 10 = mega highway',
    min: 1,
    max: 10,
    step: 1,
    format: (v) => `${Math.round(v)} ${Math.round(v) === 1 ? 'Lane' : 'Lanes'}`,
  },
  {
    key: 'railHeight',
    label: 'Side Rail Height',
    hint: 'Orange wall height on track',
    min: 0.25,
    max: 1.0,
    step: 0.02,
    format: (v) => `${v.toFixed(2)}`,
  },
  {
    key: 'railVaultThreshold',
    label: 'Rail Vault Threshold',
    hint: 'Sideways hit needed to jump rail',
    min: 5,
    max: 25,
    step: 0.5,
    format: (v) => `${v.toFixed(1)}`,
  },
];

