import Combine
import ReadiumShared
import UIKit

final class ComicImageViewController: UIViewController, ReadiumReaderHosting {
  let publication: Publication
  let bookId: String
  var viewController: UIViewController { self }

  private let subject = PassthroughSubject<ReadiumShared.Locator, Never>()
  lazy var publisher = subject.eraseToAnyPublisher()

  private let scrollView = UIScrollView()
  private let stackView = UIStackView()
  private let loadingIndicator = UIActivityIndicatorView(style: .large)
  private let links: [RLink]
  /// Decoded images; only pages in `ComicPagePlanner.decodeWindow` hold one.
  private var images: [UIImage?]
  /// Longest side, in pixels, each held image was decoded for.
  private var decodedPixelSizes: [CGFloat]
  /// Intrinsic pixel size per page, known from the image header before decoding.
  private var pageSizes: [CGSize?]
  private var imageViews: [UIImageView] = []
  /// Stack-to-scroll-view constraints for the current mode.
  private var imageSizeConstraints: [NSLayoutConstraint] = []
  /// Per-page width/height constraints, kept and updated in place so a page
  /// learning its size re-lays out that page only.
  private var pageConstraints: [Int: (width: NSLayoutConstraint, height: NSLayoutConstraint)] = [:]
  private var initialLocator: ReadiumShared.Locator?
  private var currentIndex = 0
  // A spread's cursor and saved progress name opposite ends. Neither replaces
  // the page a reader opened or picked while looking at a pair.
  private var focusedPage: Int?
  private var reportedSpreadMode: Bool?
  private var reportedFocus: Int?
  private var reportedTabletop: CGFloat?
  var onLayoutChange: ((ComicLayoutEvent) -> Void)?
  private var preferences: Preferences?
  /// Double-page pairing, rebuilt when the spread preferences change.
  private var spreadLayout: ComicSpreadLayout?
  /// Viewport the layout was last applied for while zoomed; a new size resets zoom.
  private var zoomedViewport: CGSize?
  private var isApplyingProgrammaticScroll = false
  private var isClampingContentOffset = false
  /// Reading direction of the last page change, in index space (+1 forward).
  private var loadDirection = 1
  private var warmer: ComicPageWarmer?
  private var decodingIndices = Set<Int>()
  private var inFlightData: [Int: Task<Data?, Never>] = [:]
  private var pendingSizeIndices = Set<Int>()
  private var isSizeFlushScheduled = false

  /// Chapter boundary pages; attached around the pages in scroll modes only.
  private var boundaryContent: [ComicBoundaryKind: ComicBoundaryContent] = [:]
  private var boundaryViews: [ComicBoundaryKind: ComicBoundaryPageView] = [:]
  private var activeBoundary: ComicBoundaryKind?

  /// Taps on the page, in this reader's coordinate space. Android's
  /// ComicReaderFragment emits the same event from its own touch stream.
  var onTap: ((CGPoint) -> Void)?
  /// The boundary page that fills the viewport, or nil when a comic page does.
  var onBoundaryChange: ((ComicBoundaryKind?) -> Void)?
  /// A boundary page button was pressed.
  var onBoundaryAction: ((ComicBoundaryKind, String) -> Void)?

