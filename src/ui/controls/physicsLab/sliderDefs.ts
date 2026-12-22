import { speedToScaleKmh } from '../../../entities';
import type { PhysicsConfig } from '../../../types';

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
    format: (v) =>
      v <= 0.01 ? 'Off (0%)' : v >= 0.99 ? 'Clustered (100%)' : `${Math.round(v * 100)}%`,
  },
  {
    key: 'simSpeed',
    label: 'Simulation Speed',
    hint: '0.25× toddler slow-mo to 1.50× turbo',
    min: 0.25,
    max: 1.5,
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
    format: (v) =>
      v <= 0.01 ? 'Off (0%)' : v >= 0.99 ? 'Max Speed (100%)' : `${Math.round(v * 100)}%`,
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

export const VISUAL_PBR_SLIDERS: SliderRowDef[] = [
  {
    key: 'visualExposure',
    label: 'Brightness',
    hint: 'Overall scene brightness & tone exposure',
    min: 0.7,
    max: 1.8,
    step: 0.02,
    format: (v) => `${Math.round(v * 100)}%`,
  },
  {
    key: 'visualSunIntensity',
    label: 'Sunlight',
    hint: 'Direct key sun strength across cars and track',
    min: 0.6,
    max: 3.2,
    step: 0.05,
    format: (v) => `${v.toFixed(2)}×`,
  },
  {
    key: 'visualAmbientIntensity',
    label: 'Sky & Shadow Fill',
    hint: 'Lifts shadows and brightens shaded sides of cars',
    min: 0.5,
    max: 2.2,
    step: 0.05,
    format: (v) => `${v.toFixed(2)}×`,
  },
  {
    key: 'visualReflection',
    label: 'Reflections',
    hint: 'Environment sheen on car paint, track, and ocean',
    min: 0.0,
    max: 1.5,
    step: 0.05,
    format: (v) => (v <= 0.01 ? 'Off' : `${Math.round(v * 100)}%`),
  },
  {
    key: 'visualCarMetalness',
    label: 'Car Paint Metallic',
    hint: 'Low = bright enamel toy colors, high = chrome/spectraflame',
    min: 0.0,
    max: 0.85,
    step: 0.02,
    format: (v) => (v <= 0.02 ? 'Enamel (0%)' : `${Math.round(v * 100)}%`),
  },
  {
    key: 'visualCarRoughness',
    label: 'Car Matte / Gloss',
    hint: 'Lower = sharper highlights, higher = soft satin/matte',
    min: 0.12,
    max: 0.85,
    step: 0.02,
    format: (v) =>
      v < 0.28
        ? `Gloss (${Math.round(v * 100)}%)`
        : v > 0.52
          ? `Matte (${Math.round(v * 100)}%)`
          : `Satin (${Math.round(v * 100)}%)`,
  },
  {
    key: 'visualCarClearcoat',
    label: 'Clearcoat Sheen',
    hint: 'Top lacquer reflection layer on die-cast bodies',
    min: 0.0,
    max: 1.0,
    step: 0.05,
    format: (v) => (v <= 0.01 ? 'Off' : `${Math.round(v * 100)}%`),
  },
  {
    key: 'visualTrackOpacity',
    label: 'Clear Track Opacity',
    hint: 'See-through tint density when Clear Plastic Track is on',
    min: 0.15,
    max: 0.85,
    step: 0.02,
    format: (v) => `${Math.round(v * 100)}%`,
  },
  {
    key: 'visualBloom',
    label: 'Glow / Bloom',
    hint: 'Soft highlight halo around bright sunlit accents',
    min: 0.0,
    max: 0.6,
    step: 0.02,
    format: (v) => (v <= 0.005 ? 'Off' : `${Math.round(v * 100)}%`),
  },
];
