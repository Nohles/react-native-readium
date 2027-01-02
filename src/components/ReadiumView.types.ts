import type {
  Preferences,
  Locator,
  File,
  DecorationGroup,
  SelectionAction,
  PublicationReadyEvent,
  DecorationActivatedEvent,
  SelectionEvent,
  SelectionActionEvent,
  AudiobookPlaybackState,
  AudiobookBookmark,
  AudiobookBookmarkChangeEvent,
  PublicationSearchPage,
  CustomFont,
  ComicBoundaryPages,
  ComicLayoutEvent,
  ComicBoundaryChangeEvent,
  ComicBoundaryActionEvent,
} from '../interfaces';

export type ReadiumViewRef = {
  goTo: (locator: Locator) => void;
  goForward: () => void;
  goBackward: () => void;
  /** Runs a script in the EPUB page on screen; resolves with its string result, or "". */
  evaluateJavaScript: (script: string) => Promise<string>;
  /** Lets go of the selected text. */
  clearSelection: () => void;
  search: (query: string) => Promise<PublicationSearchPage>;
  searchNext: () => Promise<PublicationSearchPage>;
  cancelSearch: () => void;
  play: () => void;
  pause: () => void;
  seekTo: (position: number) => void;
  setPlaybackRate: (rate: number) => void;
  setVolume: (volume: number) => void;
  setSleepTimer: (seconds?: number) => void;
};

export type ReadiumProps = {
  file: File;
  reopenActiveAudiobook?: boolean;
  preferences: Preferences;
  customFonts?: CustomFont[];
  decorations?: DecorationGroup[];
  selectionActions?: SelectionAction[];
  /** iOS: leaves out the system's menu for selected text. Set it before the book opens. */
  hidesSelectionMenu?: boolean;
  audiobookBookmarks?: AudiobookBookmark[];
  /**
   * Chapter boundary pages for the comic reader's scroll modes. Paginated
   * modes ignore them.
   */
  comicBoundaryPages?: ComicBoundaryPages;
  style?: any;
  onLocationChange?: (locator: Locator) => void;
  onTap?: (point: { x: number; y: number }) => void;
  onPublicationReady?: (event: PublicationReadyEvent) => void;
  onDecorationActivated?: (event: DecorationActivatedEvent) => void;
  onSelectionChange?: (event: SelectionEvent) => void;
  onSelectionAction?: (event: SelectionActionEvent) => void;
  onAudiobookPlaybackStateChange?: (state: AudiobookPlaybackState) => void;
  onAudiobookBookmarkChange?: (event: AudiobookBookmarkChangeEvent) => void;
  /** iOS paginated comics only. Layout events are independent of reading progress. */
  onComicLayoutChange?: (event: ComicLayoutEvent) => void;
  onComicBoundaryChange?: (event: ComicBoundaryChangeEvent) => void;
  onComicBoundaryAction?: (event: ComicBoundaryActionEvent) => void;
};
