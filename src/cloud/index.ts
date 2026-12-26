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
  LIKED_SCENES_STORAGE_KEY,
  clearCommunityLocalCache,
  filterCommunityScenes,
  getCommunitySceneById,
  getLikedSceneIds,
  isCommunitySceneLiked,
  likeCommunityScene,
  listCommunityScenes,
  publishCommunityScene,
} from './communityScenes';
export type { CommunityTransport, PublishCommunitySceneInput } from './communityScenes';

export {
  COMMUNITY_PACKS_CACHE_STORAGE_KEY,
  LIKED_PACKS_STORAGE_KEY,
  clearCommunityPacksLocalCache,
  deleteCommunityPack,
  filterCommunityPacks,
  getLikedPackIds,
  isCommunityPackLiked,
  likeCommunityPack,
  listCommunityPacks,
  publishCommunityPack,
} from './communityPacks';
export type {
  CommunityPackQueryOptions,
  CommunityPacksTransport,
  DeleteCommunityPackResult,
  PublishCommunityPackInput,
  PublishCommunityPackResult,
} from './communityPacks';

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

export {
  createLanStreamHost,
  createLanStreamViewer,
  fetchLanStreamIps,
  fetchNativeHostInfo,
  generateStreamCode,
  getPresetEncodingParams,
  normalizeStreamCode,
  parseDirectHostTarget,
  preferH264Codec,
  requestNativeHostPreset,
  resolveStreamTarget,
} from './lanStream';
export type {
  LanStreamControlAction,
  LanStreamHostHandle,
  LanStreamHostOptions,
  LanStreamStats,
  LanStreamStatus,
  LanStreamViewerHandle,
  LanStreamViewerOptions,
  StreamTarget,
  StreamViewerTransportKind,
  WebStreamSignalingKind,
} from './lanStream';

export {
  MDNS_SERVICE_TYPE,
  STREAM_DISCOVERY_UDP_PORT,
  STREAM_HTTP_PORT,
  STREAM_PRESET_PROFILES,
  STREAM_PROTOCOL_VERSION,
  STREAM_QUALITY_PRESETS,
  STREAM_WS_BRIDGE_PORT,
  encodeWsCommandEnvelope,
  normalizeStreamQualityPreset,
  parseStreamControlMessage,
  parseStreamDiscoveryBeacon,
  parseStreamDriveMessage,
  parseStreamHostInfo,
  parseWsAckEnvelope,
  parseWsCommandEnvelope,
  parseWsEventEnvelope,
  sanitizeStreamDriveMessage,
} from './streamProtocol';
export type {
  StreamControlMessage,
  StreamDiscoveryBeacon,
  StreamDriveMessage,
  StreamHostInfo,
  StreamPresetProfile,
  StreamQualityPreset,
  WsAckEnvelope,
  WsCommandEnvelope,
  WsEventEnvelope,
} from './streamProtocol';
