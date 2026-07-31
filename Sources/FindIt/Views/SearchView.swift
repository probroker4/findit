import SwiftUI

struct SearchView: View {
    @ObservedObject var viewModel: SearchViewModel
    @ObservedObject var settings: AppSettings
    @FocusState private var searchFieldFocused: Bool
    @State private var showingHistory = false

    var onOpenSettings: () -> Void
    var onDismiss: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            searchBar
            Divider()
            content
        }
        .frame(width: 640)
        .background(.ultraThinMaterial)
        .onAppear { searchFieldFocused = true }
        .onExitCommand { onDismiss() }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Describe the file you're looking for…", text: $viewModel.queryText)
                .textFieldStyle(.plain)
                .font(.system(size: 18))
                .focused($searchFieldFocused)
                .onSubmit { viewModel.runSearch() }

            if viewModel.isSearching {
                ProgressView()
                    .controlSize(.small)
            }

            Button {
                showingHistory.toggle()
            } label: {
                Image(systemName: "clock.arrow.circlepath")
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .popover(isPresented: $showingHistory) {
                HistoryListView(historyStore: viewModel.historyStore) { item in
                    showingHistory = false
                    viewModel.rerun(historyItem: item)
                }
            }

            Toggle(isOn: Binding(
                get: { settings.localOnlyMode },
                set: { settings.localOnlyMode = $0 }
            )) {
                Image(systemName: settings.localOnlyMode ? "lock.fill" : "sparkles")
            }
            .toggleStyle(.button)
            .help(settings.localOnlyMode ? "Local-only mode: no data leaves this device" : "AI-powered search")

            Button {
                onOpenSettings()
            } label: {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
        }
        .padding(14)
    }

    @ViewBuilder
    private var content: some View {
        if let error = viewModel.errorMessage {
            errorView(error)
        } else if viewModel.results.isEmpty && !viewModel.isSearching {
            emptyState
        } else {
            resultsList
        }
    }

    private func errorView(_ message: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle")
                .font(.largeTitle)
                .foregroundStyle(.orange)
            Text(message)
                .multilineTextAlignment(.center)
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 24)
            if !OnDeviceAIStatus.isAvailable {
                Button("Open Apple Intelligence Settings…") {
                    PermissionsManager.openAppleIntelligenceSettings()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 160)
        .padding()
    }

    private var emptyState: some View {
        VStack(spacing: 6) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.largeTitle)
                .foregroundStyle(.tertiary)
            Text("Type what you're looking for, in plain English")
                .foregroundStyle(.secondary)
                .font(.callout)
        }
        .frame(maxWidth: .infinity, minHeight: 160)
        .padding()
    }

    private var resultsList: some View {
        ScrollView {
            LazyVStack(spacing: 2) {
                ForEach(viewModel.results) { result in
                    ResultRowView(result: result, viewModel: viewModel)
                }
            }
            .padding(8)
        }
        .frame(maxHeight: 420)
    }
}

private struct HistoryListView: View {
    @ObservedObject var historyStore: SearchHistoryStore
    var onSelect: (SearchHistoryItem) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if historyStore.items.isEmpty {
                Text("No recent searches")
                    .foregroundStyle(.secondary)
                    .padding()
            } else {
                ForEach(historyStore.items) { item in
                    Button {
                        onSelect(item)
                    } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(item.query)
                                Text("\(item.resultCount) result\(item.resultCount == 1 ? "" : "s")")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(8)
                    Divider()
                }
            }
        }
        .frame(width: 320)
    }
}
