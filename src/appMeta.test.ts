import assert from 'node:assert/strict';
import fs from 'node:fs';
import test from 'node:test';
import { APP_DESCRIPTION, APP_META, APP_NAME, APP_SHORT_NAME } from './appMeta';

test('appMeta reads name and description directly from root metadata.json', () => {
  const raw = JSON.parse(fs.readFileSync('metadata.json', 'utf8')) as {
    name: string;
    description: string;
  };

  assert.equal(APP_NAME, raw.name.trim());
  assert.equal(APP_NAME, 'Playhouse');
  assert.equal(APP_SHORT_NAME, raw.name.trim().replace(/\s+/g, ''));
  assert.equal(APP_DESCRIPTION, raw.description.trim());
  assert.ok(APP_DESCRIPTION.length > 20, 'description should be descriptive');
  assert.deepEqual(APP_META, {
    name: APP_NAME,
    shortName: APP_SHORT_NAME,
    description: APP_DESCRIPTION,
  });
});

test('index.html and metadata.json do not contain legacy Apex Die-Cast or HotWheels Bedroom Sim branding', () => {
  const indexHtml = fs.readFileSync('index.html', 'utf8');
  const metadataRaw = fs.readFileSync('metadata.json', 'utf8');
  const viteConfig = fs.readFileSync('vite.config.ts', 'utf8');

  for (const content of [indexHtml, metadataRaw, viteConfig]) {
    assert.doesNotMatch(content, /Apex\s*Die-?Cast/i);
    assert.doesNotMatch(content, /HotWheels\s+Bedroom\s+Sim/i);
  }

  assert.match(indexHtml, /<title>%APP_NAME%<\/title>/);
  assert.match(indexHtml, /content="%APP_DESCRIPTION%"/);
  assert.match(indexHtml, /content="%APP_SHORT_NAME%"/);
});
