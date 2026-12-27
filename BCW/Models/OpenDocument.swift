import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

/// Anteprima semplificata dei documenti OpenDocument (LibreOffice, OpenOffice: odt, ods, odp, odg), gli unici
/// file di testo, tabelle e diapositive che Quick Look non apre (5.0, come `OfficeDocument` di BCW per Android).
/// Si legge solo il contenuto (testo con grassetto e corsivo, titoli, elenchi, tabelle, immagini, fogli e
/// diapositive), non l'impaginazione, e se ne fa una pagina HTML. Niente esce dal telefono.
///
/// I file arrivano da altri (docenti, scuola): limiti a dimensioni, righe, immagini e annidamento, nessuna entità
/// esterna nell'XML e una pagina che non esegue nulla né scarica nulla (`Content-Security-Policy`).
nonisolated enum OpenDocument {
    static let extensions: Set<String> = ["odt", "ott", "ods", "ots", "odp", "otp", "odg", "otg"]

    static func canPreview(_ name: String) -> Bool {
        extensions.contains((name as NSString).pathExtension.lowercased())
    }

    /// Colori della pagina, dai ruoli del tema (`#rrggbb`).
    struct Palette: Sendable {
        var surface: String, container: String, ink: String, secondary: String, outline: String, primary: String
        static let plain = Palette(surface: "#fffbff", container: "#f3edf0", ink: "#1c1b1f", secondary: "#49454f",
                                   outline: "#cac4d0", primary: "#6750a4")
        static let plainDark = Palette(surface: "#141218", container: "#211f26", ink: "#e6e0e9", secondary: "#cac4d0",
                                       outline: "#49454f", primary: "#d0bcff")
    }

    static let maximumPart = 16 << 20
    static let maximumRows = 1000
    static let maximumColumns = 52
    static let maximumImages = 60
    /// Somma delle immagini nella pagina.
    static let maximumImageBytes = 48 << 20

    /// La pagina con il contenuto del documento, o `nil` se non si riesce a leggere. `part` dà un file
    /// dell'archivio dal suo nome.
    static func html(light: Palette = .plain, dark: Palette = .plainDark, part: @escaping (String) -> Data?) -> String? {
        let limited: (String) -> Data? = { name in part(name).flatMap { $0.count <= maximumPart ? $0 : nil } }
        guard let content = limited("content.xml").flatMap(DocumentElement.parse) else { return nil }
        let reader = DocumentReader(part: limited)
        if let styles = limited("styles.xml").flatMap(DocumentElement.parse) {
            styles.child("styles").map(reader.collectStyles)
            styles.child("automatic-styles").map(reader.collectStyles)
        }
        content.child("automatic-styles").map(reader.collectStyles)
        guard let body = content.child("body"), let inner = reader.body(body) else { return nil }
        return page(inner, light: light, dark: dark)
    }

    /// Il testo così com'è dentro la pagina.
    static func escape(_ text: String) -> String {
        var result = ""
        result.reserveCapacity(text.count)
        for character in text {
            switch character {
            case "&": result += "&amp;"
            case "<": result += "&lt;"
            case ">": result += "&gt;"
            case "\"": result += "&quot;"
            case "'": result += "&#39;"
            default: result.append(character)
            }
        }
        return result
    }

    private static func page(_ body: String, light: Palette, dark: Palette) -> String {
        func variables(_ palette: Palette) -> String {
            "--surface:\(palette.surface);--container:\(palette.container);--ink:\(palette.ink);--secondary:\(palette.secondary);--outline:\(palette.outline);--primary:\(palette.primary)"
        }
        return """
        <!DOCTYPE html><html lang="it"><head><meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data:; style-src 'unsafe-inline'">
        <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
        <style>
        :root{color-scheme:light dark;\(variables(light))}
        @media (prefers-color-scheme:dark){:root{\(variables(dark))}}
        *{box-sizing:border-box}
        body{margin:0 auto;max-width:760px;padding:4px 20px 48px;background:var(--surface);color:var(--ink);font:16px/1.5 -apple-system,sans-serif;overflow-wrap:break-word;-webkit-text-size-adjust:100%}
        p{margin:0 0 10px;white-space:pre-wrap}h1,h2,h3,h4{margin:22px 0 8px;line-height:1.25;white-space:pre-wrap}
        h1{font-size:26px}h2{font-size:21px}h3{font-size:18px}h4{font-size:16px}
        a{color:var(--primary)}img{display:block;max-width:100%;height:auto;margin:10px 0;border-radius:8px}
        .li{display:flex;gap:8px;margin-bottom:6px}.li>span:first-child{flex:none;min-width:16px;color:var(--secondary)}
        .scroll{overflow-x:auto;margin:10px -20px;padding:0 20px 1px}
        table{border-collapse:collapse;font-size:14px;line-height:1.4}td,th{border:1px solid var(--outline);padding:6px 9px;text-align:left;vertical-align:top;white-space:pre-wrap;min-width:36px;max-width:280px}
        td p{margin:0}.sheet th{background:var(--container);color:var(--secondary);font-weight:500;text-align:center}.n{text-align:right;font-variant-numeric:tabular-nums}
        .note{color:var(--secondary);font-size:13px;margin:0 0 18px}
        .slide{background:var(--container);border-radius:24px;padding:16px 18px 10px;margin:0 0 14px}.slide h1{font-size:22px;margin:4px 0 8px}
        .eyebrow{color:var(--secondary);font-size:12px;font-weight:600;letter-spacing:.04em;text-transform:uppercase;margin:0 0 6px}
        .empty{color:var(--secondary);text-align:center;padding:64px 0}
        </style></head><body>
        <p class="note">Anteprima semplificata: caratteri e impaginazione possono essere diversi dall'originale.</p>
        \(body)
        </body></html>
        """
    }
}

