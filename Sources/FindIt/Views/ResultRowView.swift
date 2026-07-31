import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct ResultRowView: View {
    let result: SearchResult
    @ObservedObject var viewModel: SearchViewModel
    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 12) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: result.path))
                .resizable()
                .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text(result.displayName)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                Text(result.path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if !result.matchExplanation.isEmpty {
                    Text(result.matchExplanation)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(2)
                }
            }

            Spacer()

            if isHovering {
                actionButtons
            }
        }
        .padding(8)
        .background(isHovering ? Color.primary.opacity(0.06) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .onTapGesture(count: 2) { viewModel.open(result) }
        .onDrag {
            NSItemProvider(contentsOf: result.url) ?? NSItemProvider()
        }
        .contextMenu {
            Button("Open") { viewModel.open(result) }
            Button("Reveal in Finder") { viewModel.reveal(result) }
            Button("Quick Look") { viewModel.quickLook(result) }
            Button("Copy Path") { viewModel.copyPath(result) }
        }
    }

    private var actionButtons: some View {
        HStack(spacing: 6) {
            iconButton("eye", help: "Quick Look") { viewModel.quickLook(result) }
            iconButton("folder", help: "Reveal in Finder") { viewModel.reveal(result) }
            iconButton("doc.on.doc", help: "Copy Path") { viewModel.copyPath(result) }
            iconButton("arrow.up.forward.app", help: "Open") { viewModel.open(result) }
        }
    }

    private func iconButton(_ systemName: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .frame(width: 22, height: 22)
        }
        .buttonStyle(.plain)
        .help(help)
    }
}
