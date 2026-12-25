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

export type WheelId = 'chrome-5spoke' | 'gold-mesh' | 'aero-disc' | 'redline';
export type EmergencyGearId = 'none' | 'police' | 'fire' | 'ambulance' | 'hazard';
export type LightbarKind = 'none' | 'police-rb' | 'fire-red' | 'ambulance-rbw' | 'amber-hazard';
export type SirenKind = 'none' | 'police' | 'fire' | 'ambulance';
export type AiRoleId =
  | 'auto'
  | 'racer'
  | 'pursuer'
  | 'evader'
  | 'drifter'
  | 'overtaker'
  | 'aggressive';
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

export type UiTier = 'live' | 'scenes' | 'workshop' | 'garage';
export type CameraMode = 'auto' | 'tv' | 'chase' | 'front' | 'flyby' | 'hood' | 'custom';
export type CameraAnchor = 'pack' | 'lead-car' | 'player-car' | 'track-side';
export type CameraMotion = 'follow' | 'orbit' | 'pass-by';
export type ViewportFraming = 'fill' | '16:9' | '9:16';
export type GraphicsTier = 'ultra' | 'high' | 'medium' | 'tv-low' | 'software';
export type GraphicsQuality = 'ultra' | 'high' | 'medium' | 'tv-low';
export type QualityMode = GraphicsQuality | 'auto';
export type FpsCapSetting = 0 | 30 | 60;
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
export type SimMode = 'race' | 'demo';

export type StageCategory = 'open' | 'enclosed' | 'semi-enclosed';
export type TrackTopology = 'sprint' | 'circuit' | 'endless';
export type ElevationProfile = 'any' | 'downhill' | 'rolling' | 'flat';
export type ConcreteElevation = 'downhill' | 'rolling' | 'flat';
export type TrackStyleId = 'mixed' | 'hill-jumps' | 'stunts' | 'flow' | 'twisty' | 'highway' | 'custom';
export type LengthBucketId = 'short' | 'medium' | 'long' | 'marathon';
export type WidthBucketId = 'single' | 'narrow' | 'medium' | 'wide';
export type FinaleTier = 'natural' | 'assisted' | 'scripted';
export type FinaleBindingMode = 'native' | 'adaptive' | 'none';
export type FilterExpr = string | readonly string[];

export interface AutoCameraBias {
  [shot: string]: number;
}

export interface StageMeta {
  id: string;
  name: string;
  category: StageCategory;
  capabilities: string[];
  defaultLighting: LightingMode;
  allowedTopologies?: FilterExpr;
  allowedElevations?: FilterExpr;
  maxWidth?: string;
  recommendedFinales: string[];
  autoCameraBias?: AutoCameraBias;
  tags: string[];
}

export interface TopologyMeta {
  id: TrackTopology | string;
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
  id: LengthBucketId | string;
  name: string;
  minMeters: number;
  maxMeters: number;
  defaultMeters: number;
}

