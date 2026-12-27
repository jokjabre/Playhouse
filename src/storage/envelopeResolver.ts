import type {
  ConcreteElevation,
  ElevationProfile,
  EventMeta,
  FilterExpr,
  FinaleMeta,
  LengthBucketId,
  ResolvedScene,
  SceneCatalog,
  StageMeta,
  TrackConfig,
  TrackStyleId,
  TrackStyleMeta,
  TrackTopology,
  TrackTypeMeta,
  WidthBucketId,
} from '../types';
import {
  BASE_CAR_WIDTH_M,
  clampCarWidthMeters,
  getCarSizeBucketForWidth,
  getLengthBucketForMeters,
  getWidthBucketForMeters,
  MAX_TRACK_WIDTH_M,
  MIN_CAR_CLEARANCE_FACTOR,
  MIN_TRACK_WIDTH_M,
} from './sceneCatalog';

export interface FilterCandidate {
  id: string;
  traits?: readonly string[];
  orderIndex?: number;
}

export interface ParsedRange {
  min: number | null;
  max: number | null;
}

function parseListItems(raw: string): string[] {
  return raw
    .split(',')
    .map((s) => s.trim())
    .filter((s) => s.length > 0);
}

export function parseOrderedRange(expr: string): ParsedRange | null {
  const trimmed = expr.trim();
  const idx = trimmed.indexOf('..');
  if (idx === -1) return null;
  const left = trimmed.slice(0, idx).trim();
  const right = trimmed.slice(idx + 2).trim();
  const minVal = left.length > 0 ? Number(left) : null;
  const maxVal = right.length > 0 ? Number(right) : null;
  if (minVal !== null && !Number.isFinite(minVal)) return null;
  if (maxVal !== null && !Number.isFinite(maxVal)) return null;
  return { min: minVal, max: maxVal };
}

function resolveOrderToken(token: string, orderIds?: readonly string[]): number | null {
  if (token.length === 0) return null;
  const asNum = Number(token);
  if (Number.isFinite(asNum)) return asNum;
  if (!orderIds) return null;
  const idx = orderIds.indexOf(token);
  return idx >= 0 ? idx : null;
}

/**
 * Evaluates a universal catalog filter expression against a candidate item.
 * Supports: `any`, exact string/array, `any(t1, t2)` (must match ALL listed traits),
 * `not [a, b]`, and ordered ranges (`a..b`, `a..`, `..b`).
 */
export function matchesFilter(
  expr: FilterExpr | undefined | null,
  candidate: FilterCandidate,
  orderIds?: readonly string[],
): boolean {
  if (expr === undefined || expr === null) return true;

  if (typeof expr !== 'string') {
    if (expr.length === 0) return true;
    return expr.includes(candidate.id);
  }

  const trimmed = expr.trim();
  if (trimmed.length === 0 || trimmed === 'any') return true;

  if (trimmed.startsWith('any(') && trimmed.endsWith(')')) {
    const requiredTraits = parseListItems(trimmed.slice(4, -1));
    if (requiredTraits.length === 0) return true;
    const traits = candidate.traits ?? [];
    return requiredTraits.every((t) => traits.includes(t));
  }

  if (trimmed.startsWith('not [') && trimmed.endsWith(']')) {
    const excluded = parseListItems(trimmed.slice(5, -1));
    return !excluded.includes(candidate.id);
  }

  if (trimmed.startsWith('[') && trimmed.endsWith(']')) {
    const allowed = parseListItems(trimmed.slice(1, -1));
    return allowed.length === 0 || allowed.includes(candidate.id);
  }

  const dotIdx = trimmed.indexOf('..');
  if (dotIdx >= 0) {
    const left = trimmed.slice(0, dotIdx).trim();
    const right = trimmed.slice(dotIdx + 2).trim();
    const lo = resolveOrderToken(left, orderIds);
    const hi = resolveOrderToken(right, orderIds);
    const val =
      candidate.orderIndex !== undefined
        ? candidate.orderIndex
        : orderIds
          ? orderIds.indexOf(candidate.id)
          : Number(candidate.id);
    if (!Number.isFinite(val) || val < 0) return false;
    if (lo !== null && val < lo) return false;
    if (hi !== null && val > hi) return false;
    return true;
  }

  return candidate.id === trimmed;
}

