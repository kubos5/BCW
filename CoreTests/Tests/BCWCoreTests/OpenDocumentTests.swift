import Foundation
import Testing
@testable import BCWCore

/// Anteprima dei documenti OpenDocument (testi inventati).
@Suite struct OpenDocumentTests {
    private func content(_ body: String, styles: String = "") -> String {
        """
        <?xml version="1.0" encoding="UTF-8"?>
        <office:document-content xmlns:office="o" xmlns:text="t" xmlns:style="s" xmlns:fo="f" xmlns:table="ta" xmlns:draw="d"
          xmlns:xlink="x" xmlns:svg="v" xmlns:presentation="p">
        <office:automatic-styles>\(styles)</office:automatic-styles><office:body>\(body)</office:body></office:document-content>
        """
    }

    private func page(_ xml: String, parts: [String: Data] = [:]) -> String? {
        OpenDocument.html { $0 == "content.xml" ? Data(xml.utf8) : parts[$0] }
    }

    @Test func soloOpenDocument() {
        #expect(OpenDocument.canPreview("Verifica.ODT") && OpenDocument.canPreview("tabella.ods"))
        #expect(!OpenDocument.canPreview("Verifica.docx") && !OpenDocument.canPreview("odt"))
    }

    @Test func testoConStiliElenchiECollegamenti() throws {
        let html = try #require(page(content("""
        <office:text><text:p/><text:h text:outline-level="1">Unità  1</text:h>
        <text:p text:style-name="C">Perché <text:span text:style-name="B">pagina</text:span><text:s text:c="2"/>&lt;12&gt; &amp; oltre</text:p>
        <text:list text:style-name="L"><text:list-item><text:p>Uno</text:p><text:p>ancora</text:p></text:list-item>
        <text:list-item><text:p>Due</text:p><text:list><text:list-item><text:p>Dentro</text:p></text:list-item></text:list></text:list-item></text:list>
        <text:p><text:a xlink:href="https://example.com/?a=1&amp;b=2">sito</text:a> <text:a xlink:href="javascript:alert(1)">no</text:a></text:p>
        </office:text>
        """, styles: """
        <style:style style:name="B"><style:text-properties fo:font-weight="bold"/></style:style>
        <style:style style:name="C"><style:paragraph-properties fo:text-align="center"/></style:style>
        <text:list-style style:name="L"><text:list-level-style-number text:level="1" style:num-format="1"/>
        <text:list-level-style-bullet text:level="2"/></text:list-style>
        """)))
        #expect(html.contains("<h2>Unità 1</h2>"))
        #expect(html.contains("<p style=\"text-align:center\">Perché <b>pagina</b>  &lt;12&gt; &amp; oltre</p>"))
        #expect(html.contains("<span>1.</span><span>Uno</span>") && html.contains("<span></span><span>ancora</span>"))
        #expect(html.contains("<span>2.</span><span>Due</span>"))
        #expect(html.contains("margin-left:18px\"><span>◦</span><span>Dentro</span>"))
        #expect(html.contains("<a href=\"https://example.com/?a=1&amp;b=2\">sito</a>"))
        #expect(!html.contains("javascript") && html.contains("<u>no</u>"))
    }

    @Test func immaginiDentroLaPagina() throws {
        let png = Data([0x89, 0x50, 0x4E, 0x47, 1, 2, 3])
        let xml = content("""
        <office:text><text:p><draw:frame><draw:image xlink:href="Pictures/a.png"/></draw:frame></text:p>
        <text:p><draw:frame><draw:image xlink:href="https://example.com/b.png"/></draw:frame></text:p>
        <text:p><draw:frame><draw:image xlink:href="Pictures/c.emf"/></draw:frame>Fine</text:p></office:text>
        """)
        let html = try #require(page(xml, parts: ["Pictures/a.png": png, "Pictures/c.emf": Data([1, 0, 0, 0])]))
        #expect(html.contains("src=\"data:image/png;base64,\(png.base64EncodedString())\""))
        #expect(html.components(separatedBy: "<img").count == 2 && !html.contains("example.com"))
        #expect(html.contains("<p>Fine</p>"))
    }

    @Test func fogliSenzaLeRigheVuote() throws {
        let html = try #require(page(content("""
        <office:spreadsheet><table:table table:name="Voti &amp; medie">
        <table:table-row><table:table-cell><text:p>Materia</text:p></table:table-cell><table:table-cell table:number-columns-repeated="2"><text:p>7,5</text:p></table:table-cell><table:table-cell table:number-columns-repeated="16381"/></table:table-row>
        <table:table-row table:number-rows-repeated="1048575"><table:table-cell table:number-columns-repeated="16384"/></table:table-row>
        </table:table></office:spreadsheet>
        """)))
        #expect(html.contains("<h2>Voti &amp; medie</h2>"))
        #expect(html.contains("<th></th><th>A</th><th>B</th><th>C</th></tr>"))
        #expect(html.contains("<tr><th>1</th><td>Materia</td><td class=\"n\">7,5</td><td class=\"n\">7,5</td></tr>"))
        #expect(!html.contains("<th>2</th>") && !html.contains("Il foglio continua"))
    }

    @Test func fogliTroppoLunghi() throws {
        let html = try #require(page(content("""
        <office:spreadsheet><table:table table:name="Lungo"><table:table-row table:number-rows-repeated="5000"><table:table-cell><text:p>x</text:p></table:table-cell></table:table-row></table:table></office:spreadsheet>
        """)))
        #expect(html.contains("<th>1000</th>") && !html.contains("<th>1001</th>") && html.contains("Il foglio continua"))
    }

    @Test func diapositiveInOrdineDiLettura() throws {
        let html = try #require(page(content("""
        <office:presentation><draw:page>
        <draw:frame presentation:class="outline" svg:y="3in" svg:x="1cm"><draw:text-box><text:p>Punto</text:p></draw:text-box></draw:frame>
        <draw:custom-shape svg:y="50mm" svg:x="1cm"><text:p>Riquadro</text:p></draw:custom-shape>
        <draw:frame presentation:class="title" svg:y="9cm"><draw:text-box><text:p>Titolo</text:p></draw:text-box></draw:frame>
        <draw:frame presentation:class="page-number"><draw:text-box><text:p>99</text:p></draw:text-box></draw:frame>
        </draw:page><draw:page/></office:presentation>
        """)))
        let title = try #require(html.range(of: "<h1>Titolo</h1>")), box = try #require(html.range(of: "<p>Riquadro</p>"))
        let point = try #require(html.range(of: "<span>•</span><span>Punto</span>"))
        #expect(title.lowerBound < box.lowerBound && box.lowerBound < point.lowerBound)
        #expect(html.contains("Diapositiva 2 di 2") && html.contains("Nessun testo") && !html.contains(">99<"))
    }

    @Test func fileCheNonSiLeggono() {
        #expect(page("non è XML") == nil)
        #expect(page(content("<office:chart/>")) == nil)
        #expect(OpenDocument.html { _ in nil } == nil)
        let deep = String(repeating: "<text:section>", count: 500) + String(repeating: "</text:section>", count: 500)
        #expect(page(content("<office:text>\(deep)</office:text>")) == nil)
    }
}
