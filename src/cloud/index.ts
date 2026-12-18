export {
  getCloudAvailability,
  getFirebaseServices,
  isFirebaseConfigured,
} from './firebaseClient';
export type { FirebaseServices } from './firebaseClient';
export {
  decodeFirestoreDocument,
  decodeFirestoreValue,
  encodeFirestoreFields,
  encodeFirestoreValue,
  extractDocumentId,
} from './firestoreRest';
export type { FirestoreDocument, FirestoreValue } from './firestoreRest';

export {
  COMMUNITY_CACHE_STORAGE_KEY,
  LIKED_SHOWS_STORAGE_KEY,
  clearCommunityLocalCache,
  filterCommunityShows,
  getCommunityShowById,
  getLikedShowIds,
  isCommunityShowLiked,
  likeCommunityShow,
  listCommunityShows,
  publishCommunityShow,
} from './communityPresets';
export type { CommunityTransport, PublishCommunityShowInput } from './communityPresets';

export {
  REMOTE_ROOM_TTL_MS,
  ROOM_CODE_ALPHABET,
  ROOM_CODE_LENGTH,
  createTvRemoteRoom,
  generateRoomCode,
  joinRemoteRoom,
  normalizeRoomCode,
  sendRemoteCommand,
} from './remoteChannel';
export type {
  RemoteCommandPayload,
  RemoteControllerHandle,
  RemoteRoomSnapshot,
  RemoteTransport,
  TvRemoteRoomHandle,
} from './remoteChannel';

export {
  TV_ROOM_CODE_STORAGE_KEY,
  clearSavedTvRoomCode,
  getSavedTvRoomCode,
  saveTvRoomCode,
} from './remoteSession';