export function matchesNumericRange(expr: FilterExpr | undefined | null, value: number): boolean {
  if (expr === undefined || expr === null) return true;
  if (typeof expr !== 'string') {
    return expr.some((v) => Number(v) === value);
  }
  const trimmed = expr.trim();
  if (trimmed.length === 0 || trimmed === 'any') return true;
  const range = parseOrderedRange(trimmed);
  if (range) {
    if (range.min !== null && value < range.min) return false;
    if (range.max !== null && value > range.max) return false;
    return true;
  }
  const exact = Number(trimmed);
  return Number.isFinite(exact) ? value === exact : true;
}

export function clampNumberToRange(
  expr: FilterExpr | undefined | null,
  value: number,
  fallbackMin: number,
  fallbackMax: number,
): number {
  let lo = fallbackMin;
  let hi = fallbackMax;
  if (typeof expr === 'string') {
    const range = parseOrderedRange(expr);
    if (range) {
      if (range.min !== null) lo = Math.max(lo, range.min);
      if (range.max !== null) hi = Math.min(hi, range.max);
    }
  }
  return Math.max(lo, Math.min(hi, value));
}

export function deriveTrackTraits(trackConfig: TrackConfig): string[] {
  const traits: string[] = [];
  if (trackConfig.jumps > 0) {
    traits.push('has-jumps', 'has-gaps');
  }
  if (trackConfig.loops > 0) {
    traits.push('has-loops');
  }
  if (trackConfig.turns > 0 || trackConfig.helixes > 0) {
    traits.push('has-turns');
  }
  if (trackConfig.turns >= 7) {
    traits.push('tight-turns');
  }
  if (trackConfig.jumps === 0 && trackConfig.loops === 0) {
    traits.push('continuous-road');
  }
  if (trackConfig.straights >= 6) {
    traits.push('high-speed');
  }
  return traits;
}

export function getLengthOrderIds(catalog: Readonly<SceneCatalog>): string[] {
  return catalog.lengthBuckets.map((b) => b.id);
}

export function getWidthOrderIds(catalog: Readonly<SceneCatalog>): string[] {
  return catalog.widthBuckets.map((b) => b.id);
}

export function findLengthBucket(lengthMeters: number, catalog: Readonly<SceneCatalog>) {
  return getLengthBucketForMeters(lengthMeters, catalog);
}

export function findWidthBucket(widthMeters: number, catalog: Readonly<SceneCatalog>) {
  return getWidthBucketForMeters(widthMeters, catalog);
}

export function isStageAllowedForEvent(
  stageMeta: StageMeta | undefined,
  eventMeta: EventMeta | undefined,
  catalog: Readonly<SceneCatalog>,
): boolean {
  if (!stageMeta || !eventMeta) return true;
  if (!matchesFilter(eventMeta.envelope.stage, { id: stageMeta.id, traits: stageMeta.capabilities })) {
    return false;
  }
  const topologyMeta = catalog.topologies.find((t) => t.id === eventMeta.topology);
  if (
    stageMeta.allowedTopologies &&
    !matchesFilter(stageMeta.allowedTopologies, {
      id: eventMeta.topology,
      traits: topologyMeta?.traits,
    })
  ) {
    return false;
  }
  return true;
}

