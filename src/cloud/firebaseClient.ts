import type { CloudAvailabilityState } from '../types';

const AUTH_SIGNUP_URL_FMT = 'https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=';
const AUTH_REFRESH_URL_FMT = 'https://securetoken.googleapis.com/v1/token?key=';
const ANON_STORAGE_KEY = 'playhouse-firebase-anon-v1';
const TOKEN_REFRESH_BUFFER_MS = 300_000;

export interface FirebaseServices {
  projectId: string;
  uid: string;
  getIdToken: (forceRefresh?: boolean) => Promise<string>;
  firestoreRequest: (
    subPath: string,
    init?: RequestInit & { requireAuth?: boolean },
  ) => Promise<Response>;
}

interface FirebaseEnvConfig {
  apiKey: string;
  authDomain: string;
  projectId: string;
  appId: string;
}

interface StoredAnonSession {
  refreshToken: string;
  uid: string;
}

let cachedServicesPromise: Promise<FirebaseServices | null> | null = null;
let initFailedOffline = false;
const memoryAnonStorage = new Map<string, string>();

function readStaticEnv(getter: () => unknown): string {
  try {
    const raw = getter();
    return typeof raw === 'string' ? raw.trim() : '';
  } catch {
    return '';
  }
}

function getFirebaseEnvConfig(): FirebaseEnvConfig | null {
  const apiKey = readStaticEnv(() => import.meta.env.VITE_FIREBASE_API_KEY);
  const authDomain = readStaticEnv(() => import.meta.env.VITE_FIREBASE_AUTH_DOMAIN);
  const projectId = readStaticEnv(() => import.meta.env.VITE_FIREBASE_PROJECT_ID);
  const appId = readStaticEnv(() => import.meta.env.VITE_FIREBASE_APP_ID);

  if (!apiKey || !authDomain || !projectId || !appId) {
    return null;
  }

  return { apiKey, authDomain, projectId, appId };
}

export function isFirebaseConfigured(): boolean {
  return getFirebaseEnvConfig() !== null;
}

export function getCloudAvailability(): CloudAvailabilityState {
  if (!isFirebaseConfigured()) {
    return 'unconfigured';
  }
  if (typeof navigator !== 'undefined' && navigator.onLine === false) {
    return 'offline';
  }
  if (initFailedOffline) {
    return 'offline';
  }
  return 'ready';
}

function readStoredAnonSession(): StoredAnonSession | null {
  let raw: string | null = null;
  try {
    if (typeof globalThis !== 'undefined' && 'localStorage' in globalThis && globalThis.localStorage) {
      raw = globalThis.localStorage.getItem(ANON_STORAGE_KEY);
    } else {
      raw = memoryAnonStorage.get(ANON_STORAGE_KEY) ?? null;
    }
  } catch {
    raw = memoryAnonStorage.get(ANON_STORAGE_KEY) ?? null;
  }
  if (!raw) return null;
  try {
    const parsed = JSON.parse(raw) as Partial<StoredAnonSession>;
    if (
      typeof parsed.refreshToken === 'string' &&
      parsed.refreshToken.trim().length > 0 &&
      typeof parsed.uid === 'string' &&
      parsed.uid.trim().length > 0
    ) {
      return { refreshToken: parsed.refreshToken.trim(), uid: parsed.uid.trim() };
    }
  } catch {
    // Ignore malformed stored session
  }
  return null;
}

function writeStoredAnonSession(session: StoredAnonSession): void {
  const raw = JSON.stringify(session);
  memoryAnonStorage.set(ANON_STORAGE_KEY, raw);
  try {
    if (typeof globalThis !== 'undefined' && 'localStorage' in globalThis && globalThis.localStorage) {
      globalThis.localStorage.setItem(ANON_STORAGE_KEY, raw);
    }
  } catch {
    // Ignore storage quota / private mode errors
  }
}