// MARK: - XML

/// Un elemento dell'XML con i nomi senza prefisso (`text:p` → `p`), quanto basta per OpenDocument.
nonisolated private final class DocumentElement {
    enum Child { case element(DocumentElement), text(String) }

    let name: String
    private let attributes: [String: String]
    private(set) var content: [Child] = []

    init(name: String, attributes: [String: String]) {
        self.name = name
        self.attributes = attributes
    }

    var children: [DocumentElement] {
        content.compactMap { if case .element(let node) = $0 { node } else { nil } }
    }

    func child(_ name: String) -> DocumentElement? { children.first { $0.name == name } }

    subscript(_ name: String) -> String? { attributes[name] }

    static func local(_ name: String) -> String {
        name.firstIndex(of: ":").map { String(name[name.index(after: $0)...]) } ?? name
    }

    static func parse(_ data: Data) -> DocumentElement? {
        let builder = Builder()
        let parser = XMLParser(data: data)
        parser.shouldResolveExternalEntities = false
        parser.delegate = builder
        return parser.parse() ? builder.root : nil
    }

    private final class Builder: NSObject, XMLParserDelegate {
        /// Oltre non è un documento vero: l'albero si legge a ricorsione.
        private static let maximumDepth = 200
        private(set) var root: DocumentElement?
        private var stack: [DocumentElement] = []

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?,
                    attributes: [String: String] = [:]) {
            guard stack.count < Self.maximumDepth else { return parser.abortParsing() }
            // Due attributi con lo stesso nome e prefissi diversi: vale il primo in ordine alfabetico, sempre lo stesso.
            let local = Dictionary(attributes.sorted { $0.key < $1.key }.map { (DocumentElement.local($0.key), $0.value) },
                                   uniquingKeysWith: { first, _ in first })
            let node = DocumentElement(name: DocumentElement.local(name), attributes: local)
            if let parent = stack.last { parent.content.append(.element(node)) } else if root == nil { root = node }
            stack.append(node)
        }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            stack.removeLast()
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            guard let node = stack.last else { return }
            // Il parser spezza il testo sugli accenti e sulle entità: i pezzi vicini tornano uno solo.
            if case .text(let before)? = node.content.last {
                node.content[node.content.count - 1] = .text(before + string)
            } else {
                node.content.append(.text(string))
            }
        }
    }
}

