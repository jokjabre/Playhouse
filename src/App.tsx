/**
 * @license
 * SPDX-License-Identifier: Apache-2.0
 */

import { lazy, Suspense, useCallback, useEffect, useMemo, useState } from 'react';
import { APP_NAME } from './appMeta';
import { loadFavoriteSceneIds, toggleFavoriteSceneId } from './storage';
import { ErrorBoundary } from './ui/controls/ErrorBoundary';
import { importWithChunkRecovery } from './ui/controls/chunkRecovery';
import { PortalHomeView } from './ui/portal/PortalHomeView';

const StreamReceiverView = lazy(() =>
  importWithChunkRecovery(() =>
    import('./ui/stream/StreamReceiverView').then((m) => ({ default: m.StreamReceiverView })),
  ),
);

const RemoteControllerView = lazy(() =>
  importWithChunkRecovery(() =>
    import('./ui/remote/RemoteControllerView').then((m) => ({ default: m.RemoteControllerView })),
  ),
);

const WebHostCanvas = lazy(() =>
  importWithChunkRecovery(() =>
    import('./godot/WebHostCanvas').then((m) => ({ default: m.WebHostCanvas })),
  ),
);

type AppRoute =
  | { kind: 'watch'; roomCode: string }
  | { kind: 'remote'; roomCode: string }
  | { kind: 'play' }
  | { kind: 'lab' }
  | { kind: 'install' }
  | { kind: 'portal' };

function resolveAppRoute(search: string): AppRoute {
  const params = new URLSearchParams(search);
  if (params.has('watch')) {
    return { kind: 'watch', roomCode: params.get('watch') ?? '' };
  }
  if (params.has('remote')) {
    return { kind: 'remote', roomCode: params.get('remote') ?? '' };
  }
  if (params.has('lab')) {
    return { kind: 'lab' };
  }
  if (params.has('play')) {
    return { kind: 'play' };
  }
  if (params.has('install')) {
    return { kind: 'install' };
  }
  return { kind: 'portal' };
}

function ToyboxRouteFallback({ label, accentClass }: { label: string; accentClass: string }) {
  return (
    <div
      role="status"
      aria-live="polite"
      className="flex min-h-[100dvh] w-full items-center justify-center bg-gradient-to-b from-[#F0F7FF] via-[#FFFDF7] to-[#FFF6E8] px-5 text-[#18243A]"
    >
      <div className="w-full max-w-xs space-y-3 rounded-3xl border-[3px] border-[#18243A] bg-[#FFFDF7] p-6 text-center shadow-[0_6px_0_#18243A]">
        <div
          className={`mx-auto h-3.5 w-20 animate-pulse rounded-full border-[2px] border-[#18243A] ${accentClass}`}
        />
        <p className="font-display text-sm font-bold text-[#18243A]">{label}</p>
      </div>
    </div>
  );
}

function StreamWatchRouteApp({ initialRoomCode }: { initialRoomCode: string }) {
  useEffect(() => {
    document.body.dataset.state = 'stream-watch';
    document.title = `${APP_NAME} Stream Receiver`;
  }, []);

  return (
    <Suspense
      fallback={
        <ToyboxRouteFallback
          label={`Loading ${APP_NAME} Stream Receiver...`}
          accentClass="bg-[#2ECC71]"
        />
      }
    >
      <StreamReceiverView initialRoomCode={initialRoomCode} />
    </Suspense>
  );
}

function RemoteRouteApp({ initialRoomCode }: { initialRoomCode: string }) {
  const [favoriteIds, setFavoriteIds] = useState<string[]>(() => loadFavoriteSceneIds());

  useEffect(() => {
    document.body.dataset.state = 'remote';
    document.title = `${APP_NAME} Remote`;
  }, []);

  const handleToggleFavorite = useCallback((id: string) => {
    setFavoriteIds(toggleFavoriteSceneId(id));
  }, []);

  return (
    <Suspense
      fallback={
        <ToyboxRouteFallback
          label={`Loading ${APP_NAME} Remote...`}
          accentClass="bg-[#9B5DE5]"
        />
      }
    >
      <RemoteControllerView
        initialRoomCode={initialRoomCode}
        favoriteIds={favoriteIds}
        onToggleFavorite={handleToggleFavorite}
      />
    </Suspense>
  );
}

function WebHostRouteApp({ isLab = false }: { isLab?: boolean }) {
  return (
    <Suspense
      fallback={
        <ToyboxRouteFallback
          label={isLab ? `Loading ${APP_NAME} Scenario Lab...` : `Loading ${APP_NAME} Web Host...`}
          accentClass={isLab ? 'bg-[#F59E0B]' : 'bg-[#29A8FF]'}
        />
      }
    >
      <WebHostCanvas />
    </Suspense>
  );
}

function renderRoute(route: AppRoute) {
  switch (route.kind) {
    case 'watch':
      return <StreamWatchRouteApp initialRoomCode={route.roomCode} />;
    case 'remote':
      return <RemoteRouteApp initialRoomCode={route.roomCode} />;
    case 'lab':
      return <WebHostRouteApp isLab={true} />;
    case 'play':
      return <WebHostRouteApp />;
    case 'install':
      return <PortalHomeView initialInstallOpen={true} />;
    case 'portal':
      return <PortalHomeView initialInstallOpen={false} />;
  }
}

export default function App() {
  const search = typeof window !== 'undefined' ? window.location.search : '';
  const route = useMemo(() => resolveAppRoute(search), [search]);

  return (
    <ErrorBoundary variant="fullscreen" resetKey={search}>
      {renderRoute(route)}
    </ErrorBoundary>
  );
}
