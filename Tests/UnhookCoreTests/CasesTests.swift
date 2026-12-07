import Foundation
import Testing
@testable import UnhookCore

/// Runs every case in Sources/UnhookCore/Resources/cases.json against the bundled rules.json.
struct Cases: Decodable {
    struct Link: Decodable, CustomTestStringConvertible, Sendable {
        var name: String
        var input: String
        var expected: String?
        var unchanged: Bool?
        var removed: Int?
        var disabled: [String]?
        var testDescription: String { name }
    }
    struct HTML: Decodable, CustomTestStringConvertible, Sendable {
        var name: String
        var url: String
        var html: String
        var justLink: Bool
        var testDescription: String { name }
    }
    var links: [Link]
    var html: [HTML]

    static let all: Cases = {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/UnhookCore/Resources/cases.json")
        do { return try JSONDecoder().decode(Cases.self, from: Data(contentsOf: url)) }
        catch { fatalError("cases.json: \(error)") }
    }()
}

@Test("link case", arguments: Cases.all.links)
func linkCase(_ c: Cases.Link) {
    #expect((c.expected != nil) != (c.unchanged == true), "a case needs either 'expected' or 'unchanged: true'")
    let got = URLCleaner.bundled.cleanClipboardText(c.input, disabled: Set(c.disabled ?? []))
    #expect(got?.url == c.expected, "\(c.input)")
    if let removed = c.removed {
        #expect(got?.removed == removed, "tracker count for \(c.input)")
    }
}

@Test("html case", arguments: Cases.all.html)
func htmlCase(_ c: Cases.HTML) {
    #expect(URLCleaner.htmlIsJustLink(c.html, url: c.url) == c.justLink)
}

@Test func rulesLoadAndCasesExist() throws {
    let rules = try Rules.bundled()
    #expect(rules.version == 1)
    #expect(URLCleaner.bundled.optionalSiteIDs == ["figma"])
    #expect(Cases.all.links.count > 50)
}

@Test func caseNamesAreUnique() {
    let names = Cases.all.links.map(\.name) + Cases.all.html.map(\.name)
    #expect(Set(names).count == names.count)
}

@Test func displayHostDropsWWW() {
    #expect(CleanResult(url: "https://www.youtube.com/watch?v=1", removed: 1).displayHost == "youtube.com")
}
