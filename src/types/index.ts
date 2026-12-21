export type ChassisId =
  | 'twin-mill'
  | 'apex-proto'
  | 'baja-gt'
  | 'police-cruiser'
  | 'fire-truck'
  | 'ambulance'
  | 'monster-truck'
  | 'santa-camper';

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
  | 'christmas-campers'
  | 'custom';

export type UiTier = 'live' | 'lineup' | 'workshop' | 'garage';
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
export type CarCountSetting = number;
export type SimPace = 'chill' | 'gentle' | 'smooth';
export type SimMode = 'race' | 'demo';
export type StartMode = 'race' | 'show';

export type LocationCategory = 'open' | 'enclosed' | 'semi-enclosed';
export type TrackTopology = 'sprint' | 'circuit' | 'endless' | 'open-ended' | 'closed-circuit' | 'hybrid';
export type ElevationProfile = 'any' | 'downhill' | 'rolling' | 'flat';
export type ConcreteElevation = 'downhill' | 'rolling' | 'flat';
export type TrackStyleId = 'mixed' | 'hill-jumps' | 'stunts' | 'flow' | 'twisty' | 'highway' | 'custom';
export type FinishTier = 'natural' | 'assisted' | 'scripted';
export type FinishBindingMode = 'native' | 'adaptive' | 'none';
export type FilterExpr = string | readonly string[];

export interface AutoCameraBias {
  [shot: string]: number;
}

export interface TopologyMeta {
  id: 'sprint' | 'circuit' | 'endless' | string;
  name: string;
  traits: string[];
  defaultElevation: ConcreteElevation;
  description: string;
}

export interface TrackStyleMeta {
  id: string;
  name: string;
  subtitle: string;
  badge: string;
  traits: string[];
  autoCameraBias: AutoCameraBias;
}

export interface LengthBucketMeta {
  id: string;
  name: string;
  minMeters: number;
  maxMeters: number;
  defaultMeters: number;
}

export interface WidthBucketMeta {
  id: string;
  name: string;
  minLanes: number;
  maxLanes: number;
  defaultLanes: number;
}

export interface ElevationMeta {
  id: ConcreteElevation | string;
  name: string;
  description: string;
}

export interface ChassisTagMeta {
  id: string;
  name: string;
  chassis: ChassisId[];
}

export interface LocationMeta {
  id: string;
  name: string;
  category: LocationCategory;
  capabilities: string[];
  defaultLighting: LightingMode;
  allowedTopologies?: FilterExpr;
  allowedElevations?: FilterExpr;
  maxWidth?: string;
  recommendedFinishes: string[];
  autoCameraBias?: AutoCameraBias;
}

export type StageMeta = LocationMeta;

export interface EventEnvelope {
  stage: FilterExpr;
  topology: FilterExpr;
  trackStyle: FilterExpr;
  length: FilterExpr;
  width: FilterExpr;
  elevation: FilterExpr;
  finish: FilterExpr;
  defaultFinish: string;
  carCount: FilterExpr;
}

export interface EventCastGroup {
  id: string;
  visual: FilterExpr;
  quota: {
    mode: 'exact' | 'range' | 'share' | 'rest';
    count?: number;
    min?: number;
    max?: number;
    share?: number;
  };
  ai: string;
  modifiers: string[];
}

export interface EventTunable {
  key: string;
  label: string;
  type: 'int' | 'float' | 'bool' | 'enum';
  min?: number;
  max?: number;
  default: unknown;
  options?: string[];
}

export interface RaceTypeMeta {
  id: string;
  name: string;
  topology: TrackTopology;
  supportsManualDrive: boolean;
  defaultPlayerGroup?: string;
  envelope: EventEnvelope;
  castGroups: EventCastGroup[];
  placement: string;
  startState: string;
  takeoff: string;
  boundaries: string;
  oob: string;
  collisions: string;
  hazards: string;
  finishTrigger: string;
  periodicElimination: string;
  roundEnd: string;
  scoring: string;
  cameraFocus: string;
  autoCameraBias?: AutoCameraBias;
  hud: string[];
  defaultRuleConfig: Record<string, unknown>;
  tunables: EventTunable[];
}

export type EventMeta = RaceTypeMeta;

export interface FinishTypeMeta {
  id: string;
  name: string;
  tier: FinishTier;
  traits: string[];
  nativeCapability: string | null;
  adaptiveRigId: string | null;
  defaultFinishConfig: Record<string, unknown>;
}

export interface SceneCatalog {
  schemaVersion: number;
  topologies: TopologyMeta[];
  trackStyles: TrackStyleMeta[];
  lengthBuckets: LengthBucketMeta[];
  widthBuckets: WidthBucketMeta[];
  elevations: ElevationMeta[];
  chassisTags: ChassisTagMeta[];
  stages: StageMeta[];
  events: EventMeta[];
  finishes: FinishTypeMeta[];
}

