import SwiftUI
import Testing
@testable import handy_menu_dashboard

@Suite("Menu bar layout")
struct MenuBarLayoutTests {
    @Test func returnsNoColumnsForNoProviders() {
        #expect(MenuBarLayout.columns(from: [String]()).isEmpty)
    }

    @Test func keepsOneOrTwoProvidersInOneColumn() {
        #expect(MenuBarLayout.columns(from: ["Cursor"]) == [["Cursor"]])
        #expect(MenuBarLayout.columns(from: ["Cursor", "Claude"]) == [["Cursor", "Claude"]])
    }

    @Test func putsFirstProviderAloneForThreeProviders() {
        let providers = ["Cursor", "Claude", "ChatGPT"]

        #expect(MenuBarLayout.columns(from: providers) == [
            ["Cursor"],
            ["Claude", "ChatGPT"]
        ])
    }

    @Test func splitsFourProvidersIntoPairs() {
        let providers = ["Cursor", "Copilot", "Claude", "ChatGPT"]

        #expect(MenuBarLayout.columns(from: providers) == [
            ["Cursor", "Copilot"],
            ["Claude", "ChatGPT"]
        ])
    }

    @Test func keepsFirstProviderAloneForAnyOddProviderCount() {
        let providers = ["First", "Second", "Third", "Fourth", "Fifth"]

        #expect(MenuBarLayout.columns(from: providers) == [
            ["First"],
            ["Second", "Third"],
            ["Fourth", "Fifth"]
        ])
    }

    @Test func boxPositionRemovesAdjacentHorizontalBordersInStackedColumns() {
        #expect(MenuBarBoxPosition.position(rowIndex: 0, rowCount: 1) == .standalone)
        #expect(MenuBarBoxPosition.standalone.hasTopBorder)
        #expect(MenuBarBoxPosition.standalone.hasBottomBorder)

        #expect(MenuBarBoxPosition.position(rowIndex: 0, rowCount: 2) == .top)
        #expect(MenuBarBoxPosition.top.hasTopBorder)
        #expect(!MenuBarBoxPosition.top.hasBottomBorder)

        #expect(MenuBarBoxPosition.position(rowIndex: 1, rowCount: 2) == .bottom)
        #expect(!MenuBarBoxPosition.bottom.hasTopBorder)
        #expect(MenuBarBoxPosition.bottom.hasBottomBorder)
    }

    @Test func renderImageProducesUniformHeightStackedBoxes() throws {
        let single = try #require(MenuBarLabel.renderImage(
            lines: [MenuBarLine(color: .purple, text: "42%")],
            showsWarning: false,
            colorScheme: .dark,
            displayScale: 2
        ))
        #expect(single.size.width > 0)
        #expect(single.size.height == 18)

        let stacked = try #require(MenuBarLabel.renderImage(
            lines: [
                MenuBarLine(color: .purple, text: "4%"),
                MenuBarLine(color: .orange, text: "$12/$20")
            ],
            showsWarning: false,
            colorScheme: .dark,
            displayScale: 2
        ))
        #expect(stacked.size.width > 0)
        #expect(stacked.size.height == 24)

        let threeItems = try #require(MenuBarLabel.renderImage(
            lines: [
                MenuBarLine(color: .purple, text: "4%"),
                MenuBarLine(color: .orange, text: "85%"),
                MenuBarLine(color: .cyan, text: "100%")
            ],
            showsWarning: false,
            colorScheme: .dark,
            displayScale: 2
        ))
        #expect(threeItems.size.width > stacked.size.width)
        #expect(threeItems.size.height == 24)
    }
}
