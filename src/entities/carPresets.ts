import sceneCatalogContract from '@contracts/scene-catalog.json';
import type {
  AccentSwatchMeta,
  AiRoleId,
  AiRoleMeta,
  CarCustomization,
  CarTemplate,
  ChassisId,
  ChassisMeta,
  EmergencyGearId,
  EmergencyGearMeta,
  LiveryId,
  LiveryOptionMeta,
  PaintSwatchMeta,
  SceneCatalog,
  WheelId,
  WheelOptionMeta,
  WheelSizeId,
  WheelSizeOptionMeta,
} from '../types';

const catalog = sceneCatalogContract as unknown as Readonly<SceneCatalog>;

export const DEFAULT_WINDOW_TINT_HEX: string = catalog.defaults.windowTintHex;

export const CHASSIS_CATALOG: readonly ChassisMeta[] = catalog.chassis;
export const CHASSIS_IDS: readonly ChassisId[] = catalog.chassis.map((c) => c.id);

export const LIVERY_OPTIONS: readonly LiveryOptionMeta[] = catalog.carOptions.liveries;
export const LIVERY_IDS: readonly LiveryId[] = catalog.carOptions.liveries.map((l) => l.id);
export const STYLED_LIVERY_IDS: readonly LiveryId[] = catalog.carOptions.liveries
  .filter((l) => l.styled)
  .map((l) => l.id);

export const WHEEL_OPTIONS: readonly WheelOptionMeta[] = catalog.carOptions.wheels;
export const WHEEL_IDS: readonly WheelId[] = catalog.carOptions.wheels.map((w) => w.id);

export const WHEEL_SIZE_OPTIONS: readonly WheelSizeOptionMeta[] = catalog.carOptions.wheelSizes ?? [
  { id: 'stock', label: 'Stock' },
  { id: 'equal', label: 'Equal' },
  { id: 'staggered', label: 'Big Rear' },
  { id: 'oversized', label: 'Big All' },
];
export const WHEEL_SIZE_IDS: readonly WheelSizeId[] = WHEEL_SIZE_OPTIONS.map((w) => w.id);

export function resolveWheelSizeId(sizeId: string | undefined): WheelSizeId {
  if (typeof sizeId !== 'string') return 'stock';
  const clean = sizeId.trim().toLowerCase();
  if (!clean) return 'stock';
  for (const ws of WHEEL_SIZE_OPTIONS) {
    if (ws.id === clean) return ws.id;
  }
  return 'stock';
}

export const EMERGENCY_GEAR_OPTIONS: readonly EmergencyGearMeta[] =
  catalog.carOptions.emergencyGear;
export const EMERGENCY_GEAR_IDS: readonly EmergencyGearId[] = catalog.carOptions.emergencyGear.map(
  (g) => g.id,
);

export const AI_ROLE_OPTIONS: readonly AiRoleMeta[] = catalog.aiRoles;
export const AI_ROLE_IDS: readonly AiRoleId[] = catalog.aiRoles.map((r) => r.id);

export function resolveAiRoleId(roleId: string | undefined): AiRoleId {
  if (typeof roleId !== 'string') return 'auto';
  const clean = roleId.trim().toLowerCase();
  if (!clean) return 'auto';
  for (const role of AI_ROLE_OPTIONS) {
    if (role.id === clean) return role.id;
    if (role.aliases?.some((a) => a.toLowerCase() === clean)) return role.id;
  }
  return 'auto';
}

export const PAINT_PALETTE: readonly PaintSwatchMeta[] = catalog.carOptions.palettes.paint;
export const ACCENT_PALETTE: readonly AccentSwatchMeta[] = catalog.carOptions.palettes.accent;

export function getChassisIdsByTag(tag: string): ChassisId[] {
  const normalized = tag.trim().toLowerCase();
  if (!normalized) return [];
  return catalog.chassis
    .filter((c) => c.tags.some((t) => t.toLowerCase() === normalized))
    .map((c) => c.id);
}

export const RACER_CHASSIS_IDS: readonly ChassisId[] = getChassisIdsByTag('racer');
export const EMERGENCY_CHASSIS_IDS: readonly ChassisId[] = getChassisIdsByTag('emergency');

export function resolveEmergencyGear(gearId: EmergencyGearId | string | undefined): EmergencyGearMeta {
  const id = typeof gearId === 'string' && gearId.trim().length > 0 ? gearId.trim() : 'none';
  return (
    EMERGENCY_GEAR_OPTIONS.find((g) => g.id === id) ??
    EMERGENCY_GEAR_OPTIONS[0] ?? {
      id: 'none',
      label: 'Off',
      lightbar: 'none',
      sirenKind: 'none',
    }
  );
}

export function templateToCarCustomization(template: CarTemplate): CarCustomization {
  const gear = resolveEmergencyGear(template.emergencyGear);
  const wheelSize = resolveWheelSizeId(template.wheelSize);
  return {
    name: template.name,
    chassis: template.chassis,
    paintHex: template.paintHex,
    accentHex: template.accentHex,
    livery: template.livery,
    wheels: template.wheels,
    ...(wheelSize !== 'stock' ? { wheelSize } : {}),
    emergencyGear: gear.id,
    lightbar: gear.lightbar,
    sirenKind: gear.sirenKind,
  };
}

export const DEFAULT_PLAYER_CAR: Readonly<CarCustomization> = Object.freeze(
  templateToCarCustomization(catalog.carOptions.defaultPlayerCar),
);

export const RIVAL_PRESETS: readonly CarCustomization[] = Object.freeze(
  catalog.carOptions.rivalCars.map((tpl) => Object.freeze(templateToCarCustomization(tpl))),
);

export const PRESET_POOLS: Readonly<Record<string, readonly CarCustomization[]>> = Object.freeze(
  Object.fromEntries(
    Object.entries(catalog.carOptions.presetPools).map(([poolKey, list]) => [
      poolKey,
      Object.freeze(list.map((tpl) => Object.freeze(templateToCarCustomization(tpl)))),
    ]),
  ),
);