  init(
    publication: Publication,
    locator: ReadiumShared.Locator?,
    bookId: String
  ) {
    self.publication = publication
    self.bookId = bookId
    self.initialLocator = locator
    let bitmapLinks = publication.readingOrder.filter { $0.mediaType?.isBitmap == true }
    self.links = bitmapLinks.isEmpty ? publication.readingOrder : bitmapLinks
    self.images = Array(repeating: nil, count: links.count)
    self.decodedPixelSizes = Array(repeating: 0, count: links.count)
    self.pageSizes = Array(repeating: nil, count: links.count)
    super.init(nibName: nil, bundle: nil)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    applyTheme()
    configureScrollView()
    #if compiler(>=6.4)
    if #available(iOS 27.1, *) {
      view.addInteraction(UIHingeInteraction { [weak self] _, _ in
        guard let self, self.preferences?.comicAdaptive == true else { return }
        self.view.setNeedsLayout()
      })
    }
    #endif
    configureLoadingIndicator()
    Task { await loadImages() }
  }

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    applyLayoutForCurrentPreferences()
    reportLayout()
  }

  func updatePreferences(_ preferences: Preferences) {
    let target = isPaginatedMode && self.preferences?.comicAdaptive == true
      ? focusedPage ?? currentIndex : currentIndex
    let changedPagination = self.preferences?.scroll != preferences.scroll
    if (self.preferences?.comicAdaptive == true) != (preferences.comicAdaptive == true) {
      // Switching to a scrolling layout also changes who owns the page width.
      for constraints in pageConstraints.values {
        NSLayoutConstraint.deactivate([constraints.width, constraints.height])
      }
      pageConstraints.removeAll()
    }
    if self.preferences?.comicSpreadCoverAlone != preferences.comicSpreadCoverAlone
      || self.preferences?.comicSpreadShift != preferences.comicSpreadShift {
      spreadLayout = nil
      reportedSpreadMode = nil
    }
    self.preferences = preferences
    guard isViewLoaded else { return }
    resetZoom()
    applyTheme()
    if changedPagination {
      rebuildArrangedSubviews()
    }
    applyLayoutForCurrentPreferences()
    navigateToIndex(target, animated: false, emit: false)
  }

  /// Sets the chapter boundary pages. Adding or removing one keeps the
  /// current page where it is on screen.
  func setBoundaryPages(previous: ComicBoundaryContent?, next: ComicBoundaryContent?) {
    var content: [ComicBoundaryKind: ComicBoundaryContent] = [:]
    content[.previous] = previous
    content[.next] = next
    guard content != boundaryContent else { return }
    let presenceChanged = Set(content.keys) != Set(boundaryContent.keys)
    boundaryContent = content
    guard isViewLoaded, !imageViews.isEmpty else { return }
    guard presenceChanged, !isPaginatedMode else {
      configureBoundaryViews()
      return
    }
    let anchor = scrollAnchor()
    rebuildArrangedSubviews()
    applyLayoutForCurrentPreferences()
    scrollView.layoutIfNeeded()
    if let anchor {
      restoreScrollAnchor(anchor)
    }
    updateActiveBoundary()
  }

  func positions() -> [ReadiumShared.Locator] {
    links.indices.map { locator(for: $0) }
  }

  @MainActor
  func goTo(_ locator: ReadiumShared.Locator) async {
    let index = index(for: locator) ?? currentIndex
    navigateToIndex(index, animated: true)
  }

  @MainActor
  func goForward() async {
    if isWebtoonMode {
      scrollWebtoon(forward: true)
      return
    }
    let target = isDoublePageMode && isPaginatedMode
      ? spreads().nextSpreadStart(from: currentIndex)
      : (currentIndex + 1 <= links.count - 1 ? currentIndex + 1 : nil)
    guard let target else {
      if let boundary = attachedBoundaryView(.next) {
        scrollToBoundary(boundary)
      }
      return
    }
    navigateToIndex(target, animated: true)
  }

  @MainActor
  func goBackward() async {
    if isWebtoonMode {
      scrollWebtoon(forward: false)
      return
    }
    let target = isDoublePageMode && isPaginatedMode
      ? spreads().previousSpreadStart(from: currentIndex)
      : (currentIndex - 1 >= 0 ? currentIndex - 1 : nil)
    guard let target else {
      if let boundary = attachedBoundaryView(.previous) {
        scrollToBoundary(boundary)
      }
      return
    }
    navigateToIndex(target, animated: true)
  }

  /// The double-page pairing for the current preferences.
  private func spreads() -> ComicSpreadLayout {
    if let spreadLayout { return spreadLayout }
    let layout = ComicSpreadLayout(
      standalone: links.map { link in
        ComicSpreadLayout.isStandalone(
          width: link.width,
          height: link.height,
          page: link.properties.otherProperties["page"] as? String
        )
      },
      coverAlone: preferences?.comicSpreadCoverAlone ?? true,
      shift: preferences?.comicSpreadShift ?? false,
      hints: links.map { $0.properties.otherProperties["readerSpread"] as? String }
    )
    spreadLayout = layout
    return layout
  }

  private func configureScrollView() {
    scrollView.translatesAutoresizingMaskIntoConstraints = false
    scrollView.delegate = self
    scrollView.contentInsetAdjustmentBehavior = .never
    scrollView.isDirectionalLockEnabled = true
    // Pinch to zoom the page (or the whole strip in scroll modes).
    scrollView.minimumZoomScale = 1
    scrollView.maximumZoomScale = 4
    scrollView.bouncesZoom = true
    scrollView.showsVerticalScrollIndicator = false
    scrollView.showsHorizontalScrollIndicator = false
    view.addSubview(scrollView)

    // This reader is a bare UIViewController over a UIScrollView, not a
    // Readium VisualNavigator, so it never gets the shared `.tap` observer that
    // ReaderViewController installs. Without this, a host has no way to receive
    // comic taps on iOS — the app's tap zones and tap-to-toggle-chrome have no
    // native path here. Android classifies taps in ComicReaderFragment instead,
    // so the two readers reach the same behaviour by different means.
    let tapRecognizer = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
    tapRecognizer.cancelsTouchesInView = false
    tapRecognizer.delegate = self
    scrollView.addGestureRecognizer(tapRecognizer)
    let focus = UILongPressGestureRecognizer(target: self, action: #selector(focusPage(_:)))
    focus.delegate = self
    scrollView.addGestureRecognizer(focus)

    stackView.translatesAutoresizingMaskIntoConstraints = false
    stackView.alignment = .center
    scrollView.addSubview(stackView)

    NSLayoutConstraint.activate([
      scrollView.topAnchor.constraint(equalTo: view.topAnchor),
      scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
      scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      stackView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
      stackView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
      stackView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
      stackView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
    ])
  }

  /// Tap in the reader's own coordinate space, matching the `Point` that
  /// `ReadiumView.onTap` receives from a VisualNavigator tap.
  @objc private func handleTap(_ recognizer: UITapGestureRecognizer) {
    guard recognizer.state == .ended else { return }
    // While zoomed the content is scaled and offset; report where the finger
    // is on screen so tap zones still match what the reader sees.
    onTap?(recognizer.location(in: isZoomed ? view : scrollView))
  }

  @objc private func focusPage(_ gesture: UILongPressGestureRecognizer) {
    guard gesture.state == .began, preferences?.comicAdaptive == true, isSpreadPaging,
          let page = visiblePageIndices.first(where: {
            imageViews[$0].bounds.contains(gesture.location(in: imageViews[$0]))
          }) else { return }
    focusedPage = page
    reportLayout(focusGesture: true)
    UISelectionFeedbackGenerator().selectionChanged()
  }

  private func reportLayout(focusGesture: Bool = false) {
    guard preferences?.comicAdaptive == true, isPaginatedMode, let focusedPage else {
      reportedSpreadMode = nil
      reportedFocus = nil
      return
    }
    let regrouped = reportedSpreadMode != isSpreadPaging
    let tabletop = paneLayout.tabletopTop
    guard regrouped || focusGesture || reportedFocus != focusedPage || reportedTabletop != tabletop else { return }
    reportedTabletop = tabletop
    let starts: [Double]? = regrouped
      ? (isSpreadPaging ? spreads().spreads.map { Double($0[0]) } : []) : nil
    reportedSpreadMode = isSpreadPaging
    reportedFocus = focusedPage
    onLayoutChange?(ComicLayoutEvent(focusIndex: Double(focusedPage),
                                     pageCount: Double(links.count), spreadStarts: starts,
                                     tabletopTop: tabletop.map { Double($0) }, focusGesture: focusGesture))
  }

  private var zoomViewport: CGSize {
    preferences?.comicAdaptive == true && isPaginatedMode ? paneLayout.frame.size : scrollView.bounds.size
  }

  private var isZoomed: Bool {
    scrollView.zoomScale > 1.01
  }

  private func resetZoom() {
    zoomedViewport = nil
    guard scrollView.zoomScale != 1 else { return }
    scrollView.setZoomScale(1, animated: false)
    scrollView.isPagingEnabled = isPaginatedMode
  }

  private func configureLoadingIndicator() {
    loadingIndicator.translatesAutoresizingMaskIntoConstraints = false
    loadingIndicator.color = .white
    loadingIndicator.startAnimating()
    view.addSubview(loadingIndicator)
    NSLayoutConstraint.activate([
      loadingIndicator.centerXAnchor.constraint(equalTo: view.centerXAnchor),
      loadingIndicator.centerYAnchor.constraint(equalTo: view.centerYAnchor),
    ])
  }

  private func loadImages() async {
    await MainActor.run {
      imageViews = links.enumerated().map { index, _ in
        let imageView = UIImageView()
        imageView.tag = index
        imageView.contentMode = .scaleAspectFit
        imageView.clipsToBounds = true
        imageView.backgroundColor = self.readerBackgroundColor
        imageView.translatesAutoresizingMaskIntoConstraints = false
        return imageView
      }
      rebuildArrangedSubviews()
      applyLayoutForCurrentPreferences()
    }

    let startIndex = initialLocator.flatMap(index(for:)) ?? 0
    await MainActor.run {
      currentIndex = startIndex
      focusedPage = startIndex
      warmer = ComicPageWarmer { [weak self] index in
        guard let self else { throw CancellationError() }
        try await self.warmPage(index)
      }
    }
    // The first page goes first; navigating below plans everything else.
    await decodePage(startIndex)

    await MainActor.run {
      loadingIndicator.stopAnimating()
      loadingIndicator.removeFromSuperview()
      navigateToIndex(startIndex, animated: false)
      initialLocator = nil
    }
  }

  // MARK: - Page loading
  //
  // Every page is downloaded in reading order by `ComicPageWarmer` (streamed
  // pages land in `ComicPageDiskCache`); each download reads the page's pixel
  // size from its header so placeholders match the page before it is decoded;
  // only pages inside `ComicPagePlanner.decodeWindow` hold a decoded image.
  // Mirrors Android's ComicReaderFragment.

  /// Moves the cursor and re-plans downloads and decoded pages around it.
  @MainActor
  private func setCurrentIndex(_ index: Int) {
    if index != currentIndex {
      loadDirection = index > currentIndex ? 1 : -1
    }
    currentIndex = index
    refreshPageLoading()
  }

  @MainActor
  private func refreshPageLoading() {
    guard !links.isEmpty, !imageViews.isEmpty else { return }
    warmer?.plan(
      ComicPagePlanner.warmupOrder(pageCount: links.count, cursor: currentIndex, direction: loadDirection)
    )
    let window = currentDecodeWindow
    for index in images.indices where images[index] != nil && !window.contains(index) {
      images[index] = nil
      decodedPixelSizes[index] = 0
      imageViews[index].image = nil
    }
    // Decode nearest-first so the visible page never waits behind its neighbours.
    for index in window.sorted(by: { abs($0 - currentIndex) < abs($1 - currentIndex) }) {
      Task { await decodePage(index) }
    }
  }

  private var currentDecodeWindow: Set<Int> {
    ComicPagePlanner.decodeWindow(
      pageCount: links.count,
      cursor: currentIndex,
      direction: loadDirection,
      paginated: isPaginatedMode,
      doublePage: isDoublePageMode
    )
  }

  /// Warmup task: fetch (and disk-cache) the page and learn its size from the header.
  @MainActor
  private func warmPage(_ index: Int) async throws {
    guard let data = await pageData(index) else {
      throw CocoaError(.fileReadUnknown)
    }
    let size = await Task.detached(priority: .utility) { ComicPageImage.pixelSize(of: data) }.value
    if let size {
      setPageSize(size, at: index)
    }
  }

  /// Decodes a page, or re-decodes it when its image is now drawn larger than
  /// it was decoded for. The old image stays on screen until the new one lands.
  @MainActor
  private func decodePage(_ index: Int) async {
    guard images.indices.contains(index), needsDecode(index), !decodingIndices.contains(index) else { return }
    decodingIndices.insert(index)
    defer { decodingIndices.remove(index) }

    guard let data = await pageData(index) else { return }
    if pageSizes[index] == nil {
      let size = await Task.detached(priority: .userInitiated) { ComicPageImage.pixelSize(of: data) }.value
      if let size { setPageSize(size, at: index) }
    }
    guard let maxPixelSize = targetPixelSize(index) else { return }
    let image = await Task.detached(priority: .userInitiated) {
      ComicPageImage.decode(data, maxPixelSize: maxPixelSize)
    }.value

    guard let image, currentDecodeWindow.contains(index) else { return }
    images[index] = image
    decodedPixelSizes[index] = maxPixelSize
    imageViews[index].image = image
    // The layout may have grown the page while it was decoding.
    if needsDecode(index) {
      Task { await decodePage(index) }
    }
  }

  /// Longest side, in pixels, a page must be decoded at to stay sharp at its
  /// current display size. Before the first layout the screen stands in for
  /// the viewport; a later layout re-decodes the page if that was too small.
  private func targetPixelSize(_ index: Int) -> CGFloat? {
    guard let naturalSize = pageSizes[index] else { return nil }
    let screen = view.window?.screen ?? UIScreen.main
    let viewport = [scrollView.bounds.size, view.bounds.size, screen.bounds.size]
      .first { $0.width > 0 && $0.height > 0 } ?? screen.bounds.size
    let displaySize = displayedImageSize(for: naturalSize, viewport: viewport)
    let scale = traitCollection.displayScale > 0 ? traitCollection.displayScale : screen.scale
    return max(displaySize.width, displaySize.height) * scale
  }

  /// True when a page holds no image, or one decoded noticeably smaller than
  /// it is drawn now: decoded before the first layout, or in a mode that drew
  /// it smaller (a webtoon strip fit to the screen height in paginated mode).
  private func needsDecode(_ index: Int) -> Bool {
    guard images[index] != nil else { return true }
    guard let target = targetPixelSize(index) else { return false }
    return decodedPixelSizes[index] < target * 0.9
  }

  /// Re-decodes held pages that the current layout draws larger than they
  /// were decoded for.
  private func refreshDecodedResolution() {
    for index in currentDecodeWindow
    where images[index] != nil && !decodingIndices.contains(index) && needsDecode(index) {
      Task { await decodePage(index) }
    }
  }

  /// Page bytes, shared between the warmer and the decoder so a page is never
  /// fetched twice at once. Streamed pages are served from (and written to)
  /// the disk cache; local publications read straight from the publication.
  @MainActor
  private func pageData(_ index: Int) async -> Data? {
    if let pending = inFlightData[index] {
      return await pending.value
    }
    let publication = publication
    let link = links[index]
    let task = Task.detached(priority: .userInitiated) { () -> Data? in
      guard let resource = publication.get(link) else { return nil }
      let cacheKey = resource.sourceURL.flatMap { ComicPageDiskCache.key(for: $0.url) }
      let cache = cacheKey == nil ? nil : ComicPageDiskCache.shared
      if let cacheKey, let cached = cache?.read(cacheKey) {
        return cached
      }
      guard let data = try? await resource.read().get() else { return nil }
      if let cacheKey {
        cache?.write(data, for: cacheKey)
      }
      return data
    }
    inFlightData[index] = task
    let data = await task.value
    if inFlightData[index] == task {
      inFlightData[index] = nil
    }
    return data
  }

  @MainActor
  private func setPageSize(_ size: CGSize, at index: Int) {
    guard pageSizes.indices.contains(index), pageSizes[index] != size else { return }
    pageSizes[index] = size
    pendingSizeIndices.insert(index)
    guard !isSizeFlushScheduled else { return }
    isSizeFlushScheduled = true
    // Coalesce the sizes learned in one run-loop turn into a single layout pass.
    Task { @MainActor [weak self] in
      self?.flushPageSizes()
    }
  }

  /// Re-sizes pages whose size became known, holding the current page in place
  /// so content above it cannot shift the reader.
  private func flushPageSizes() {
    isSizeFlushScheduled = false
    let indices = pendingSizeIndices
    pendingSizeIndices.removeAll()
    let viewport = scrollView.bounds.size
    guard isViewLoaded, viewport.width > 0, viewport.height > 0 else { return }

    let anchor = scrollAnchor()
    for index in indices where imageViews.indices.contains(index) && imageViews[index].superview != nil {
      let naturalSize = pageSizes[index] ?? viewport
      setPageConstraints(index, size: displayedImageSize(for: naturalSize, viewport: viewport))
    }
    guard let anchor else { return }
    scrollView.layoutIfNeeded()
    restoreScrollAnchor(anchor)
  }

  private func scrollAnchor() -> (index: Int, offset: CGFloat)? {
    guard !isPaginatedMode, !isApplyingProgrammaticScroll, imageViews.indices.contains(currentIndex) else {
      return nil
    }
    let anchorView = imageViews[currentIndex]
    guard anchorView.superview != nil else { return nil }
    return (currentIndex, anchorPosition(of: anchorView))
  }

  private func restoreScrollAnchor(_ anchor: (index: Int, offset: CGFloat)) {
    let drift = anchorPosition(of: imageViews[anchor.index]) - anchor.offset
    guard abs(drift) >= 0.5 else { return }
    var offset = scrollView.contentOffset
    if isHorizontalScrollMode {
      offset.x = max(offset.x + drift, 0)
    } else {
      offset.y = max(offset.y + drift, 0)
    }
    // Assigning (rather than setContentOffset(_:animated:)) keeps any
    // in-flight deceleration going from the corrected position.
    scrollView.contentOffset = offset
  }

  private func anchorPosition(of view: UIView) -> CGFloat {
    let frame = view.convert(view.bounds, to: scrollView)
    return isHorizontalScrollMode
      ? frame.minX - scrollView.contentOffset.x
      : frame.minY - scrollView.contentOffset.y
  }

  private func setPageConstraints(_ index: Int, size: CGSize) {
    if let constraints = pageConstraints[index] {
      if constraints.width.constant != size.width { constraints.width.constant = size.width }
      if constraints.height.constant != size.height { constraints.height.constant = size.height }
      return
    }
    let imageView = imageViews[index]
    let width = imageView.widthAnchor.constraint(equalToConstant: size.width)
    // The stack owns the available slot during a resize.
    if preferences?.comicAdaptive == true && isPaginatedMode { width.priority = .defaultHigh }
    let height = imageView.heightAnchor.constraint(equalToConstant: size.height)
    NSLayoutConstraint.activate([width, height])
    pageConstraints[index] = (width, height)
  }

  private func rebuildArrangedSubviews() {
    clearImageSizeConstraints()
    removeArrangedSubviews(from: stackView)

    if isPaginatedMode {
      addPaginatedSubviews()
    } else {
      addBoundarySubview(.previous)
      imageViews.forEach { stackView.addArrangedSubview($0) }
      addBoundarySubview(.next)
    }
  }

  // MARK: - Chapter boundary pages

  private func addBoundarySubview(_ kind: ComicBoundaryKind) {
    guard let content = boundaryContent[kind] else { return }
    let boundary: ComicBoundaryPageView
    if let existing = boundaryViews[kind] {
      boundary = existing
    } else {
      boundary = ComicBoundaryPageView()
      boundary.onAction = { [weak self] actionId in
        self?.onBoundaryAction?(kind, actionId)
      }
      boundaryViews[kind] = boundary
    }
    boundary.configure(content, textColor: readerTextColor, backgroundColor: readerBackgroundColor)
    stackView.addArrangedSubview(boundary)
    // A boundary page fills the viewport, like the web reader's.
    NSLayoutConstraint.activate([
      boundary.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
      boundary.heightAnchor.constraint(equalTo: scrollView.frameLayoutGuide.heightAnchor),
    ])
  }

  private func attachedBoundaryView(_ kind: ComicBoundaryKind) -> ComicBoundaryPageView? {
    guard !isPaginatedMode, let boundary = boundaryViews[kind], boundary.superview === stackView else {
      return nil
    }
    return boundary
  }

  private func configureBoundaryViews() {
    for (kind, boundary) in boundaryViews {
      guard let content = boundaryContent[kind] else { continue }
      boundary.configure(content, textColor: readerTextColor, backgroundColor: readerBackgroundColor)
    }
  }

  private func scrollToBoundary(_ boundary: UIView) {
    scrollView.layoutIfNeeded()
    let frame = boundary.convert(boundary.bounds, to: scrollView)
    let maxX = max(scrollView.contentSize.width - scrollView.bounds.width, 0)
    let maxY = max(scrollView.contentSize.height - scrollView.bounds.height, 0)
    let offset = isHorizontalScrollMode
      ? CGPoint(x: min(max(frame.minX, 0), maxX), y: 0)
      : CGPoint(x: 0, y: min(max(frame.minY, 0), maxY))
    // An unchanged offset ends no animation, which would leave the flag set.
    guard offset != scrollView.contentOffset else { return }
    isApplyingProgrammaticScroll = true
    scrollView.setContentOffset(offset, animated: true)
  }

  /// Offsets that keep boundary pages out of view, so programmatic page
  /// navigation lands on comic pages and only an explicit move past the first
  /// or last page reveals a boundary.
  private func pageOffsetRange() -> ClosedRange<CGFloat> {
    let horizontal = isHorizontalScrollMode
    var lower: CGFloat = 0
    var upper = CGFloat.greatestFiniteMagnitude
    if attachedBoundaryView(.previous) != nil, let first = imageViews.first {
      let frame = first.convert(first.bounds, to: scrollView)
      lower = horizontal ? frame.minX : frame.minY
    }
    if attachedBoundaryView(.next) != nil, let last = imageViews.last {
      let frame = last.convert(last.bounds, to: scrollView)
      upper = horizontal
        ? frame.maxX - scrollView.bounds.width
        : frame.maxY - scrollView.bounds.height
    }
    return lower...max(upper, lower)
  }

  /// Same rule as the web reader: a boundary page is active when the scroll
  /// sits at that end and the page covers the viewport center.
  private func updateActiveBoundary() {
    let active = currentActiveBoundary()
    guard active != activeBoundary else { return }
    activeBoundary = active
    onBoundaryChange?(active)
  }

  private func currentActiveBoundary() -> ComicBoundaryKind? {
    let horizontal = isHorizontalScrollMode
    let offset = horizontal ? scrollView.contentOffset.x : scrollView.contentOffset.y
    let viewportLength = horizontal ? scrollView.bounds.width : scrollView.bounds.height
    let contentLength = horizontal ? scrollView.contentSize.width : scrollView.contentSize.height
    guard viewportLength > 0 else { return nil }
    let center = offset + viewportLength / 2
    let edgeTolerance: CGFloat = 2
    for kind in [ComicBoundaryKind.previous, .next] {
      guard let boundary = attachedBoundaryView(kind) else { continue }
      if kind == .previous && offset > edgeTolerance { continue }
      if kind == .next && offset + viewportLength < contentLength - edgeTolerance { continue }
      let frame = boundary.convert(boundary.bounds, to: scrollView)
      let start = horizontal ? frame.minX : frame.minY
      let end = horizontal ? frame.maxX : frame.maxY
      if start <= center && end >= center { return kind }
    }
    return nil
  }

  private func addPaginatedSubviews() {
    guard !imageViews.isEmpty else { return }
    for index in visiblePageIndices {
      stackView.addArrangedSubview(imageViews[index])
    }
  }

  private func removeArrangedSubviews(from stack: UIStackView) {
    for arrangedSubview in stack.arrangedSubviews {
      if let nestedStack = arrangedSubview as? UIStackView {
        removeArrangedSubviews(from: nestedStack)
      }
      stack.removeArrangedSubview(arrangedSubview)
      arrangedSubview.removeFromSuperview()
    }
  }

  private func clearImageSizeConstraints() {
    NSLayoutConstraint.deactivate(imageSizeConstraints)
    imageSizeConstraints.removeAll()
  }

  private func applyLayoutForCurrentPreferences() {
    guard isViewLoaded else { return }
    if isZoomed {
      // Re-laying out under a zoom transform would fight it; keep the zoomed
      // layout until the viewport itself changes (e.g. rotation).
      if zoomedViewport == nil || zoomedViewport == zoomViewport { return }
      resetZoom()
    }

    clearImageSizeConstraints()

    let adaptive = isPaginatedMode && preferences?.comicAdaptive == true
    let frame = adaptive ? paneLayout.frame : view.bounds
    stackView.isLayoutMarginsRelativeArrangement = adaptive
    if adaptive {
      stackView.insetsLayoutMarginsFromSafeArea = false
      let margins = UIEdgeInsets(top: frame.minY, left: frame.minX,
                                 bottom: view.bounds.height - frame.maxY,
                                 right: view.bounds.width - frame.maxX)
      if stackView.layoutMargins != margins { stackView.layoutMargins = margins }
    }
    stackView.spacing = gap
    stackView.axis = isPaginatedMode || isHorizontalScrollMode ? .horizontal : .vertical
    stackView.distribution = adaptive ? .fillEqually : (isPaginatedMode ? .equalCentering : .fill)
    scrollView.isPagingEnabled = isPaginatedMode && !isZoomed
    applyTheme()
    applyScrollAxisPolicy()

    if isPaginatedMode {
      rebuildPaginatedSubviewsIfNeeded()
    }

    let viewport = scrollView.bounds.size
    guard viewport.width > 0, viewport.height > 0 else { return }

    if isPaginatedMode {
      imageSizeConstraints.append(stackView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor))
      imageSizeConstraints.append(stackView.heightAnchor.constraint(equalTo: scrollView.frameLayoutGuide.heightAnchor))
    } else if isHorizontalScrollMode {
      imageSizeConstraints.append(stackView.heightAnchor.constraint(equalTo: scrollView.frameLayoutGuide.heightAnchor))
    } else {
      imageSizeConstraints.append(stackView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor))
    }

    NSLayoutConstraint.activate(imageSizeConstraints)

    // Pages whose size is not known yet reserve the viewport.
    for (index, imageView) in imageViews.enumerated() where imageView.superview != nil {
      let naturalSize = pageSizes[index] ?? viewport
      setPageConstraints(index, size: displayedImageSize(for: naturalSize, viewport: viewport))
    }
    clampContentOffsetForCurrentMode()
    refreshDecodedResolution()
  }

  private func rebuildPaginatedSubviewsIfNeeded() {
    let visibleTags = stackView.arrangedSubviews.compactMap { ($0 as? UIImageView)?.tag }

    let expected = visiblePageIndices

    if visibleTags != expected {
      rebuildArrangedSubviews()
    }
  }

  private func navigateToIndex(_ index: Int, animated: Bool, emit: Bool = true) {
    guard !links.isEmpty else { return }
    // A saved locator names a spread's last page; the cursor sits on its first.
    let clamped = min(max(index, 0), links.count - 1)
    focusedPage = clamped
    setCurrentIndex(isSpreadPaging ? spreads().spread(containing: clamped).first ?? clamped : clamped)

    if isPaginatedMode {
      // A new page starts unzoomed.
      resetZoom()
      rebuildArrangedSubviews()
      applyLayoutForCurrentPreferences()
      scrollView.setContentOffset(.zero, animated: false)
    } else if imageViews.indices.contains(currentIndex) {
      scrollView.layoutIfNeeded()
      let targetView = imageViews[currentIndex]
      let rect = targetView.convert(targetView.bounds, to: scrollView)
      let range = pageOffsetRange()
      let offset: CGPoint
      if isHorizontalScrollMode {
        let x = max(rect.midX - scrollView.bounds.width / 2, 0)
        offset = CGPoint(x: min(max(x, range.lowerBound), range.upperBound), y: 0)
      } else {
        let y = max(rect.midY - scrollView.bounds.height / 2, 0)
        // Keep a zoomed reader's horizontal pan.
        let x = isZoomed ? scrollView.contentOffset.x : 0
        offset = CGPoint(x: x, y: min(max(y, range.lowerBound), range.upperBound))
      }
      isApplyingProgrammaticScroll = true
      scrollView.setContentOffset(offset, animated: animated)
      if !animated {
        isApplyingProgrammaticScroll = false
      }
    }

    reportLayout()
    if emit {
      subject.send(locator(for: progressIndex(currentIndex)))
    }
    if isPaginatedMode || !animated {
      updateActiveBoundary()
    }
  }

  /// Probe point at the viewport center along the scroll axis; nearest page
  /// center wins. Page centers are monotonic along the axis, so the distance to
  /// the probe is unimodal in the page index: walk from the current page toward
  /// the probe instead of measuring every page on every scroll event.
  private func updateCurrentIndexFromScrollPosition() {
    guard !isPaginatedMode, !links.isEmpty, imageViews.indices.contains(currentIndex) else { return }

    let probe = isHorizontalScrollMode
      ? scrollView.contentOffset.x + scrollView.bounds.width / 2
      : scrollView.contentOffset.y + scrollView.bounds.height / 2

    func distance(_ index: Int) -> CGFloat? {
      guard imageViews.indices.contains(index) else { return nil }
      let imageView = imageViews[index]
      guard imageView.superview != nil else { return nil }
      let frame = imageView.convert(imageView.bounds, to: scrollView)
      return abs((isHorizontalScrollMode ? frame.midX : frame.midY) - probe)
    }

    var closestIndex = currentIndex
    guard var closestDistance = distance(closestIndex) else { return }
    for step in [1, -1] {
      var candidate = closestIndex + step
      while let candidateDistance = distance(candidate), candidateDistance < closestDistance {
        closestIndex = candidate
        closestDistance = candidateDistance
        candidate += step
      }
    }

    guard closestIndex != currentIndex else { return }
    setCurrentIndex(closestIndex)
    subject.send(locator(for: closestIndex))
  }

  private func index(for locator: ReadiumShared.Locator) -> Int? {
    if let position = locator.locations.position, position > 0 {
      return min(position - 1, max(links.count - 1, 0))
    }

    return links.firstIndex { link in
      link.url().normalized.string == locator.href.normalized.string
        || link.url().string == locator.href.string
        || link.href == locator.href.string
    }
  }

  private func locator(for index: Int) -> ReadiumShared.Locator {
    let link = links[index]
    let total = max(links.count, 1)
    let totalProgression = total > 1 ? Double(index) / Double(total - 1) : 0
    return ReadiumShared.Locator(
      href: link.url(),
      mediaType: link.mediaType ?? MediaType("image/jpeg")!,
      title: link.title,
      locations: .init(
        progression: 0,
        totalProgression: totalProgression,
        position: index + 1
      )
    )
  }

  private var isPaginatedMode: Bool {
    !(preferences?.scroll ?? false)
  }

  private var isDoublePageMode: Bool {
    preferences?.spread == "always"
  }

  /// Paginated double-page mode, where the cursor moves a spread at a time.
  private var isSpreadPaging: Bool {
    isDoublePageMode && isPaginatedMode
  }

  /// The page saved progress records for `index`: the last page of its spread
  /// in double-page mode, so finishing the final spread reaches the end.
  private func progressIndex(_ index: Int) -> Int {
    guard isSpreadPaging, links.indices.contains(index) else { return index }
    return spreads().spread(containing: index).last ?? index
  }

  private var isHorizontalScrollMode: Bool {
    preferences?.comicReadingMode == "continuousHorizontal"
  }

  private var isWebtoonMode: Bool {
    preferences?.comicReadingMode == "webtoon"
  }

  private var isRTL: Bool {
    preferences?.readingProgression == "rtl"
  }

  /// Pages shown for the current page, left to right on screen.
  private var visiblePageIndices: [Int] {
    guard imageViews.indices.contains(currentIndex) else { return [] }
    guard isDoublePageMode else { return [currentIndex] }
    let spread = spreads().spread(containing: currentIndex)
      .filter { imageViews.indices.contains($0) }
    // RTL books put the first page of a spread on the right.
    return isRTL ? spread.reversed() : spread
  }

  private var gap: CGFloat {
    let requested = CGFloat(max(preferences?.pageMargins ?? 0, 0) * 16)
    return preferences?.comicAdaptive == true && isPaginatedMode ? paneLayout.gap : requested
  }

  private var readerBackgroundColor: UIColor {
    UIColor(readerHex: preferences?.backgroundColor) ?? .black
  }

  private var readerTextColor: UIColor {
    UIColor(readerHex: preferences?.textColor) ?? .white
  }

  private func applyTheme() {
    let color = readerBackgroundColor
    view.backgroundColor = color
    scrollView.backgroundColor = color
    stackView.backgroundColor = color
    imageViews.forEach { $0.backgroundColor = color }
    configureBoundaryViews()
  }

  // Work in view coordinates. A status rail can leave less room on one
  // side of the fold, so size both pages against the narrower half.
  private var division: CGRect? {
    #if compiler(>=6.4)
    if #available(iOS 27.1, *) {
      return view.reservedRegions(kind: .division).first(where: { $0.isActive })?.frame
    }
    #endif
    return nil
  }

  private var paneLayout: ComicPaneLayout {
    let safe = view.safeAreaLayoutGuide.layoutFrame
    return ComicPaneLayout(safe: safe.isEmpty ? view.bounds : safe, division: division,
                           paired: visiblePageIndices.count == 2,
                           requestedGap: CGFloat(max(preferences?.pageMargins ?? 0, 0) * 16))
  }

  private func displayedImageSize(for naturalSize: CGSize, viewport: CGSize) -> CGSize {
    let adaptive = preferences?.comicAdaptive == true && isPaginatedMode
    let viewport = adaptive ? paneLayout.frame.size : viewport
    let naturalWidth = max(naturalSize.width, 1)
    let naturalHeight = max(naturalSize.height, 1)
    // A cover or a stored two-page spread shows alone at full width.
    let pageWidth = isDoublePageMode && isPaginatedMode && visiblePageIndices.count > 1
      ? max((viewport.width - gap) / 2, 1)
      : viewport.width
    let scaleType = preferences?.comicScaleType ?? "originalSize"
    let widthLimitApplies = scaleType == "fitWidth" || scaleType == "fitScreen"
    let widthPercent = CGFloat(min(max(preferences?.comicWidthLimitPercent ?? 50, 10), 100) / 100)
    let availableWidth = max(
      1,
      pageWidth * ((preferences?.comicWidthLimitEnabled == true && widthLimitApplies) ? widthPercent : 1)
    )
    let capHeight = isPaginatedMode || isHorizontalScrollMode
    let widthScale = availableWidth / naturalWidth
    let heightScale = viewport.height / naturalHeight
    let scale: CGFloat

    switch scaleType {
    case "fitWidth":
      scale = capHeight ? min(widthScale, heightScale) : widthScale
    case "fitHeight":
      scale = min(heightScale, widthScale)
    case "fitScreen":
      scale = min(widthScale, heightScale)
    default:
      var originalScale = min(1, widthScale)
      if capHeight {
        originalScale = min(originalScale, heightScale)
      }
      scale = originalScale
    }

    let canStretch = preferences?.comicStretchSmallPages == true && scaleType != "originalSize"
    let widthDriven = scaleType == "fitWidth" || scaleType == "fitScreen"
    let effectiveScale = canStretch || widthDriven
      ? scale
      : min(scale, 1)
    return CGSize(
      width: adaptive ? pageWidth : max(1, naturalWidth * effectiveScale),
      height: max(1, naturalHeight * effectiveScale)
    )
  }

  private func scrollWebtoon(forward: Bool) {
    let amount = CGFloat(min(max(preferences?.comicScrollAmountPercent ?? 95, 10), 100) / 100)
    let delta = scrollView.bounds.height * amount * (forward ? 1 : -1)
    let maxY = max(scrollView.contentSize.height - scrollView.bounds.height, 0)
    let targetY = min(max(scrollView.contentOffset.y + delta, 0), maxY)
    isApplyingProgrammaticScroll = true
    let x = isZoomed ? scrollView.contentOffset.x : 0
    scrollView.setContentOffset(CGPoint(x: x, y: targetY), animated: true)
  }

  private func applyScrollAxisPolicy() {
    if isPaginatedMode {
      scrollView.alwaysBounceVertical = false
      scrollView.alwaysBounceHorizontal = false
      scrollView.bounces = false
      return
    }

    scrollView.bounces = true
    if isHorizontalScrollMode {
      scrollView.alwaysBounceVertical = false
      scrollView.alwaysBounceHorizontal = true
    } else {
      scrollView.alwaysBounceVertical = true
      scrollView.alwaysBounceHorizontal = false
    }
  }

  private func clampContentOffsetForCurrentMode() {
    // A zoomed reader pans freely within the zoomed content.
    guard !isClampingContentOffset, !isZoomed else { return }

    let maxX = max(scrollView.contentSize.width - scrollView.bounds.width, 0)
    let maxY = max(scrollView.contentSize.height - scrollView.bounds.height, 0)
    let current = scrollView.contentOffset
    let clamped: CGPoint

    if isPaginatedMode {
      clamped = .zero
    } else if isHorizontalScrollMode {
      clamped = CGPoint(x: min(max(current.x, 0), maxX), y: 0)
    } else {
      clamped = CGPoint(x: 0, y: min(max(current.y, 0), maxY))
    }

    guard current != clamped else { return }
    isClampingContentOffset = true
    scrollView.setContentOffset(clamped, animated: false)
    isClampingContentOffset = false
  }
}

