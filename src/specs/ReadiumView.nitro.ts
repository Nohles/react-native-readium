import {
  type HybridView,
  type HybridViewProps,
  type HybridViewMethods,
} from 'react-native-nitro-modules';

// ── Locator ──────────────────────────────────────────────────────────────────

export interface LocatorLocations {
  progression: number;
  position?: number;
  totalProgression?: number;
  /**
   * The element to search for `text` in, so a passage that appears more than
   * once resolves to the copy inside this element. Honoured on locators sent
   * to the reader (decorations and navigation); never reported back.
   */
  cssSelector?: string;
}

export interface LocatorText {
  before?: string;
  highlight?: string;
  after?: string;
}

export interface Locator {
  href: string;
  type: string;
  target?: number;
  title?: string;
  locations?: LocatorLocations;
  text?: LocatorText;
}

// ── Link ─────────────────────────────────────────────────────────────────────

export interface Link {
  href: string;
  title?: string;
  rels?: string[];
  languages?: string[];
  depth?: number;
  hasChildren?: boolean;
  parentHref?: string;
  position?: number;
}

// ── Preferences ──────────────────────────────────────────────────────────────

export interface Preferences {
  backgroundColor?: string;
  columnCount?: string;
  fit?: string;
  fontFamily?: string;
  fontSize?: number;
  fontWeight?: number;
  hyphens?: boolean;
  imageFilter?: string;
  language?: string;
  letterSpacing?: number;
  ligatures?: boolean;
  linkColor?: string;
  lineHeight?: number;
  pageMargins?: number;
  paragraphIndent?: number;
  paragraphSpacing?: number;
  publisherStyles?: boolean;
  readingProgression?: string;
  scroll?: boolean;
  spread?: string;
  textAlign?: string;
  textColor?: string;
  textNormalization?: boolean;
  theme?: string;
  typeScale?: number;
  verticalText?: boolean;
  wordSpacing?: number;
  merging?: boolean;
  comicReadingMode?: string;
  comicScaleType?: string;
  comicStretchSmallPages?: boolean;
  comicWidthLimitEnabled?: boolean;
  comicWidthLimitPercent?: number;
  comicScrollAmountPercent?: number;
  /** Double page: show the first page alone (default true). */
  comicSpreadCoverAlone?: boolean;
  /** Double page: flip the first-page choice when pairs come out wrong (default false). */
  comicSpreadShift?: boolean;
  /** Preserve the focused page through single/spread transitions. */
  comicAdaptive?: boolean;
  /** @deprecated Ignored by the native comic readers; kept for binary compatibility. */
  comicImagePreloadAmount?: number;
}

// ── Decoration ───────────────────────────────────────────────────────────────

export interface DecorationStyle {
  type: string;
  tint?: string;
  isActive?: boolean;
  id?: string;
  html?: string;
  css?: string;
  layout?: string;
  width?: string;
}

export interface Decoration {
  id: string;
  locator: Locator;
  style: DecorationStyle;
  extras?: Record<string, string>;
}

export interface DecorationGroup {
  name: string;
  decorations: Decoration[];
}

// ── Rect / Point ─────────────────────────────────────────────────────────────

export interface Rect {
  x: number;
  y: number;
  width: number;
  height: number;
}

export interface Point {
  x: number;
  y: number;
}

// ── Selection ────────────────────────────────────────────────────────────────

export interface SelectionAction {
  id: string;
  label: string;
}

// ── Publication Metadata ─────────────────────────────────────────────────────

export interface Contributor {
  name: string;
  sortAs?: string;
  identifier?: string;
  role?: string;
  position?: number;
}

export interface Subject {
  name: string;
  sortAs?: string;
  code?: string;
  scheme?: string;
}

export interface SeriesInfo {
  name: string;
  position?: number;
}

export interface BelongsTo {
  series?: SeriesInfo[];
  collection?: SeriesInfo[];
}

export interface AccessibilityCertification {
  certifiedBy?: string;
  credential?: string;
  report?: string;
}

export interface Accessibility {
  conformsTo?: string[];
  certification?: AccessibilityCertification;
  accessMode?: string[];
  accessModeSufficient?: string[];
  feature?: string[];
  hazard?: string[];
  summary?: string;
}

export interface PublicationMetadata {
  title: string;
  sortAs?: string;
  subtitle?: string;
  identifier?: string;
  accessibility?: Accessibility;
  modified?: string;
  published?: string;
  language?: string[];
  author?: Contributor[];
  translator?: Contributor[];
  editor?: Contributor[];
  artist?: Contributor[];
  illustrator?: Contributor[];
  letterer?: Contributor[];
  penciler?: Contributor[];
  colorist?: Contributor[];
  inker?: Contributor[];
  narrator?: Contributor[];
  contributor?: Contributor[];
  publisher?: Contributor[];
  imprint?: Contributor[];
  subject?: Subject[];
  layout?: string;
  readingProgression?: string;
  description?: string;
  duration?: number;
  numberOfPages?: number;
  belongsTo?: BelongsTo;
}

// ── Events ───────────────────────────────────────────────────────────────────

export interface PublicationReadyEvent {
  tableOfContents: Link[];
  positions: Locator[];
  metadata: PublicationMetadata;
  capabilities: PublicationCapabilities;
}

export interface PublicationCapabilities {
  search: boolean;
  searchHref?: string;
}

