import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const REPO_ROOT = process.cwd();
const CONTRACTS_DIR = path.join(REPO_ROOT, 'tv-godot/assets/contracts');

const INSTRUCTION_FILES = [
  'AGENTS.md',
  'tv-godot/AGENTS.md',
  ...listMarkdownFiles('.instructions'),
  ...listMarkdownFiles('.agents/skills', true),
];

const KNOWN_ROOT_PREFIXES = [
  'src/',
  'tv-godot/',
  'contracts/',
  'docker/',
  'scripts/',
  'docs/',
  '.instructions/',
  '.agents/',
  '.github/',
];

const IGNORED_PATH_PREFIXES = [
  'public/godot/',
  'tv-godot/.godot/',
  'tv-godot/gdext/playhouse_stream/bin/',
  'dist/',
];

function listMarkdownFiles(dir, recursive = false) {
  const absDir = path.join(REPO_ROOT, dir);
  if (!fs.existsSync(absDir)) return [];
  const results = [];
  for (const entry of fs.readdirSync(absDir, { withFileTypes: true })) {
    const rel = path.posix.join(dir, entry.name);
    if (entry.isDirectory() && recursive) {
      results.push(...listMarkdownFiles(rel, true));
    } else if (entry.isFile() && entry.name.endsWith('.md')) {
      results.push(rel);
    }
  }
  return results.sort();
}

function extractQuotedStrings(block) {
  return [...block.matchAll(/['"]([^'"]+)['"]/g)].map((m) => m[1]);
}

function checkCanonicalContracts() {
  const required = ['scene-catalog.json', 'builtin-scenes.json', 'scene.schema.json'];
  for (const file of required) {
    const abs = path.join(CONTRACTS_DIR, file);
    assert.ok(fs.existsSync(abs), `Missing canonical contract: tv-godot/assets/contracts/${file}`);
  }

  const catalog = JSON.parse(fs.readFileSync(path.join(CONTRACTS_DIR, 'scene-catalog.json'), 'utf8'));
  const builtins = JSON.parse(fs.readFileSync(path.join(CONTRACTS_DIR, 'builtin-scenes.json'), 'utf8'));
  const schema = JSON.parse(fs.readFileSync(path.join(CONTRACTS_DIR, 'scene.schema.json'), 'utf8'));

  assert.equal(catalog.schemaVersion, 6, 'scene-catalog.json must be schemaVersion 6');
  assert.equal(builtins.schemaVersion, 6, 'builtin-scenes.json must be schemaVersion 6');
  assert.equal(schema.properties?.schemaVersion?.const, 6, 'scene.schema.json must be schemaVersion 6');
  assert.ok(builtins.factoryScene && Array.isArray(builtins.builtinScenes) && builtins.builtinScenes.length > 0, 'Invalid builtin-scenes.json structure');
  assert.ok(Array.isArray(catalog.trackTypes) && catalog.trackTypes.length > 0, 'scene-catalog.json must define trackTypes[]');
  for (const tt of catalog.trackTypes) {
    assert.ok(Array.isArray(tt.supportedHazards), `trackType '${tt.id}' must define supportedHazards array`);
    for (const hid of tt.supportedHazards) {
      assert.ok(typeof hid === 'string' && hid.length > 0, `trackType '${tt.id}' has invalid supportedHazards entry`);
    }
  }
  assert.ok(Array.isArray(catalog.carSizeBuckets) && catalog.carSizeBuckets.length > 0, 'scene-catalog.json must define carSizeBuckets[]');
  for (const wb of catalog.widthBuckets || []) {
    assert.equal(typeof wb.defaultMeters, 'number', `widthBucket '${wb.id}' missing defaultMeters`);
    assert.equal('defaultLanes' in wb, false, `widthBucket '${wb.id}' has stale defaultLanes`);
  }

  const catalogChassisIds = catalog.chassis.map((c) => c.id);
  const schemaChassisIds = schema.$defs?.CustomFleetSlot?.properties?.chassis?.enum;
  assert.ok(Array.isArray(schemaChassisIds) && schemaChassisIds.length > 0, 'Missing schema chassis enum');
  assert.deepEqual(catalogChassisIds, schemaChassisIds, 'scene-catalog.json chassis IDs != scene.schema.json enum');

  const tsTypes = fs.readFileSync(path.join(REPO_ROOT, 'src/types/index.ts'), 'utf8');
  const tsTypeMatch = tsTypes.match(/export type ChassisId\s*=([\s\S]*?);/);
  assert.ok(tsTypeMatch, 'Could not find ChassisId union in src/types/index.ts');
  const tsTypeIds = extractQuotedStrings(tsTypeMatch[1]);
  assert.deepEqual(tsTypeIds, catalogChassisIds, 'src/types/index.ts ChassisId != scene-catalog.json chassis IDs');

  // Verify no stale hardcoded VALID_CHASSIS / CHASSIS_IDS duplication remains
  for (const rel of ['src/storage/sceneIo.ts', 'src/storage/scenes.ts', 'src/storage/sceneCatalog.ts']) {
    const abs = path.join(REPO_ROOT, rel);
    if (!fs.existsSync(abs)) continue;
    const text = fs.readFileSync(abs, 'utf8');
    assert.equal(/const VALID_CHASSIS\s*=/.test(text), false, `Stale hardcoded VALID_CHASSIS in ${rel}`);
  }
  const gdDomainTypes = path.join(REPO_ROOT, 'tv-godot/src/core/types/domain_types.gd');
  if (fs.existsSync(gdDomainTypes)) {
    const text = fs.readFileSync(gdDomainTypes, 'utf8');
    assert.equal(/const CHASSIS_IDS\s*:?=/.test(text), false, 'Stale hardcoded CHASSIS_IDS in domain_types.gd');
  }

  // Verify built-in scenes reference valid catalog stage/track/event/finale IDs and no stale trackLanes
  const stageIds = new Set(catalog.stages.map((s) => s.id));
  const trackTypeIds = new Set(catalog.trackTypes.map((t) => t.id));
  const eventIds = new Set(catalog.events.map((e) => e.id));
  const finaleIds = new Set(catalog.finales.map((f) => f.id));
  for (const scene of [builtins.factoryScene, ...builtins.builtinScenes]) {
    assert.equal(scene.schemaVersion, 6, `Scene '${scene.id}' must be schemaVersion 6`);
    assert.ok(stageIds.has(scene.stage?.id), `Unknown stage '${scene.stage?.id}' in scene '${scene.id}'`);
    assert.ok(trackTypeIds.has(scene.track?.id), `Unknown track type '${scene.track?.id}' in scene '${scene.id}'`);
    assert.ok(eventIds.has(scene.event?.id), `Unknown event '${scene.event?.id}' in scene '${scene.id}'`);
    assert.ok(finaleIds.has(scene.finale?.id), `Unknown finale '${scene.finale?.id}' in scene '${scene.id}'`);
    assert.equal(scene.overrides?.physics?.trackLanes, undefined, `Stale trackLanes override in scene '${scene.id}'`);
  }

  assert.equal('trackLanes' in (catalog.defaults?.physics || {}), false, 'Stale trackLanes in defaults.physics');

  return {
    chassisCount: catalogChassisIds.length,
    trackTypeCount: catalog.trackTypes.length,
    sceneCount: builtins.builtinScenes.length,
  };
}