// MARK: - Lettura

nonisolated private final class DocumentReader {
    private struct Style {
        var bold: Bool?, italic: Bool?, underline: Bool?, strike: Bool?
        /// 1 apice, -1 pedice.
        var baseline: Int?
        var align: String?
        var parent: String?
        var title = false

        func over(_ base: Style) -> Style {
            Style(bold: bold ?? base.bold, italic: italic ?? base.italic, underline: underline ?? base.underline,
                  strike: strike ?? base.strike, baseline: baseline ?? base.baseline, align: align ?? base.align,
                  parent: nil, title: title || base.title)
        }
    }

    /// Un pezzo del documento già in HTML. `isEmpty`: un paragrafo vuoto, che serve solo da spazio.
    private struct Block {
        var html: String
        var isEmpty = false
        /// Il testo di un paragrafo semplice, che in una diapositiva può diventare titolo o voce di elenco.
        var paragraph: String?
    }

    private final class ListState {
        let formats: [Int: String]
        private var counters = [Int](repeating: 0, count: 10)
        /// Il primo paragrafo di una voce ha il segno, gli altri della stessa voce no.
        var pending = false

        init(formats: [Int: String]) { self.formats = formats }

        func next(_ level: Int) {
            guard counters.indices.contains(level) else { return }
            counters[level] += 1
            for deeper in counters.indices.dropFirst(level + 1) { counters[deeper] = 0 }
        }

        func label(_ level: Int) -> String {
            guard let format = formats[level] else { return ["•", "◦", "▪"][level % 3] }
            return DocumentReader.number(max(1, counters[min(level, 9)]), format: format) + "."
        }
    }

    private let part: (String) -> Data?
    private var styles: [String: Style] = [:]
    /// Stile di elenco → il formato dei numeri di ogni livello numerato (da 0).
    private var listStyles: [String: [Int: String]] = [:]
    private var images = 0
    private var imageBytes = 0

    init(part: @escaping (String) -> Data?) { self.part = part }

    func body(_ body: DocumentElement) -> String? {
        if let text = body.child("text") {
            let blocks = collapse(blocks(of: text))
            return blocks.isEmpty ? empty("Documento vuoto") : blocks.map(\.html).joined(separator: "\n")
        }
        if let book = body.child("spreadsheet") {
            let sheets = book.children.filter { $0.name == "table" }.map(sheet)
            return sheets.isEmpty ? empty("Foglio vuoto") : sheets.joined(separator: "\n")
        }
        if let show = body.child("presentation") ?? body.child("drawing") {
            let pages = show.children.filter { $0.name == "page" }
            guard !pages.isEmpty else { return empty("Presentazione vuota") }
            return pages.enumerated().map { index, page in
                let blocks = slide(page)
                let inner = blocks.isEmpty ? "<p class=\"note\">Nessun testo</p>" : blocks.map(\.html).joined(separator: "\n")
                return "<section class=\"slide\"><p class=\"eyebrow\">Diapositiva \(index + 1) di \(pages.count)</p>\(inner)</section>"
            }.joined(separator: "\n")
        }
        return nil
    }

    private func empty(_ text: String) -> String { "<p class=\"empty\">\(text)</p>" }

    // MARK: Stili

    func collectStyles(_ root: DocumentElement) {
        for node in root.children {
            guard let name = node["name"] else { continue }
            switch node.name {
            case "style":
                let text = node.child("text-properties"), paragraph = node.child("paragraph-properties")
                let display = (node["display-name"] ?? name).lowercased()
                styles[name] = Style(
                    bold: text?["font-weight"].map { $0 == "bold" || (Int($0) ?? 400) >= 600 },
                    italic: text?["font-style"].map { $0 == "italic" || $0 == "oblique" },
                    underline: text?["text-underline-style"].map { $0 != "none" },
                    strike: text?["text-line-through-style"].map { $0 != "none" },
                    baseline: text?["text-position"].map(baseline),
                    align: paragraph?["text-align"].flatMap { ["center": "center", "end": "right", "right": "right", "justify": "justify"][$0] },
                    parent: node["parent-style-name"],
                    title: display == "title" || display == "titolo")
            case "list-style":
                var formats: [Int: String] = [:]
                for level in node.children where level.name == "list-level-style-number" {
                    if let number = level["level"].flatMap(Int.init), let format = level["num-format"], !format.isEmpty {
                        formats[number - 1] = format
                    }
                }
                listStyles[name] = formats
            default: break
            }
        }
    }

    private func baseline(_ position: String) -> Int {
        if position.hasPrefix("super") { return 1 }
        if position.hasPrefix("sub") || position.hasPrefix("-") { return -1 }
        return position.first?.isNumber == true && !position.hasPrefix("0") ? 1 : 0
    }

    private func style(_ name: String?, depth: Int = 0) -> Style {
        guard let style = name.flatMap({ styles[$0] }) else { return Style() }
        guard let parent = style.parent, depth < 8 else { return style }
        return style.over(self.style(parent, depth: depth + 1))
    }

    // MARK: Testo

    private func blocks(of parent: DocumentElement, level: Int = 0, list: ListState? = nil) -> [Block] {
        var result: [Block] = []
        for node in parent.children {
            switch node.name {
            case "p", "h": result += paragraph(node, level: level, list: list)
            case "list":
                let state = list ?? ListState(formats: node["style-name"].flatMap { listStyles[$0] } ?? [:])
                let inner = list == nil ? 0 : level + 1
                for item in node.children where item.name == "list-item" || item.name == "list-header" {
                    if item.name == "list-item" { state.next(inner) }
                    state.pending = item.name == "list-item"
                    result += blocks(of: item, level: inner, list: state)
                }
            case "table": result.append(table(node))
            case "section", "index-body", "table-of-content", "alphabetical-index", "illustration-index", "bibliography",
                 "user-index", "text-box":
                result += blocks(of: node, level: level, list: list)
            case "frame": result += frame(node)
            default: break
            }
        }
        return result
    }

    private func paragraph(_ node: DocumentElement, level: Int, list: ListState?) -> [Block] {
        let style = style(node["style-name"])
        var text = "", pictures: [Block] = []
        inline(node, style: Style(), into: &text, pictures: &pictures)
        text = wrap(text, style: style)
        let isEmpty = plain(node).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let align = style.align.map { " style=\"text-align:\($0)\"" } ?? ""
        let block: Block
        if node.name == "h" || style.title {
            let heading = style.title && node.name != "h" ? 1 : min(4, max(1, node["outline-level"].flatMap(Int.init) ?? 1) + 1)
            block = isEmpty ? Block(html: "<p><br></p>", isEmpty: true) : Block(html: "<h\(heading)\(align)>\(text)</h\(heading)>")
        } else if let list {
            let label = list.pending ? list.label(level) : ""
            list.pending = false
            block = Block(html: item(text, label: label, level: level))
        } else {
            block = isEmpty ? Block(html: "<p><br></p>", isEmpty: true) : Block(html: "<p\(align)>\(text)</p>", paragraph: text)
        }
        // Un paragrafo che c'è solo per tenere un'immagine non lascia una riga vuota.
        return (isEmpty && !pictures.isEmpty ? [] : [block]) + pictures
    }

    private func item(_ text: String, label: String, level: Int) -> String {
        "<p class=\"li\" style=\"margin-left:\(min(level, 8) * 18)px\"><span>\(OpenDocument.escape(label))</span><span>\(text)</span></p>"
    }

    private func wrap(_ text: String, style: Style) -> String {
        guard !text.isEmpty else { return text }
        var result = text
        if style.bold == true { result = "<b>\(result)</b>" }
        if style.italic == true { result = "<i>\(result)</i>" }
        if style.underline == true { result = "<u>\(result)</u>" }
        if style.strike == true { result = "<s>\(result)</s>" }
        if style.baseline == 1 { result = "<sup>\(result)</sup>" }
        if style.baseline == -1 { result = "<sub>\(result)</sub>" }
        // Un tratto normale dentro un paragrafo in grassetto o corsivo.
        if style.bold == false { result = "<span style=\"font-weight:400\">\(result)</span>" }
        if style.italic == false { result = "<span style=\"font-style:normal\">\(result)</span>" }
        return result
    }

    private static let ignored: Set<String> = ["note", "annotation", "bookmark", "bookmark-start", "bookmark-end", "soft-page-break",
                                               "reference-mark", "change", "change-start", "change-end"]

    /// Gli spazi di seguito valgono uno: gli altri sono `text:s`.
    private func single(_ text: String) -> String {
        text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
    }

    private func spaces(_ node: DocumentElement) -> String {
        String(repeating: " ", count: min(64, max(1, node["c"].flatMap(Int.init) ?? 1)))
    }

    private func inline(_ parent: DocumentElement, style: Style, into html: inout String, pictures: inout [Block]) {
        for child in parent.content {
            switch child {
            case .text(let text): html += OpenDocument.escape(single(text))
            case .element(let node):
                switch node.name {
                case "span":
                    var inner = ""
                    inline(node, style: style, into: &inner, pictures: &pictures)
                    html += wrap(inner, style: self.style(node["style-name"]))
                case "a":
                    var inner = ""
                    inline(node, style: style, into: &inner, pictures: &pictures)
                    let link = node["href"] ?? ""
                    let opens = ["http://", "https://", "mailto:"].contains { link.lowercased().hasPrefix($0) }
                    html += opens ? "<a href=\"\(OpenDocument.escape(link))\">\(inner)</a>" : "<u>\(inner)</u>"
                case "s": html += spaces(node)
                case "tab": html += "\u{2003}"
                case "line-break": html += "<br>"
                case "frame": pictures += frame(node)
                case let name where Self.ignored.contains(name): break
                default: inline(node, style: style, into: &html, pictures: &pictures)
                }
            }
        }
    }

    /// Il testo senza stile (celle dei fogli, paragrafi vuoti).
    private func plain(_ parent: DocumentElement) -> String {
        parent.content.map { child in
            switch child {
            case .text(let text): return single(text)
            case .element(let node):
                switch node.name {
                case "s": return spaces(node)
                case "tab": return "\t"
                case "line-break": return "\n"
                case "frame": return ""
                case let name where Self.ignored.contains(name): return ""
                default: return plain(node)
                }
            }
        }.joined()
    }

    // MARK: Immagini

    private func frame(_ node: DocumentElement) -> [Block] {
        var result = node.child("text-box").map { blocks(of: $0) } ?? []
        if let table = node.child("table") { result.append(self.table(table)) }
        guard let href = node.child("image")?["href"], images < OpenDocument.maximumImages, !href.lowercased().hasPrefix("http"),
              let data = part(href.hasPrefix("./") ? String(href.dropFirst(2)) : href), let type = Self.imageType(data, name: href),
              imageBytes + data.count <= OpenDocument.maximumImageBytes else { return result }
        images += 1
        imageBytes += data.count
        result.append(Block(html: "<img alt=\"Immagine\" src=\"data:\(type);base64,\(data.base64EncodedString())\">"))
        return result
    }

    /// Dai primi byte; gli SVG, che sono testo, dal nome. I disegni di Windows (EMF, WMF) non si vedono.
    private static func imageType(_ data: Data, name: String) -> String? {
        let head = [UInt8](data.prefix(12))
        if head.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return "image/png" }
        if head.starts(with: [0xFF, 0xD8, 0xFF]) { return "image/jpeg" }
        if head.starts(with: [0x47, 0x49, 0x46, 0x38]) { return "image/gif" }
        if head.starts(with: [0x52, 0x49, 0x46, 0x46]), head.count == 12, head[8...] == [0x57, 0x45, 0x42, 0x50] { return "image/webp" }
        return name.lowercased().hasSuffix(".svg") ? "image/svg+xml" : nil
    }

    // MARK: Tabelle

    private func rows(of table: DocumentElement) -> [DocumentElement] {
        table.children.flatMap { node -> [DocumentElement] in
            switch node.name {
            case "table-row": [node]
            case "table-header-rows", "table-rows", "table-row-group": rows(of: node)
            default: []
            }
        }
    }

    private func cells(of row: DocumentElement) -> [DocumentElement] {
        row.children.filter { $0.name == "table-cell" || $0.name == "covered-table-cell" }
    }

    /// Righe e colonne di una tabella o di un foglio, senza quelle vuote in fondo (un foglio ne dichiara un milione).
    private func grid(_ table: DocumentElement, cell: (DocumentElement) -> String) -> (rows: [[String]], columns: Int, truncated: Bool) {
        var result: [[String]] = []
        var truncated = false
        for row in rows(of: table) {
            var values: [String] = []
            for node in cells(of: row) {
                let value = cell(node)
                let times = max(1, node["number-columns-repeated"].flatMap(Int.init) ?? 1)
                if !value.isEmpty, values.count + times > OpenDocument.maximumColumns { truncated = true }
                values += Array(repeating: value, count: max(0, min(times, OpenDocument.maximumColumns - values.count)))
            }
            let isEmpty = values.allSatisfy(\.isEmpty)
            let times = max(1, row["number-rows-repeated"].flatMap(Int.init) ?? 1)
            let room = OpenDocument.maximumRows - result.count
            if !isEmpty, times > room { truncated = true }
            result += Array(repeating: values, count: min(times, room))
        }
        let kept = result.prefix((result.lastIndex { !$0.allSatisfy(\.isEmpty) } ?? -1) + 1)
        let columns = kept.map { ($0.lastIndex { !$0.isEmpty } ?? -1) + 1 }.max() ?? 0
        return (kept.map { row in (0..<columns).map { row.indices.contains($0) ? row[$0] : "" } }, columns, truncated)
    }

    private func table(_ node: DocumentElement) -> Block {
        let grid = grid(node) { cell in
            self.blocks(of: cell).filter { !$0.isEmpty }.map(\.html).joined()
        }
        guard grid.columns > 0 else { return Block(html: "", isEmpty: true) }
        let rows = grid.rows.map { "<tr>" + $0.map { "<td>\($0)</td>" }.joined() + "</tr>" }.joined(separator: "\n")
        return Block(html: "<div class=\"scroll\"><table>\(rows)</table></div>")
    }

    private func sheet(_ node: DocumentElement) -> String {
        let grid = grid(node) { cell in
            cell.children.filter { $0.name == "p" }.map(self.plain).joined(separator: "\n")
        }
        let title = "<h2>\(OpenDocument.escape(node["name"] ?? "Foglio"))</h2>"
        guard grid.columns > 0 else { return title + "<p class=\"note\">Foglio vuoto</p>" }
        let head = "<tr><th></th>" + (1...grid.columns).map { "<th>\(Self.letters($0))</th>" }.joined() + "</tr>"
        let rows = grid.rows.enumerated().map { index, row in
            "<tr><th>\(index + 1)</th>" + row.map { "<td\(Self.isNumeric($0) ? " class=\"n\"" : "")>\(OpenDocument.escape($0))</td>" }.joined() + "</tr>"
        }.joined(separator: "\n")
        let more = grid.truncated
            ? "<p class=\"note\">Il foglio continua: qui ci sono le prime \(OpenDocument.maximumRows) righe e \(OpenDocument.maximumColumns) colonne. Aprilo con un'altra app per vederlo tutto.</p>"
            : ""
        return title + "<div class=\"scroll sheet\"><table>\(head)\n\(rows)</table></div>" + more
    }

    private static func isNumeric(_ text: String) -> Bool {
        text.contains(where: \.isNumber) && text.allSatisfy { $0.isNumber || ",.-%€ /:".contains($0) }
    }

    // MARK: Diapositive

    private func slide(_ page: DocumentElement) -> [Block] {
        var placed: [(y: Double, x: Double, blocks: [Block])] = []
        for node in page.children where node.name != "notes" && node.name != "forms" {
            let role = node["class"] ?? ""
            if ["notes", "page-number", "footer", "header", "date-time"].contains(role) { continue }
            var blocks: [Block]
            switch node.name {
            case "frame": blocks = frame(node)
            case "custom-shape", "rect", "ellipse", "g": blocks = self.blocks(of: node)
            default: continue
            }
            blocks.removeAll(where: \.isEmpty)
            guard !blocks.isEmpty else { continue }
            blocks = blocks.map { block in
                guard let text = block.paragraph else { return block }
                switch role {
                case "title": return Block(html: "<h1>\(text)</h1>")
                case "outline": return Block(html: item(text, label: "•", level: 0))
                default: return block
                }
            }
            placed.append((role == "title" ? -.infinity : length(node["y"]), length(node["x"]), blocks))
        }
        return placed.sorted { ($0.y, $0.x) < ($1.y, $1.x) }.flatMap(\.blocks)
    }

    /// Una lunghezza di OpenDocument ("2.5cm", "1in") in centimetri, per l'ordine di lettura.
    private func length(_ value: String?) -> Double {
        guard let value else { return 0 }
        let digits = value.prefix { $0.isNumber || $0 == "." || $0 == "-" }
        guard let number = Double(digits) else { return 0 }
        switch value.dropFirst(digits.count) {
        case "mm": return number / 10
        case "in": return number * 2.54
        case "pt": return number / 72 * 2.54
        default: return number
        }
    }

    // MARK: Aiuti

    /// Al massimo un paragrafo vuoto di seguito, nessuno all'inizio né alla fine.
    private func collapse(_ blocks: [Block]) -> [Block] {
        var result: [Block] = []
        for block in blocks where !(block.isEmpty && (result.last?.isEmpty ?? true)) { result.append(block) }
        while result.last?.isEmpty == true { result.removeLast() }
        return result
    }

    /// Il numero di un elenco nel formato di OpenDocument ("1", "a", "A", "i", "I").
    static func number(_ value: Int, format: String) -> String {
        switch format {
        case "a": letters(value).lowercased()
        case "A": letters(value)
        case "i": roman(value).lowercased()
        case "I": roman(value)
        default: String(value)
        }
    }

    /// 1 → A, 27 → AA (anche i nomi delle colonne).
    static func letters(_ value: Int) -> String {
        var rest = value, result = ""
        while rest > 0 {
            rest -= 1
            result = String(UnicodeScalar(UInt8(65 + rest % 26))) + result
            rest /= 26
        }
        return result
    }

    private static func roman(_ value: Int) -> String {
        guard (1..<4000).contains(value) else { return String(value) }
        let symbols = [(1000, "M"), (900, "CM"), (500, "D"), (400, "CD"), (100, "C"), (90, "XC"), (50, "L"), (40, "XL"),
                       (10, "X"), (9, "IX"), (5, "V"), (4, "IV"), (1, "I")]
        var rest = value, result = ""
        for (amount, symbol) in symbols {
            while rest >= amount { result += symbol; rest -= amount }
        }
        return result
    }
}
