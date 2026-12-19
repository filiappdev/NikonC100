import { useEffect, useRef, useState } from 'react';
import {
  CalendarClock,
  Camera,
  Check,
  CheckCircle2,
  ChevronDown,
  DraftingCompass,
  FolderOpen,
  Image as ImageIcon,
  LocateFixed,
  Lock,
  LogOut,
  MapPin,
  Moon,
  Plus,
  RefreshCw,
  Settings,
  Sun,
  User as UserIcon,
  X,
} from 'lucide-react';
import {
  MAX_PLAN_COUNT,
  normalizePlanIndex,
  PhotoSource,
  ProjectStatus,
  SurveyStation,
} from '../types/survey';
import { assetUrl } from '../utils/assetUrl';

export interface HeaderUserProfile {
  email: string | null;
  displayName: string | null;
  photoURL: string | null;
  uid?: string;
}

interface SurveyHeaderProps {
  projectTitle: string;
  projectStatus: ProjectStatus;
  savedProjectsCount: number;
  surveyDateTime: string;
  startCoordinates: string;
  stations: SurveyStation[];
  computedStationGrounds?: number[];
  isLocating: boolean;
  photoSource: PhotoSource;
  planImgPaths: (string | null)[];
  isDarkTheme: boolean;
  user: HeaderUserProfile | null;
  isAuthBusy: boolean;
  onProjectTitleChanged: (title: string) => void;
  onSurveyDateTimeChanged: (dateTime: string) => void;
  onRefreshSurveyDateTime: () => void;
  onStartCoordinatesChanged: (coords: string) => void;
  onStationChanged: (index: number, patch: Partial<SurveyStation>) => void;
  onAddStation: () => void;
  onRemoveStation: (index: number) => void;
  onOpenStationPlanMarker: (index: number) => void;
  onCaptureCoordinates: () => void;
  onPhotoSourceChanged: (source: PhotoSource) => void;
  onCapturePlan: (planNumber: number) => void;
  onRemovePlan: (planNumber: number) => void;
  onAddPlan: () => void;
  onRemovePlanSlot: (planNumber: number) => void;
  onPreviewPhoto: (path: string, title: string) => void;
  onUnlockProject: () => void;
  onOpenProjectsManager: () => void;
  onToggleTheme: () => void;
  onSignIn: () => void;
  onSignOut: () => void;
  onOpenSettings: () => void;
}

