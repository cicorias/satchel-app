import XCTest

/// Ticket 10: the library's search, filters, detail view, export, and delete, on items the app seeds when launched
/// with `-SatchelSeedLibrary` (Debug builds; see `UITestSeed`).
final class LibraryUITests: XCTestCase {
    private let pageTitle = "Satchel seeded page"
    private let linkTitle = "Satchel seeded link"

    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        // Remote images off, so the detail view must load nothing from the network.
        app.launchArguments = ["-SatchelSeedLibrary", "-SatchelRemoteImagesOff", "-SatchelOnboardingDone"]
        app.launch()
        XCTAssertTrue(row(pageTitle, in: app).waitForExistence(timeout: 10), "no seeded page\n\(app.debugDescription)")
        return app
    }

    @MainActor
    private func row(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }

    @MainActor
    func testSearchAndFilters() throws {
        var app = launch()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5), "no search field")
        search.tap()
        search.typeText("seeded page")
        XCTAssertTrue(row(pageTitle, in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(row(linkTitle, in: app).exists, "the search matched the link too")

        // Body text is searched too: only the page's Markdown has "footnote".
        search.buttons["Clear text"].tap()
        search.typeText("footnote")
        XCTAssertTrue(row(pageTitle, in: app).waitForExistence(timeout: 5), "body text isn't searched")
        XCTAssertFalse(row(linkTitle, in: app).exists)

        // Start over without the search (iOS 27's search bar has no Cancel button to leave it).
        app.terminate()
        app = launch()
        app.buttons["filter"].tap()
        app.buttons["filter-Links"].tap()
        app.buttons["Done"].tap()
        XCTAssertTrue(row(linkTitle, in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(row(pageTitle, in: app).exists, "the Links filter shows pages")
        // The active facet is a chip in the bar; tapping it removes it.
        app.buttons["facet-kind"].tap()
        XCTAssertTrue(row(pageTitle, in: app).waitForExistence(timeout: 5), "the Links chip doesn't clear the filter")
    }

    /// Idea 2: tags narrow together, the bar offers only tags that leave something, and a search that finds nothing
    /// under the filters offers what it found without them.
    @MainActor
    func testTagFiltersNarrowTogether() throws {
        let app = launch()
        app.buttons["tag-seed"].tap()
        XCTAssertTrue(app.buttons["selected-tag-seed"].waitForExistence(timeout: 5), "no selected chip")
        XCTAssertTrue(row(pageTitle, in: app).exists && row(linkTitle, in: app).exists)
        app.buttons["tag-link"].tap()
        XCTAssertTrue(app.buttons["selected-tag-link"].waitForExistence(timeout: 5))
        XCTAssertTrue(row(pageTitle, in: app).waitForNonExistence(timeout: 5), "two tags don't narrow together")
        XCTAssertTrue(row(linkTitle, in: app).exists)
        XCTAssertTrue(app.staticTexts["match-count"].exists, "no count of the matches")
        XCTAssertFalse(app.buttons["tag-page"].exists, "the bar offers a tag that would leave nothing")
        attach("two tags", of: app)

        let search = app.searchFields.firstMatch
        search.tap()
        search.typeText("footnote")
        let clear = app.buttons["clear-filters"]
        XCTAssertTrue(clear.waitForExistence(timeout: 5), "no way out of an empty result\n\(app.debugDescription)")
        attach("no matches", of: app)
        clear.tap()
        XCTAssertTrue(row(pageTitle, in: app).waitForExistence(timeout: 5), "clearing the filters lost the search")
        XCTAssertFalse(row(linkTitle, in: app).exists)
    }

    /// Tapping a tag in the detail view, native for a link and in the web view for a page, filters the library by it.
    @MainActor
    func testTagInDetailFiltersTheLibrary() throws {
        let app = launch()
        row(linkTitle, in: app).tap()
        let tag = app.buttons["detail-tag-link"]
        XCTAssertTrue(tag.waitForExistence(timeout: 10), "no tag in the link's detail view")
        tag.tap()
        let selected = app.buttons["selected-tag-link"]
        XCTAssertTrue(selected.waitForExistence(timeout: 5), "the tag didn't filter the library")
        XCTAssertTrue(row(pageTitle, in: app).waitForNonExistence(timeout: 5))
        selected.tap()

        XCTAssertTrue(row(pageTitle, in: app).waitForExistence(timeout: 5))
        row(pageTitle, in: app).tap()
        let link = app.webViews["markdown-view"].links["page"]
        XCTAssertTrue(link.waitForExistence(timeout: 10), "no tag in the page's header")
        attach("page header", of: app)
        link.tap()
        XCTAssertTrue(app.buttons["selected-tag-page"].waitForExistence(timeout: 5), "the header's tag didn't filter")
        XCTAssertTrue(row(linkTitle, in: app).waitForNonExistence(timeout: 5))
    }

    /// The site and tags under a row's title filter; the title itself opens the item, right down to its lower edge.
    @MainActor
    func testWholeRowTitleOpensTheItem() throws {
        let app = launch()
        let link = row(linkTitle, in: app)
        let topLeft = link.coordinate(withNormalizedOffset: .zero)
        // The one-line title spans about 15 to 35 pt down the row.
        for y in [18.0, 25, 32] {
            topLeft.withOffset(CGVector(dx: 30, dy: y)).tap()
            let tag = app.buttons["detail-tag-link"]
            XCTAssertTrue(tag.waitForExistence(timeout: 5), "a tap \(y) pt down the row, on the title, didn't open the item")
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(link.waitForExistence(timeout: 5))
        }
    }

    @MainActor
    private func attach(_ name: String, of app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// The page's body tries an inline script, an event handler, and two remote images; none may run or load.
    @MainActor
    func testDetailRendersWithoutScriptsOrRemoteLoads() throws {
        let app = launch()
        row(pageTitle, in: app).tap()
        let webView = app.webViews["markdown-view"]
        XCTAssertTrue(webView.waitForExistence(timeout: 10), "no rendered page")
        XCTAssertTrue(
            webView.staticTexts.matching(NSPredicate(format: "label CONTAINS 'A page with a'")).firstMatch
                .waitForExistence(timeout: 10), "the body didn't render\n\(webView.debugDescription)")
        XCTAssertTrue(webView.links["link to Example"].exists, "links aren't rendered")

        let report = app.descendants(matching: .any)["render-report"]
        let rendered = expectation(
            for: NSPredicate(format: "value == 'scripts 0, handlers 0, resources 0, violations 0, blocked 2'"),
            evaluatedWith: report)
        wait(for: [rendered], timeout: 10)
    }

    @MainActor
    func testExportOffersTheMarkdownFile() throws {
        let app = launch()
        row(pageTitle, in: app).tap()
        let export = app.buttons["export"]
        XCTAssertTrue(export.waitForExistence(timeout: 10), "no Export button")
        export.tap()
        let sheet = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier == 'ActivityListView' OR label CONTAINS 'Save to Files'")
        ).firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10), "no share sheet\n\(app.debugDescription)")
        let file = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", pageTitle))
            .firstMatch
        XCTAssertTrue(file.exists, "the share sheet doesn't name the file\n\(app.debugDescription)")
    }

    @MainActor
    func testDeleteRemovesTheItem() throws {
        let app = launch()
        let link = row(linkTitle, in: app)
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        link.swipeLeft()
        app.buttons["Delete"].firstMatch.tap()
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: link)
        wait(for: [gone], timeout: 10)
    }
}