export function isTrackTypeAllowed(
  trackTypeMeta: TrackTypeMeta | undefined,
  eventMeta: EventMeta | undefined,
  catalog: Readonly<SceneCatalog>,
): boolean {
  if (!trackTypeMeta || !eventMeta) return true;
  if (
    eventMeta.envelope.trackType &&
    !matchesFilter(eventMeta.envelope.trackType, {
      id: trackTypeMeta.id,
      traits: trackTypeMeta.traits,
    })
  ) {
    return false;
  }
  const topologyMeta = catalog.topologies.find((t) => t.id === eventMeta.topology);
  if (
    trackTypeMeta.allowedTopologies &&
    !matchesFilter(trackTypeMeta.allowedTopologies, {
      id: eventMeta.topology,
      traits: topologyMeta?.traits,
    })
  ) {
    return false;
  }
  return true;
}

export function isTrackStyleAllowedForTrack(
  styleId: string,
  trackTypeMeta: TrackTypeMeta | undefined,
  catalog: Readonly<SceneCatalog>,
  trackConfig?: TrackConfig,
): boolean {
  if (!trackTypeMeta || !trackTypeMeta.allowedTrackStyles) return true;
  if (styleId === 'custom') {
    const traits = trackConfig ? deriveTrackTraits(trackConfig) : [];
    return matchesFilter(trackTypeMeta.allowedTrackStyles, { id: 'custom', traits });
  }
  const style = catalog.trackStyles.find((s) => s.id === styleId);
  if (!style) return false;
  return matchesFilter(trackTypeMeta.allowedTrackStyles, { id: style.id, traits: style.traits });
}

export function isTrackStyleAllowed(
  styleId: string,
  eventMeta: EventMeta | undefined,
  catalog: Readonly<SceneCatalog>,
  trackConfig?: TrackConfig,
  trackTypeMeta?: TrackTypeMeta,
): boolean {
  if (!isTrackStyleAllowedForTrack(styleId, trackTypeMeta, catalog, trackConfig)) {
    return false;
  }
  if (!eventMeta) return true;
  if (styleId === 'custom') {
    const traits = trackConfig ? deriveTrackTraits(trackConfig) : [];
    return matchesFilter(eventMeta.envelope.trackStyle, { id: 'custom', traits });
  }
  const style = catalog.trackStyles.find((s) => s.id === styleId);
  if (!style) return false;
  return matchesFilter(eventMeta.envelope.trackStyle, { id: style.id, traits: style.traits });
}

export function isFinaleAllowed(
  finale: FinaleMeta,
  eventMeta: EventMeta | undefined,
): boolean {
  if (!eventMeta) return true;
  return matchesFilter(eventMeta.envelope.finale, { id: finale.id, traits: finale.traits });
}

export function isElevationAllowed(
  elevation: ElevationProfile,
  eventMeta: EventMeta | undefined,
  stageMeta: StageMeta | undefined,
  trackTypeMeta?: TrackTypeMeta,
): boolean {
  if (elevation === 'any') return true;
  if (eventMeta && !matchesFilter(eventMeta.envelope.elevation, { id: elevation })) return false;
  if (stageMeta && !matchesFilter(stageMeta.allowedElevations, { id: elevation })) return false;
  if (trackTypeMeta && !matchesFilter(trackTypeMeta.allowedElevations, { id: elevation })) {
    return false;
  }
  return true;
}

export function getAllowedStageIds(
  eventMeta: EventMeta | undefined,
  catalog: Readonly<SceneCatalog>,
): string[] {
  return catalog.stages
    .filter((stage) => isStageAllowedForEvent(stage, eventMeta, catalog))
    .map((stage) => stage.id);
}

export function getAllowedEventIdsForStage(
  stageMeta: StageMeta | undefined,
  catalog: Readonly<SceneCatalog>,
): string[] {
  return catalog.events
    .filter((event) => isStageAllowedForEvent(stageMeta, event, catalog))
    .map((event) => event.id);
}

export function getAllowedFinaleIds(
  eventMeta: EventMeta | undefined,
  catalog: Readonly<SceneCatalog>,
): string[] {
  return catalog.finales.filter((f) => isFinaleAllowed(f, eventMeta)).map((f) => f.id);
}

