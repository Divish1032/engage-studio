import SwiftUI

struct StudioSidebarView: View {
    @Bindable var state: AppState

    var body: some View {
        VStack(spacing: 0) {
            // Segmented header
            HStack(spacing: 8) {
                Picker("Studio Mode", selection: $state.studioTab) {
                    Text("Compose").tag(StudioTab.compose)
                    Text("Drafts (\(state.drafts.count))").tag(StudioTab.drafts)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color(nsColor: .windowBackgroundColor))

            Divider()

            if !state.dataWarnings.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(state.dataWarnings, id: \.self) { warning in
                        Label(warning, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                    }
                    Button("Dismiss Warnings") {
                        state.dataWarnings.removeAll()
                    }
                    .font(.caption2)
                    .controlSize(.mini)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.orange.opacity(0.10))
                Divider()
            }

            switch state.studioTab {
            case .compose:
                ComposeView(state: state)
            case .drafts:
                DraftsLibraryView(state: state)
            }
        }
        .background(Color(nsColor: .underPageBackgroundColor).opacity(0.35))
    }
}
