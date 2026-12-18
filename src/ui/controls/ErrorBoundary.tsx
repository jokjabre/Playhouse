import { Component, type ErrorInfo, type ReactNode } from 'react';
import { RefreshCw, X } from 'lucide-react';
import { APP_NAME } from '../../appMeta';
import { isChunkLoadError, tryChunkRecoveryReload } from './chunkRecovery';

interface ErrorBoundaryProps {
  children: ReactNode;
  variant?: 'fullscreen' | 'overlay';
  resetKey?: string;
  onClose?: () => void;
}

interface ErrorBoundaryState {
  hasError: boolean;
  error: unknown;
}

export class ErrorBoundary extends Component<ErrorBoundaryProps, ErrorBoundaryState> {
  state: ErrorBoundaryState = {
    hasError: false,
    error: null,
  };

  static getDerivedStateFromError(error: unknown): ErrorBoundaryState {
    return { hasError: true, error };
  }

  componentDidCatch(error: unknown, info: ErrorInfo): void {
    console.error(`[${APP_NAME}] UI error boundary caught:`, error, info.componentStack);
  }

  componentDidUpdate(prevProps: ErrorBoundaryProps): void {
    if (this.state.hasError && prevProps.resetKey !== this.props.resetKey) {
      this.setState({ hasError: false, error: null });
    }
  }

  private handleReload = () => {
    tryChunkRecoveryReload({ force: true });
  };

  private handleClose = () => {
    this.setState({ hasError: false, error: null });
    this.props.onClose?.();
  };

  render(): ReactNode {
    if (!this.state.hasError) {
      return this.props.children;
    }

    const chunkError = isChunkLoadError(this.state.error);
    const isOverlay = this.props.variant === 'overlay';
    const title = chunkError ? `${APP_NAME} Updated` : `Something went wrong`;
    const description = chunkError
      ? 'A newer version of the app was published while this page was open. Reload to load the latest controls.'
      : 'An unexpected error interrupted this panel. You can close it or reload the app.';

    return (
      <div
        role="alertdialog"
        aria-modal="true"
        aria-labelledby="error-boundary-title"
        data-testid={isOverlay ? 'overlay-error-boundary' : 'root-error-boundary'}
        className={
          isOverlay
            ? 'fixed inset-0 z-50 bg-slate-950/75 backdrop-blur-sm flex items-center justify-center p-4'
            : 'fixed inset-0 z-50 bg-slate-950 flex items-center justify-center p-4'
        }
      >
        <div className="w-full max-w-sm rounded-2xl bg-slate-900 border border-slate-700 p-5 space-y-4 shadow-2xl text-slate-100">
          <div className="flex items-start justify-between gap-3">
            <h2
              id="error-boundary-title"
              className="font-display font-bold text-base text-white"
            >
              {title}
            </h2>
            {isOverlay && this.props.onClose && (
              <button
                type="button"
                aria-label="Close"
                onClick={this.handleClose}
                className="min-w-[36px] min-h-[36px] rounded-lg bg-slate-800 hover:bg-slate-700 text-slate-300 flex items-center justify-center cursor-pointer"
              >
                <X className="w-4 h-4" />
              </button>
            )}
          </div>

          <p className="text-xs text-slate-300 leading-relaxed">{description}</p>

          <div className="flex items-center justify-end gap-2 pt-1">
            {isOverlay && this.props.onClose && (
              <button
                type="button"
                onClick={this.handleClose}
                className="min-h-[42px] px-4 rounded-xl bg-slate-800 hover:bg-slate-700 text-xs font-display font-bold text-slate-200 cursor-pointer"
              >
                Close
              </button>
            )}
            <button
              type="button"
              onClick={this.handleReload}
              className="min-h-[42px] px-4 rounded-xl bg-[#FF5A0A] hover:bg-[#ff6d24] text-xs font-display font-bold text-white inline-flex items-center gap-1.5 cursor-pointer"
            >
              <RefreshCw className="w-3.5 h-3.5" aria-hidden="true" />
              <span>Reload App</span>
            </button>
          </div>
        </div>
      </div>
    );
  }
}