function isCheckablePath(candidate) {
  if (!candidate || /[*<>{}]/.test(candidate)) return false;
  if (candidate.startsWith('http://') || candidate.startsWith('https://')) return false;
  if (candidate.startsWith('#') || candidate.startsWith('mailto:') || candidate.startsWith('/')) {
    return false;
  }
  const normalized = candidate.replace(/^\.\//, '').split('#')[0];
  if (!normalized) return false;
  if (IGNORED_PATH_PREFIXES.some((p) => normalized.startsWith(p))) return false;
  return true;
}

function collectMarkdownLinks(text) {
  return [...text.matchAll(/\[[^\]]*\]\(([^)]+)\)/g)]
    .map((m) => m[1].trim())
    .filter(isCheckablePath);
}

function collectBacktickedPaths(text) {
  const candidates = [];
  for (const match of text.matchAll(/`([^`\n]+)`/g)) {
    const raw = match[1].trim().replace(/^\.\//, '');
    if (!isCheckablePath(raw)) continue;
    if (!KNOWN_ROOT_PREFIXES.some((p) => raw.startsWith(p))) continue;
    if (/\s/.test(raw) || raw.includes('$')) continue;
    candidates.push(raw.replace(/[.,;:]+$/, ''));
  }
  return candidates;
}

function pathExistsForFile(sourceFile, target, allowFileRelative) {
  const clean = target.replace(/^\.\//, '').split('#')[0];
  if (allowFileRelative) {
    const relResolved = path.resolve(REPO_ROOT, path.dirname(sourceFile), clean);
    return fs.existsSync(relResolved);
  }
  if (fs.existsSync(path.join(REPO_ROOT, clean))) return true;
  const fileDir = path.dirname(sourceFile);
  if (fileDir !== '.' && fs.existsSync(path.join(REPO_ROOT, fileDir, clean))) return true;
  return false;
}

function checkInstructionPaths() {
  const missing = [];
  for (const file of INSTRUCTION_FILES) {
    const text = fs.readFileSync(path.join(REPO_ROOT, file), 'utf8');
    for (const link of collectMarkdownLinks(text)) {
      if (!pathExistsForFile(file, link, true)) {
        missing.push(`${file}: broken link -> ${link}`);
      }
    }
    for (const ref of collectBacktickedPaths(text)) {
      if (!pathExistsForFile(file, ref, false)) {
        missing.push(`${file}: missing path -> ${ref}`);
      }
    }
  }
  assert.equal(missing.length, 0, `Broken instruction references:\n  ${missing.join('\n  ')}`);
  return INSTRUCTION_FILES.length;
}

const { chassisCount, trackTypeCount, sceneCount } = checkCanonicalContracts();
const checkedFiles = checkInstructionPaths();
console.log(
  `Parity OK (v6): ${chassisCount} chassis IDs aligned, ${trackTypeCount} track types, ${sceneCount} built-in scenes valid, ${checkedFiles} instruction files verified.`,
);
