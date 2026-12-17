export type ChassisId =
  | 'twin-mill'
  | 'apex-proto'
  | 'baja-gt'
  | 'police-cruiser'
  | 'fire-truck'
  | 'ambulance'
  | 'monster-truck';

export type LiveryId =
  | 'clean'
  | 'rally-stripes'
  | 'flames'
  | 'checkered'
  | 'police'
  | 'fire-rescue'
  | 'ambulance';

export type LightbarKind = 'none' | 'police-rb' | 'fire-red' | 'ambulance-rbw' | 'amber-hazard';
export type SirenKind = 'none' | 'police' | 'fire' | 'ambulance';
export type SirenMode = 'off' | 'smart' | 'continuous';
export type LightingMode = 'day' | 'sunset' | 'night';
export type SoundPackId = 'plastic-toy' | 'diecast-metal' | 'real-cars';
export type DriveMode = 'auto' | 'simple' | 'expert';
export type FleetPresetId =
  | 'rainbow'
  | 'police-chase'
  | 'fire-rescue'
  | 'emergency-mix'
  | 'muscle-monster'
  | 'all-police'
  | 'custom';

export type UiTier = 'live' | 'drawer' | 'studio' | 'garage';
export type WheelId = 'chrome-5spoke' | 'gold-mesh' | 'aero-disc' | 'redline';
export type CameraMode = 'auto' | 'tv' | 'chase' | 'front' | 'flyby' | 'hood' | 'custom';
export type CameraAnchor = 'pack' | 'lead-car' | 'player-car' | 'track-side';
export type CameraMotion = 'follow' | 'orbit' | 'pass-by';
export type ViewportFraming = 'fill' | '16:9' | '9:16';
export type GraphicsTier = 'high' | 'medium' | 'tv-low' | 'software';
export type GraphicsQuality = 'high' | 'medium' | 'tv-low';
export type QualityMode = GraphicsQuality | 'auto';
export type GraphicsProfileSource = 'url' | 'saved' | 'auto' | 'software';

export interface CustomCameraRig {
  anchor: CameraAnchor;
  motion: CameraMotion;
  side: number;       // -18..18 m
  height: number;     // 1.5..24 m
  back: number;       // -16..24 m
  fov: number;        // 28..78 deg
  orbitSpeed: number; // -2.0..2.0 rad/s
  lookAhead: number;  // 0..18 m
}

export type GamePhase = 'title' | 'garage' | 'playing' | 'paused' | 'gameover';
export type LoopCountSetting = 'random' | 0 | 1 | 2 | 3 | 5 | 'endless';
export type CarCountSetting = number;
export type SimPace = 'chill' | 'gentle' | 'smooth';
export type SimMode = 'race' | 'demo';
export type StartMode = 'race' | 'show';

export interface CustomTrackConfig {
  /** Steep downhill slopes / plunges (0..10) */
  slopes: number;
  /** Fast straightaways (0..10) */
  straights: number;
  /** Rolling camelback hills (0..10) */
  hills: number;
  /** Sky jumps & gap ramps (0..10) */
  jumps: number;
  /** Vertical 360° loops (0..10) */
  loops: number;
  /** Banked curves & S-chicanes (0..10) */
  turns: number;
  /** Descending spiral helixes (0..10) */
  helixes: number;
  /** Flywheel booster gates (0..10) */
  boosters: number;
  /** Target track length in meters (100..650) */
  lengthMeters: number;
  /** Ocean finish jump ramp height/angle (0 = chute dive, 1..10 = soaring ocean jump) */
  oceanJump: number;
}