export function SurveyHeader({
  projectTitle,
  projectStatus,
  savedProjectsCount,
  surveyDateTime,
  startCoordinates,
  stations,
  computedStationGrounds,
  isLocating,
  photoSource,
  planImgPaths,
  isDarkTheme,
  user,
  isAuthBusy,
  onProjectTitleChanged,
  onSurveyDateTimeChanged,
  onRefreshSurveyDateTime,
  onStartCoordinatesChanged,
  onStationChanged,
  onAddStation,
  onRemoveStation,
  onOpenStationPlanMarker,
  onCaptureCoordinates,
  onPhotoSourceChanged,
  onCapturePlan,
  onRemovePlan,
  onAddPlan,
  onRemovePlanSlot,
  onPreviewPhoto,
  onUnlockProject,
  onOpenProjectsManager,
  onToggleTheme,
  onSignIn,
  onSignOut,
  onOpenSettings,
}: SurveyHeaderProps) {
  const [heroImgFailed, setHeroImgFailed] = useState(false);
  const [nikonImgFailed, setNikonImgFailed] = useState(false);
  const [c100ImgFailed, setC100ImgFailed] = useState(false);
  const [avatarFailed, setAvatarFailed] = useState(false);
  const [menuOpen, setMenuOpen] = useState(false);
  const menuContainerRef = useRef<HTMLDivElement | null>(null);
  const isClosed = projectStatus === 'CLOSED';

  useEffect(() => {
    setAvatarFailed(false);
  }, [user?.photoURL]);

  useEffect(() => {
    if (!menuOpen) return;
    const handlePointerDown = (e: MouseEvent) => {
      if (
        menuContainerRef.current &&
        !menuContainerRef.current.contains(e.target as Node)
      ) {
        setMenuOpen(false);
      }
    };
    const handleKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') setMenuOpen(false);
    };
    window.addEventListener('mousedown', handlePointerDown);
    window.addEventListener('keydown', handleKeyDown);
    return () => {
      window.removeEventListener('mousedown', handlePointerDown);
      window.removeEventListener('keydown', handleKeyDown);
    };
  }, [menuOpen]);

  const userLabel =
    user?.displayName?.trim().split(/\s+/)[0] ||
    user?.email?.split('@')[0] ||
    'Account';

  return (
    <section className="rounded-[18px] border border-[#A8A29E]/45 bg-[#FAF9F6] pt-3 sm:pt-4 dark:border-[#57534E]/60 dark:bg-[#1E1B18]">
      {/* Top header strip (#7E8477) */}
      <div className="relative rounded-t-[17px] bg-[#7E8477]">
        <div className="pointer-events-none absolute inset-0 overflow-hidden rounded-t-[17px]">
          {!heroImgFailed && (
            <img
              src={assetUrl('/assets/img_hero_survey.jpg')}
              alt=""
              aria-hidden="true"
              referrerPolicy="no-referrer"
              onError={() => setHeroImgFailed(true)}
              className="h-full w-full object-cover opacity-15 mix-blend-multiply"
            />
          )}
          <div
            aria-hidden="true"
            className="absolute inset-0 bg-gradient-to-r from-[#7E8477]/90 via-[#7E8477]/82 to-[#7E8477]/78"
          />
        </div>

        <div className="relative flex flex-wrap items-center justify-between gap-x-2 gap-y-2 px-3 py-2.5 sm:flex-nowrap sm:px-4 sm:py-3.5">
          <div className="flex shrink-0 items-center gap-2 sm:min-w-0 sm:flex-1 sm:gap-3">
            {/* Nikon + C-100 aligned dual brand badge + instrument figurine + signature */}
            <div className="flex shrink-0 items-center gap-1.5 sm:gap-2.5">
              <div className="flex shrink-0 flex-col items-start gap-0.5 sm:gap-1">
                <div className="flex shrink-0 items-center gap-1 sm:gap-2">
                  <div className="flex h-7 w-[52px] shrink-0 items-center justify-center overflow-hidden rounded-md border border-white/85 bg-white px-1 shadow-[0_2px_10px_rgba(0,0,0,0.28)] sm:h-10 sm:w-[92px] sm:px-1.5">
                    {!nikonImgFailed ? (
                      <img
                        src={assetUrl('/assets/aistudio/image_7b55822c.png')}
                        alt="Nikon"
                        onError={() => setNikonImgFailed(true)}
                        className="h-auto w-full object-contain"
                      />
                    ) : (
                      <span className="text-[11px] font-black italic tracking-tight text-[#111111] sm:text-sm">
                        Nikon
                      </span>
                    )}
                  </div>

                  <div className="flex h-7 w-[58px] shrink-0 items-center justify-center overflow-hidden rounded-md border border-white/25 bg-[#232323] shadow-[0_2px_10px_rgba(0,0,0,0.35)] sm:h-10 sm:w-[95px]">
                    {!c100ImgFailed ? (
                      <img
                        src={assetUrl('/assets/aistudio/image_905ea4cd.png')}
                        alt="C-100"
                        onError={() => setC100ImgFailed(true)}
                        className="h-full w-full scale-[1.24] object-cover sm:scale-[1.18]"
                      />
                    ) : (
                      <span className="text-[11px] font-extrabold tracking-tight text-white sm:text-sm">
                        C-100
                      </span>
                    )}
                  </div>
                </div>

                <span className="pl-0.5 text-[10px] font-bold italic tracking-[0.1em] text-[#EA7C2A] drop-shadow-[0_1px_1px_rgba(0,0,0,0.38)] lowercase sm:text-[11px] sm:tracking-[0.12em]">
                  filmec engineering
                </span>
              </div>

              {/* Instrument Figurine / Thumbnail in Station Box */}
              <div
                className="flex h-8 w-8 shrink-0 overflow-hidden rounded-lg border border-white/40 bg-white shadow-md sm:h-12 sm:w-12 cursor-zoom-in"
                onClick={() => onPreviewPhoto(assetUrl('/assets/aistudio/Foto_strumento_nikon_c100_29713cb5.png'), 'Stazione Totale Nikon C-100')}
                title="Tocca per ingrandire figurina Nikon C-100"
              >
                <img
                  src={assetUrl('/assets/aistudio/Foto_strumento_nikon_c100_29713cb5.png')}
                  alt="Nikon C-100 Figurina"
                  className="h-full w-full object-cover"
                />
              </div>

              {/* Filmec Engineering FE Cube Logo Badge */}
              <div
                className="flex h-8 w-8 shrink-0 overflow-hidden rounded-lg border border-white/40 bg-white shadow-md sm:h-12 sm:w-12 cursor-zoom-in"
                onClick={() => onPreviewPhoto(assetUrl('/assets/aistudio/Logo_reparto_nuove_esperienze_20a2f86e.jpeg'), 'Filmec Engineering - Reparto Nuove Esperienze')}
                title="Tocca per ingrandire logo Filmec Engineering"
              >
                <img
                  src={assetUrl('/assets/aistudio/Logo_reparto_nuove_esperienze_20a2f86e.jpeg')}
                  alt="Filmec Engineering Logo"
                  className="h-full w-full object-cover"
                />
              </div>
            </div>

            <div className="hidden min-w-0 flex-1 md:block">
              <h1 className="truncate text-xl font-extrabold tracking-tight text-white">
                STAZIONE TOTALE
              </h1>
              <p className="truncate text-[13px] font-medium text-white/90">
                OCR display, dettatura vocale e mirino collimato
              </p>
            </div>
          </div>

          <div className="ml-auto flex shrink-0 items-center gap-0.5 sm:gap-1.5">
            {user ? (
              <div ref={menuContainerRef} className="relative">
                <button
                  type="button"
                  onClick={() => setMenuOpen((prev) => !prev)}
                  aria-expanded={menuOpen}
                  aria-haspopup="menu"
                  title={user.email ? `Account Google: ${user.email}` : 'Account Google'}
                  className="flex h-9 items-center gap-1.5 rounded-xl border border-white/35 bg-black/18 pr-2 pl-1 text-xs font-semibold text-white whitespace-nowrap transition-colors hover:bg-black/28 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[#FB923C] sm:h-10 sm:gap-2 sm:pr-2.5 sm:pl-1.5"
                >
                  <div className="relative flex h-7 w-7 shrink-0 items-center justify-center overflow-hidden rounded-full bg-[#EA580C] text-white">
                    {user.photoURL && !avatarFailed ? (
                      <img
                        src={user.photoURL}
                        alt={userLabel}
                        referrerPolicy="no-referrer"
                        onError={() => setAvatarFailed(true)}
                        className="h-full w-full object-cover"
                      />
                    ) : (
                      <UserIcon className="h-4 w-4" />
                    )}
                    <span
                      aria-hidden="true"
                      className="absolute right-0 bottom-0 h-2 w-2 rounded-full bg-[#22C55E] ring-1 ring-[#7E8477]"
                    />
                  </div>
                  <span className="hidden max-w-[110px] truncate sm:inline">
                    {userLabel}
                  </span>
                  <ChevronDown className="h-3.5 w-3.5 shrink-0 text-white/90" />
                </button>

                {menuOpen && (
                  <div
                    role="menu"
                    className="absolute top-12 right-0 z-40 w-64 rounded-2xl border border-[#A8A29E]/50 bg-[#FAF9F6] p-2 text-[#1C1917] shadow-xl dark:border-[#57534E] dark:bg-[#292420] dark:text-[#F5F5F4]"
                  >
                    <div className="flex items-center gap-2.5 rounded-xl bg-[#F1EFEA] px-3 py-2.5 dark:bg-[#1E1B18]">
                      <div className="flex h-9 w-9 shrink-0 items-center justify-center overflow-hidden rounded-full bg-[#EA580C] text-white">
                        {user.photoURL && !avatarFailed ? (
                          <img
                            src={user.photoURL}
                            alt={userLabel}
                            referrerPolicy="no-referrer"
                            className="h-full w-full object-cover"
                          />
                        ) : (
                          <UserIcon className="h-5 w-5" />
                        )}
                      </div>
                      <div className="min-w-0 flex-1">
                        <p className="truncate text-xs font-bold">
                          {user.displayName || userLabel}
                        </p>
                        {user.email && (
                          <p className="truncate text-[11px] text-[#57534E] dark:text-[#A8A29E]">
                            {user.email}
                          </p>
                        )}
                        <div className="mt-0.5 flex items-center gap-1 text-[10px] font-semibold text-[#1D6F42] dark:text-[#4ADE80]">
                          <CheckCircle2 className="h-3 w-3 shrink-0" />
                          <span>Google Cloud attivo</span>
                        </div>
                      </div>
                    </div>

                    <div className="mt-1.5 space-y-1">
                      <button
                        type="button"
                        role="menuitem"
                        onClick={() => {
                          setMenuOpen(false);
                          onOpenSettings();
                        }}
                        className="flex w-full items-center gap-2.5 rounded-xl px-3 py-2 text-left text-xs font-semibold transition-colors hover:bg-[#ECEAE6] dark:hover:bg-[#332D28]"
                      >
                        <Settings className="h-4 w-4 text-[#57534E] dark:text-[#A8A29E]" />
                        <span>Impostazioni e versione</span>
                      </button>

                      <button
                        type="button"
                        role="menuitem"
                        disabled={isAuthBusy}
                        onClick={() => {
                          setMenuOpen(false);
                          onSignIn();
                        }}
                        className="flex w-full items-center gap-2.5 rounded-xl px-3 py-2 text-left text-xs font-semibold transition-colors hover:bg-[#ECEAE6] disabled:opacity-50 dark:hover:bg-[#332D28]"
                      >
                        <RefreshCw className="h-4 w-4 text-[#57534E] dark:text-[#A8A29E]" />
                        <span>Cambia account Google</span>
                      </button>

                      <button
                        type="button"
                        role="menuitem"
                        onClick={() => {
                          setMenuOpen(false);
                          onSignOut();
                        }}
                        className="flex w-full items-center gap-2.5 rounded-xl px-3 py-2 text-left text-xs font-semibold text-[#DC2626] transition-colors hover:bg-[#DC2626]/10 dark:text-[#F87171]"
                      >
                        <LogOut className="h-4 w-4" />
                        <span>Disconnetti</span>
                      </button>
                    </div>
                  </div>
                )}
              </div>
            ) : (
              <button
                type="button"
                onClick={onSignIn}
                disabled={isAuthBusy}
                title="Accedi con account Google"
                aria-label="Accedi con Google"
                className="flex h-9 w-9 items-center justify-center gap-2 rounded-xl border border-white/35 bg-black/18 text-xs font-semibold text-white whitespace-nowrap transition-colors hover:bg-black/28 disabled:opacity-60 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[#FB923C] sm:h-10 sm:w-auto sm:px-3"
              >
                <span className="flex h-6 w-6 shrink-0 items-center justify-center rounded-full bg-white/20">
                  {isAuthBusy ? (
                    <RefreshCw className="h-3.5 w-3.5 animate-spin" />
                  ) : (
                    <UserIcon className="h-3.5 w-3.5" />
                  )}
                </span>
                <span className="hidden sm:inline">
                  {isAuthBusy ? 'Accesso...' : 'Accedi'}
                </span>
              </button>
            )}

            <button
              type="button"
              onClick={onOpenSettings}
              aria-label="Impostazioni account e versione app"
              title="Impostazioni e versione app"
              className="flex h-9 w-9 shrink-0 items-center justify-center rounded-xl text-white transition-colors hover:bg-black/15 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[#FB923C] sm:h-11 sm:w-11"
            >
              <Settings className="h-5 w-5" />
            </button>

            <button
              type="button"
              onClick={onToggleTheme}
              aria-label={isDarkTheme ? 'Attiva tema chiaro' : 'Attiva tema scuro'}
              title={isDarkTheme ? 'Tema chiaro' : 'Tema scuro'}
              className="flex h-9 w-9 shrink-0 items-center justify-center rounded-xl text-white transition-colors hover:bg-black/15 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[#FB923C] sm:h-11 sm:w-11"
            >
              {isDarkTheme ? <Sun className="h-5 w-5" /> : <Moon className="h-5 w-5" />}
            </button>
          </div>
        </div>

        <div className="relative border-t border-white/20 px-4 pt-2 pb-3 md:hidden">
          <h1 className="truncate text-lg font-extrabold tracking-tight text-white">
            STAZIONE TOTALE
          </h1>
          <p className="truncate text-xs font-medium text-white/90">
            OCR display, dettatura vocale e mirino collimato
          </p>
        </div>
      </div>

      {/* Project & Instrument controls */}
      <div className="space-y-3 p-4">
        {isClosed && (
          <div className="flex flex-wrap items-center justify-between gap-2 rounded-xl border border-[#DC2626]/45 bg-[#DC2626]/8 px-3 py-2 text-xs text-[#991B1B] dark:border-[#F87171]/45 dark:bg-[#DC2626]/15 dark:text-[#FCA5A5]">
            <div className="flex items-center gap-1.5 font-semibold">
              <Lock className="h-3.5 w-3.5 shrink-0" />
              <span>Progetto chiuso in memoria.</span>
            </div>
            <button
              type="button"
              onClick={onUnlockProject}
              className="rounded-lg bg-[#DC2626] px-2.5 py-1 text-xs font-bold text-white transition-colors hover:bg-[#B91C1C]"
            >
              Riapri per modificare
            </button>
          </div>
        )}

        <div>
          <div className="mb-1.5 flex items-center justify-between gap-2">
            <label
              htmlFor="project-title-input"
              className="text-xs font-semibold text-[#57534E] dark:text-[#A8A29E]"
            >
              Cantiere / Progetto
            </label>
            <button
              type="button"
              onClick={onOpenProjectsManager}
              className="inline-flex items-center gap-1 text-xs font-bold text-[#EA580C] hover:underline dark:text-[#FB923C]"
            >
              <FolderOpen className="h-3.5 w-3.5" />
              <span>Progetti ({savedProjectsCount})</span>
            </button>
          </div>
          <div className="relative">
            <DraftingCompass className="pointer-events-none absolute top-1/2 left-3.5 h-4 w-4 -translate-y-1/2 text-[#57534E] dark:text-[#A8A29E]" />
            <input
              id="project-title-input"
              type="text"
              value={projectTitle}
              disabled={isClosed}
              onChange={(e) => onProjectTitleChanged(e.target.value)}
              placeholder="Es. Rilievo Facciata Sud - Lotto 2"
              className="h-11 w-full rounded-xl border border-[#A8A29E]/60 bg-[#FAF9F6] pr-3.5 pl-10 text-[15px] text-[#1C1917] placeholder:text-[#57534E]/70 focus:border-[#EA580C] focus:outline-none disabled:opacity-65 dark:border-[#57534E] dark:bg-[#292420] dark:text-[#F5F5F4] dark:placeholder:text-[#A8A29E]/70 dark:focus:border-[#FB923C]"
            />
          </div>
        </div>

        {/* Date/Time & Start GPS Coordinates row */}
        <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
          <div>
            <label
              htmlFor="survey-datetime-input"
              className="mb-1.5 block text-xs font-semibold text-[#57534E] dark:text-[#A8A29E]"
            >
              Data e ora rilievo
            </label>
            <div className="flex items-center gap-1.5">
              <div className="relative min-w-0 flex-1">
                <CalendarClock className="pointer-events-none absolute top-1/2 left-3.5 h-4 w-4 -translate-y-1/2 text-[#57534E] dark:text-[#A8A29E]" />
                <input
                  id="survey-datetime-input"
                  type="datetime-local"
                  value={surveyDateTime}
                  disabled={isClosed}
                  onChange={(e) => onSurveyDateTimeChanged(e.target.value)}
                  className="h-11 w-full rounded-xl border border-[#A8A29E]/60 bg-[#FAF9F6] pr-2.5 pl-10 font-mono text-[13px] text-[#1C1917] focus:border-[#EA580C] focus:outline-none disabled:opacity-65 dark:border-[#57534E] dark:bg-[#292420] dark:text-[#F5F5F4] dark:focus:border-[#FB923C]"
                />
              </div>
              <button
                type="button"
                disabled={isClosed}
                onClick={onRefreshSurveyDateTime}
                title="Imposta data e ora attuali"
                aria-label="Imposta data e ora attuali"
                className="flex h-11 shrink-0 items-center justify-center gap-1.5 rounded-xl border border-[#A8A29E]/60 bg-[#F1EFEA] px-3 text-xs font-bold text-[#1C1917] whitespace-nowrap transition-colors hover:bg-[#E5E2DC] disabled:opacity-55 dark:border-[#57534E] dark:bg-[#292420] dark:text-[#F5F5F4] dark:hover:bg-[#332D28]"
              >
                <RefreshCw className="h-3.5 w-3.5 text-[#EA580C] dark:text-[#FB923C]" />
                <span>Ora</span>
              </button>
            </div>
          </div>

          <div>
            <label
              htmlFor="start-coordinates-input"
              className="mb-1.5 block text-xs font-semibold text-[#57534E] dark:text-[#A8A29E]"
            >
              Coordinate inizio (GPS)
            </label>
            <div className="flex items-center gap-1.5">
              <div className="relative min-w-0 flex-1">
                <MapPin className="pointer-events-none absolute top-1/2 left-3.5 h-4 w-4 -translate-y-1/2 text-[#57534E] dark:text-[#A8A29E]" />
                <input
                  id="start-coordinates-input"
                  type="text"
                  value={startCoordinates}
                  disabled={isClosed}
                  onChange={(e) => onStartCoordinatesChanged(e.target.value)}
                  placeholder="Es. 45.464210, 9.190020"
                  className="h-11 w-full rounded-xl border border-[#A8A29E]/60 bg-[#FAF9F6] pr-3 pl-10 font-mono text-[13px] text-[#1C1917] placeholder:font-sans placeholder:text-[#57534E]/70 focus:border-[#EA580C] focus:outline-none disabled:opacity-65 dark:border-[#57534E] dark:bg-[#292420] dark:text-[#F5F5F4] dark:placeholder:text-[#A8A29E]/70 dark:focus:border-[#FB923C]"
                />
              </div>
              <button
                type="button"
                onClick={onCaptureCoordinates}
                disabled={isLocating || isClosed}
                title="Acquisisci posizione GPS smartphone"
                aria-label="Acquisisci posizione GPS smartphone"
                className="flex h-11 shrink-0 items-center justify-center gap-1.5 rounded-xl border border-[#EA580C]/45 bg-[#EA580C]/10 px-3 text-xs font-bold text-[#EA580C] whitespace-nowrap transition-colors hover:bg-[#EA580C]/18 disabled:opacity-55 dark:border-[#FB923C]/50 dark:bg-[#FB923C]/15 dark:text-[#FB923C] dark:hover:bg-[#FB923C]/25"
              >
                {isLocating ? (
                  <RefreshCw className="h-3.5 w-3.5 animate-spin" />
                ) : (
                  <LocateFixed className="h-3.5 w-3.5" />
                )}
                <span>{isLocating ? 'GPS...' : 'GPS'}</span>
              </button>
            </div>
          </div>
        </div>

        {/* Sorgente foto row: narrower compact buttons so Fotocamera never overflows */}
        <div className="flex items-center justify-between gap-2">
          <span className="shrink-0 text-xs font-semibold tracking-wide text-[#57534E] dark:text-[#A8A29E]">
            Sorgente
          </span>

          <div
            role="group"
            aria-label="Sorgente foto"
            className="inline-flex max-w-full rounded-xl border border-[#A8A29E]/50 bg-[#F1EFEA] p-1 dark:border-[#57534E] dark:bg-[#292420]"
          >
            {(['CAMERA', 'GALLERY'] as PhotoSource[]).map((source) => {
              const selected = photoSource === source;
              return (
                <button
                  key={source}
                  type="button"
                  onClick={() => onPhotoSourceChanged(source)}
                  aria-pressed={selected}
                  className={`inline-flex min-h-8 items-center justify-center gap-1 rounded-lg px-2.5 py-1 text-[11px] whitespace-nowrap shrink-0 transition-colors ${
                    selected
                      ? 'border border-[#DC2626]/65 bg-white font-bold text-[#DC2626] shadow-xs dark:border-[#F87171]/65 dark:bg-[#1E1B18] dark:text-[#FCA5A5]'
                      : 'border border-transparent font-medium text-[#57534E] hover:text-[#1C1917] dark:text-[#A8A29E] dark:hover:text-[#F5F5F4]'
                  }`}
                >
                  {selected && <Check className="h-3 w-3 shrink-0 stroke-[2.75]" />}
                  <span>{source === 'CAMERA' ? 'Fotocamera' : 'Galleria'}</span>
                </button>
              );
            })}
          </div>
        </div>

        {/* Dynamic STAZIONE rows (starts with STAZIONE 1 + Aggiungi stazione button) */}
        <div className="space-y-2 pt-0.5">
          <div className="grid grid-cols-[64px_minmax(0,1fr)_56px_72px_auto] items-center gap-1.5 text-[11px] font-semibold tracking-wide text-[#57534E] sm:grid-cols-[78px_minmax(0,1fr)_68px_84px_auto] dark:text-[#A8A29E]">
            <span>Stazione</span>
            <span>Descrizione</span>
            <span className="text-right">Q. terra</span>
            <span className="text-right pr-2">Alt. strum.</span>
            <span>Azioni</span>
          </div>

          {stations.map((st, idx) => {
            const label = `STAZIONE ${idx + 1}`;
            const nameId = `station-${idx + 1}-input`;
            const groundId = `station-${idx + 1}-ground-input`;
            const heightId = `station-${idx + 1}-height-input`;
            return (
              <div
                key={idx}
                className="grid grid-cols-[64px_minmax(0,1fr)_56px_72px_auto] items-center gap-1.5 sm:grid-cols-[78px_minmax(0,1fr)_68px_84px_auto]"
              >
                <label
                  htmlFor={nameId}
                  className="truncate text-[11px] font-bold tracking-wide text-[#57534E] sm:text-xs dark:text-[#A8A29E]"
                >
                  {label}
                </label>

                <input
                  id={nameId}
                  type="text"
                  value={st.name}
                  disabled={isClosed}
                  onChange={(e) => onStationChanged(idx, { name: e.target.value })}
                  placeholder={`Descrizione ${label}`}
                  aria-label={`${label} descrizione`}
                  className="h-10 min-w-0 w-full rounded-xl border border-[#A8A29E]/60 bg-[#FAF9F6] px-2 text-sm font-medium text-[#1C1917] placeholder:text-xs placeholder:text-[#57534E]/70 focus:border-[#EA580C] focus:outline-none disabled:opacity-65 dark:border-[#57534E] dark:bg-[#292420] dark:text-[#F5F5F4] dark:placeholder:text-[#A8A29E]/70 dark:focus:border-[#FB923C]"
                />

                <input
                  id={groundId}
                  type="text"
                  inputMode="decimal"
                  value={st.groundElevation ?? ''}
                  disabled={isClosed}
                  onChange={(e) => onStationChanged(idx, { groundElevation: e.target.value })}
                  placeholder={(() => {
                    const gz = computedStationGrounds?.[idx];
                    if (gz === undefined || !Number.isFinite(gz)) return '0.00';
                    const rounded = Math.abs(gz) < 0.0005 ? 0 : gz;
                    return `${rounded > 0 ? '+' : ''}${rounded.toFixed(2)}`;
                  })()}
                  title={`Quota terra rel. ST1 (${idx === 0 ? 'riferimento 0.00' : 'calcolata o inserita manualmente'})`}
                  aria-label={`${label} quota terra stazione in metri`}
                  className="h-10 w-full rounded-xl border border-[#A8A29E]/60 bg-[#FAF9F6] px-1 text-right font-mono text-xs font-semibold tabular-nums text-[#1C1917] placeholder:font-mono placeholder:text-xs placeholder:font-semibold placeholder:text-[#57534E]/80 focus:border-[#EA580C] focus:outline-none disabled:opacity-65 dark:border-[#57534E] dark:bg-[#292420] dark:text-[#F5F5F4] dark:placeholder:text-[#A8A29E]/80 dark:focus:border-[#FB923C]"
                />

                <div className="flex items-center gap-1">
                  <input
                    id={heightId}
                    type="text"
                    inputMode="decimal"
                    value={st.height}
                    disabled={isClosed}
                    onChange={(e) => onStationChanged(idx, { height: e.target.value })}
                    placeholder="1.540"
                    aria-label={`${label} altezza strumento in metri`}
                    className="h-10 min-w-0 w-full rounded-xl border border-[#A8A29E]/60 bg-[#FAF9F6] px-1 text-right font-mono text-xs font-semibold tabular-nums text-[#1C1917] placeholder:font-sans placeholder:text-[11px] placeholder:font-normal placeholder:text-[#57534E]/70 focus:border-[#EA580C] focus:outline-none disabled:opacity-65 dark:border-[#57534E] dark:bg-[#292420] dark:text-[#F5F5F4] dark:placeholder:text-[#A8A29E]/70 dark:focus:border-[#FB923C]"
                  />
                  <span
                    aria-hidden="true"
                    className="shrink-0 font-mono text-[11px] font-bold text-[#57534E] select-none dark:text-[#A8A29E]"
                  >
                    m
                  </span>
                </div>

                <div className="flex shrink-0 items-center gap-1">
                  <button
                    type="button"
                    disabled={isClosed}
                    onClick={() => onOpenStationPlanMarker(idx)}
                    title={
                      planImgPaths.some(Boolean)
                        ? st.planParams
                          ? `Simbolo rosso stazione su Planimetria ${normalizePlanIndex(st.planIndex)} (tocca per spostare)`
                          : `Posiziona simbolo rosso ${label} su planimetria`
                        : 'Carica prima la planimetria a inizio lavoro'
                    }
                    aria-label={`Posiziona simbolo rosso ${label} su planimetria`}
                    className={`flex h-9 shrink-0 items-center gap-1 rounded-lg border px-2 text-[11px] font-bold transition-colors disabled:opacity-50 ${
                      st.planParams
                        ? 'border-[#DC2626] bg-[#DC2626] text-white'
                        : 'border-[#DC2626]/45 bg-[#DC2626]/10 text-[#DC2626] hover:bg-[#DC2626]/18 dark:border-[#F87171]/50 dark:bg-[#DC2626]/20 dark:text-[#F87171]'
                    }`}
                  >
                    <MapPin className="h-3.5 w-3.5 shrink-0" />
                    <span className="hidden sm:inline">
                      {st.planParams ? `P${normalizePlanIndex(st.planIndex)}` : 'Pin'}
                    </span>
                  </button>
                  {idx > 0 && !isClosed && (
                    <button
                      type="button"
                      onClick={() => onRemoveStation(idx)}
                      aria-label={`Rimuovi ${label}`}
                      title={`Rimuovi ${label}`}
                      className="flex h-7 w-7 shrink-0 items-center justify-center rounded-lg text-[#DC2626] transition-colors hover:bg-[#DC2626]/12 dark:text-[#F87171]"
                    >
                      <X className="h-3.5 w-3.5" />
                    </button>
                  )}
                </div>
              </div>
            );
          })}

          {!isClosed && (
            <button
              type="button"
              onClick={onAddStation}
              disabled={stations.length >= 20}
              className="inline-flex h-9 items-center justify-center gap-1.5 rounded-xl border border-[#EA580C]/45 bg-[#EA580C]/10 px-3 text-xs font-bold text-[#EA580C] transition-colors hover:bg-[#EA580C]/18 disabled:opacity-50 dark:border-[#FB923C]/50 dark:bg-[#FB923C]/15 dark:text-[#FB923C] dark:hover:bg-[#FB923C]/25"
            >
              <Plus className="h-3.5 w-3.5 shrink-0" />
              <span>Aggiungi stazione</span>
            </button>
          )}
        </div>

        {/* Planimetrie loaded once at start of survey (dynamic 2, 3, 4+ with + button) */}
        <div className="space-y-2 rounded-xl border border-[#A8A29E]/35 bg-[#F1EFEA]/70 p-2.5 dark:border-[#57534E]/50 dark:bg-[#292420]/60">
          <div className="flex items-center justify-between gap-2">
            <p className="text-[11px] font-bold tracking-wide text-[#57534E] dark:text-[#A8A29E]">
              Planimetrie rilievo (carica ad inizio lavoro)
            </p>
            {!isClosed && (
              <button
                type="button"
                onClick={onAddPlan}
                disabled={planImgPaths.length >= MAX_PLAN_COUNT}
                title="Aggiungi una nuova planimetria"
                aria-label="Aggiungi planimetria"
                className="inline-flex h-7 shrink-0 items-center justify-center gap-1 rounded-lg border border-[#EA580C]/45 bg-[#EA580C]/10 px-2 text-[11px] font-bold text-[#EA580C] whitespace-nowrap transition-colors hover:bg-[#EA580C]/18 disabled:opacity-50 dark:border-[#FB923C]/50 dark:bg-[#FB923C]/15 dark:text-[#FB923C] dark:hover:bg-[#FB923C]/25"
              >
                <Plus className="h-3.5 w-3.5 shrink-0" />
                <span>Aggiungi</span>
              </button>
            )}
          </div>
          {planImgPaths.map((imgPath, idx) => {
            const planNumber = idx + 1;
            return (
              <PlanimetriaHeaderRow
                key={planNumber}
                label={`Planimetria ${planNumber}`}
                planNumber={planNumber}
                imagePath={imgPath}
                photoSource={photoSource}
                disabled={isClosed}
                canRemoveSlot={planNumber > 2 && !isClosed}
                onCapture={() => onCapturePlan(planNumber)}
                onRemove={() => onRemovePlan(planNumber)}
                onRemoveSlot={() => onRemovePlanSlot(planNumber)}
                onPreview={() => {
                  if (imgPath) onPreviewPhoto(imgPath, `Planimetria ${planNumber}`);
                }}
              />
            );
          })}
        </div>
      </div>
    </section>
  );
}

