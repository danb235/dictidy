import SwiftUI
import DictidyKit

/// The corrections list at full height: search, a two-column editor, add and remove beneath it, and a
/// bulk import. A new row is scrolled into view and focused, so adding never lands below the fold.
struct CorrectionsTab: View {
    @EnvironmentObject var state: AppState
    @State private var search = ""
    @State private var selectedID: UUID?
    /// A row to bring into view. Set only when the app moves the selection, so clicking a row that
    /// is already visible never makes the list jump.
    @State private var revealID: UUID?
    @State private var showingImport = false
    @State private var importText = ""
    @FocusState private var focus: Field?

    private enum Field: Hashable {
        case heard(UUID), replacement(UUID)

        var id: UUID {
            switch self {
            case .heard(let id), .replacement(let id): return id
            }
        }
    }

    private var visible: [Correction] { Corrections.search(state.corrections, for: search) }
    private var duplicates: Set<UUID> { Corrections.duplicateIDs(state.corrections) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Words or names that dictation gets wrong, and how to write them. Dictidy fixes them in "
                 + "every dictation and includes them in every rewrite.")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                searchField
                Spacer()
                Text(countLabel).font(.callout).foregroundStyle(.secondary)
            }

            table

            HStack {
                ControlGroup {
                    Button { add() } label: { Image(systemName: "plus") }
                        .help("Add a correction")
                    Button { removeSelected() } label: { Image(systemName: "minus") }
                        .help("Remove the selected correction")
                        .disabled(selectedID == nil)
                }
                .fixedSize()
                Spacer()
                Button("Import List…") { importText = ""; showingImport = true }
                    .help("Paste several corrections at once, one per line")
            }
        }
        .padding()
        .onChange(of: focus) { field in
            if let field { selectedID = field.id }
        }
        .onDisappear { discardBlankRows() }
        .sheet(isPresented: $showingImport) { importSheet }
    }

    private var countLabel: String {
        let count = state.corrections.filter(\.isComplete).count
        return count == 1 ? "1 correction" : "\(count) corrections"
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search corrections", text: $search).textFieldStyle(.plain)
            if !search.isEmpty {
                Button { search = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.borderless).help("Clear search")
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary))
        .frame(maxWidth: 260)
    }

    // MARK: - Table

    private var table: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Text("Heard").padding(.horizontal, 10).frame(maxWidth: .infinity, alignment: .leading)
                Text("Write as").padding(.horizontal, 10).frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.caption).foregroundStyle(.secondary)
            .padding(.vertical, 5)
            Divider()
            if visible.isEmpty {
                emptyState
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(Array(visible.enumerated()), id: \.element.id) { index, correction in
                                row(correction, striped: index.isMultiple(of: 2) == false).id(correction.id)
                            }
                        }
                    }
                    .onChange(of: revealID) { id in
                        guard let id else { return }
                        // A row added this instant is not laid out yet, so scroll on the next pass.
                        DispatchQueue.main.async {
                            proxy.scrollTo(id, anchor: id == visible.last?.id ? .bottom : .center)
                            revealID = nil
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .textBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary))
    }

    private func row(_ correction: Correction, striped: Bool) -> some View {
        let id = correction.id
        return HStack(spacing: 0) {
            TextField("Heard", text: binding(id, \.heard))
                .focused($focus, equals: .heard(id))
                .onSubmit { focus = .replacement(id) }
                .padding(.horizontal, 10).padding(.vertical, 6)
            Divider()
            HStack(spacing: 4) {
                TextField("Write as", text: binding(id, \.replacement))
                    .focused($focus, equals: .replacement(id))
                    .onSubmit { advance(from: id) }
                if duplicates.contains(id) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.yellow)
                        .help("This word is in the list more than once. The first one wins in dictation.")
                }
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
        }
        .textFieldStyle(.plain)
        .background(id == selectedID ? Color.accentColor.opacity(0.18)
                    : striped ? Color.primary.opacity(0.04) : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture { selectedID = id }
    }

    @ViewBuilder private var emptyState: some View {
        VStack(spacing: 6) {
            if state.corrections.isEmpty {
                Text("No corrections yet").font(.headline)
                Text("Click + to add a word dictation keeps getting wrong, or import a list.")
                    .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
            } else {
                Text("No corrections match “\(search)”").font(.headline)
                Button("Clear Search") { search = "" }
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Import

    private var importSheet: some View {
        let summary = Corrections.importSummary(importText, into: state.corrections)
        return VStack(alignment: .leading, spacing: 10) {
            Text("Import a List").font(.headline)
            Text("Paste several corrections at once, one per line. Put what dictation hears on the left "
                 + "and how to write it on the right, with an arrow between them:")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("Scott → Scot\nVJ -> Vijay")
                .font(.system(.callout, design: .monospaced)).foregroundStyle(.secondary)
            TextEditor(text: $importText)
                .font(.body).frame(minWidth: 380, minHeight: 180)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary))
            Text(summary.description).font(.caption)
                .foregroundStyle(summary.skipped > 0 ? Color.orange : Color.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Cancel") { showingImport = false }
                    .keyboardShortcut(.cancelAction)
                Button(summary.recognized == 0 ? "Import" : "Import \(summary.recognized)") {
                    state.corrections = Corrections.merge(Corrections.parse(importText), into: state.corrections)
                    showingImport = false
                }
                .keyboardShortcut(.defaultAction)
                .disabled(summary.recognized == 0)
            }
        }
        .padding()
        .frame(width: 440)
    }

    // MARK: - Actions

    /// Adds a row at the end and puts the cursor in it. Reuses a trailing blank row instead of
    /// stacking another, and clears the search so the new row is always shown.
    private func add() {
        search = ""
        let id: UUID
        if let last = state.corrections.last, last.isBlank {
            id = last.id
        } else {
            let correction = Correction(heard: "", replacement: "")
            state.corrections.append(correction)
            id = correction.id
        }
        selectedID = id
        revealID = id
        // Focus once the row exists in the view tree.
        DispatchQueue.main.async { focus = .heard(id) }
    }

    private func removeSelected() {
        guard let id = selectedID, let index = visible.firstIndex(where: { $0.id == id }) else { return }
        let next = visible.indices.contains(index + 1) ? visible[index + 1].id
            : index > 0 ? visible[index - 1].id : nil
        focus = nil
        state.corrections.removeAll { $0.id == id }
        selectedID = next
    }

    /// Return in "Write as" moves to the next row, or starts a new one after the last.
    private func advance(from id: UUID) {
        guard let index = visible.firstIndex(where: { $0.id == id }) else { return }
        if visible.indices.contains(index + 1) {
            revealID = visible[index + 1].id
            focus = .heard(visible[index + 1].id)
        } else if visible[index].isComplete {
            add()
        }
    }

    private func discardBlankRows() {
        let kept = Corrections.withoutBlankRows(state.corrections)
        if kept.count != state.corrections.count { state.corrections = kept }
    }

    /// Bindings go through the id, so removing or filtering rows never leaves one pointing at a stale index.
    private func binding(_ id: UUID, _ keyPath: WritableKeyPath<Correction, String>) -> Binding<String> {
        Binding(
            get: { state.corrections.first(where: { $0.id == id })?[keyPath: keyPath] ?? "" },
            set: { value in
                guard let index = state.corrections.firstIndex(where: { $0.id == id }) else { return }
                state.corrections[index][keyPath: keyPath] = value
            }
        )
    }
}
