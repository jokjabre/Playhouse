import type { Auth } from 'firebase/auth';
import type { Firestore } from 'firebase/firestore';
import type { CloudAvailabilityState } from '../types';

export interface FirebaseServices {
  db: Firestore;
  auth: Auth;
  uid: string;
}

interface FirebaseEnvConfig {
  apiKey: string;
  authDomain: string;
  projectId: string;
  appId: string;
}

let cachedServicesPromise: Promise<FirebaseServices | null> | null = null;
let initFailedOffline = false;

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

async function initializeFirebaseServices(
  config: FirebaseEnvConfig,
): Promise<FirebaseServices | null> {
  try {
    const [{ initializeApp, getApps, getApp }, { getFirestore }, { getAuth, signInAnonymously }] =
      await Promise.all([
        import('firebase/app'),
        import('firebase/firestore'),
        import('firebase/auth'),
      ]);

    const app = getApps().length > 0 ? getApp() : initializeApp(config);
    const db = getFirestore(app);
    const auth = getAuth(app);

    let uid = auth.currentUser?.uid ?? '';
    if (!uid) {
      const cred = await signInAnonymously(auth);
      uid = cred.user.uid;
    }

    initFailedOffline = false;
    return { db, auth, uid };
  } catch (err) {
    console.warn('[Playhouse Cloud] Firebase initialization failed:', err);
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
