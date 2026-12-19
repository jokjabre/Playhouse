import { PWAInstallButton } from '../controls/PWAInstallButton';
import { TvAppDownloadCard } from '../controls/TvAppDownloadCard';

export function GetAppSection() {
  return (
    <div className="space-y-4">
      <div className="space-y-0.5">
        <h3 className="text-sm font-display font-bold text-white">Get App</h3>
        <p className="text-[11px] text-slate-400">
          Native Android TV app and offline web installation.
        </p>
      </div>

      <div className="space-y-2.5">
        <TvAppDownloadCard />
        <PWAInstallButton />
      </div>
    </div>
  );
}
