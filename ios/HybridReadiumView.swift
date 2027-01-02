import Combine
import Foundation
import NitroModules
import ReadiumShared
import ReadiumStreamer
import UIKit
import ReadiumNavigator

class HybridReadiumView: HybridReadiumViewSpec {

  // MARK: - HybridReadiumViewSpec conformance

  var view: UIView {
    ensureHostViewConfigured()
    return hostView
  }

  var file: ReadiumFile? = nil {
    didSet {
      guard let file = file else { return }
      ensureHostViewConfigured()

      // Changing the file on a mounted view has to replace the reader. This
      // previously just stashed the new URL, which `tryLoadBook` then refused to
      // act on because `hasLoadedBook` was still true, so a host that reused one
      // `ReadiumView` for a second publication kept showing the first. Android
      // has torn down and rebuilt on URL change since CHANGELOG rc.6; this is
      // the same behaviour for iOS.
      let previousUrl = oldValue?.url
      if hasLoadedBook {
        // React can send an unchanged file again. Keeping it as pending would
        // reopen the book once the view is torn down.
        if previousUrl == file.url { return }
        teardownReader()
      }

      pendingFileUrl = file.url
      pendingInitialLocation = file.initialLocation
      tryLoadBook()
    }
  }

  /// Detaches the current reader, and drops any open still in progress, so
  /// another file can be opened in its place.
  private func teardownReader() {
    loadGeneration += 1
    pendingFileUrl = nil
    pendingInitialLocation = nil
    cancelSearch()
    detachEmbeddedReaderView()
    readerHost = nil
    hasLoadedBook = false
    hasNotifiedPublicationReady = false
    for subscription in subscriptions {
      subscription.cancel()
    }
    subscriptions = Set<AnyCancellable>()
    activeDecorationGroups.removeAll()
    observedDecorationGroups.removeAll()
  }

  var reopenActiveAudiobook: Bool? = nil

  private func ensureHostViewConfigured() {
    guard !didConfigureHostView else { return }
    didConfigureHostView = true
    hostView.onLayoutSubviews = { [weak self] in
      self?.attemptEmbedReaderView()
    }
    hostView.onDidMoveToWindow = { [weak self] in
      self?.attemptEmbedReaderView()
      self?.retryLoadBookIfNeeded()
    }
  }

  var preferences: Preferences? = nil {
    didSet {
      updatePreferences()
    }
  }

  var customFonts: [CustomFont]? = nil

  var decorations: [DecorationGroup]? = nil {
    didSet {
      updateDecorations()
    }
  }

  var selectionActions: [SelectionAction]? = nil {
    didSet {
      selectionActionsReceived = true
      tryLoadBook()
    }
  }

  var hidesSelectionMenu: Bool? = nil {
    didSet { (readerHost as? EPUBViewController)?.hidesSelectionMenu = hidesSelectionMenu ?? false }
  }

  var audiobookBookmarks: [AudiobookBookmark]? = nil {
    didSet {
      (readerHost as? AudiobookViewController)?.setBookmarks(audiobookBookmarks ?? [])
    }
  }

  var comicBoundaryPages: ComicBoundaryPages? = nil {
    didSet { updateComicBoundaryPages() }
  }

  var onLocationChange: ((Locator) -> Void)? = nil
  var onTap: ((Point) -> Void)? = nil {
    didSet { bindReaderTapHandler() }
  }
  var onPublicationReady: ((PublicationReadyEvent) -> Void)? = nil
  var onDecorationActivated: ((DecorationActivatedEvent) -> Void)? = nil
  var onSelectionChange: ((SelectionEvent) -> Void)? = nil
  var onSelectionAction: ((SelectionActionEvent) -> Void)? = nil
  var onAudiobookPlaybackStateChange: ((AudiobookPlaybackState) -> Void)? = nil
  var onAudiobookBookmarkChange: ((AudiobookBookmarkChangeEvent) -> Void)? = nil
  var onComicLayoutChange: ((ComicLayoutEvent) -> Void)? = nil
  var onComicBoundaryChange: ((ComicBoundaryChangeEvent) -> Void)? = nil
  var onComicBoundaryAction: ((ComicBoundaryActionEvent) -> Void)? = nil

