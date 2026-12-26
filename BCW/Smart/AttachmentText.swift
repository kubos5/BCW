import Foundation
import PDFKit

/// Il testo di un allegato di una circolare: PDF (anche firmati, `.p7m`), Word, OpenDocument e RTF.
nonisolated enum AttachmentText {
    private static let maximumSize = 12_000_000

    /// BCW sa leggere questo file (dal nome).
    static func canRead(_ name: String) -> Bool { kind(name) != nil }

    /// Vuoto se dentro non c'è testo (una scansione) o se il file è troppo grande.
    @concurrent static func read(_ file: URL, name: String) async -> String {
        guard let kind = kind(name) ?? kind(file.lastPathComponent), let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= maximumSize,
              let data = try? Data(contentsOf: file) else { return "" }
        switch kind {
        case "pdf": return pdf(data)
        case "docx": return document(data, part: "word/document.xml")
        case "odt": return document(data, part: "content.xml")
        default: return (try? NSAttributedString(data: data, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil))?.string ?? ""
        }
    }

    private static func kind(_ name: String) -> String? {
        let name = name.lowercased()
        let plain = name.hasSuffix(".p7m") ? String(name.dropLast(4)) : name
        return ["pdf", "docx", "odt", "rtf"].first { plain.hasSuffix(".\($0)") }
    }

    private static func pdf(_ data: Data) -> String {
        // Un PDF firmato sta dentro alla sua firma: si prende dall'inizio alla fine del documento.
        guard let start = data.range(of: Data("%PDF-".utf8)), let end = data.range(of: Data("%%EOF".utf8), options: .backwards), start.lowerBound < end.upperBound,
              let document = PDFDocument(data: data[start.lowerBound..<end.upperBound]) else { return "" }
        // Una circolare dice tutto nelle prime pagine.
        return (0..<min(document.pageCount, 30)).compactMap { document.page(at: $0)?.string }.joined(separator: "\n")
    }

    /// Word e OpenDocument sono archivi con dentro il testo in XML.
    private static func document(_ data: Data, part: String) -> String {
        guard let xml = ZipArchive.file(in: [UInt8](data), where: { $0 == part }) else { return "" }
        let reader = ParagraphReader()
        let parser = XMLParser(data: xml)
        parser.delegate = reader
        parser.parse()
        return reader.text
    }

    /// I paragrafi vanno a capo, le celle di una tabella sono separate da uno spazio.
    private final class ParagraphReader: NSObject, XMLParserDelegate {
        private(set) var text = ""
        private var isInText = false

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
            switch name {
            case "w:t", "text:p", "text:h": isInText = true
            case "w:tab", "text:tab", "text:s": text += " "
            case "w:br", "text:line-break": text += "\n"
            default: break
            }
        }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            switch name {
            case "w:t": isInText = false
            case "text:p", "text:h":
                isInText = false
                text += "\n"
            case "w:p", "w:tr", "table:table-row": text += "\n"
            default: break
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) { if isInText { text += string } }
    }
}
