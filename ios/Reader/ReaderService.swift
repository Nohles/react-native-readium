import Combine
import Foundation
import ReadiumShared
import ReadiumStreamer
import UIKit

final class ReaderService: Loggable {
  var app: AppModule?
  private let assetRetriever: AssetRetriever
  private let publicationOpener: PublicationOpener
  private var subscriptions = Set<AnyCancellable>()

  init() {
    let httpClient = DefaultHTTPClient()
    let assetRetriever = AssetRetriever(httpClient: httpClient)
    let parser = DefaultPublicationParser(
      httpClient: httpClient,
      assetRetriever: assetRetriever,
      pdfFactory: DefaultPDFDocumentFactory()
    )

    self.assetRetriever = assetRetriever
    self.publicationOpener = PublicationOpener(parser: parser)

    do {
      self.app = try AppModule()
    } catch {
      log(.error, "Failed to instantiate AppModule: \(error)")
    }
  }
  
  /// - Parameter shouldPresentError: Asked when opening fails. Return `false`
  ///   once the reader is closed, so it doesn't alert over the next screen.
  func buildViewController(
    url: String,
    bookId: String,
    locator: ReadiumShared.Locator?,
    selectionActions: [SelectionActionData]?,
    customFonts: [CustomFont]?,
    sender: UIViewController?,
    shouldPresentError: @escaping () -> Bool = { true },
    completion: @escaping (ReadiumReaderHosting) -> Void,
    onFailure: ((Error) -> Void)? = nil
  ) {
    guard let reader = self.app?.reader else {
      let error = ReaderError.openFailed(
        NSError(
          domain: "ReadiumReader",
          code: -1,
          userInfo: [NSLocalizedDescriptionKey: "Reader module is not initialized."]
        )
      )
      log(.error, "Failed to open publication: reader module is not initialized")
      if let sender = sender {
        app?.presentError(error, from: sender)
      }
      onFailure?(error)
      return
    }
    self.url(path: url)
      .flatMap { self.openPublication(at: $0, allowUserInteraction: true, sender: sender ) }
      .flatMap { (pub, _) in self.checkIsReadable(publication: pub) }
      .receive(on: DispatchQueue.main)
      .sink(
        receiveCompletion: { [weak self] completion in
          if case .failure(let error) = completion {
            self?.log(.error, "Failed to open publication: \(error)")
            if let sender = sender, shouldPresentError() {
              self?.app?.presentError(error, from: sender)
            }
            onFailure?(error)
          }
        },
        receiveValue: { [weak self] pub in
          Task { @MainActor in
            guard let self else { return }
            guard let viewController = reader.getViewController(
              for: pub,
              bookId: bookId,
              locator: locator,
              selectionActions: selectionActions,
              customFonts: customFonts
            ) else {
              let error = ReaderError.formatNotSupported
              self.log(.error, "Failed to open publication: no reader format module supports this publication")
              if let sender = sender, shouldPresentError() {
                self.app?.presentError(error, from: sender)
              }
              onFailure?(error)
              return
            }

            completion(viewController)
          }
        }
      )
      .store(in: &subscriptions)
  }

  func url(path: String) -> AnyPublisher<URL, ReaderError> {
    // Absolute URL.
    if let url = URL(string: path), url.scheme != nil {
      return .just(url)
    }

    // Absolute file path.
    if path.hasPrefix("/") {
      return .just(URL(fileURLWithPath: path))
    }

    let error = NSError(
      domain: "ReadiumReader",
      code: NSFileNoSuchFileError,
      userInfo: [NSLocalizedDescriptionKey: "Unable to locate file: \(path)"]
    )
    return .fail(ReaderError.fileNotFound(error))
  }

  private func openPublication(
    at url: URL,
    allowUserInteraction: Bool,
    sender: UIViewController?
  ) -> AnyPublisher<(Publication, MediaType), ReaderError> {
    Deferred {
      Future<(Publication, MediaType), ReaderError> { promise in
        Task {
          let absoluteURLCandidate = AnyURL(url: url)
          guard let absoluteURL = absoluteURLCandidate.absoluteURL else {
            promise(.failure(.fileNotFound(URLError(.badURL))))
            return
          }

          let hints = Self.formatHints(for: url)
          let assetResult = await self.assetRetriever.retrieve(
            url: absoluteURL,
            hints: hints
          )

          let asset: Asset
          switch assetResult {
          case .success(let retrievedAsset):
            asset = retrievedAsset
          case .failure(let error):
            switch error {
            case .schemeNotSupported:
              promise(.failure(.openFailed(error)))
            case .formatNotSupported:
              promise(.failure(.formatNotSupported))
            case .reading(let readError):
              promise(.failure(.openFailed(readError)))
            }
            return
          }

          let mediaType = asset.format.mediaType ?? .binary

          let openResult = await self.publicationOpener.open(
            asset: asset,
            allowUserInteraction: allowUserInteraction,
            sender: sender
          )

          switch openResult {
          case .success(let publication):
            promise(.success((publication, mediaType)))
          case .failure(let error):
            switch error {
            case .formatNotSupported:
              promise(.failure(.formatNotSupported))
            case .reading(let readError):
              promise(.failure(.openFailed(readError)))
            }
          }
        }
      }
    }
    .eraseToAnyPublisher()
  }

  /// Streamed Readium Web Publications are opened from a remote manifest.json URL.
  private static func formatHints(for url: URL) -> FormatHints {
    guard url.lastPathComponent == "manifest.json" else {
      return FormatHints()
    }
    return FormatHints(mediaType: .readiumWebPubManifest)
  }

  private func checkIsReadable(publication: Publication) -> AnyPublisher<Publication, ReaderError> {
    guard !publication.isRestricted else {
      if let error = publication.protectionError {
        return .fail(.openFailed(error))
      } else {
        return .fail(.cancelled)
      }
    }
    return .just(publication)
  }
}