private extension UIColor {
  convenience init?(readerHex value: String?) {
    guard let value else { return nil }
    let hex = value.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
    guard hex.count == 6, let raw = UInt64(hex, radix: 16) else { return nil }
    self.init(
      red: CGFloat((raw >> 16) & 0xFF) / 255,
      green: CGFloat((raw >> 8) & 0xFF) / 255,
      blue: CGFloat(raw & 0xFF) / 255,
      alpha: 1
    )
  }
}

extension ComicImageViewController: UIScrollViewDelegate {
  func scrollViewDidScroll(_ scrollView: UIScrollView) {
    clampContentOffsetForCurrentMode()
    updateActiveBoundary()
    guard !isApplyingProgrammaticScroll else { return }
    updateCurrentIndexFromScrollPosition()
  }

  func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
    isApplyingProgrammaticScroll = false
    updateCurrentIndexFromScrollPosition()
  }

  func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
    isApplyingProgrammaticScroll = false
  }

  func viewForZooming(in scrollView: UIScrollView) -> UIView? {
    stackView
  }

  func scrollViewDidZoom(_ scrollView: UIScrollView) {
    // Paging snaps to viewport-sized pages, which would fight panning a
    // zoomed spread; restore it once the reader zooms back out.
    if isZoomed {
      if zoomedViewport == nil { zoomedViewport = zoomViewport }
      scrollView.isPagingEnabled = false
    } else {
      zoomedViewport = nil
      scrollView.isPagingEnabled = isPaginatedMode
    }
  }

  func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
    if scale <= 1.01 {
      scrollView.setZoomScale(1, animated: true)
      clampContentOffsetForCurrentMode()
    }
  }
}

extension ComicImageViewController: UIGestureRecognizerDelegate {
  /// Boundary page buttons handle their own touches; they are not tap zones.
  func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
    if gestureRecognizer is UILongPressGestureRecognizer {
      guard preferences?.comicAdaptive == true, isSpreadPaging, visiblePageIndices.count == 2, !isZoomed else { return false }
    }
    var view = touch.view
    while let current = view, current !== scrollView {
      if current is UIControl { return false }
      view = current.superview
    }
    return true
  }
}
