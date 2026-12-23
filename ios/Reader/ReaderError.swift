import Foundation

// The library ships no Localizable.strings. A host app can translate these keys
// in its own; `value` is the English used otherwise.
enum ReaderError: LocalizedError {
  case formatNotSupported
  case epubNotValid
  case openFailed(Error)
  case fileNotFound(Error)
  case cancelled

  var errorDescription: String? {
    switch self {
    case .formatNotSupported:
      return NSLocalizedString("reader_error_formatNotSupported", value: "This publication’s format isn’t supported.", comment: "Error message when trying to read a publication with a unsupported format")
    case .epubNotValid:
      return NSLocalizedString("reader_error_epubNotValid", value: "This EPUB is damaged or invalid.", comment: "Error message when trying to read an EPUB that is invalid")
    case .openFailed(let error):
      return String(format: NSLocalizedString("reader_error_openFailed", value: "The publication couldn’t be opened. %@", comment: "Error message used when a low-level error occured while opening a publication"), error.localizedDescription)
    case .fileNotFound(let error):
      return String(format: NSLocalizedString("reader_error_openFailed", value: "The publication couldn’t be opened. %@", comment: "Error message used when a low-level error occured while attempting to open the specified file"), error.localizedDescription)
    default:
      return nil
    }
  }

}
