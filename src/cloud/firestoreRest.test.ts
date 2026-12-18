import assert from 'node:assert/strict';
import test from 'node:test';
import {
  decodeFirestoreDocument,
  decodeFirestoreValue,
  encodeFirestoreFields,
  encodeFirestoreValue,
  extractDocumentId,
} from './firestoreRest';

test('encodeFirestoreValue and decodeFirestoreValue round-trip all primitive and nested types', () => {
  assert.deepEqual(encodeFirestoreValue(null), { nullValue: null });
  assert.deepEqual(encodeFirestoreValue(undefined), { nullValue: null });
  assert.deepEqual(encodeFirestoreValue(true), { booleanValue: true });
  assert.deepEqual(encodeFirestoreValue(42), { integerValue: '42' });
  assert.deepEqual(encodeFirestoreValue(3.5), { doubleValue: 3.5 });
  assert.deepEqual(encodeFirestoreValue(Number.NaN), { nullValue: null });
  assert.deepEqual(encodeFirestoreValue('hello'), { stringValue: 'hello' });

  const sample = {
    title: 'Sky Loop',
    likes: 12,
    simSpeed: 0.78,
    featured: false,
    empty: null,
    ignored: undefined,
    tags: ['sunset', 'stunt'],
    nested: {
      roomCode: 'AB12CD',
      expiresAt: 1700000000000,
    },
  };

  const encodedDoc = { fields: encodeFirestoreFields(sample).fields };
  const decoded = decodeFirestoreDocument(encodedDoc);

  assert.deepEqual(decoded, {
    title: 'Sky Loop',
    likes: 12,
    simSpeed: 0.78,
    featured: false,
    empty: null,
    tags: ['sunset', 'stunt'],
    nested: {
      roomCode: 'AB12CD',
      expiresAt: 1700000000000,
    },
  });

  assert.equal(decodeFirestoreValue({ timestampValue: '2026-12-18T00:00:00Z' }), '2026-12-18T00:00:00Z');
  assert.deepEqual(decodeFirestoreValue({ arrayValue: {} }), []);
  assert.deepEqual(decodeFirestoreValue({ mapValue: {} }), {});
});

test('extractDocumentId parses trailing document ID from Firestore resource names', () => {
  assert.equal(
    extractDocumentId('projects/demo/databases/(default)/documents/community_shows/abc123'),
    'abc123',
  );
  assert.equal(extractDocumentId('standalone-id'), 'standalone-id');
  assert.equal(extractDocumentId(''), '');
  assert.equal(extractDocumentId(null), '');
});
