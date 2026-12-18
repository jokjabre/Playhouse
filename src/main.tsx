import { createRoot } from 'react-dom/client';
import App from './App.tsx';
import './index.css';
import { ErrorBoundary } from './ui/controls/ErrorBoundary';
import { tryChunkRecoveryReload } from './ui/controls/chunkRecovery';

if (typeof window !== 'undefined') {
  window.addEventListener('vite:preloadError', (event) => {
    event.preventDefault();
    tryChunkRecoveryReload();
  });
}

createRoot(document.getElementById('root')!).render(
  <ErrorBoundary variant="fullscreen">
    <App />
  </ErrorBoundary>,
);

if (import.meta.env.PROD && typeof window !== 'undefined' && window.isSecureContext) {
  window.addEventListener('load', () => {
    try {
      if (window.self !== window.top) return;
      if ('serviceWorker' in navigator) {
        navigator.serviceWorker.register('./sw.js', { scope: './' }).catch(() => {
          // Ignore registration rejections in restricted or private browsing contexts.
        });
      }
    } catch {
      // Ignore SecurityError in sandboxed/embedded iframes.
    }
  });
}

