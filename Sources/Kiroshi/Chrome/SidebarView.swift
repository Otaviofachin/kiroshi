import KiroshiCore
import SwiftUI

/// Every terminal by group, to go straight to one.
struct SidebarView: View {
    let controller: DeskController
    @Environment(\.colorScheme) private var colorScheme

    private var palette: Palette { colorScheme == .dark ? .dark : .light }

    var body: some View {
        List {
            ForEach(controller.desk.groups) { group in
                Section {
                    rows(in: group.id)
                } header: {
                    Button(group.name) { controller.showGroup(group.id) }
                        .buttonStyle(.plain)
                        .help("Mostrar o grupo inteiro")
                }
            }
            if !controller.desk.panes(in: nil).isEmpty {
                Section(controller.desk.groups.isEmpty ? "Terminais" : "Sem grupo") { rows(in: nil) }
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .background(Color(nsColor: palette.panel))
    }

    private func rows(in groupID: UUID?) -> some View {
        ForEach(controller.desk.panes(in: groupID)) { pane in
            SidebarRow(
                title: pane.title,
                folder: controller.sessions[pane.id]?.folderLabel ?? "",
                status: controller.sessions[pane.id]?.status ?? .idle,
                isFocused: controller.focusedPaneID == pane.id,
                palette: palette
            ) { controller.focus(pane.id) }
        }
    }
}

private struct SidebarRow: View {
    let title: String
    let folder: String
    let status: PaneStatus
    let isFocused: Bool
    let palette: Palette
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            // Between the status and the folder, the status stays.
            ViewThatFits(in: .horizontal) {
                line(showsFolder: true)
                line(showsFolder: status == .idle)
            }
            .fontWeight(status.needsYou ? .medium : nil)
            .lineLimit(1)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .listRowBackground(isFocused ? RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: palette.group)).padding(.horizontal, 10) : nil)
        .accessibilityAddTraits(isFocused ? .isSelected : [])
    }

    private func line(showsFolder: Bool) -> some View {
        HStack(spacing: 6) {
            Text(title).foregroundStyle(statusColor(otherwise: palette.ink)).layoutPriority(1)
            if showsFolder {
                Text(folder).foregroundStyle(Color(nsColor: palette.secondary)).truncationMode(.middle)
            }
            Spacer(minLength: 0)
            if status != .idle {
                Text(status.label).font(.callout).foregroundStyle(statusColor(otherwise: palette.secondary)).layoutPriority(2)
            }
        }
    }

    private func statusColor(otherwise color: NSColor) -> Color {
        Color(nsColor: status.needsYou ? palette.accent : color)
    }
}
