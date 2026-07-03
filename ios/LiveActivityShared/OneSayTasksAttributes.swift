import ActivityKit
import Foundation

@available(iOS 16.2, *)
struct OneSayTaskItem: Codable, Hashable, Identifiable {
  let id: String
  let title: String
  let dueLabel: String
  let isUrgent: Bool
  let isOverdue: Bool
  let isDueSoon: Bool
}

@available(iOS 16.2, *)
struct OneSayTasksAttributes: ActivityAttributes {
  public struct ContentState: Codable, Hashable {
    let privacyMode: String
    let count: Int
    let activeCount: Int
    let overdueCount: Int
    let urgentCount: Int
    let tasks: [OneSayTaskItem]
    let updatedAt: Date
    let locale: String?

    var showsTitles: Bool {
      privacyMode == "titles"
    }
  }

  let name: String
}