export function getAllowedTrackStyleIds(
  eventMeta: EventMeta | undefined,
  catalog: Readonly<SceneCatalog>,
  trackTypeMeta?: TrackTypeMeta,
): string[] {
  return catalog.trackStyles
    .filter((s) => isTrackStyleAllowed(s.id, eventMeta, catalog, undefined, trackTypeMeta))
    .map((s) => s.id);
}

export function getAllowedElevations(
  eventMeta: EventMeta | undefined,
  stageMeta: StageMeta | undefined,
  catalog: Readonly<SceneCatalog>,
  trackTypeMeta?: TrackTypeMeta,
): ConcreteElevation[] {
  return catalog.elevations
    .map((e) => e.id as ConcreteElevation)
    .filter((id) => isElevationAllowed(id, eventMeta, stageMeta, trackTypeMeta));
}

export interface EnvelopeInput {
  stageId: string;
  trackTypeId: string;
  eventId: string;
  finaleId: string;
  trackStyleId: string;
  carCount: number;
  carWidthMeters?: number;
  trackOverrides: TrackConfig;
  widthMeters: number;
}

export interface CoercedEnvelopeResult {
  stageId: string;
  trackTypeId: string;
  eventId: string;
  topology: TrackTopology;
  finaleId: string;
  trackStyleId: TrackStyleId;
  elevation: ConcreteElevation;
  lengthMeters: number;
  lengthBucketId: LengthBucketId;
  widthMeters: number;
  widthBucketId: WidthBucketId;
  carWidthMeters: number;
  carSizeBucketId: string;
  carCount: number;
  coercions: string[];
}

function toEnvelopeInput(input: EnvelopeInput | ResolvedScene): EnvelopeInput {
  if ('stage' in input) {
    return {
      stageId: input.stage.id,
      trackTypeId: input.track.id,
      eventId: input.event.id,
      finaleId: input.finale.id,
      trackStyleId: input.track.style,
      carCount: input.carCount,
      carWidthMeters: input.carWidthMeters,
      trackOverrides: input.trackOverrides,
      widthMeters: input.track.widthMeters,
    };
  }
  return input;
}

function roundCm(val: number): number {
  return Math.round(val * 100) / 100;
}

/**
 * Non-destructively coerces a scene's settings into the active Event + Stage + TrackType envelope
 * and guarantees cars always fit inside the track width (`widthMeters >= carWidthMeters * 1.35`).
 */