async function initializeFirebaseServices(
  config: FirebaseEnvConfig,
): Promise<FirebaseServices | null> {
  try {
    let idToken = '';
    let refreshToken = readStoredAnonSession()?.refreshToken ?? '';
    let uid = readStoredAnonSession()?.uid ?? '';
    let expiresAtMs = 0;
    let tokenPromise: Promise<string> | null = null;

    const signUpAnonymously = async (): Promise<string> => {
      const res = await fetch(`${AUTH_SIGNUP_URL_FMT}${encodeURIComponent(config.apiKey)}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ returnSecureToken: true }),
      });
      if (!res.ok) {
        throw new Error(`Anonymous sign-up failed (${res.status})`);
      }
      const data = (await res.json()) as {
        idToken?: string;
        refreshToken?: string;
        localId?: string;
        expiresIn?: string | number;
      };
      if (!data.idToken || !data.localId) {
        throw new Error('Missing idToken or localId from anonymous sign-up');
      }
      idToken = data.idToken;
      refreshToken = data.refreshToken ?? '';
      uid = data.localId;
      const expiresSec = Math.max(60, Number(data.expiresIn ?? 3600) || 3600);
      expiresAtMs = Date.now() + expiresSec * 1000;
      if (refreshToken && uid) {
        writeStoredAnonSession({ refreshToken, uid });
      }
      return idToken;
    };

    const refreshSession = async (): Promise<string> => {
      if (!refreshToken) {
        return signUpAnonymously();
      }
      const body = `grant_type=refresh_token&refresh_token=${encodeURIComponent(refreshToken)}`;
      const res = await fetch(`${AUTH_REFRESH_URL_FMT}${encodeURIComponent(config.apiKey)}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
        body,
      });
      if (!res.ok) {
        refreshToken = '';
        return signUpAnonymously();
      }
      const data = (await res.json()) as {
        id_token?: string;
        idToken?: string;
        refresh_token?: string;
        refreshToken?: string;
        user_id?: string;
        expires_in?: string | number;
        expiresIn?: string | number;
      };
      const nextToken = data.id_token || data.idToken || '';
      if (!nextToken) {
        refreshToken = '';
        return signUpAnonymously();
      }
      idToken = nextToken;
      refreshToken = data.refresh_token || data.refreshToken || refreshToken;
      uid = data.user_id || uid;
      const expiresSec = Math.max(60, Number(data.expires_in ?? data.expiresIn ?? 3600) || 3600);
      expiresAtMs = Date.now() + expiresSec * 1000;
      if (refreshToken && uid) {
        writeStoredAnonSession({ refreshToken, uid });
      }
      return idToken;
    };

    const getIdToken = async (forceRefresh = false): Promise<string> => {
      if (!forceRefresh && idToken && Date.now() < expiresAtMs - TOKEN_REFRESH_BUFFER_MS) {
        return idToken;
      }
      if (!tokenPromise) {
        tokenPromise = (refreshToken ? refreshSession() : signUpAnonymously()).finally(() => {
          tokenPromise = null;
        });
      }
      return tokenPromise;
    };

    await getIdToken(false);
    initFailedOffline = false;

    const baseUrl = `https://firestore.googleapis.com/v1/projects/${encodeURIComponent(config.projectId)}/databases/(default)/`;

    const firestoreRequest = async (
      subPath: string,
      init: RequestInit & { requireAuth?: boolean } = {},
    ): Promise<Response> => {
      const { requireAuth = true, headers: extraHeaders, ...restInit } = init;
      const url = `${baseUrl}${subPath.replace(/^\/+/, '')}`;

      const buildHeaders = async (forceRefresh: boolean): Promise<Headers> => {
        const headers = new Headers(extraHeaders);
        if (requireAuth) {
          const token = await getIdToken(forceRefresh);
          headers.set('Authorization', `Bearer ${token}`);
        }
        if (restInit.body && !headers.has('Content-Type')) {
          headers.set('Content-Type', 'application/json');
        }
        return headers;
      };

      try {
        let res = await fetch(url, {
          ...restInit,
          headers: await buildHeaders(false),
        });
        if (res.status === 401 && requireAuth) {
          res = await fetch(url, {
            ...restInit,
            headers: await buildHeaders(true),
          });
        }
        initFailedOffline = false;
        return res;
      } catch (err) {
        initFailedOffline = true;
        throw err;
      }
    };

    return {
      projectId: config.projectId,
      uid,
      getIdToken,
      firestoreRequest,
    };
  } catch (err) {
    console.warn('[Playhouse Cloud] Firebase REST initialization failed:', err);
    initFailedOffline = true;
    cachedServicesPromise = null;
    return null;
  }
}

export function getFirebaseServices(): Promise<FirebaseServices | null> {
  const config = getFirebaseEnvConfig();
  if (!config) {
    return Promise.resolve(null);
  }
  if (typeof navigator !== 'undefined' && navigator.onLine === false) {
    return Promise.resolve(null);
  }
  if (!cachedServicesPromise) {
    cachedServicesPromise = initializeFirebaseServices(config);
  }
  return cachedServicesPromise;
}
