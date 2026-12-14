import type { PhysicsConfig } from "../types";

export const SIM_GRAVITY = 19.0;

export const DEFAULT_PHYSICS_CONFIG: PhysicsConfig = {
  gravity: SIM_GRAVITY,
  carWeight: 1.35,
  rollingResistance: 0.8,
  airDrag: 0.85,
  downforce: 0.5,
  crestGrip: 24.0,
  lateralDamping: 2.0,
  sideSlideScale: 0.0,
  edgeAvoidance: 0.75,
  bounceRestitution: 0.09,
  angularDamping: 1.6,
  flipPrevention: 0.5,
  railHeight: 0.87,
  railVaultThreshold: 12.5,
  boosterStrength: 1.35,
  rubberBanding: 0.9,
  minCarSpeed: 12.5,
  trackLanes: 7,
  transparentTrack: true,
  transparentLoops: true,
  transparentRails: true,
  simSpeed: 0.78,
  lightingMode: 'day',
  cameraSide: 17.5,
  cameraHeight: 15.0,
  cameraBack: 12.0,
  visualExposure: 1.0,
  visualSunIntensity: 1.55,
  visualAmbientIntensity: 1.5,
  visualReflection: 0.4,
  visualCarMetalness: 0.14,
  visualCarRoughness: 0.38,
  visualCarClearcoat: 0.18,
  visualTrackOpacity: 0.42,
  visualBloom: 0.0,
  visualTrackColor: '#E87A3E',
  visualOceanColor: '#35AEE0',
  visualSkyColor: '#9CD0F5',
};

export const TRACK_WALL_HEIGHT = 0.62;
export const OCEAN_WATER_Y = 0.0;