export function resolveSceneEnvelope(
  rawInput: EnvelopeInput | ResolvedScene,
  catalog: Readonly<SceneCatalog>,
): CoercedEnvelopeResult {
  const input = toEnvelopeInput(rawInput);
  const coercions: string[] = [];

  let stage = catalog.stages.find((s) => s.id === input.stageId) ?? catalog.stages[0];
  if (stage.id !== input.stageId && input.stageId) {
    coercions.push(`stage:${input.stageId}->${stage.id}`);
  }

  let event = catalog.events.find((e) => e.id === input.eventId) ?? catalog.events[0];
  if (event.id !== input.eventId && input.eventId) {
    coercions.push(`event:${input.eventId}->${event.id}`);
  }

  // Enforce stage capabilities and stage.allowedTopologies against event
  if (!isStageAllowedForEvent(stage, event, catalog)) {
    const compatibleStage = catalog.stages.find((s) => isStageAllowedForEvent(s, event, catalog));
    if (compatibleStage) {
      coercions.push(`stage:${stage.id}->${compatibleStage.id}`);
      stage = compatibleStage;
    } else {
      const compatibleEvent = catalog.events.find((e) => isStageAllowedForEvent(stage, e, catalog));
      if (compatibleEvent) {
        coercions.push(`event:${event.id}->${compatibleEvent.id}`);
        event = compatibleEvent;
      }
    }
  }

  // Track type coercion against event & topology
  let trackType =
    catalog.trackTypes.find((t) => t.id === input.trackTypeId) ?? catalog.trackTypes[0];
  if (trackType.id !== input.trackTypeId && input.trackTypeId) {
    coercions.push(`trackType:${input.trackTypeId}->${trackType.id}`);
  }
  if (!isTrackTypeAllowed(trackType, event, catalog)) {
    const compatibleTrack = catalog.trackTypes.find((t) => isTrackTypeAllowed(t, event, catalog));
    if (compatibleTrack) {
      coercions.push(`trackType:${trackType.id}->${compatibleTrack.id}`);
      trackType = compatibleTrack;
    }
  }

  const topologyMeta = catalog.topologies.find((t) => t.id === event.topology) ?? catalog.topologies[0];

  // Finale coercion
  let finaleMeta = catalog.finales.find((f) => f.id === input.finaleId);
  if (!finaleMeta || !isFinaleAllowed(finaleMeta, event)) {
    const fallbackId = event.envelope.defaultFinale || catalog.defaults.scene.finale.id;
    finaleMeta =
      catalog.finales.find((f) => f.id === fallbackId && isFinaleAllowed(f, event)) ??
      catalog.finales.find((f) => isFinaleAllowed(f, event)) ??
      catalog.finales[0];
    coercions.push(`finale:${input.finaleId || 'unset'}->${finaleMeta.id}`);
  }

  // Track style coercion (must satisfy BOTH Event and TrackType)
  let trackStyleId = (input.trackStyleId || catalog.defaults.scene.track.style) as TrackStyleId;
  if (trackStyleId !== 'custom') {
    const style = catalog.trackStyles.find((s) => s.id === trackStyleId);
    if (!style || !isTrackStyleAllowed(style.id, event, catalog, input.trackOverrides, trackType)) {
      const compatible = catalog.trackStyles.find((s) =>
        isTrackStyleAllowed(s.id, event, catalog, input.trackOverrides, trackType),
      );
      const nextId = (compatible?.id ?? catalog.defaults.scene.track.style) as TrackStyleId;
      coercions.push(`trackStyle:${trackStyleId}->${nextId}`);
      trackStyleId = nextId;
    }
  } else if (!isTrackStyleAllowed('custom', event, catalog, input.trackOverrides, trackType)) {
    const compatible: TrackStyleMeta | undefined = catalog.trackStyles.find((s) =>
      isTrackStyleAllowed(s.id, event, catalog, input.trackOverrides, trackType),
    );
    const nextId = (compatible?.id ?? 'flow') as TrackStyleId;
    coercions.push(`trackStyle:custom->${nextId}`);
    trackStyleId = nextId;
  }

  // Elevation coercion
  const requestedElev = (input.trackOverrides.elevationProfile ?? 'any') as ElevationProfile;
  const allowedElevations = getAllowedElevations(event, stage, catalog, trackType);
  let elevation: ConcreteElevation = topologyMeta.defaultElevation;
  if (requestedElev !== 'any' && allowedElevations.includes(requestedElev)) {
    elevation = requestedElev;
  } else if (allowedElevations.length > 0 && !allowedElevations.includes(elevation)) {
    elevation = allowedElevations[0];
  }
  if (requestedElev !== 'any' && requestedElev !== elevation) {
    coercions.push(`elevation:${requestedElev}->${elevation}`);
  }

  // Length coercion
  const lengthOrder = getLengthOrderIds(catalog);
  const allowedLengths = catalog.lengthBuckets.filter((b) =>
    matchesFilter(event.envelope.length, { id: b.id }, lengthOrder),
  );
  const minLen = allowedLengths.length > 0 ? allowedLengths[0].minMeters : 120;
  const maxLen = allowedLengths.length > 0 ? allowedLengths[allowedLengths.length - 1].maxMeters : 1000;
  const lengthMeters = Math.round(Math.max(minLen, Math.min(maxLen, input.trackOverrides.lengthMeters)));
  if (lengthMeters !== input.trackOverrides.lengthMeters) {
    coercions.push(`length:${input.trackOverrides.lengthMeters}->${lengthMeters}`);
  }
  let matchedBucket = findLengthBucket(lengthMeters, catalog);
  if (matchedBucket && !allowedLengths.some((b) => b.id === matchedBucket!.id)) {
    matchedBucket =
      allowedLengths.find((b) => lengthMeters >= b.minMeters && lengthMeters <= b.maxMeters) ??
      allowedLengths[0];
  }
  const lengthBucketId = (matchedBucket?.id ?? 'medium') as LengthBucketId;

  // Width coercion (meters across Event, Stage, and TrackType)
  const widthOrder = getWidthOrderIds(catalog);
  let allowedWidths = catalog.widthBuckets.filter((b) =>
    matchesFilter(event.envelope.width, { id: b.id }, widthOrder),
  );
  if (trackType.allowedWidths) {
    allowedWidths = allowedWidths.filter((b) =>
      matchesFilter(trackType.allowedWidths, { id: b.id }, widthOrder),
    );
  }
  if (stage.maxWidth) {
    const maxIdx = widthOrder.indexOf(stage.maxWidth);
    if (maxIdx >= 0) {
      allowedWidths = allowedWidths.filter((b) => widthOrder.indexOf(b.id) <= maxIdx);
    }
  }
  const minWidthM = allowedWidths.length > 0 ? allowedWidths[0].minMeters : MIN_TRACK_WIDTH_M;
  const maxWidthM =
    allowedWidths.length > 0 ? allowedWidths[allowedWidths.length - 1].maxMeters : MAX_TRACK_WIDTH_M;
  let widthMeters = roundCm(Math.max(minWidthM, Math.min(maxWidthM, input.widthMeters)));
  if (Math.abs(widthMeters - input.widthMeters) > 0.005) {
    coercions.push(`width:${roundCm(input.widthMeters)}m->${widthMeters}m`);
  }

  // Car width coercion & minimum track clearance invariant: widthMeters >= carWidthMeters * 1.35
  const rawCarWidth = input.carWidthMeters ?? catalog.defaults.carWidthMeters ?? BASE_CAR_WIDTH_M;
  let carWidthMeters = clampCarWidthMeters(rawCarWidth, catalog);
  if (Math.abs(carWidthMeters - rawCarWidth) > 0.005) {
    coercions.push(`carWidth:${roundCm(rawCarWidth)}m->${carWidthMeters}m`);
  }
  const requiredWidthM = roundCm(carWidthMeters * MIN_CAR_CLEARANCE_FACTOR);
  if (widthMeters < requiredWidthM) {
    if (requiredWidthM <= maxWidthM) {
      coercions.push(`width:${widthMeters}m->${requiredWidthM}m`);
      widthMeters = requiredWidthM;
    } else {
      const clampedCar = roundCm(maxWidthM / MIN_CAR_CLEARANCE_FACTOR);
      coercions.push(`carWidth:${carWidthMeters}m->${clampedCar}m`);
      carWidthMeters = clampCarWidthMeters(clampedCar, catalog);
      widthMeters = maxWidthM;
    }
  }

  const widthBucketId = (findWidthBucket(widthMeters, catalog)?.id ?? 'wide') as WidthBucketId;
  const carSizeBucketId = getCarSizeBucketForWidth(carWidthMeters, catalog)?.id ?? 'classic';

  // Car count coercion
  const carCount = Math.round(clampNumberToRange(event.envelope.carCount, input.carCount, 1, 16));
  if (carCount !== input.carCount) {
    coercions.push(`carCount:${input.carCount}->${carCount}`);
  }

  return {
    stageId: stage.id,
    trackTypeId: trackType.id,
    eventId: event.id,
    topology: event.topology,
    finaleId: finaleMeta.id,
    trackStyleId,
    elevation,
    lengthMeters,
    lengthBucketId,
    widthMeters,
    widthBucketId,
    carWidthMeters,
    carSizeBucketId,
    carCount,
    coercions,
  };
}