export interface PhysicsConfig {
  /** World gravity (m/s^2), default 21.5 */
  gravity: number;
  /** Global car weight multiplier, default 1.0 */
  carWeight: number;
  /** Rolling friction multiplier, default 1.0 */
  rollingResistance: number;
  /** Aerodynamic drag / momentum damping multiplier, default 1.0 */
  airDrag: number;
  /** Aerodynamic downforce multiplier, default 1.0 */
  downforce: number;
  /** Extra crest/lip stickiness margin (0 = pure real-life), default 8.5 */
  crestGrip: number;
  /** Lateral slide damping coefficient, default 1.2 */
  lateralDamping: number;
  /** Sideways sliding intensity on angled/banked tracks and curves (0 = none, 1 = real-life), default 0.55 */
  sideSlideScale: number;
  /** Gentle self-steering away from track edges toward an open lane ahead (0 = off, 1.5 = strong), default 0.45 */
  edgeAvoidance: number;
  /** Deck & body bounce restitution (0.05..0.85), default 0.42 */
  bounceRestitution: number;
  /** Mid-air & landing rotational damping, default 0.55 */
  angularDamping: number;
  /** Flip prevention & self-leveling with track slope (0 = regular physics, 1 = 100% no flipping), default 0.0 */
  flipPrevention: number;
  /** Physical orange track side rail height (0.25..1.0), default 0.62 */
  railHeight: number;
  /** Lateral impact speed needed to vault over side rails, default 13.2 */
  railVaultThreshold: number;
  /** Booster target speed multiplier, default 1.0 */
  boosterStrength: number;
  /** Pack clustering rubber-banding (0 = none at all, 1 = 100% tightly clustered), default 0.55 */
  rubberBanding: number;
  /** Minimum car speed below which catch-up speed burst fires (0 = off), default 8.0 */
  minCarSpeed: number;
  /** Track width in lanes (1..10), default 2 */
  trackLanes: number;
  /** Render main track floor deck in clear translucent plastic so cars and ocean pop cleanly */
  transparentTrack: boolean;
  /** Render loop-the-loop decks in clear translucent plastic so cars stay visible at the top */
  transparentLoops: boolean;
  /** Render side guardrails/fences in clear translucent plastic so cars stay visible behind rails */
  transparentRails: boolean;
  /** Unified simulation speed scale (0.35..1.4), default 0.78 */
  simSpeed: number;
  /** Time-of-day lighting preset */
  lightingMode: LightingMode;
  /** Camera X-axis offset relative to track (negative = left, 0 = centered, positive = right), default 6.5 */
  cameraSide: number;
  /** Camera Y-axis height above cars/track (1.5..24.0 m), default 7.0 */
  cameraHeight: number;
  /** Camera Z-axis depth along track (positive = behind, 0 = side-on, negative = in front), default 4.4 */
  cameraBack: number;
  /** Overall scene brightness / tone-mapping exposure (0.7..1.8) */
  visualExposure: number;
  /** Key sunlight intensity (0.6..3.2) */
  visualSunIntensity: number;
  /** Sky & bounce fill brightness (0.5..2.2) */
  visualAmbientIntensity: number;
  /** Environment reflection strength across cars, glass & ocean (0..1.5) */
  visualReflection: number;
  /** Die-cast car paint metalness (0 = bright enamel, 0.85 = chrome-metallic) */
  visualCarMetalness: number;
  /** Die-cast car paint roughness (0.12 = glossy, 0.85 = matte) */
  visualCarRoughness: number;
  /** Clearcoat glossy top layer on car paint (0..1) */
  visualCarClearcoat: number;
  /** Translucent clear-plastic track deck opacity (0.15..0.85) */
  visualTrackOpacity: number;
  /** Selective glow/bloom intensity on lights & flames (0..0.6) */
  visualBloom: number;
  /** Track deck & guardrail hex tint */
  visualTrackColor: string;
  /** Ocean water surface hex tint */
  visualOceanColor: string;
  /** Daylight sky & horizon hex tint */
  visualSkyColor: string;
}

export type PhysicsSectionId = 'speed' | 'physics' | 'grip' | 'track' | 'camera' | 'visuals';

export interface PhysicsPreset {
  id: string;
  name: string;
  config: PhysicsConfig;
  recommendedStyle?: string;
  builtIn?: boolean;
  savedAt?: number;
}

export interface SectionPreset {
  id: string;
  section: PhysicsSectionId;
  name: string;
  values: Partial<PhysicsConfig>;
  recommendedStyle?: string;
  builtIn?: boolean;
  savedAt?: number;
}

export interface SectionedSaveFile {
  app: 'apex-diecast-physics';
  version: 2;
  exportedAt: string;
  sections: Partial<Record<PhysicsSectionId, Partial<PhysicsConfig>>>;
}

export interface Vec3 {
  x: number;
  y: number;
  z: number;
}

export interface CarCustomization {
  name: string;
  chassis: ChassisId;
  paintHex: string;
  accentHex: string;
  livery: LiveryId;
  wheels: WheelId;
  windowTintHex: string;
  hasSunroof: boolean;
  /** 0..1: 0 = ultra-light, 1 = heavy die-cast */
  weightBias: number;
  /** 0..1: 0 = low-friction bearings, 1 = high-grip rubber */
  gripBias: number;
  /** 0..1: 0 = low-drag wedge, 1 = high-downforce wing */
  downforceBias: number;
  lightbar?: LightbarKind;
  sirenKind?: SirenKind;
}