  // MARK: - Private state

  private final class ReaderHostContainerView: UIView {
    var onLayoutSubviews: (() -> Void)?
    var onDidMoveToWindow: (() -> Void)?

    override func layoutSubviews() {
      super.layoutSubviews()
      onLayoutSubviews?()
    }

    override func didMoveToWindow() {
      super.didMoveToWindow()
      onDidMoveToWindow?()
    }
  }

  private let hostView = ReaderHostContainerView()
  private var readerService = ReaderService()
  private var readerHost: ReadiumReaderHosting?
  private var subscriptions = Set<AnyCancellable>()
  private var pendingFileUrl: String?
  private var pendingInitialLocation: Locator?
  private var hasLoadedBook = false
  /// Bumped on teardown, so an open that finishes afterwards is ignored.
  private var loadGeneration = 0
  private var isReaderEmbedded = false
  private var hasNotifiedPublicationReady = false
  private var selectionActionsReceived = false
  private var activeDecorationGroups = Set<String>()
  private var observedDecorationGroups = Set<String>()
  private var didConfigureHostView = false
  private var searchIterator: SearchIterator?
  private var searchQuery = ""
  private var searchResultOffset = 0

  /// Resolves the parent view controller for embedding reader children.
  /// Falls back to the app root controller when the responder chain does not
  /// include a UIViewController (common in Expo / Fabric-hosted Nitro views).
  private var parentViewController: UIViewController? {
    if let vc = sequence(first: hostView, next: { $0.next }).first(where: { $0 is UIViewController }) as? UIViewController {
      return vc
    }
    return UIApplication.shared.delegate?.window??.rootViewController
  }

  // MARK: - Book loading

  private func tryLoadBook() {
    guard let url = pendingFileUrl,
          selectionActionsReceived,
          !hasLoadedBook else {
      return
    }

    guard parentViewController != nil else {
      DispatchQueue.main.async { [weak self] in
        self?.tryLoadBook()
      }
      return
    }

    hasLoadedBook = true
    let initialLoc = pendingInitialLocation
    pendingFileUrl = nil
    pendingInitialLocation = nil

    loadBook(url: url, location: initialLoc)
  }

  private func retryLoadBookIfNeeded() {
    // Also called when the view leaves its window, which is no time to open.
    guard hostView.window != nil else { return }
    tryLoadBook()
  }

  private func loadBook(url: String, location: Locator?) {
    guard parentViewController != nil else {
      hasLoadedBook = false
      pendingFileUrl = url
      pendingInitialLocation = location
      DispatchQueue.main.async { [weak self] in
        self?.tryLoadBook()
      }
      return
    }

    if let activeAudiobook = AudiobookSession.shared.host(for: url) {
      addViewControllerAsSubview(host: activeAudiobook)
      return
    }

    if reopenActiveAudiobook == true,
       let activeAudiobook = AudiobookSession.shared.activeHost() {
      addViewControllerAsSubview(host: activeAudiobook)
      return
    }

    // Convert Nitro Locator directly to Readium Locator
    let readiumLocator: RLocator? = location.flatMap { nitroLocatorToReadium($0) }

    // Convert selection actions to typed array
    let actionData: [SelectionActionData]? = selectionActions?.isEmpty == false
      ? selectionActions?.map { SelectionActionData(id: $0.id, label: $0.label) }
      : nil

    let generation = loadGeneration
    readerService.buildViewController(
      url: url,
      bookId: url,
      locator: readiumLocator,
      selectionActions: actionData,
      customFonts: customFonts,
      sender: parentViewController,
      shouldPresentError: { [weak self] in self?.loadGeneration == generation },
      completion: { [weak self] vc in
        guard let self = self, self.loadGeneration == generation else { return }

        if let epubVC = vc as? EPUBViewController {
          epubVC.selectionActionDelegate = self
        }

        self.addViewControllerAsSubview(host: vc)
        self.bindReaderTapHandler()
      },
      onFailure: { [weak self] error in
        let reset = {
          guard let self = self, self.loadGeneration == generation else { return }
          print("[ReadiumNative] Failed to open publication: \(error.localizedDescription)")
          self.hasLoadedBook = false
          self.pendingFileUrl = url
          self.pendingInitialLocation = location
        }
        if Thread.isMainThread {
          reset()
        } else {
          DispatchQueue.main.async(execute: reset)
        }
      }
    )
  }

