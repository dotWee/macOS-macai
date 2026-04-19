//
//  ChatListView.swift
//  macai
//
//  Created by Renat on 17.11.2024.
//

import CoreData
import SwiftUI

struct ChatListView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @EnvironmentObject private var attentionStore: ChatAttentionStore
    @State private var scrollOffset: CGFloat = 0
    @State private var previousOffset: CGFloat = 0
    @State private var debouncedSearchText: String = ""
    @State private var debounceTimer: Timer?
    @AppStorage("sidebarChatGroupingMode") private var sidebarChatGroupingModeRaw: String = SidebarChatGroupingMode.timestamp.rawValue

    @FetchRequest(
        entity: ChatEntity.entity(),
        sortDescriptors: [
            NSSortDescriptor(keyPath: \ChatEntity.isPinned, ascending: false),
            NSSortDescriptor(keyPath: \ChatEntity.updatedDate, ascending: false)
        ],
        animation: .default
    )
    private var chats: FetchedResults<ChatEntity>

    @Binding var selectedChat: ChatEntity?
    @Binding var searchText: String

    private var sidebarChatGroupingMode: SidebarChatGroupingMode {
        SidebarChatGroupingMode(rawValue: sidebarChatGroupingModeRaw) ?? .timestamp
    }

    private var filteredChats: [ChatEntity] {
        if debouncedSearchText.isEmpty {
            return Array(chats)
        } else {
            return chats.filter { chat in
                // Check chat name first (most likely match)
                if chat.name.localizedCaseInsensitiveContains(debouncedSearchText) {
                    return true
                }
                
                // Check persona name
                if let personaName = chat.persona?.name,
                   personaName.localizedCaseInsensitiveContains(debouncedSearchText) {
                    return true
                }
                
                // Use a Core Data fetch with predicate for message search
                // This is more efficient than iterating through messagesArray
                // because Core Data can use indexes and limit results
                guard let context = chat.managedObjectContext else {
                    return false
                }
                
                let fetchRequest = NSFetchRequest<MessageEntity>(entityName: "MessageEntity")
                fetchRequest.predicate = NSPredicate(
                    format: "chat == %@ AND body CONTAINS[cd] %@",
                    chat, debouncedSearchText
                )
                
                let count = (try? context.count(for: fetchRequest)) ?? 0
                return count > 0
            }.sorted { first, second in
                max(first.updatedDate, first.createdDate) > max(second.updatedDate, second.createdDate)
            }
        }
    }

    private var groupedSections: [SidebarGroupingSection] {
        let items = filteredChats.map { chat in
            SidebarGroupingItem(
                id: chat.id,
                personaName: chat.persona?.name,
                createdDate: chat.createdDate,
                updatedDate: chat.updatedDate
            )
        }

        return SidebarChatGrouping.group(items: items, mode: sidebarChatGroupingMode)
    }

    private var chatByID: [UUID: ChatEntity] {
        Dictionary(uniqueKeysWithValues: filteredChats.map { ($0.id, $0) })
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(groupedSections) { section in
                        Text(section.title)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 8)
                            .padding(.top, 4)

                        ForEach(section.chatIDs, id: \.self) { chatID in
                            if let chat = chatByID[chatID] {
                                ChatListRow(
                                    chat: chat,
                                    showsAttentionIndicator: attentionStore.contains(chat.id),
                                    selectedChat: $selectedChat,
                                    viewContext: viewContext,
                                    searchText: debouncedSearchText
                                )
                                .id(chat.objectID)
                            }
                        }
                    }
                }
                .padding(12)
            }
        }
        .onChange(of: searchText) { newValue in
            debounceTimer?.invalidate()
            
            debounceTimer = Timer.scheduledTimer(withTimeInterval: AppConstants.searchDebounceTime, repeats: false) { _ in
                debouncedSearchText = newValue
            }
        }
        .onAppear {
            debouncedSearchText = searchText
        }
        .onDisappear {
            debounceTimer?.invalidate()
        }
    }
}

enum SidebarChatGroupingMode: String, CaseIterable, Identifiable {
    case assistant
    case timestamp

    var id: String { rawValue }

    var title: String {
        switch self {
        case .assistant:
            return "AI Assistant"
        case .timestamp:
            return "Timestamp"
        }
    }
}

struct SidebarGroupingItem: Equatable {
    let id: UUID
    let personaName: String?
    let createdDate: Date
    let updatedDate: Date

    var activityDate: Date {
        max(createdDate, updatedDate)
    }
}

struct SidebarGroupingSection: Equatable, Identifiable {
    let id: String
    let title: String
    let chatIDs: [UUID]
}

enum SidebarChatGrouping {
    private enum TimeBucket: CaseIterable {
        case today
        case last7Days
        case last30Days
        case older

        var title: String {
            switch self {
            case .today:
                return "Today"
            case .last7Days:
                return "Last 7 Days"
            case .last30Days:
                return "Last 30 Days"
            case .older:
                return "Older"
            }
        }
    }

    static func group(
        items: [SidebarGroupingItem],
        mode: SidebarChatGroupingMode,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [SidebarGroupingSection] {
        switch mode {
        case .assistant:
            return groupByAssistant(items: items)
        case .timestamp:
            return groupByTimestamp(items: items, now: now, calendar: calendar)
        }
    }

    private static func groupByAssistant(items: [SidebarGroupingItem]) -> [SidebarGroupingSection] {
        let grouped = Dictionary(grouping: items) { item in
            let trimmedName = item.personaName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return trimmedName.isEmpty ? "No assistant selected" : trimmedName
        }

        return grouped
            .map { groupName, groupItems in
                SidebarGroupingSection(
                    id: "assistant:\(groupName)",
                    title: groupName,
                    chatIDs: groupItems
                        .sorted { lhs, rhs in
                            lhs.activityDate > rhs.activityDate
                        }
                        .map(\.id)
                )
            }
            .sorted { lhs, rhs in
                lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
            }
    }

    private static func groupByTimestamp(
        items: [SidebarGroupingItem],
        now: Date,
        calendar: Calendar
    ) -> [SidebarGroupingSection] {
        let sevenDaysAgo = calendar.date(byAdding: .day, value: -7, to: now) ?? now
        let thirtyDaysAgo = calendar.date(byAdding: .day, value: -30, to: now) ?? now

        let grouped = Dictionary(grouping: items) { item in
            if calendar.isDate(item.activityDate, inSameDayAs: now) {
                return TimeBucket.today
            }
            if item.activityDate >= sevenDaysAgo {
                return TimeBucket.last7Days
            }
            if item.activityDate >= thirtyDaysAgo {
                return TimeBucket.last30Days
            }
            return TimeBucket.older
        }

        return TimeBucket.allCases.compactMap { bucket in
            guard let bucketItems = grouped[bucket], !bucketItems.isEmpty else {
                return nil
            }
            return SidebarGroupingSection(
                id: "timestamp:\(bucket.title)",
                title: bucket.title,
                chatIDs: bucketItems
                    .sorted { lhs, rhs in
                        lhs.activityDate > rhs.activityDate
                    }
                    .map(\.id)
            )
        }
    }
}
