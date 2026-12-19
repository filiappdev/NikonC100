import { useEffect, useState } from 'react';
import {
  CheckCircle2,
  CloudOff,
  Download,
  Info,
  LogIn,
  LogOut,
  Moon,
  RefreshCw,
  SlidersHorizontal,
  Sun,
  User as UserIcon,
  X,
} from 'lucide-react';
import firebaseConfig from '../../firebase-applet-config.json';
import { isFirebaseConfigured } from '../firebase';
import { DistoModel, PhotoSource } from '../types/survey';
import { assetUrl } from '../utils/assetUrl';
import { HeaderUserProfile } from './SurveyHeader';

interface AccountSettingsViewProps {
  user: HeaderUserProfile | null;
  isAuthBusy: boolean;
  isDarkTheme: boolean;
  distoModel: DistoModel;
  photoSource: PhotoSource;
  pointsCount: number;
  isModal?: boolean;
  onSignIn: () => void;
  onSignOut: () => void;
  onToggleTheme: () => void;
  onDistoModelChanged: (model: DistoModel) => void;
  onPhotoSourceChanged: (source: PhotoSource) => void;
  onClose?: () => void;
}

export function AccountSettingsView({
  user,
  isAuthBusy,
  isDarkTheme,
  distoModel,
  photoSource,
  pointsCount,
  isModal = false,
  onSignIn,
  onSignOut,
  onToggleTheme,
  onDistoModelChanged,
  onPhotoSourceChanged,
  onClose,
}: AccountSettingsViewProps) {
  const [avatarFailed, setAvatarFailed] = useState(false);
  const [appIconFailed, setAppIconFailed] = useState(false);

  useEffect(() => {
    setAvatarFailed(false);
  }, [user?.photoURL]);

  const appVersion =
    typeof __APP_VERSION__ === 'string' && __APP_VERSION__.trim()
      ? __APP_VERSION__
      : '1.0.0';

  const displayName =
    user?.displayName?.trim() ||
    user?.email?.split('@')[0] ||
    'Utente Google';

  const cloudProjectLabel = isFirebaseConfigured
    ? firebaseConfig.projectId
    : 'Non configurato (solo locale)';

  return (
    <section
      aria-label="Impostazioni account e versione app"
      className={`rounded-[18px] border border-[#A8A29E]/45 bg-[#FAF9F6] p-4 text-[#1C1917] dark:border-[#57534E]/60 dark:bg-[#1E1B18] dark:text-[#F5F5F4] ${
        isModal ? 'shadow-2xl' : ''
      }`}
    >
      {/* Header */}
      <div className="flex items-center justify-between gap-3 border-b border-[#A8A29E]/30 pb-3 dark:border-[#57534E]/40">
        <div>
          <h2 className="text-base font-extrabold tracking-tight">
            Impostazioni e Account
          </h2>
          <p className="text-xs text-[#57534E] dark:text-[#A8A29E]">
            Account Google, preferenze strumento e versione applicazione
          </p>
        </div>

        {isModal && onClose && (
          <button
            type="button"
            onClick={onClose}
            aria-label="Chiudi impostazioni"
            className="flex h-11 w-11 shrink-0 items-center justify-center rounded-xl text-[#57534E] transition-colors hover:bg-[#ECEAE6] hover:text-[#1C1917] dark:text-[#A8A29E] dark:hover:bg-[#292420] dark:hover:text-[#F5F5F4]"
          >
            <X className="h-5 w-5" />
          </button>
        )}
      </div>

      <div className="mt-4 space-y-5">
        {/* Account Section */}
        <div className="space-y-3">
          <div className="flex items-center gap-2 text-xs font-bold tracking-wide text-[#57534E] dark:text-[#A8A29E]">
            <UserIcon className="h-4 w-4 text-[#EA580C] dark:text-[#FB923C]" />
            <span>Account Google e Cloud</span>
          </div>

          {user ? (
            <div className="space-y-3 rounded-[14px] border border-[#A8A29E]/35 bg-[#F1EFEA] p-3.5 dark:border-[#57534E]/45 dark:bg-[#292420]">
              <div className="flex items-center gap-3">
                <div className="flex h-12 w-12 shrink-0 items-center justify-center overflow-hidden rounded-full bg-[#EA580C] text-white">
                  {user.photoURL && !avatarFailed ? (
                    <img
                      src={user.photoURL}
                      alt={displayName}
                      referrerPolicy="no-referrer"
                      onError={() => setAvatarFailed(true)}
                      className="h-full w-full object-cover"
                    />
                  ) : (
                    <UserIcon className="h-6 w-6" />
                  )}
                </div>

                <div className="min-w-0 flex-1">
                  <p className="truncate text-sm font-bold">{displayName}</p>
                  {user.email && (
                    <p className="truncate text-xs text-[#57534E] dark:text-[#A8A29E]">
                      {user.email}
                    </p>
                  )}
                  <div className="mt-1 flex items-center gap-1.5 text-[11px] font-semibold text-[#1D6F42] dark:text-[#4ADE80]">
                    <CheckCircle2 className="h-3.5 w-3.5 shrink-0" />
                    <span>Sincronizzazione Google Cloud attiva</span>
                  </div>
                </div>
              </div>

              {user.uid && (
                <div className="flex items-center justify-between gap-3 border-t border-[#A8A29E]/25 pt-2.5 text-xs dark:border-[#57534E]/40">
                  <span className="text-[#57534E] dark:text-[#A8A29E]">
                    ID account
                  </span>
                  <span className="max-w-[200px] truncate font-mono text-[11px] tabular-nums">
                    {user.uid}
                  </span>
                </div>
              )}

              <p className="text-xs leading-relaxed text-[#57534E] dark:text-[#A8A29E]">
                I punti tabella e le preferenze del cantiere sono sincronizzati
                sul cloud Firebase; le foto acquisite restano salvate
                localmente sul dispositivo.
              </p>

              <div className="grid grid-cols-1 gap-2 sm:grid-cols-2">
                <button
                  type="button"
                  onClick={onSignIn}
                  disabled={isAuthBusy}
                  className="flex h-11 items-center justify-center gap-2 rounded-xl border border-[#A8A29E]/55 bg-[#FAF9F6] px-3 text-xs font-bold whitespace-nowrap transition-colors hover:bg-[#ECEAE6] disabled:opacity-55 dark:border-[#57534E] dark:bg-[#1E1B18] dark:hover:bg-[#332D28]"
                >
                  <RefreshCw
                    className={`h-4 w-4 shrink-0 ${isAuthBusy ? 'animate-spin' : ''}`}
                  />
                  <span>Cambia account</span>
                </button>

                <button
                  type="button"
                  onClick={onSignOut}
                  className="flex h-11 items-center justify-center gap-2 rounded-xl border border-[#DC2626]/40 bg-[#DC2626]/10 px-3 text-xs font-bold text-[#DC2626] whitespace-nowrap transition-colors hover:bg-[#DC2626]/18 dark:border-[#F87171]/40 dark:text-[#F87171]"
                >
                  <LogOut className="h-4 w-4 shrink-0" />
                  <span>Disconnetti</span>
                </button>
              </div>
            </div>
          ) : (
            <div className="space-y-3 rounded-[14px] border border-[#A8A29E]/35 bg-[#F1EFEA] p-3.5 dark:border-[#57534E]/45 dark:bg-[#292420]">
              <div className="flex items-start gap-3">
                <div className="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl bg-[#A8A29E]/20 text-[#57534E] dark:bg-[#57534E]/35 dark:text-[#D6D3D1]">
                  <CloudOff className="h-5 w-5" />
                </div>
                <div className="min-w-0 flex-1">
                  <p className="text-sm font-bold">Modalità solo locale</p>
                  <p className="mt-0.5 text-xs leading-relaxed text-[#57534E] dark:text-[#A8A29E]">
                    Accedi con Google per sincronizzare automaticamente rilievi e
                    impostazioni tra i tuoi dispositivi.
                  </p>
                </div>
              </div>

              <button
                type="button"
                onClick={onSignIn}
                disabled={isAuthBusy}
                className="flex h-11 w-full items-center justify-center gap-2 rounded-xl bg-[#EA580C] px-4 text-sm font-bold text-white whitespace-nowrap transition-colors hover:bg-[#D44E0A] disabled:opacity-60 dark:bg-[#FB923C] dark:text-[#2B1204] dark:hover:bg-[#F97316]"
              >
                {isAuthBusy ? (
                  <RefreshCw className="h-4 w-4 shrink-0 animate-spin" />
                ) : (
                  <LogIn className="h-4 w-4 shrink-0" />
                )}
                <span>{isAuthBusy ? 'Accesso in corso...' : 'Accedi con Google'}</span>
              </button>
            </div>
          )}
        </div>

        {/* App Preferences */}
        <div className="space-y-3 border-t border-[#A8A29E]/30 pt-4 dark:border-[#57534E]/40">
          <div className="flex items-center gap-2 text-xs font-bold tracking-wide text-[#57534E] dark:text-[#A8A29E]">
            <SlidersHorizontal className="h-4 w-4 text-[#EA580C] dark:text-[#FB923C]" />
            <span>Preferenze applicazione</span>
          </div>

          <div className="space-y-2.5">
            <div className="flex items-center justify-between gap-4">
              <span className="text-xs font-semibold text-[#57534E] dark:text-[#A8A29E]">
                Tema aspetto
              </span>
              <button
                type="button"
                onClick={onToggleTheme}
                className="flex h-11 items-center gap-2 rounded-xl border border-[#A8A29E]/50 bg-[#F1EFEA] px-3.5 text-xs font-bold whitespace-nowrap transition-colors hover:bg-[#E5E2DC] dark:border-[#57534E] dark:bg-[#292420] dark:hover:bg-[#332D28]"
              >
                {isDarkTheme ? (
                  <>
                    <Moon className="h-4 w-4 text-[#FB923C]" />
                    <span>Scuro</span>
                  </>
                ) : (
                  <>
                    <Sun className="h-4 w-4 text-[#EA580C]" />
                    <span>Chiaro</span>
                  </>
                )}
              </button>
            </div>

            <div className="flex items-center justify-between gap-4">
              <span className="text-xs font-semibold text-[#57534E] dark:text-[#A8A29E]">
                Strumento DISTO
              </span>
              <div
                role="group"
                aria-label="Modello DISTO nelle impostazioni"
                className="inline-flex rounded-xl border border-[#A8A29E]/50 bg-[#F1EFEA] p-1 dark:border-[#57534E] dark:bg-[#292420]"
              >
                {(['CLASSIC', 'D5'] as DistoModel[]).map((model) => {
                  const selected = distoModel === model;
                  return (
                    <button
                      key={model}
                      type="button"
                      onClick={() => onDistoModelChanged(model)}
                      aria-pressed={selected}
                      className={`min-h-9 rounded-lg px-3.5 py-1.5 text-xs font-bold whitespace-nowrap transition-colors ${
                        selected
                          ? 'bg-[#EA580C] text-white dark:bg-[#FB923C] dark:text-[#2B1204]'
                          : 'text-[#57534E] hover:text-[#1C1917] dark:text-[#A8A29E] dark:hover:text-[#F5F5F4]'
                      }`}
                    >
                      {model === 'CLASSIC' ? 'Classic' : 'D5'}
                    </button>
                  );
                })}
              </div>
            </div>

            <div className="flex items-center justify-between gap-4">
              <span className="text-xs font-semibold text-[#57534E] dark:text-[#A8A29E]">
                Sorgente foto
              </span>
              <div
                role="group"
                aria-label="Sorgente foto nelle impostazioni"
                className="inline-flex rounded-xl border border-[#A8A29E]/50 bg-[#F1EFEA] p-1 dark:border-[#57534E] dark:bg-[#292420]"
              >
                {(['CAMERA', 'GALLERY'] as PhotoSource[]).map((source) => {
                  const selected = photoSource === source;
                  return (
                    <button
                      key={source}
                      type="button"
                      onClick={() => onPhotoSourceChanged(source)}
                      aria-pressed={selected}
                      className={`min-h-9 rounded-lg px-3 py-1.5 text-xs font-bold whitespace-nowrap transition-colors ${
                        selected
                          ? 'bg-[#EA580C] text-white dark:bg-[#FB923C] dark:text-[#2B1204]'
                          : 'text-[#57534E] hover:text-[#1C1917] dark:text-[#A8A29E] dark:hover:text-[#F5F5F4]'
                      }`}
                    >
                      {source === 'CAMERA' ? 'Fotocamera' : 'Galleria'}
                    </button>
                  );
                })}
              </div>
            </div>
          </div>
        </div>

        {/* App Version & Details */}
        <div className="space-y-3 border-t border-[#A8A29E]/30 pt-4 dark:border-[#57534E]/40">
          <div className="flex items-center gap-2 text-xs font-bold tracking-wide text-[#57534E] dark:text-[#A8A29E]">
            <Info className="h-4 w-4 text-[#EA580C] dark:text-[#FB923C]" />
            <span>Versione applicazione</span>
          </div>

          <div className="space-y-3 rounded-[14px] border border-[#A8A29E]/35 bg-[#F1EFEA] p-3 dark:border-[#57534E]/45 dark:bg-[#292420]">
            <div className="flex items-center gap-3">
              <div className="flex h-12 w-12 shrink-0 items-center justify-center overflow-hidden rounded-xl border border-[#A8A29E]/40 bg-[#F4F3EF] shadow-sm dark:border-[#57534E]/60">
                {!appIconFailed ? (
                  <img
                    src={assetUrl('/assets/app-icon.png')}
                    alt="Icona Rilievo Nikon C-100"
                    referrerPolicy="no-referrer"
                    onError={() => setAppIconFailed(true)}
                    className="h-full w-full object-cover"
                  />
                ) : (
                  <span className="text-xs font-black text-[#EA580C]">C100</span>
                )}
              </div>
              <div className="min-w-0 flex-1">
                <p className="truncate text-sm font-extrabold tracking-tight">
                  Rilievo Nikon C-100
                </p>
                <p className="text-xs text-[#57534E] dark:text-[#A8A29E]">
                  Stazione Totale &amp; Planimetria · v{appVersion}
                </p>
              </div>
            </div>

            <div className="flex flex-wrap items-center gap-2 border-t border-[#A8A29E]/25 pt-2.5 dark:border-[#57534E]/40">
              <span className="text-[11px] font-semibold text-[#57534E] dark:text-[#A8A29E]">
                Icona mobile:
              </span>
              <a
                href={assetUrl('/pwa-512x512.png')}
                download="nikon-c100-icon-512x512.png"
                className="inline-flex min-h-9 items-center gap-1.5 rounded-lg border border-[#A8A29E]/50 bg-[#FAF9F6] px-2.5 py-1 text-[11px] font-bold text-[#1C1917] transition-colors hover:bg-[#ECEAE6] dark:border-[#57534E] dark:bg-[#1E1B18] dark:text-[#F5F5F4] dark:hover:bg-[#332D28]"
              >
                <Download className="h-3.5 w-3.5 text-[#EA580C] dark:text-[#FB923C]" />
                <span>PNG 512×512</span>
              </a>
              <a
                href={assetUrl('/app-icon-1024x1024.png')}
                download="nikon-c100-icon-1024x1024.png"
                className="inline-flex min-h-9 items-center gap-1.5 rounded-lg border border-[#A8A29E]/50 bg-[#FAF9F6] px-2.5 py-1 text-[11px] font-bold text-[#1C1917] transition-colors hover:bg-[#ECEAE6] dark:border-[#57534E] dark:bg-[#1E1B18] dark:text-[#F5F5F4] dark:hover:bg-[#332D28]"
              >
                <Download className="h-3.5 w-3.5 text-[#EA580C] dark:text-[#FB923C]" />
                <span>PNG 1024×1024</span>
              </a>
              <a
                href={assetUrl('/icon.svg')}
                download="nikon-c100-icon.svg"
                className="inline-flex min-h-9 items-center gap-1.5 rounded-lg border border-[#A8A29E]/50 bg-[#FAF9F6] px-2.5 py-1 text-[11px] font-bold text-[#1C1917] transition-colors hover:bg-[#ECEAE6] dark:border-[#57534E] dark:bg-[#1E1B18] dark:text-[#F5F5F4] dark:hover:bg-[#332D28]"
              >
                <Download className="h-3.5 w-3.5 text-[#EA580C] dark:text-[#FB923C]" />
                <span>SVG</span>
              </a>
            </div>
          </div>

          <dl className="divide-y divide-[#A8A29E]/25 rounded-[14px] border border-[#A8A29E]/35 bg-[#F1EFEA] px-3.5 text-xs dark:divide-[#57534E]/40 dark:border-[#57534E]/45 dark:bg-[#292420]">
            <div className="flex items-center justify-between gap-3 py-2.5">
              <dt className="text-[#57534E] dark:text-[#A8A29E]">Applicazione</dt>
              <dd className="font-bold">Rilievo Nikon C-100</dd>
            </div>
            <div className="flex items-center justify-between gap-3 py-2.5">
              <dt className="text-[#57534E] dark:text-[#A8A29E]">Versione</dt>
              <dd className="font-mono font-bold tabular-nums text-[#EA580C] dark:text-[#FB923C]">
                v{appVersion}
              </dd>
            </div>
            <div className="flex items-center justify-between gap-3 py-2.5">
              <dt className="text-[#57534E] dark:text-[#A8A29E]">Piattaforma</dt>
              <dd className="font-semibold">Web App</dd>
            </div>
            <div className="flex items-center justify-between gap-3 py-2.5">
              <dt className="text-[#57534E] dark:text-[#A8A29E]">Progetto cloud</dt>
              <dd className="max-w-[200px] truncate font-mono text-[11px]">
                {cloudProjectLabel}
              </dd>
            </div>
            <div className="flex items-center justify-between gap-3 py-2.5">
              <dt className="text-[#57534E] dark:text-[#A8A29E]">
                Punti nel rilievo
              </dt>
              <dd className="font-mono font-bold tabular-nums">{pointsCount}</dd>
            </div>
          </dl>

          <p className="text-center text-[11px] text-[#57534E] dark:text-[#A8A29E]">
            Rilievi Nikon C100 · OCR display, mirino collimato ed export
            XLSX, CSV e ZIP
          </p>
        </div>
      </div>
    </section>
  );
}