  // MARK: - Preferences

  private func updatePreferences() {
    guard readerHost != nil else { return }
    guard let prefs = preferences else { return }

    if let comicReader = readerHost as? ComicImageViewController {
      comicReader.updatePreferences(prefs)
      return
    }

    guard let reader = readerHost as? ReaderViewController,
          let navigator = reader.navigator as? EPUBNavigatorViewController else { return }
    let epubPrefs = nitroPreferencesToEPUB(prefs)
    navigator.submitPreferences(epubPrefs)
    reader.syncBackgroundWithNavigator()
  }

  // MARK: - Decorations

  private func updateDecorations() {
    guard readerHost != nil else { return }
    guard let navigator = (readerHost as? ReaderViewController)?.navigator as? DecorableNavigator else { return }
    guard let groups = decorations else { return }

    // Drop whole groups that are no longer requested so an empty decorations
    // prop actually clears what was previously applied.
    let requestedGroups = Set(groups.map(\.name))
    for staleGroup in activeDecorationGroups.subtracting(requestedGroups) {
      // This Readium fork has no removeDecorations API; applying an empty
      // list clears the whole group.
      navigator.apply(decorations: [], in: staleGroup)
      activeDecorationGroups.remove(staleGroup)
    }
    for group in groups {
      let readiumDecorations = group.decorations.compactMap { dec -> RDecoration? in
        return nitroDecorationToReadium(dec)
      }

      // apply() replaces the entire group state, so removed ids and updated
      // highlights are handled by the diff inside the navigator.
      navigator.apply(decorations: readiumDecorations, in: group.name)

      // Observer registration is deduped separately from applied groups so a
      // removed-then-reapplied group never registers twice.
      if !observedDecorationGroups.contains(group.name) {
        observedDecorationGroups.insert(group.name)

        navigator.observeDecorationInteractions(inGroup: group.name) { [weak self] event in
          guard let self = self else { return }

          let decorationPayload = readiumDecorationToNitro(event.decoration, group: event.group)

          var rect: Rect?
          if let r = event.rect {
            rect = Rect(x: Double(r.origin.x), y: Double(r.origin.y), width: Double(r.size.width), height: Double(r.size.height))
          }

          var point: Point?
          if let p = event.point {
            point = Point(x: Double(p.x), y: Double(p.y))
          }

          let payload = DecorationActivatedEvent(
            decoration: decorationPayload,
            group: event.group,
            rect: rect,
            point: point
          )

          self.onDecorationActivated?(payload)
        }
      }
    }
  }

  // MARK: - Selection Actions

  private func updateSelectionActions() {
    guard let actions = selectionActions, !actions.isEmpty else { return }
    // iOS bakes editing actions into the navigator's Configuration at init, so a
    // runtime update would mean rebuilding the navigator (losing position,
    // selection and submitted preferences). `EPUBViewController.updateSelectionActions`
    // reports this rather than pretending it worked; Android applies it live.
  }

  // MARK: - View lifecycle

  private func addViewControllerAsSubview(host vc: ReadiumReaderHosting) {
    attachReaderHost(vc)
    attemptEmbedReaderView()
  }