export interface PublicationSearchPage {
  query: string;
  locators: Locator[];
  total?: number;
  hasNext: boolean;
}

export interface DecorationActivatedEvent {
  decoration: Decoration;
  group: string;
  rect?: Rect;
  point?: Point;
}

export interface SelectionEvent {
  locator?: Locator;
  selectedText?: string;
  /** Where the selection is in the view. iOS only. */
  rect?: Rect;
}

export interface SelectionActionEvent {
  locator: Locator;
  selectedText: string;
  actionId: string;
}

export interface AudiobookPlaybackState {
  isPlaying: boolean;
  position: number;
  duration: number;
  rate: number;
  volume: number;
  currentHref?: string;
  currentTitle?: string;
  sleepTimerRemaining?: number;
  /**
   * Playback was requested but the clock has not started moving yet, usually
   * because audio data is still arriving. `isPlaying` (or the `playing` status)
   * can already be true while this is set. Not reported on Android.
   */
  isBuffering?: boolean;
}

export interface AudiobookBookmark {
  id: string;
  locator: Locator;
  position: number;
  note?: string;
}

export interface AudiobookBookmarkChangeEvent {
  type: string;
  bookmark: AudiobookBookmark;
}

// ── Comic chapter boundaries ─────────────────────────────────────────────────

export interface ComicBoundaryAction {
  id: string;
  label: string;
  /** Outlined style instead of the filled primary button. */
  secondary?: boolean;
}

/**
 * A full-viewport page the comic reader shows before the first or after the
 * last page in scroll modes. Strings come from the host so they can be
 * localized; the reader only lays them out.
 */
export interface ComicBoundaryPage {
  /** Upper section, e.g. "Finished:" / "Chapter 12". */
  finishedLabel?: string;
  finishedTitle?: string;
  /** Lower section, e.g. "Next:" / "Chapter 13", or "No chapters left". */
  label?: string;
  title?: string;
  actions?: ComicBoundaryAction[];
}

export interface ComicBoundaryPages {
  previous?: ComicBoundaryPage;
  next?: ComicBoundaryPage;
}

/** Display state only. Indices are zero-based, in reading order. */
export interface ComicLayoutEvent {
  focusIndex: number;
  pageCount: number;
  /** Sent on open and regrouping only. Empty for a single-page layout. */
  spreadStarts?: number[];
  /** Lower edge of an active horizontal fold, in view points (iOS). */
  tabletopTop?: number;
  /** True for a deliberate focus gesture, independent of navigation. */
  focusGesture: boolean;
}

export interface ComicBoundaryChangeEvent {
  /** "previous", "next", or absent when no boundary page is active. */
  kind?: string;
}

export interface ComicBoundaryActionEvent {
  /** "previous" or "next". */
  kind: string;
  actionId: string;
}

// ── File ─────────────────────────────────────────────────────────────────────

export interface ReadiumFile {
  url: string;
  initialLocation?: Locator;
}

export interface CustomFont {
  family: string;
  fileUri: string;
}

// ── HybridView ───────────────────────────────────────────────────────────────

export interface ReadiumViewProps extends HybridViewProps {
  reopenActiveAudiobook?: boolean;
  file?: ReadiumFile;
  preferences?: Preferences;
  customFonts?: CustomFont[];
  decorations?: DecorationGroup[];
  selectionActions?: SelectionAction[];
  /**
   * iOS: leaves out the system's menu for selected text, for a host that draws
   * its own from `onSelectionChange`. Set it before the book opens.
   */
  hidesSelectionMenu?: boolean;
  audiobookBookmarks?: AudiobookBookmark[];
  comicBoundaryPages?: ComicBoundaryPages;
  onLocationChange?: (locator: Locator) => void;
  onTap?: (point: Point) => void;
  onPublicationReady?: (event: PublicationReadyEvent) => void;
  onDecorationActivated?: (event: DecorationActivatedEvent) => void;
  onSelectionChange?: (event: SelectionEvent) => void;
  onSelectionAction?: (event: SelectionActionEvent) => void;
  onAudiobookPlaybackStateChange?: (state: AudiobookPlaybackState) => void;
  onAudiobookBookmarkChange?: (event: AudiobookBookmarkChangeEvent) => void;
  onComicLayoutChange?: (event: ComicLayoutEvent) => void;
  onComicBoundaryChange?: (event: ComicBoundaryChangeEvent) => void;
  onComicBoundaryAction?: (event: ComicBoundaryActionEvent) => void;
}

export interface ReadiumViewMethods extends HybridViewMethods {
  goTo(locator: Locator): void;
  goForward(): void;
  goBackward(): void;
  /**
   * Runs a script in the EPUB page on screen and resolves with the string it
   * returns, or "" when it returns something else or no page is showing.
   */
  evaluateJavaScript(script: string): Promise<string>;
  /** Lets go of the selected text. */
  clearSelection(): void;
  search(query: string): Promise<PublicationSearchPage>;
  searchNext(): Promise<PublicationSearchPage>;
  cancelSearch(): void;
  play(): void;
  pause(): void;
  seekTo(position: number): void;
  setPlaybackRate(rate: number): void;
  setVolume(volume: number): void;
  setSleepTimer(seconds?: number): void;
  destroy(): void;
}

export type ReadiumView = HybridView<ReadiumViewProps, ReadiumViewMethods>;
