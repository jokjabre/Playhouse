import {
  ArrowLeft,
  ArrowRight,
  Download,
  FlaskConical,
  Gamepad2,
  Play,
  Sparkles,
  Tv,
  Wrench,
} from 'lucide-react';
import type { ComponentType, MouseEvent } from 'react';
import { useCallback, useEffect, useState } from 'react';
import { APP_DESCRIPTION, APP_NAME } from '../../appMeta';
import { OfflineIndicator, PWAInstallButton } from '../controls/PWAInstallButton';
import { InstallSoftwareSection } from '../settings/InstallSoftwareSection';

export interface PortalHomeViewProps {
  initialInstallOpen?: boolean;
}

interface PortalCardSpec {
  id: 'play' | 'watch' | 'remote' | 'install' | 'lab';
  title: string;
  subtitle: string;
  ctaLabel: string;
  href: string;
  accentBg: string;
  cardBg: string;
  spanFull?: boolean;
  icon: ComponentType<{ className?: string }>;
}

const PORTAL_CARDS: readonly PortalCardSpec[] = [
  {
    id: 'play',
    title: 'Play in Browser',
    subtitle: 'Launch the fullscreen 3D stunt sandbox right in your browser via WebAssembly.',
    ctaLabel: 'Launch 3D Host',
    href: './?play',
    accentBg: 'bg-[#29A8FF]',
    cardBg: 'bg-[#E9F6FF]',
    icon: Play,
  },
  {
    id: 'watch',
    title: 'Watch Stream',
    subtitle: 'Connect to a Linux PC Host or Web room to watch live 60 FPS video.',
    ctaLabel: 'Open Receiver',
    href: './?watch',
    accentBg: 'bg-[#2ECC71]',
    cardBg: 'bg-[#E8FBF0]',
    icon: Tv,
  },
  {
    id: 'remote',
    title: 'Phone Remote',
    subtitle: 'Pair your phone as a couch controller to pick shows, cameras, and drive.',
    ctaLabel: 'Pair Remote',
    href: './?remote',
    accentBg: 'bg-[#9B5DE5]',
    cardBg: 'bg-[#F3EBFF]',
    icon: Gamepad2,
  },
  {
    id: 'install',
    title: 'Install Software',
    subtitle: 'Get Linux PC Host, Android TV Host, or tiny 32/64-bit Receiver APKs.',
    ctaLabel: 'View Downloads',
    href: './?install',
    accentBg: 'bg-[#FF8A2B]',
    cardBg: 'bg-[#FFF1E4]',
    icon: Download,
  },
  {
    id: 'lab',
    title: 'Scenario Lab',
    subtitle: 'Isolated tuning sandbox with scripted fixtures, live AI/physics sliders, and step debugging.',
    ctaLabel: 'Open Lab',
    href: './?lab',
    accentBg: 'bg-[#EAB308]',
    cardBg: 'bg-[#FEFCE8]',
    spanFull: true,
    icon: FlaskConical,
  },
];

function isModifiedLinkClick(e: MouseEvent<HTMLAnchorElement>): boolean {
  return e.metaKey || e.ctrlKey || e.shiftKey || e.altKey || e.button !== 0;
}