  private func attachReaderHost(_ vc: ReadiumReaderHosting) {
    if readerHost === vc {
      return
    }

    detachEmbeddedReaderView()

    vc.publisher.sink(receiveValue: { [weak self] locator in
      guard let self = self else { return }
      let nitroLocator = readiumLocatorToNitro(locator)
      self.onLocationChange?(nitroLocator)
    })
    .store(in: &subscriptions)

    readerHost = vc

    if let audiobookVC = vc as? AudiobookViewController {
      AudiobookSession.shared.adopt(audiobookVC, url: audiobookVC.bookId)
      audiobookVC.setBookmarks(audiobookBookmarks ?? [])
      audiobookVC.onPlaybackStateChange = { [weak self] state in
        self?.onAudiobookPlaybackStateChange?(state)
        AudiobookSession.shared.receivePlayback(state)
      }
      audiobookVC.onBookmarkChange = { [weak self] event in
        self?.onAudiobookBookmarkChange?(event)
      }
    }

    if let epubVC = vc as? EPUBViewController {
      epubVC.hidesSelectionMenu = hidesSelectionMenu ?? false
      epubVC.onSelectionChange = { [weak self] locator, highlight, frame in
        self?.onSelectionChange?(
          SelectionEvent(
            locator: locator.map { readiumLocatorToNitro($0) },
            selectedText: highlight,
            rect: frame.map {
              Rect(x: Double($0.minX), y: Double($0.minY), width: Double($0.width), height: Double($0.height))
            }
          )
        )
      }
    }

    if let comic = vc as? ComicImageViewController {
      comic.onLayoutChange = { [weak self, weak comic] event in
        guard let self, let comic, self.readerHost === comic else { return }
        self.onComicLayoutChange?(event)
      }
    }
    if preferences != nil { updatePreferences() }
    if decorations != nil { updateDecorations() }
    bindReaderTapHandler()
    bindComicBoundaryHandlers()
    updateComicBoundaryPages()
  }

  // MARK: - Comic chapter boundaries

  private func updateComicBoundaryPages() {
    guard let comicReader = readerHost as? ComicImageViewController else { return }
    comicReader.setBoundaryPages(
      previous: comicBoundaryPages?.previous.map(comicBoundaryContent),
      next: comicBoundaryPages?.next.map(comicBoundaryContent)
    )
  }

  private func bindComicBoundaryHandlers() {
    guard let comicReader = readerHost as? ComicImageViewController else { return }
    comicReader.onBoundaryChange = { [weak self] kind in
      self?.onComicBoundaryChange?(ComicBoundaryChangeEvent(kind: kind?.rawValue))
    }
    comicReader.onBoundaryAction = { [weak self] kind, actionId in
      self?.onComicBoundaryAction?(ComicBoundaryActionEvent(kind: kind.rawValue, actionId: actionId))
    }
  }

  private func comicBoundaryContent(_ page: ComicBoundaryPage) -> ComicBoundaryContent {
    ComicBoundaryContent(
      finishedLabel: page.finishedLabel,
      finishedTitle: page.finishedTitle,
      label: page.label,
      title: page.title,
      actions: (page.actions ?? []).map {
        ComicBoundaryContent.Action(id: $0.id, label: $0.label, secondary: $0.secondary ?? false)
      }
    )
  }

  private func bindReaderTapHandler() {
    if let readerVC = readerHost as? ReaderViewController {
      readerVC.onTap = { [weak self] point in
        self?.onTap?(Point(x: Double(point.x), y: Double(point.y)))
      }
      return
    }
    // The comic reader is a bare UIViewController over a UIScrollView rather
    // than a Readium navigator, so it carries its own tap recognizer.
    if let comicReader = readerHost as? ComicImageViewController {
      comicReader.onTap = { [weak self] point in
        self?.onTap?(Point(x: Double(point.x), y: Double(point.y)))
      }
    }
  }

