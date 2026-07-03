import ActivityKit
import Flutter
import Foundation

final class OneSayLiveActivityController {
  private static var channel: FlutterMethodChannel?

  static func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "com.onesay/live_activity",
      binaryMessenger: messenger
    )
    self.channel = channel
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "syncTasksActivity":
        guard let payload = call.arguments as? [String: Any] else {
          result(FlutterError(
            code: "bad_args",
            message: "Expected task live activity payload.",
            details: nil
          ))
          return
        }
        if #available(iOS 16.2, *) {
          Task {
            do {
              try await OneSayTasksActivityManager.sync(payload: payload)
              result(true)
            } catch {
              result(FlutterError(
                code: "live_activity_error",
                message: error.localizedDescription,
                details: nil
              ))
            }
          }
        } else {
          result(false)
        }
      case "endTasksActivity":
        if #available(iOS 16.2, *) {
          Task {
            await OneSayTasksActivityManager.endAll()
            result(true)
          }
        } else {
          result(false)
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

@available(iOS 16.2, *)
private enum OneSayTasksActivityManager {
  static func sync(payload: [String: Any]) async throws {
    guard ActivityAuthorizationInfo().areActivitiesEnabled else {
      await endAll()
      return
    }

    let state = contentState(from: payload)
    guard state.count > 0 else {
      await endAll()
      return
    }

    let content = ActivityContent(state: state, staleDate: nil)
    if let activity = Activity<OneSayTasksAttributes>.activities.first {
      await activity.update(content)
    } else {
      _ = try Activity.request(
        attributes: OneSayTasksAttributes(name: "onesay"),
        content: content,
        pushType: nil
      )
    }
  }

  static func endAll() async {
    for activity in Activity<OneSayTasksAttributes>.activities {
      await activity.end(nil, dismissalPolicy: .immediate)
    }
  }

  private static func contentState(
    from payload: [String: Any]
  ) -> OneSayTasksAttributes.ContentState {
    let rawItems = payload["tasks"] as? [[String: Any]] ?? []
    let items = rawItems.map { item in
      OneSayTaskItem(
        id: item["id"] as? String ?? UUID().uuidString,
        title: item["title"] as? String ?? "",
        dueLabel: item["dueLabel"] as? String ?? "",
        isUrgent: item["isUrgent"] as? Bool ?? false,
        isOverdue: item["isOverdue"] as? Bool ?? false,
        isDueSoon: item["isDueSoon"] as? Bool ?? false
      )
    }

    return OneSayTasksAttributes.ContentState(
      privacyMode: payload["privacyMode"] as? String ?? "titles",
      count: payload["count"] as? Int ?? items.count,
      activeCount: payload["activeCount"] as? Int ?? items.count,
      overdueCount: payload["overdueCount"] as? Int ?? 0,
      urgentCount: payload["urgentCount"] as? Int ?? 0,
      tasks: items,
      updatedAt: Date(),
      locale: payload["locale"] as? String
    )
  }
}