export function PortalHomeView({ initialInstallOpen = false }: PortalHomeViewProps) {
  const [installOpen, setInstallOpen] = useState<boolean>(initialInstallOpen);

  useEffect(() => {
    document.body.dataset.state = 'portal';
    document.title = installOpen ? `${APP_NAME} — Install Software` : APP_NAME;
  }, [installOpen]);

  useEffect(() => {
    const handlePopState = () => {
      const params = new URLSearchParams(window.location.search);
      setInstallOpen(params.has('install'));
    };
    window.addEventListener('popstate', handlePopState);
    return () => window.removeEventListener('popstate', handlePopState);
  }, []);

  const handleOpenInstall = useCallback((e: MouseEvent<HTMLAnchorElement>) => {
    if (isModifiedLinkClick(e)) return;
    e.preventDefault();
    setInstallOpen(true);
    try {
      window.history.pushState({ portalView: 'install' }, '', './?install');
    } catch {
      // Ignore history push errors in restricted contexts
    }
  }, []);

  const handleBackToPortal = useCallback(() => {
    setInstallOpen(false);
    try {
      window.history.pushState({ portalView: 'home' }, '', './');
    } catch {
      // Ignore history push errors in restricted contexts
    }
  }, []);

  return (
    <div
      data-testid="portal-home-view"
      className="h-full w-full overflow-y-auto bg-gradient-to-b from-[#F0F7FF] via-[#FFFDF7] to-[#FFF6E8] text-[#18243A]"
    >
      <div className="safe-area-inset mx-auto flex min-h-full max-w-4xl flex-col justify-between gap-6 py-6 sm:py-10">
        {installOpen ? (
          <div className="space-y-5" data-testid="portal-install-view">
            <div className="flex flex-wrap items-center justify-between gap-3">
              <button
                type="button"
                onClick={handleBackToPortal}
                data-testid="portal-back-button"
                className="inline-flex min-h-[44px] items-center gap-2 rounded-2xl border-[3px] border-[#18243A] bg-[#FFFDF7] px-4 py-2 font-display text-sm font-bold text-[#18243A] shadow-[0_4px_0_#18243A] transition-transform hover:-translate-y-0.5 hover:shadow-[0_6px_0_#18243A] active:translate-y-[2px] active:shadow-[0_2px_0_#18243A] cursor-pointer"
              >
                <ArrowLeft className="h-4 w-4 shrink-0" aria-hidden="true" />
                <span>Back to Portal</span>
              </button>

              <span className="inline-flex items-center gap-1.5 rounded-full border-[3px] border-[#18243A] bg-[#FF8A2B] px-3.5 py-1 font-display text-xs font-bold uppercase tracking-wider text-white shadow-[0_3px_0_#18243A]">
                <Wrench className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
                <span>Hosts &amp; Receivers</span>
              </span>
            </div>

            <div className="overflow-hidden rounded-3xl border-[3px] border-[#18243A] bg-[#18243A] shadow-[0_8px_0_#0D1524]">
              <div className="border-b-[3px] border-[#18243A] bg-[#FF8A2B] px-5 py-4 sm:px-6">
                <h1 className="font-display text-xl font-bold tracking-tight text-white sm:text-2xl">
                  Install {APP_NAME} Software
                </h1>
                <p className="mt-1 text-xs font-medium text-[#FFF8F0] sm:text-sm">
                  Run a full GPU Host on Linux PC or Android TV, and watch on any device with the
                  lightweight Receiver.
                </p>
              </div>
              <div className="p-5 sm:p-6">
                <InstallSoftwareSection />
              </div>
            </div>
          </div>
        ) : (
          <main className="my-auto space-y-6 sm:space-y-8">
            <header className="space-y-3 text-center">
              <div className="inline-flex items-center gap-2 rounded-full border-[3px] border-[#18243A] bg-[#FFE066] px-4 py-1.5 font-display text-xs font-bold uppercase tracking-wider text-[#18243A] shadow-[0_4px_0_#18243A]">
                <Sparkles className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
                <span>Toybox 3D Sandbox</span>
              </div>
              <h1 className="font-display text-4xl font-bold tracking-tight text-[#18243A] sm:text-5xl">
                {APP_NAME}
              </h1>
              {APP_DESCRIPTION && (
                <p className="mx-auto max-w-xl text-sm font-medium leading-relaxed text-[#364663] sm:text-base">
                  {APP_DESCRIPTION}
                </p>
              )}
            </header>

            <section
              aria-label="Playhouse launch options"
              className="grid grid-cols-1 gap-4 sm:gap-5 md:grid-cols-2"
            >
              {PORTAL_CARDS.map((card) => {
                const Icon = card.icon;
                const isInstallCard = card.id === 'install';
                return (
                  <a
                    key={card.id}
                    href={card.href}
                    onClick={isInstallCard ? handleOpenInstall : undefined}
                    data-testid={`portal-card-${card.id}`}
                    className={`group flex flex-col justify-between gap-4 rounded-3xl border-[3px] border-[#18243A] ${card.cardBg} ${card.spanFull ? 'md:col-span-2' : ''} p-5 text-left shadow-[0_6px_0_#18243A] transition-transform duration-150 hover:-translate-y-0.5 hover:shadow-[0_8px_0_#18243A] active:translate-y-[3px] active:shadow-[0_3px_0_#18243A] sm:p-6`}
                  >
                    <div className="flex items-start gap-4">
                      <div
                        className={`flex h-13 w-13 shrink-0 items-center justify-center rounded-2xl border-[3px] border-[#18243A] ${card.accentBg} text-white shadow-[0_4px_0_#18243A]`}
                      >
                        <Icon className="h-6 w-6" aria-hidden="true" />
                      </div>
                      <div className="space-y-1">
                        <h2 className="font-display text-lg font-bold tracking-tight text-[#18243A] sm:text-xl">
                          {card.title}
                        </h2>
                        <p className="text-xs font-medium leading-relaxed text-[#364663] sm:text-sm">
                          {card.subtitle}
                        </p>
                      </div>
                    </div>

                    <div className="flex items-center justify-end">
                      <span
                        className={`inline-flex items-center gap-1.5 rounded-xl border-[3px] border-[#18243A] ${card.accentBg} px-3.5 py-1.5 font-display text-xs font-bold text-white shadow-[0_3px_0_#18243A] transition-transform group-hover:translate-x-0.5`}
                      >
                        <span>{card.ctaLabel}</span>
                        <ArrowRight className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
                      </span>
                    </div>
                  </a>
                );
              })}
            </section>
          </main>
        )}

        <footer className="flex flex-col items-center gap-3 pt-2 text-center">
          <div className="w-full max-w-xs">
            <PWAInstallButton />
          </div>
          <p className="text-xs font-semibold text-[#526585]">
            Zero-download Watch &amp; Remote routes • Native GPU Host &amp; Browser WASM
          </p>
        </footer>
      </div>

      <OfflineIndicator />
    </div>
  );
}