export interface WidthBucketMeta {
  id: WidthBucketId | string;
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

export interface EventEnvelope {
  stage: FilterExpr;
  topology: FilterExpr;
  trackStyle: FilterExpr;
  length: FilterExpr;
  width: FilterExpr;
  elevation: FilterExpr;
  finale: FilterExpr;
  defaultFinale: string;
  carCount: FilterExpr;
}

export type CastQuotaMode = 'count' | 'range' | 'share' | 'ratio' | 'rest';

export interface EventCastGroup {
  id: string;
  visual: FilterExpr;
  quota: {
    mode: CastQuotaMode;
    count?: number;
    min?: number;
    max?: number;
    share?: number;
    round?: 'round' | 'floor' | 'ceil';
  };
  ai: string;
  modifiers: string[];
  oob?: string;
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

export interface EventMeta {
  id: string;
  name: string;
  topology: TrackTopology;
  tags: string[];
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

export interface FinaleMeta {
  id: string;
  name: string;
  tier: FinaleTier;
  traits: string[];
  nativeCapability: string | null;
  adaptiveRigId: string | null;
  defaultFinaleConfig: Record<string, unknown>;
}

export interface ChassisPhysics {
  mass: number;
  drag: number;
  downforce: number;
  grip: number;
}

export interface AiRoleMeta {
  id: AiRoleId;
  label: string;
  description: string;
  aliases?: string[];
}

export interface CustomFleetSlot {
  name?: string;
  chassis: ChassisId;
  paintHex: string;
  accentHex: string;
  livery: LiveryId;
  wheels?: WheelId;
  emergencyGear: EmergencyGearId;
  preferredRole?: AiRoleId;
  isDriver?: boolean;
}

export interface SavedCarPack {
  id: string;
  name: string;
  description?: string;
  tags?: string[];
  slots: CustomFleetSlot[];
  createdAt: number;
  updatedAt: number;
  authorName?: string;
  sourceCommunityId?: string;
}

export interface CommunityCarPackRecord {
  id: string;
  authorUid: string;
  authorName: string;
  title: string;
  description: string;
  tags: string[];
  likes: number;
  createdAt: number;
  slots: CustomFleetSlot[];
}

export interface ChassisMeta {
  id: ChassisId;
  name: string;
  shortLabel: string;
  note: string;
  category: 'racer' | 'specialty' | string;
  tags: string[];
  physics: ChassisPhysics;
  defaultSlot: CustomFleetSlot;
}

export interface LiveryOptionMeta {
  id: LiveryId;
  label: string;
  styled: boolean;
}

export interface WheelOptionMeta {
  id: WheelId;
  label: string;
}

export interface EmergencyGearMeta {
  id: EmergencyGearId;
  label: string;
  lightbar: LightbarKind;
  sirenKind: SirenKind;
}

export interface PaintSwatchMeta {
  id: string;
  name: string;
  hex: string;
  accent: string;
}

export interface AccentSwatchMeta {
  id: string;
  name: string;
  hex: string;
}

export interface CarTemplate {
  name: string;
  chassis: ChassisId;
  paintHex: string;
  accentHex: string;
  livery: LiveryId;
  wheels: WheelId;
  emergencyGear: EmergencyGearId;
}

export interface CarOptionsCatalog {
  liveries: LiveryOptionMeta[];
  wheels: WheelOptionMeta[];
  emergencyGear: EmergencyGearMeta[];
  palettes: {
    paint: PaintSwatchMeta[];
    accent: AccentSwatchMeta[];
  };
  defaultPlayerCar: CarTemplate;
  rivalCars: CarTemplate[];
  presetPools: Record<string, CarTemplate[]>;
}

export type FleetRecipe =
  | { mode: 'rival-cars' }
  | { mode: 'pool'; pool: string }
  | { mode: 'interleave'; pools: string[]; count: number }
  | { mode: 'cars'; cars: CarTemplate[] };

export interface FleetMeta {
  id: string;
  name: string;
  subtitle: string;
  tags: string[];
  hasSirens: boolean;
  recipe?: FleetRecipe;
  cars?: CarTemplate[];
}

export interface SoundPackMeta {
  id: SoundPackId;
  name: string;
  shortLabel: string;
  description: string;
  tags: string[];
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
  /** Road narrowing / bottleneck band (0 = off, 1..4 = some, 5..8 = more, 9..10 = lots) */
  narrowings: number;
  /** Big multi-lane road holes band (0 = off, 1..4 = some, 5..8 = more, 9..10 = lots) */
  holes: number;
  /** Broken-off side deck & guardrail band (0 = off, 1..4 = some, 5..8 = more, 9..10 = lots) */
  brokenTrack: number;
  /** Target track length in meters (120..1000) */
  lengthMeters: number;
  /** Macro vertical elevation profile ('any' lets Topology/Stage decide) */
  elevationProfile?: ElevationProfile;
}

export interface PhysicsConfig {
  /** World gravity (m/s^2) */
  gravity: number;
  /** Global car weight multiplier */
  carWeight: number;
  /** Rolling friction multiplier */
  rollingResistance: number;
  /** Aerodynamic drag / momentum damping multiplier */
  airDrag: number;
  /** Aerodynamic downforce multiplier */
  downforce: number;
  /** Extra crest/lip stickiness margin */
  crestGrip: number;
  /** Lateral slide damping coefficient */
  lateralDamping: number;
  /** Sideways sliding intensity on angled/banked tracks and curves (0..1) */
  sideSlideScale: number;
  /** Gentle self-steering away from track edges toward an open lane ahead (0..1.5) */
  edgeAvoidance: number;
  /** Deck & body bounce restitution (0.05..0.85) */
  bounceRestitution: number;
  /** Mid-air & landing rotational damping */
  angularDamping: number;
  /** Flip prevention & self-leveling with track slope (0..1) */
  flipPrevention: number;
  /** Physical track side rail height (0.25..1.0) */
  railHeight: number;
  /** Lateral impact speed needed to vault over side rails */
  railVaultThreshold: number;
  /** Keep cars inside track side barriers everywhere except jump gaps */
  preventFallOffTrack: boolean;
  /** Pack clustering rubber-banding (0..1) */
  rubberBanding: number;
  /** Minimum car speed below which catch-up speed burst fires (0 = off) */
  minCarSpeed: number;
  /** Track width in lanes (1..10) */
  trackLanes: number;
  /** Render track decks, loops, and rails in clear translucent plastic */
  clearTrack: boolean;
  /** Human-normalized playback speed multiplier (0.25..1.5, default 1.0) */
  simSpeed: number;
  /** Time-of-day lighting preset */
  lightingMode: LightingMode;
  /** Overall scene brightness / tone-mapping exposure (0.7..1.8) */
  visualExposure: number;
  /** Key sunlight intensity (0.6..3.2) */
  visualSunIntensity: number;
  /** Sky & bounce fill brightness (0.5..2.2) */
  visualAmbientIntensity: number;
  /** Environment reflection strength across cars, glass & ocean (0..1.5) */
  visualReflection: number;
  /** Die-cast car paint metalness (0..0.85) */
  visualCarMetalness: number;
  /** Die-cast car paint roughness (0.12..0.85) */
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

export interface PhysicsProfileMeta {
  id: string;
  name: string;
  description: string;
  tags: string[];
  values: Partial<PhysicsConfig>;
}

export interface LookThemeMeta {
  id: string;
  name: string;
  lightingMode: LightingMode;
  clearTrack: boolean;
  tags: string[];
  values: Partial<PhysicsConfig>;
}

export interface StageRef {
  id: string;
  lighting: LightingMode;
}

export interface EventRef {
  id: string;
  ruleConfig?: Record<string, unknown>;
}

export interface FinaleRef {
  id: string;
  finaleConfig?: Record<string, unknown>;
}

export interface ToyBoxSpec {
  id?: string;
  trackStyleId?: TrackStyleId | string;
  length?: LengthBucketId | string;
  width?: WidthBucketId | string;
  elevation?: ElevationProfile;
  fleetId?: FleetPresetId;
  carCount?: CarCountSetting;
  soundPackId?: SoundPackId;
  physicsProfileId?: string;
  lookThemeId?: string;
  cameraMode?: CameraMode;
  sirenMode?: SirenMode;
  emergencyLightsEnabled?: boolean;
  simSpeed?: number;
  customFleetSlots?: CustomFleetSlot[];
}

export interface ToyBoxMeta {
  id: string;
  name: string;
  description: string;
  tags: string[];
  trackStyleId: TrackStyleId;
  length: LengthBucketId;
  width: WidthBucketId;
  elevation: ElevationProfile;
  fleetId: FleetPresetId;
  carCount: CarCountSetting;
  soundPackId: SoundPackId;
  physicsProfileId: string;
  lookThemeId: string;
  cameraMode: CameraMode;
  sirenMode: SirenMode;
  emergencyLightsEnabled: boolean;
  simSpeed: number;
  customFleetSlots?: CustomFleetSlot[];
}

export type ToyBoxRef = string | ToyBoxSpec;

export interface SceneDefaults {
  windowTintHex: string;
  defaultLookThemeByLighting: Record<LightingMode, string>;
  physics: PhysicsConfig;
  customTrack: CustomTrackConfig;
  customCamera: CustomCameraRig;
  scene: {
    stage: StageRef;
    event: EventRef;
    finale: FinaleRef;
    trackStyleId: TrackStyleId;
    length: LengthBucketId;
    width: WidthBucketId;
    elevation: ElevationProfile;
    fleetId: FleetPresetId;
    carCount: CarCountSetting;
    soundPackId: SoundPackId;
    physicsProfileId: string;
    lookThemeId: string;
    cameraMode: CameraMode;
    sirenMode: SirenMode;
    emergencyLightsEnabled: boolean;
    simSpeed: number;
    lockedSeed: number | null;
    autoVariety: boolean;
    customFleetSlots: CustomFleetSlot[];
  };
}

export interface SceneCatalog {
  schemaVersion: number;
  defaults: SceneDefaults;
  stages: StageMeta[];
  topologies: TopologyMeta[];
  trackStyles: TrackStyleMeta[];
  lengthBuckets: LengthBucketMeta[];
  widthBuckets: WidthBucketMeta[];
  elevations: ElevationMeta[];
  events: EventMeta[];
  finales: FinaleMeta[];
  chassis: ChassisMeta[];
  aiRoles: AiRoleMeta[];
  carOptions: CarOptionsCatalog;
  fleets: FleetMeta[];
  soundPacks: SoundPackMeta[];
  physicsProfiles: PhysicsProfileMeta[];
  lookThemes: LookThemeMeta[];
  toyBoxes: ToyBoxMeta[];
}

export interface SceneOverrides {
  physics?: Partial<PhysicsConfig>;
  customTrack?: Partial<CustomTrackConfig>;
  customCamera?: Partial<CustomCameraRig>;
  customFleetSlots?: CustomFleetSlot[];
  lockedSeed?: number | null;
  autoVariety?: boolean;
}

export interface SceneThumbnailHint {
  accentHex?: string;
  badgeLabel?: string;
  icon?: string;
}

export interface Scene {
  schemaVersion?: number;
  id: string;
  name: string;
  description?: string;
  builtIn?: boolean;
  createdAt?: number;
  stage: StageRef;
  event: EventRef;
  finale: FinaleRef;
  toyBox: ToyBoxRef;
  overrides?: SceneOverrides;
  tags?: string[];
  thumbnailHint?: SceneThumbnailHint;
}

export interface ResolvedScene {
  schemaVersion: number;
  id: string;
  name: string;
  description: string;
  builtIn: boolean;
  createdAt?: number;
  stage: StageRef;
  event: {
    id: string;
    ruleConfig: Record<string, unknown>;
  };
  finale: {
    id: string;
    finaleConfig: Record<string, unknown>;
  };
  toyBoxId: string | null;
  topology: TrackTopology;
  trackStyleId: TrackStyleId;
  length: LengthBucketId;
  width: WidthBucketId;
  elevation: ConcreteElevation;
  fleetId: FleetPresetId;
  carCount: CarCountSetting;
  soundPackId: SoundPackId;
  physicsProfileId: string;
  lookThemeId: string;
  cameraMode: CameraMode;
  sirenMode: SirenMode;
  emergencyLightsEnabled: boolean;
  simSpeed: number;
  lightingMode: LightingMode;
  physics: PhysicsConfig;
  customTrack: CustomTrackConfig;
  customCamera: CustomCameraRig;
  customFleetSlots: CustomFleetSlot[];
  lockedSeed: number | null;
  autoVariety: boolean;
  tags: string[];
  thumbnailHint?: SceneThumbnailHint;
  coercions: string[];
}

export interface SceneComboPatch {
  stageId?: string;
  lighting?: LightingMode;
  eventId?: string;
  finaleId?: string;
  ruleConfig?: Record<string, unknown>;
  finaleConfig?: Record<string, unknown>;
}

export interface CarCustomization {
  name: string;
  chassis: ChassisId;
  paintHex: string;
  accentHex: string;
  livery: LiveryId;
  wheels: WheelId;
  emergencyGear: EmergencyGearId;
  lightbar?: LightbarKind;
  sirenKind?: SirenKind;
}

export type GarageCameraPreset = 'three-quarter' | 'side' | 'top' | 'rear';
export type GarageTransitionDir = 'prev' | 'next' | 'none';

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
  transitionDir?: GarageTransitionDir;
  transitionNonce?: number;
}

export interface CarPhysicsSpec {
  mass: number;
  rollingCoeff: number;
  dragCoeff: number;
  downforceCoeff: number;
  lateralGrip: number;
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
  simMs?: number;
  visMs?: number;
  substeps?: number;
  gpuTier?: string;
  cpuBudget?: string;
}

export interface CommunitySceneRecord {
  id: string;
  authorUid: string;
  authorName: string;
  title: string;
  description: string;
  tags: string[];
  featured: boolean;
  likes: number;
  createdAt: number;
  scene: Scene;
}

export interface CommunityQueryOptions {
  search?: string;
  tag?: string | null;
  featuredOnly?: boolean;
  sortBy?: 'newest' | 'likes';
  limit?: number;
}

export type RemoteCommand =
  | { id: string; type: 'load-scene'; scene: Scene }
  | { id: string; type: 'set-siren'; sirenMode: SirenMode; emergencyLightsEnabled?: boolean }
  | { id: string; type: 'set-camera'; cameraMode: CameraMode }
  | { id: string; type: 'set-speed'; simSpeed: number }
  | { id: string; type: 'set-lighting'; lightingMode: LightingMode }
  | { id: string; type: 'shuffle-track' }
  | { id: string; type: 'toggle-play' }
  | { id: string; type: 'toggle-variety'; enabled: boolean }
  | { id: string; type: 'pulse-siren' }
  | { id: string; type: 'next-scene' }
  | { id: string; type: 'set-sound-pack'; soundPack: SoundPackId }
  | { id: string; type: 'set-quality'; quality: QualityMode }
  | {
      id: string;
      type: 'set-scene-combo';
      stageId?: string;
      lighting?: LightingMode;
      eventId?: string;
      finaleId?: string;
      ruleConfig?: Record<string, unknown>;
      finaleConfig?: Record<string, unknown>;
    };

export interface RemoteRoomState {
  roomCode: string;
  activeSceneName: string;
  activeSceneId: string;
  stageId: string;
  eventId: string;
  finaleId: string;
  fleetId: FleetPresetId;
  cameraMode: CameraMode;
  sirenMode: SirenMode;
  emergencyLightsEnabled: boolean;
  lightingMode: LightingMode;
  soundPack: SoundPackId;
  graphicsQuality?: QualityMode;
  simSpeed: number;
  autoVariety: boolean;
  isPaused: boolean;
  updatedAt: number;
}

export type CloudAvailabilityState = 'unconfigured' | 'offline' | 'ready';
