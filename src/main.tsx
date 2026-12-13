import {createRoot} from 'react-dom/client';
import App from './App.tsx';
import './index.css';

createRoot(document.getElementById('root')!).render(<App />);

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