interface PlanimetriaHeaderRowProps {
  label: string;
  planNumber: number;
  imagePath: string | null;
  photoSource: PhotoSource;
  disabled: boolean;
  canRemoveSlot: boolean;
  onCapture: () => void;
  onRemove: () => void;
  onRemoveSlot: () => void;
  onPreview: () => void;
}

function PlanimetriaHeaderRow({
  label,
  planNumber,
  imagePath,
  photoSource,
  disabled,
  canRemoveSlot,
  onCapture,
  onRemove,
  onRemoveSlot,
  onPreview,
}: PlanimetriaHeaderRowProps) {
  return (
    <div className="flex items-center justify-between gap-2 pt-0.5">
      <div className="flex min-w-0 items-center gap-1.5">
        <span className="min-w-0 truncate text-xs font-semibold tracking-wide text-[#57534E] dark:text-[#A8A29E]">
          {label}
        </span>
        {canRemoveSlot && (
          <button
            type="button"
            onClick={onRemoveSlot}
            aria-label={`Elimina riga Planimetria ${planNumber}`}
            title={`Elimina riga Planimetria ${planNumber}`}
            className="flex h-5 w-5 shrink-0 items-center justify-center rounded-md text-[#DC2626] transition-colors hover:bg-[#DC2626]/12 dark:text-[#F87171]"
          >
            <X className="h-3.5 w-3.5" />
          </button>
        )}
      </div>

      <div className="flex shrink-0 items-center gap-2">
        {imagePath && (
          <div className="relative h-9 w-12 overflow-hidden rounded-lg border border-[#A8A29E]/55 bg-[#1C1917]">
            <button
              type="button"
              onClick={onPreview}
              title={`Visualizza Planimetria ${planNumber}`}
              className="h-full w-full cursor-zoom-in"
            >
              <img
                src={imagePath}
                alt={`Miniatura Planimetria ${planNumber}`}
                className="h-full w-full object-cover"
              />
            </button>
            {!disabled && (
              <button
                type="button"
                onClick={onRemove}
                aria-label={`Rimuovi Planimetria ${planNumber}`}
                className="absolute top-0.5 right-0.5 flex h-4 w-4 items-center justify-center rounded-full bg-[#DC2626] text-white"
              >
                <X className="h-2.5 w-2.5" />
              </button>
            )}
          </div>
        )}

        <button
          type="button"
          disabled={disabled}
          onClick={onCapture}
          title={
            photoSource === 'GALLERY'
              ? `Carica Planimetria ${planNumber} da Galleria`
              : `Scatta foto Planimetria ${planNumber}`
          }
          className="inline-flex h-9 shrink-0 items-center justify-center gap-1.5 rounded-lg bg-[#EA580C] px-3 text-xs font-bold text-white whitespace-nowrap transition-colors hover:bg-[#D44E0A] disabled:opacity-50 dark:bg-[#FB923C] dark:text-[#2B1204]"
        >
          {photoSource === 'GALLERY' ? (
            <ImageIcon className="h-3.5 w-3.5 shrink-0" />
          ) : (
            <Camera className="h-3.5 w-3.5 shrink-0" />
          )}
          <span>{photoSource === 'GALLERY' ? 'Galleria' : 'Foto'}</span>
        </button>
      </div>
    </div>
  );
}
