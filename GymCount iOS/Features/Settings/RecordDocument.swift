import SwiftUI
import UniformTypeIdentifiers

struct RecordDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json, .commaSeparatedText] }
    var data: Data
    var sourceURL: URL?
    var preferredFilename: String?
    init(data: Data) { self.data = data }
    init(url: URL, filename: String) { data = Data(); sourceURL = url; preferredFilename = filename }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw RecordFileError.invalid }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        if let sourceURL {
            // Keep the exported name independent of the staging file's original filename.
            let wrapper = FileWrapper(regularFileWithContents: try Data(contentsOf: sourceURL, options: .mappedIfSafe))
            wrapper.preferredFilename = preferredFilename
            return wrapper
        }
        return FileWrapper(regularFileWithContents: data)
    }
}
