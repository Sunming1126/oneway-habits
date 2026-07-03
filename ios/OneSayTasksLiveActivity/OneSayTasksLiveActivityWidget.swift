import ActivityKit
import SwiftUI
import WidgetKit

struct OneSayTasksLiveActivityWidget: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: OneSayTasksAttributes.self) { context in
      OneSayTasksLockScreenView(state: context.state)
        .activityBackgroundTint(.white)
        .activitySystemActionForegroundColor(.blue)
    } dynamicIsland: { context in
      DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          Text(taskCountText(context.state.count, locale: context.state.locale))
            .font(.headline)
            .foregroundStyle(.primary)
        }
        DynamicIslandExpandedRegion(.trailing) {
          Text("onesay")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.blue)
        }
        DynamicIslandExpandedRegion(.bottom) {
          if context.state.showsTitles, let first = context.state.tasks.first {
            HStack(spacing: 8) {
              Image(systemName: "circle")
                .font(.caption)
                .foregroundStyle(.red)
              Text(first.title)
                .lineLimit(1)
                .font(.subheadline.weight(.semibold))
              Spacer(minLength: 8)
              Text(first.dueLabel)
                .lineLimit(1)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(first.isDueSoon ? .red : .primary)
            }
          } else {
            Text(countOnlyText(context.state.count, locale: context.state.locale))
              .font(.subheadline.weight(.semibold))
              .lineLimit(1)
          }
        }
      } compactLeading: {
        Text("\(context.state.count)")
          .font(.caption.weight(.bold))
      } compactTrailing: {
        Image(systemName: "checkmark.circle")
          .foregroundStyle(.blue)
      } minimal: {
        Text("\(context.state.count)")
          .font(.caption2.weight(.bold))
      }
      .keylineTint(.blue)
    }
  }
}

private struct OneSayTasksLockScreenView: View {
  let state: OneSayTasksAttributes.ContentState

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 10) {
        Text(taskCountText(state.count, locale: state.locale))
          .font(.system(size: 18, weight: .bold, design: .rounded))
          .foregroundStyle(.black)

        if state.overdueCount > 0 {
          Text(overdueText(state.overdueCount, locale: state.locale))
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(.red.opacity(0.72))
            .lineLimit(1)
        }

        if state.urgentCount > 0 {
          Text(urgentText(state.urgentCount, locale: state.locale))
            .font(.system(size: 13, weight: .bold, design: .rounded))
            .foregroundStyle(.red)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.red.opacity(0.10), in: Capsule())
        }

        Spacer(minLength: 12)

        HStack(spacing: 5) {
          Image(systemName: "bell.fill")
            .font(.system(size: 16, weight: .semibold))
            .symbolRenderingMode(.palette)
            .foregroundStyle(.blue.opacity(0.82), .blue.opacity(0.22))
          Text("onesay")
            .font(.system(size: 17, weight: .bold, design: .rounded))
            .foregroundStyle(.blue)
        }
      }

      if state.showsTitles {
        VStack(spacing: 10) {
          ForEach(state.tasks.prefix(3)) { task in
            OneSayTaskRow(task: task)
          }
        }
      } else {
        HStack(spacing: 10) {
          Image(systemName: "lock.fill")
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(.secondary)
          Text(countOnlyText(state.count, locale: state.locale))
            .font(.system(size: 16, weight: .semibold, design: .rounded))
            .foregroundStyle(.black)
          Spacer()
        }
        .padding(.vertical, 8)
      }
    }
    .padding(.horizontal, 18)
    .padding(.vertical, 16)
  }
}

private struct OneSayTaskRow: View {
  let task: OneSayTaskItem
  private var timeColor: Color {
    task.isDueSoon ? .red : .black
  }

  var body: some View {
    HStack(spacing: 12) {
      Circle()
        .stroke(task.isUrgent ? Color.red : Color.red.opacity(0.72), lineWidth: 2)
        .frame(width: 19, height: 19)

      Text(task.title)
        .font(.system(size: 17, weight: .semibold, design: .rounded))
        .foregroundStyle(.black)
        .lineLimit(1)

      Spacer(minLength: 10)

      HStack(spacing: 4) {
        Image(systemName: "clock")
          .font(.system(size: 12, weight: .semibold))
        Text(task.dueLabel)
          .font(.system(size: 13, weight: .semibold, design: .rounded))
          .lineLimit(1)
      }
      .foregroundStyle(timeColor)
    }
  }
}

private func currentLanguageCode(_ locale: String?) -> String {
  if let code = locale {
    if code.hasPrefix("zh") { return "zh" }
    if code.hasPrefix("es") { return "es" }
    if code.hasPrefix("ja") { return "ja" }
    return "en"
  }
  // Fallback to system language for older activities without a locale.
  let preferred = Locale.preferredLanguages.first ?? ""
  if preferred.hasPrefix("zh") { return "zh" }
  if preferred.hasPrefix("es") { return "es" }
  if preferred.hasPrefix("ja") { return "ja" }
  return "en"
}

private func taskCountText(_ count: Int, locale: String?) -> String {
  switch currentLanguageCode(locale) {
  case "zh": return "\(count)件待办"
  case "es": return "\(count) tareas"
  case "ja": return "\(count)件のタスク"
  default: return "\(count) tasks"
  }
}

private func overdueText(_ count: Int, locale: String?) -> String {
  switch currentLanguageCode(locale) {
  case "zh": return "\(count)件事已逾期"
  case "es": return "\(count) atrasadas"
  case "ja": return "\(count)件期限超過"
  default: return "\(count) overdue"
  }
}

private func urgentText(_ count: Int, locale: String?) -> String {
  switch currentLanguageCode(locale) {
  case "zh": return "\(count)项紧急"
  case "es": return "\(count) urgentes"
  case "ja": return "\(count)件緊急"
  default: return "\(count) urgent"
  }
}

private func countOnlyText(_ count: Int, locale: String?) -> String {
  switch currentLanguageCode(locale) {
  case "zh": return "还有 \(count) 件待办"
  case "es": return "\(count) tareas restantes"
  case "ja": return "残り \(count) 件"
  default: return "\(count) tasks remaining"
  }
}
