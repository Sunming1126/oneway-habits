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
          Text(taskCountText(context.state.count))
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
            Text(countOnlyText(context.state.count))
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
        Text(taskCountText(state.count))
          .font(.system(size: 18, weight: .bold, design: .rounded))
          .foregroundStyle(.black)

        if state.overdueCount > 0 {
          Text(overdueText(state.overdueCount))
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(.red.opacity(0.72))
            .lineLimit(1)
        }

        if state.urgentCount > 0 {
          Text(urgentText(state.urgentCount))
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
          Text(countOnlyText(state.count))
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

private func isChineseLocale() -> Bool {
  Locale.preferredLanguages.first?.hasPrefix("zh") == true
}

private func taskCountText(_ count: Int) -> String {
  isChineseLocale() ? "\(count)件待办" : "\(count) tasks"
}

private func overdueText(_ count: Int) -> String {
  isChineseLocale() ? "\(count)件事已逾期" : "\(count) overdue"
}

private func urgentText(_ count: Int) -> String {
  isChineseLocale() ? "\(count)项紧急" : "\(count) urgent"
}

private func countOnlyText(_ count: Int) -> String {
  isChineseLocale() ? "还有 \(count) 件待办" : "\(count) tasks remaining"
}
