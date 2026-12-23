import DictationCore
import SwiftUI

/// What the Words & Names window shows.
struct VocabularyView: View {
    @ObservedObject var editor: VocabularyEditor
    @ObservedObject var vocabulary: VocabularyController

    @FocusState private var focus: VocabularyEditor.Box?

    private var isSwaps: Bool { editor.list == .swaps }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("List", selection: $editor.list) {
                ForEach(VocabularyList.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            Text(editor.list.explanation)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            form
            message
            lastDictation
            entries
            unusableLines
            footer
        }
        .padding(16)
        .onAppear { focus = editor.focusRequest.box }
        .onChange(of: editor.focusRequest) { focus = editor.focusRequest.box }
        .alert(
            "That's an everyday word",
            isPresented: Binding {
                editor.warning != nil
            } set: {
                if !$0 { editor.warning = nil }
            },
            presenting: editor.warning
        ) { warning in
            Button("Save Anyway") { editor.saveAnyway(warning) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text($0.text)
        }
    }

    private var form: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if isSwaps {
                box("When it writes", text: $editor.heard, example: "gonna", field: .heard)
                box("Write this instead", text: $editor.text, example: "going to", field: .text)
            } else {
                box("Word", text: $editor.text, example: editor.list == .names ? "Shaarav" : "finna", field: .text)
                box(
                    "Also heard as (optional)", text: $editor.heard,
                    example: editor.list == .names ? "Sharav, Shah rav" : "fin a", field: .heard)
            }
            if editor.editing != nil {
                Button("Cancel", action: editor.cancelEditing)
                    .keyboardShortcut(.cancelAction)
            }
            Button(editor.editing == nil ? "Add" : "Save", action: editor.save)
                .keyboardShortcut(.defaultAction)
        }
    }

    private func box(_ label: String, text: Binding<String>, example: String, field: VocabularyEditor.Box) -> some View
    {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.callout)
            TextField(label, text: text, prompt: Text(example))
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()
                .focused($focus, equals: field)
        }
    }

    @ViewBuilder private var message: some View {
        if editor.message != nil || editor.lastChange != nil {
            HStack(alignment: .firstTextBaseline) {
                if let message = editor.message {
                    Label(
                        message.text,
                        systemImage: message.isProblem ? "exclamationmark.triangle.fill" : "checkmark.circle"
                    )
                    .foregroundStyle(message.isProblem ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                    .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                if editor.lastChange != nil { Button("Undo Last Change", action: editor.undo) }
            }
        }
    }

    @ViewBuilder private var lastDictation: some View {
        let heard = editor.lastDictation
        if !heard.words.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("What it heard last time. Click a word it got wrong:").font(.callout)
                ScrollView {
                    WrappingRow {
                        ForEach(Array(heard.words.enumerated()), id: \.offset) { i, word in
                            let isPicked = heard.picked?.contains(i) == true
                            Button(word) { editor.click(i) }
                                .buttonStyle(.plain)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(
                                    isPicked ? Color.accentColor.opacity(0.4) : Color.secondary.opacity(0.15),
                                    in: RoundedRectangle(cornerRadius: 5)
                                )
                                .accessibilityAddTraits(isPicked ? .isSelected : [])
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 76)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Lines written by hand that don't fit the format, so they aren't silently ignored.
    @ViewBuilder private var unusableLines: some View {
        let lines = vocabulary.overview.unusable
        if !lines.isEmpty {
            DisclosureGroup(
                lines.count == 1 ? "1 line in the file isn't used" : "\(lines.count) lines in the file aren't used"
            ) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(lines, id: \.number) { line in
                            Text("Line \(line.number): “\(line.text)”. \(line.reason)")
                        }
                    }
                    .font(.callout)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 80)
            }
        }
    }

    private var entries: some View {
        let shown = vocabulary.overview.entries.filter { $0.list == editor.list }
        return List {
            ForEach(Array(shown.enumerated()), id: \.offset) { _, entry in
                HStack {
                    EntryText(entry: entry)
                    Spacer()
                    Button("Edit", systemImage: "pencil") { editor.edit(entry) }
                        .help("Edit")
                    Button("Delete", systemImage: "trash") { editor.delete(entry) }
                        .help("Delete")
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .contentShape(Rectangle())
                .onTapGesture { editor.edit(entry) }
                .listRowBackground(entry == editor.editing ? Color.accentColor.opacity(0.25) : nil)
            }
        }
        .listStyle(.bordered(alternatesRowBackgrounds: true))
        .overlay {
            if shown.isEmpty { Text("Nothing here yet").foregroundStyle(.secondary) }
        }
    }

    private var footer: some View {
        HStack {
            if let problem = vocabulary.fileProblem {
                Text(problem).foregroundStyle(.red)
            }
            Spacer()
            Button("Open as a Text File…") { vocabulary.openFile() }
                .buttonStyle(.link)
        }
    }
}

/// Lays views out like words in a paragraph.
private struct WrappingRow: Layout {
    private let spacing: CGFloat = 5

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let places = arrange(subviews, width: width)
        let height = zip(places, subviews).map { $0.y + $1.sizeThatFits(.unspecified).height }.max() ?? 0
        let used = zip(places, subviews).map { $0.x + $1.sizeThatFits(.unspecified).width }.max() ?? 0
        return CGSize(width: min(used, width), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (place, view) in zip(arrange(subviews, width: bounds.width), subviews) {
            view.place(at: CGPoint(x: bounds.minX + place.x, y: bounds.minY + place.y), proposal: .unspecified)
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [CGPoint] {
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        return subviews.map { view in
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            defer {
                x += size.width + spacing
                rowHeight = max(rowHeight, size.height)
            }
            return CGPoint(x: x, y: y)
        }
    }
}

private struct EntryText: View {
    let entry: VocabularyEntry

    var body: some View {
        if entry.list == .swaps {
            Text(
                "\(entry.heard[0]) \(Image(systemName: "arrow.right")) \(entry.text.isEmpty ? "(nothing)" : entry.text)"
            )
            .accessibilityLabel("\(entry.heard[0]) becomes \(entry.text.isEmpty ? "nothing" : entry.text)")
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.text)
                if !entry.heard.isEmpty {
                    Text("Also heard as \(entry.heard.joined(separator: ", "))")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

extension VocabularyList {
    fileprivate var title: String {
        switch self {
        case .names: return "Names"
        case .slang: return "Slang"
        case .swaps: return "Swaps"
        }
    }

    fileprivate var explanation: String {
        switch self {
        case .names: return "Names, places and terms, spelled how you want them. Used in every app."
        case .slang: return "Words you actually say. Used only in apps set to Casual."
        case .swaps: return "Always writes one thing instead of another, in every app."
        }
    }
}