export interface CustomFleetSlot {
  chassis: ChassisId;
  paintHex: string;
  accentHex: string;
  livery: LiveryId;
  lightbar: LightbarKind;
  sirenKind: SirenKind;
  name?: string;
}

export interface ShowPresetThumbnailHint {
  accentHex?: string;
  badgeLabel?: string;
  icon?: string;
}

export interface ShowPreset {
  schemaVersion?: number;
  id: string;
  name: string;
  description?: string;
  builtIn?: boolean;
  createdAt?: number;
  trackStyleId: string;
  customTrack: CustomTrackConfig;
  carCount: CarCountSetting;
  startMode: StartMode;
  fleetId: FleetPresetId;
  customFleetSlots: CustomFleetSlot[];
  simSpeed: number;
  sirenMode: SirenMode;
  emergencyLightsEnabled: boolean;
  cameraMode: CameraMode;
  customCamera: CustomCameraRig;
  lightingMode: LightingMode;
  soundPack?: SoundPackId;
  physics: PhysicsConfig;
  lockedSeed: number | null;
  autoVariety?: boolean;
  tags?: string[];
  runMode?: string;
  finishMode?: string;
  locationId?: string;
  thumbnailHint?: ShowPresetThumbnailHint;
}

export interface CarPhysicsSpec {
  mass: number;
  rollingCoeff: number;
  dragCoeff: number;
  downforceCoeff: number;
  lateralGrip: number;
  boosterEfficiency: number;
}

export interface TrackSample {
  s: number;
  pos: Vec3;
  tangent: Vec3;
  normal: Vec3;
  right: Vec3;
  curvatureNormal: number;
  curvatureLateral: number;
  bankAngle: number;
  halfWidth: number;
  isGap: boolean;
  isLoop: boolean;
  isBooster: boolean;
  boosterTargetSpeed: number;
  segmentIndex: number;
}

export interface BoosterPlacement {
  id: string;
  sStart: number;
  sEnd: number;
  sMid: number;
  targetSpeed: number;
  power: number;
}

export interface LoopPlacement {
  sStart: number;
  sEnd: number;
  center: Vec3;
  radius: number;
  normalAxis: Vec3;
  tangentEntry: Vec3;
  lateralShift: number;
}

export interface OceanSplashZone {
  center: Vec3; // finish landing focus point on water y = 0
  radius: number;
  waterLevel: number;
  entryForward: Vec3;
}

export interface TrackChunkSlice {
  id: number;
  sStart: number;
  sEnd: number;
  sampleStartIndex: number;
  sampleEndIndex: number;
  boosterStartIndex: number;
  boosterEndIndex: number;
  loopStartIndex: number;
  loopEndIndex: number;
}

export interface TrackCourse {
  id: string;
  name: string;
  subtitle: string;
  difficulty: 'Beginner' | 'Intermediate' | 'Pro';
  parTimeSec: number;
  totalLength: number;
  trackHalfWidth: number;
  trackLanes: number;
  startGateS: number;
  samples: TrackSample[];
  boosters: BoosterPlacement[];
  loops: LoopPlacement[];
  checkpoints: number[];
  startElevation: number;
  loopCount: number;
  jumpCount: number;
  /** Finish splashdown zone on the surrounding ocean (waterLevel = 0) */
  splashZone: OceanSplashZone;
  /** True for endless on-the-fly streaming Demo Track Mode (no water, no finish!) */
  isEndlessDemo?: boolean;
  /** Internal streaming cursor state for on-the-fly Demo Track generation */
  streamCursor?: {
    pos: Vec3;
    yaw: number;
    s: number;
    segmentIndex: number;
    rngState: number;
    chunkId: number;
    style: string;
    lastFeature: string | null;
    customTrack?: CustomTrackConfig;
  };
  /** Track chunks created during endless Demo streaming */
  chunks?: TrackChunkSlice[];
  seed?: number;
  isProcedural?: boolean;
}

export interface ControlInput {
  steer: number;
  tuck?: boolean;
  throttle?: number;
  brake: boolean;
  airPitch?: number;
}

