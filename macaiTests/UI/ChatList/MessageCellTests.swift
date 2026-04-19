import XCTest
@testable import macai

final class MessageCellTests: XCTestCase {
    func testAssistantDisplayNameReturnsPersonaNameWhenEnabled() {
        let displayName = MessageCell.assistantDisplayName(
            personaName: "Software Engineer",
            showAssistantNameInSidebar: true
        )

        XCTAssertEqual(displayName, "Software Engineer")
    }

    func testAssistantDisplayNameReturnsFallbackWhenEnabledWithoutPersona() {
        let displayName = MessageCell.assistantDisplayName(
            personaName: nil,
            showAssistantNameInSidebar: true
        )

        XCTAssertEqual(displayName, "No assistant selected")
    }

    func testAssistantDisplayNameReturnsNilWhenDisabled() {
        let displayName = MessageCell.assistantDisplayName(
            personaName: "History Buff",
            showAssistantNameInSidebar: false
        )

        XCTAssertNil(displayName)
    }

    func testSidebarAssistantGroupingGroupsByPersonaAndSortsByActivityDate() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let assistantA = SidebarGroupingItem(
            id: UUID(),
            personaName: "Software Engineer",
            createdDate: now.addingTimeInterval(-500),
            updatedDate: now.addingTimeInterval(-100)
        )
        let assistantB = SidebarGroupingItem(
            id: UUID(),
            personaName: "Software Engineer",
            createdDate: now.addingTimeInterval(-800),
            updatedDate: now.addingTimeInterval(-700)
        )
        let noAssistant = SidebarGroupingItem(
            id: UUID(),
            personaName: nil,
            createdDate: now.addingTimeInterval(-1000),
            updatedDate: now.addingTimeInterval(-900)
        )

        let sections = SidebarChatGrouping.group(
            items: [assistantB, noAssistant, assistantA],
            mode: .assistant,
            now: now,
            calendar: Calendar(identifier: .gregorian)
        )

        XCTAssertEqual(sections.count, 2)
        XCTAssertEqual(sections[0].title, "No assistant selected")
        XCTAssertEqual(sections[1].title, "Software Engineer")
        XCTAssertEqual(sections[1].chatIDs, [assistantA.id, assistantB.id])
    }

    func testSidebarTimestampGroupingUsesExpectedBuckets() {
        let calendar = Calendar(identifier: .gregorian)
        let now = Date(timeIntervalSince1970: 1_700_000_000)

        let today = SidebarGroupingItem(
            id: UUID(),
            personaName: "A",
            createdDate: now,
            updatedDate: now
        )
        let last7Days = SidebarGroupingItem(
            id: UUID(),
            personaName: "B",
            createdDate: now,
            updatedDate: calendar.date(byAdding: .day, value: -3, to: now) ?? now
        )
        let last30Days = SidebarGroupingItem(
            id: UUID(),
            personaName: "C",
            createdDate: now,
            updatedDate: calendar.date(byAdding: .day, value: -20, to: now) ?? now
        )
        let older = SidebarGroupingItem(
            id: UUID(),
            personaName: "D",
            createdDate: now,
            updatedDate: calendar.date(byAdding: .day, value: -40, to: now) ?? now
        )

        let sections = SidebarChatGrouping.group(
            items: [older, last30Days, last7Days, today],
            mode: .timestamp,
            now: now,
            calendar: calendar
        )

        XCTAssertEqual(sections.map(\.title), ["Today", "Last 7 Days", "Last 30 Days", "Older"])
        XCTAssertEqual(sections[0].chatIDs, [today.id])
        XCTAssertEqual(sections[1].chatIDs, [last7Days.id])
        XCTAssertEqual(sections[2].chatIDs, [last30Days.id])
        XCTAssertEqual(sections[3].chatIDs, [older.id])
    }
}