export interface SceneComboPatch {
  locationId?: string;
  raceTypeId?: string;
  finishTypeId?: string;
  ruleConfig?: Record<string, unknown>;
  finishConfig?: Record<string, unknown>;
}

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
  /** Target track length in meters (100..1000) */
  lengthMeters: number;
  /** Ocean finish jump ramp height/angle (0 = chute dive, 1..10 = soaring ocean jump) */
  oceanJump: number;
  /** Macro vertical elevation profile ('any' lets Topology/Stage decide) */
  elevationProfile?: ElevationProfile;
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
  /** Keep cars inside track side barriers everywhere except jump gaps */
  preventFallOffTrack: boolean;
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

export type CarFieldKey =
  | 'chassis'
  | 'paintHex'
  | 'accentHex'
  | 'windowTintHex'
  | 'livery'
  | 'wheels'
  | 'hasSunroof'
  | 'lightbar'
  | 'sirenKind'
  | 'weightBias'
  | 'gripBias'
  | 'downforceBias';

export type BasicFieldMode = 'fixed' | 'random-all';
export type ChassisFieldMode = 'fixed' | 'random-all' | 'random-racers' | 'random-emergency';
export type LiveryFieldMode = 'fixed' | 'random-all' | 'random-styled';
export type LightbarFieldMode = 'fixed' | 'random-all' | 'random-active';
export type SirenFieldMode = 'fixed' | 'random-all' | 'random-active' | 'match-lightbar';
export type CarFieldMode =
  | BasicFieldMode
  | ChassisFieldMode
  | LiveryFieldMode
  | LightbarFieldMode
  | SirenFieldMode;

export interface CarFieldModes {
  chassis?: ChassisFieldMode;
  paintHex?: BasicFieldMode;
  accentHex?: BasicFieldMode;
  windowTintHex?: BasicFieldMode;
  livery?: LiveryFieldMode;
  wheels?: BasicFieldMode;
  hasSunroof?: BasicFieldMode;
  lightbar?: LightbarFieldMode;
  sirenKind?: SirenFieldMode;
  weightBias?: BasicFieldMode;
  gripBias?: BasicFieldMode;
  downforceBias?: BasicFieldMode;
}

export type GarageCameraPreset = 'three-quarter' | 'side' | 'top' | 'rear';

export interface GarageViewOptions {
  lightingMode?: 'day' | 'night';
  cameraPreset?: GarageCameraPreset;
  autoSpin?: boolean;
  lightsActive?: boolean;
  orbitYaw?: number;
  orbitPitch?: number;
  zoomDist?: number;
  viewportBiasX?: number;
  viewportBiasY?: number;
}

export interface CustomFleetSlot {
  chassis: ChassisId;
  paintHex: string;
  accentHex: string;
  livery: LiveryId;
  wheels?: WheelId;
  windowTintHex?: string;
  hasSunroof?: boolean;
  weightBias?: number;
  gripBias?: number;
  downforceBias?: number;
  lightbar: LightbarKind;
  sirenKind: SirenKind;
  name?: string;
  isDriver?: boolean;
  fieldModes?: CarFieldModes;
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
  locationId?: string;
  raceTypeId?: string;
  finishTypeId?: string;
  ruleConfig?: Record<string, unknown>;
  finishConfig?: Record<string, unknown>;
  runMode?: string;
  finishMode?: string;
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
  scoringMode?: string;
  standings: Array<{
    id: string;
    name: string;
    isPlayer: boolean;
    paintHex: string;
    finished: boolean;
    finishTime: number;
    progress: number;
    topSpeedKmh: number;
    score?: number;
    eliminated?: boolean;
    teamId?: string;
    finishReason?: string;
  }>;
}

export interface HudTelemetry {
  hud: string[];
  eventId?: string;
  lapCurrent?: number;
  lapTotal?: number;
  countdownSec?: number;
  leaderScore?: number;
  aliveCount?: number;
  totalCount?: number;
  groupStatus?: Record<string, number>;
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
  | { id: string; type: 'set-quality'; quality: QualityMode }
  | {
      id: string;
      type: 'set-scene-combo';
      locationId?: string;
      raceTypeId?: string;
      finishTypeId?: string;
      ruleConfig?: Record<string, unknown>;
      finishConfig?: Record<string, unknown>;
    };

export interface RemoteRoomState {
  roomCode: string;
  activePresetName: string;
  activePresetId: string;
  locationId?: string;
  raceTypeId?: string;
  finishTypeId?: string;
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