export interface RacerState {
  id: string;
  name: string;
  isPlayer: boolean;
  customization: CarCustomization;
  spec: CarPhysicsSpec;
  // Track-relative kinematics
  s: number;
  lateral: number;
  lateralVel: number;
  speed: number;
  // 3D world kinematics (unclamped ballistic jumps, falls, pull-back respawn, water splashdown)
  airborne: boolean;
  airTime: number;
  loopDetached: boolean;
  inOcean: boolean;
  oceanTimer: number;
  justSplashedOcean: boolean;
  hiddenForRespawn: boolean;
  waitingToStart?: boolean;
  spawnPopTimer: number;
  respawning: boolean;
  respawnProgress: number;
  respawnStartPos: Vec3;
  respawnTargetS: number;
  justRespawned: boolean;
  divingToOcean: boolean;
  inWater: boolean;
  waterAge: number;
  justSplashed: boolean;
  pos: Vec3;
  vel: Vec3;
  forward: Vec3;
  up: Vec3;
  right: Vec3;
  pitchOffset: number;
  rollOffset: number;
  yawOffset: number;
  pitchVel: number;
  rollVel: number;
  yawVel: number;
  normalOffset: number;
  normalVel: number;
  bounceCount: number;
  wheelSpin: number;
  // Telemetry & gameplay
  gForce: number;
  peakGForce: number;
  topSpeed: number;
  inBooster: boolean;
  drafting: boolean;
  rubberBandActive: boolean;
  kineticCharge: number;
  wallScrub: number;
  justBoosted: boolean;
  justLandedImpact: number;
  stallTimer: number;
  // Progress
  finished: boolean;
  finishTime: number;
  checkpointIndex: number;
  // AI personality
  aiLaneTarget: number;
  aiSkill: number;
  aiLaneTimer: number;
}

export interface RaceSnapshot {
  courseId: string;
  courseName: string;
  playerRank: number;
  totalRacers: number;
  playerFinishTime: number;
  personalBestTime: number | null;
  isNewBest: boolean;
  topSpeedKmh: number;
  peakGForce: number;
  standings: Array<{
    id: string;
    name: string;
    isPlayer: boolean;
    paintHex: string;
    finished: boolean;
    finishTime: number;
    progress: number;
    topSpeedKmh: number;
  }>;
}

export interface RenderDiagnostics {
  fps: number;
  tier: GraphicsTier;
  isWebGl2: boolean;
  gpuRenderer: string;
  canvasWidth: number;
  canvasHeight: number;
  drawCalls: number;
  triangles: number;
  maxFps: number;
}

export interface CommunityShowRecord {
  id: string;
  authorUid: string;
  authorName: string;
  title: string;
  description: string;
  tags: string[];
  featured: boolean;
  likes: number;
  createdAt: number;
  preset: ShowPreset;
}

export interface CommunityQueryOptions {
  search?: string;
  tag?: string | null;
  featuredOnly?: boolean;
  sortBy?: 'newest' | 'likes';
  limit?: number;
}

export type RemoteCommand =
  | { id: string; type: 'load-preset'; preset: ShowPreset }
  | { id: string; type: 'set-siren'; sirenMode: SirenMode; emergencyLightsEnabled?: boolean }
  | { id: string; type: 'set-camera'; cameraMode: CameraMode }
  | { id: string; type: 'set-speed'; simSpeed: number }
  | { id: string; type: 'set-lighting'; lightingMode: LightingMode }
  | { id: string; type: 'shuffle-track' }
  | { id: string; type: 'toggle-play' }
  | { id: string; type: 'toggle-variety'; enabled: boolean }
  | { id: string; type: 'pulse-siren' }
  | { id: string; type: 'next-show' }
  | { id: string; type: 'set-sound-pack'; soundPack: SoundPackId }
  | { id: string; type: 'set-quality'; quality: QualityMode };

export interface RemoteRoomState {
  roomCode: string;
  activePresetName: string;
  activePresetId: string;
  fleetId: FleetPresetId;
  cameraMode: CameraMode;
  sirenMode: SirenMode;
  emergencyLightsEnabled: boolean;
  lightingMode: LightingMode;
  soundPack?: SoundPackId;
  graphicsQuality?: QualityMode;
  simSpeed: number;
  autoVariety: boolean;
  isPaused: boolean;
  updatedAt: number;
}

export type CloudAvailabilityState = 'unconfigured' | 'offline' | 'ready';