  private func attemptEmbedReaderView() {
    guard let vc = readerHost, !isReaderEmbedded else { return }
    guard hostView.window != nil,
          hostView.superview != nil,
          let containerViewController = parentViewController else {
      print(
        "[ReadiumNative] Reader not embedded yet (window: \(hostView.window != nil), superview: \(hostView.superview != nil), parentVC: \(parentViewController != nil))"
      )
      return
    }

    let readerVC = vc.viewController
    readerVC.willMove(toParent: nil)
    readerVC.view.removeFromSuperview()
    readerVC.removeFromParent()

    containerViewController.addChild(readerVC)
    let rootView = readerVC.view!
    hostView.addSubview(rootView)
    readerVC.didMove(toParent: containerViewController)

    rootView.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      rootView.topAnchor.constraint(equalTo: hostView.topAnchor),
      rootView.bottomAnchor.constraint(equalTo: hostView.bottomAnchor),
      rootView.leftAnchor.constraint(equalTo: hostView.leftAnchor),
      rootView.rightAnchor.constraint(equalTo: hostView.rightAnchor),
    ])

    isReaderEmbedded = true
    notifyPublicationReadyIfNeeded(for: vc)
  }

  private func notifyPublicationReadyIfNeeded(for vc: ReadiumReaderHosting) {
    guard !hasNotifiedPublicationReady else { return }
    hasNotifiedPublicationReady = true

    Task { @MainActor [weak self] in
      guard let self = self else { return }

      let tocResult = await vc.publication.tableOfContents()
      let positionsResult = await vc.publication.positions()

      var tocLinks: [Link] = []
      switch tocResult {
      case .success(let links):
        tocLinks = flattenReadiumLinks(links)
      case .failure:
        tocLinks = []
      }

      var positions: [Locator] = []
      switch positionsResult {
      case .success(let pos):
        positions = pos.map { readiumLocatorToNitro($0) }
      case .failure:
        positions = []
      }
      if positions.isEmpty, let comicReader = vc as? ComicImageViewController {
        positions = comicReader.positions().map { readiumLocatorToNitro($0) }
      }

      let metadata = readiumMetadataToNitro(vc.publication.metadata)
      let searchLink = vc.publication.linkWithRel(.search)

      let event = PublicationReadyEvent(
        tableOfContents: tocLinks,
        positions: positions,
        metadata: metadata,
        capabilities: PublicationCapabilities(
          search: vc.publication.isSearchable || searchLink != nil,
          searchHref: searchLink?.href
        )
      )

      self.onPublicationReady?(event)
    }
  }

  private func detachEmbeddedReaderView() {
    guard let host = readerHost, isReaderEmbedded else { return }

    let vc = host.viewController
    vc.willMove(toParent: nil)
    if vc.view.superview != nil {
      vc.view.removeFromSuperview()
    }
    vc.removeFromParent()
    isReaderEmbedded = false
  }

  // MARK: - Imperative navigation

  func goTo(locator: Locator) {
    Task { @MainActor [weak self] in
      guard let self else { return }
      guard let readiumLocator = nitroLocatorToReadium(locator) else { return }
      await self.readerHost?.goTo(readiumLocator)
    }
  }

  func goForward() {
    Task { @MainActor [weak self] in
      await self?.readerHost?.goForward()
    }
  }

  func goBackward() {
    Task { @MainActor [weak self] in
      await self?.readerHost?.goBackward()
    }
  }

  func evaluateJavaScript(script: String) -> Promise<String> {
    Promise.async { @MainActor [weak self] in
      guard let reader = self?.readerHost as? EPUBViewController else { return "" }
      return await reader.evaluateJavaScript(script)
    }
  }

  func clearSelection() {
    DispatchQueue.main.async { [weak self] in
      (self?.readerHost as? EPUBViewController)?.clearSelection()
    }
  }

  func search(query: String) -> Promise<PublicationSearchPage> {
    Promise.async { [weak self] in
      guard let self else {
        throw NSError(
          domain: "ReadiumSearch",
          code: 1,
          userInfo: [NSLocalizedDescriptionKey: "Reader is unavailable."]
        )
      }
      self.cancelSearch()
      guard let publication = self.readerHost?.publication else {
        throw NSError(
          domain: "ReadiumSearch",
          code: 2,
          userInfo: [NSLocalizedDescriptionKey: "Publication is not ready."]
        )
      }
      let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !normalizedQuery.isEmpty else {
        throw NSError(
          domain: "ReadiumSearch",
          code: 3,
          userInfo: [NSLocalizedDescriptionKey: "Search query must not be empty."]
        )
      }
      let iterator = try await publication.search(query: normalizedQuery).get()
      self.searchIterator = iterator
      self.searchQuery = normalizedQuery
      self.searchResultOffset = 0
      return try await self.nextSearchPage(iterator: iterator, query: normalizedQuery)
    }
  }

  func searchNext() -> Promise<PublicationSearchPage> {
    Promise.async { [weak self] in
      guard let self, let iterator = self.searchIterator else {
        return PublicationSearchPage(
          query: self?.searchQuery ?? "",
          locators: [],
          total: nil,
          hasNext: false
        )
      }
      return try await self.nextSearchPage(iterator: iterator, query: self.searchQuery)
    }
  }

  private func nextSearchPage(
    iterator: SearchIterator,
    query: String
  ) async throws -> PublicationSearchPage {
    guard let collection = try await iterator.next().get() else {
      let total = iterator.resultCount.map(Double.init)
      iterator.close()
      if searchIterator === iterator { searchIterator = nil }
      return PublicationSearchPage(
        query: query,
        locators: [],
        total: total,
        hasNext: false
      )
    }
    searchResultOffset += collection.locators.count
    let total = iterator.resultCount
    return PublicationSearchPage(
      query: query,
      locators: collection.locators.map { readiumLocatorToNitro($0) },
      total: total.map(Double.init),
      hasNext: total.map { searchResultOffset < $0 } ?? !collection.locators.isEmpty
    )
  }

  func cancelSearch() {
    searchIterator?.close()
    searchIterator = nil
    searchResultOffset = 0
  }

  func play() {
    if readerHost is AudiobookViewController {
      AudiobookSession.shared.play()
    }
  }

  func pause() {
    if readerHost is AudiobookViewController {
      AudiobookSession.shared.pause()
    }
  }

  func seekTo(position: Double) {
    if readerHost is AudiobookViewController {
      AudiobookSession.shared.seekTo(position)
    }
  }

  func setPlaybackRate(rate: Double) {
    if readerHost is AudiobookViewController {
      AudiobookSession.shared.setPlaybackRate(rate)
    }
  }

  func setVolume(volume: Double) {
    if readerHost is AudiobookViewController {
      AudiobookSession.shared.setVolume(volume)
    }
  }

  func setSleepTimer(seconds: Double?) {
    if readerHost is AudiobookViewController {
      AudiobookSession.shared.setSleepTimer(seconds)
    }
  }

  func destroy() {
    if Thread.isMainThread {
      cleanup()
    } else {
      DispatchQueue.main.async { [weak self] in
        self?.cleanup()
      }
    }
  }

  // Cleanup
  func cleanup() {
    teardownReader()
  }
}

// MARK: - SelectionActionDelegate

extension HybridReadiumView: SelectionActionDelegate {
  func onSelectionAction(actionId: String, locator: RLocator, selectedText: String) {
    let nitroLocator = readiumLocatorToNitro(locator)

    let event = SelectionActionEvent(
      locator: nitroLocator,
      selectedText: selectedText,
      actionId: actionId
    )

    self.onSelectionAction?(event)
  }
}
