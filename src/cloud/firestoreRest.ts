export type FirestoreValue =
  | { nullValue: null }
  | { booleanValue: boolean }
  | { integerValue: string }
  | { doubleValue: number }
  | { stringValue: string }
  | { timestampValue: string }
  | { arrayValue: { values?: FirestoreValue[] } }
  | { mapValue: { fields?: Record<string, FirestoreValue> } };

export interface FirestoreDocument {
  name?: string;
  fields?: Record<string, FirestoreValue>;
  createTime?: string;
  updateTime?: string;
}

/**
 * Encodes a JS value into Firestore REST v1 typed Value JSON,
 * matching `tv-godot/src/cloud/firebase_rest_client.gd`.
 */
export function encodeFirestoreValue(val: unknown): FirestoreValue {
  if (val === null || val === undefined) {
    return { nullValue: null };
  }
  if (typeof val === 'boolean') {
    return { booleanValue: val };
  }
  if (typeof val === 'number') {
    if (!Number.isFinite(val)) {
      return { nullValue: null };
    }
    if (Number.isInteger(val) && Number.isSafeInteger(val)) {
      return { integerValue: String(val) };
    }
    return { doubleValue: val };
  }
  if (typeof val === 'string') {
    return { stringValue: val };
  }
  if (Array.isArray(val)) {
    return {
      arrayValue: {
        values: val.map((item) => encodeFirestoreValue(item)),
      },
    };
  }
  if (typeof val === 'object') {
    const fields: Record<string, FirestoreValue> = {};
    for (const [key, item] of Object.entries(val as Record<string, unknown>)) {
      if (item !== undefined) {
        fields[key] = encodeFirestoreValue(item);
      }
    }
    return {
      mapValue: { fields },
    };
  }
  return { stringValue: String(val) };
}

export function encodeFirestoreFields(
  obj: Record<string, unknown>,
): { fields: Record<string, FirestoreValue> } {
  const fields: Record<string, FirestoreValue> = {};
  for (const [key, val] of Object.entries(obj)) {
    if (val !== undefined) {
      fields[key] = encodeFirestoreValue(val);
    }
  }
  return { fields };
}

/**
 * Decodes a Firestore REST v1 typed Value JSON back into a plain JS value.
 */
export function decodeFirestoreValue(wrapped: unknown): unknown {
  if (!wrapped || typeof wrapped !== 'object' || Array.isArray(wrapped)) {
    return null;
  }
  const d = wrapped as Record<string, unknown>;
  if ('nullValue' in d) {
    return null;
  }
  if ('stringValue' in d) {
    return String(d.stringValue ?? '');
  }
  if ('booleanValue' in d) {
    return Boolean(d.booleanValue);
  }
  if ('integerValue' in d) {
    const parsed = Number(d.integerValue);
    return Number.isFinite(parsed) ? parsed : 0;
  }
  if ('doubleValue' in d) {
    const parsed = Number(d.doubleValue);
    return Number.isFinite(parsed) ? parsed : 0;
  }
  if ('timestampValue' in d) {
    return String(d.timestampValue ?? '');
  }
  if ('arrayValue' in d) {
    const arrWrap = d.arrayValue;
    if (arrWrap && typeof arrWrap === 'object' && Array.isArray((arrWrap as { values?: unknown[] }).values)) {
      return ((arrWrap as { values: unknown[] }).values).map((item) => decodeFirestoreValue(item));
    }
    return [];
  }
  if ('mapValue' in d) {
    const mapWrap = d.mapValue;
    const out: Record<string, unknown> = {};
    if (mapWrap && typeof mapWrap === 'object') {
      const fields = (mapWrap as { fields?: Record<string, unknown> }).fields;
      if (fields && typeof fields === 'object') {
        for (const [k, v] of Object.entries(fields)) {
          out[k] = decodeFirestoreValue(v);
        }
      }
    }
    return out;
  }
  return null;
}

export function decodeFirestoreDocument(doc: unknown): Record<string, unknown> {
  if (!doc || typeof doc !== 'object' || Array.isArray(doc)) {
    return {};
  }
  const fields = (doc as FirestoreDocument).fields;
  if (!fields || typeof fields !== 'object') {
    return {};
  }
  const out: Record<string, unknown> = {};
  for (const [k, v] of Object.entries(fields)) {
    out[k] = decodeFirestoreValue(v);
  }
  return out;
}

export function extractDocumentId(docName: unknown): string {
  if (typeof docName !== 'string') return '';
  const trimmed = docName.trim();
  if (!trimmed) return '';
  const slashIdx = trimmed.lastIndexOf('/');
  return slashIdx >= 0 ? trimmed.slice(slashIdx + 1) : trimmed;
}
