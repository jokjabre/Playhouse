import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const REPO_ROOT = process.cwd();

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

const IGNORED_PATH_PREFIXES = ['public/godot/', 'tv-godot/.godot/', 'dist/'];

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

function readChassisParity() {
  const schema = JSON.parse(
    fs.readFileSync(path.join(REPO_ROOT, 'contracts/show-preset.schema.json'), 'utf8'),
  );
  const schemaIds = schema.$defs?.CustomFleetSlot?.properties?.chassis?.enum;
  assert.ok(Array.isArray(schemaIds) && schemaIds.length > 0, 'Missing schema chassis enum');

  const tsTypes = fs.readFileSync(path.join(REPO_ROOT, 'src/types/index.ts'), 'utf8');
  const tsTypeMatch = tsTypes.match(/export type ChassisId\s*=([\s\S]*?);/);
  assert.ok(tsTypeMatch, 'Could not find ChassisId union in src/types/index.ts');
  const tsTypeIds = extractQuotedStrings(tsTypeMatch[1]);

  const presetIo = fs.readFileSync(path.join(REPO_ROOT, 'src/storage/showPresetIo.ts'), 'utf8');
  const presetIoMatch = presetIo.match(/const VALID_CHASSIS[^=]*=\s*new Set(?:<[^>]+>)?\(\[([\s\S]*?)\]\)/);
  assert.ok(presetIoMatch, 'Could not find VALID_CHASSIS in src/storage/showPresetIo.ts');
  const presetIoIds = extractQuotedStrings(presetIoMatch[1]);

  const gdTypes = fs.readFileSync(
    path.join(REPO_ROOT, 'tv-godot/src/core/types/domain_types.gd'),
    'utf8',
  );
  const gdMatch = gdTypes.match(/const CHASSIS_IDS[^=]*=\s*\[([\s\S]*?)\]/);
  assert.ok(gdMatch, 'Could not find CHASSIS_IDS in domain_types.gd');
  const gdIds = extractQuotedStrings(gdMatch[1]);

  assert.deepEqual(tsTypeIds, schemaIds, 'src/types/index.ts ChassisId != schema enum');
  assert.deepEqual(presetIoIds, schemaIds, 'src/storage/showPresetIo.ts VALID_CHASSIS != schema enum');
  assert.deepEqual(gdIds, schemaIds, 'tv-godot domain_types.gd CHASSIS_IDS != schema enum');
  return schemaIds;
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
    // Skip prose snippets with spaces, shell args, or bare parent globs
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
  // Allow subtree-relative paths (e.g. `src/core/types/` inside `tv-godot/AGENTS.md`)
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

const chassisIds = readChassisParity();
const checkedFiles = checkInstructionPaths();
console.log(
  `Parity OK: ${chassisIds.length} chassis IDs aligned across 4 files; ${checkedFiles} instruction files verified.`,
);
