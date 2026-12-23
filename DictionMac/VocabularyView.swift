import DictationCore
import SwiftUI

/// What the Words & Names window shows.
struct VocabularyView: View {
    @ObservedObject var editor: VocabularyEditor
    @ObservedObject var vocabulary: VocabularyController

    private enum Field { case text, heard }
    @FocusState private var focus: Field?

    private var isSwaps: Bool { editor.list == .swaps }
    private var firstField: Field { isSwaps ? .heard : .text }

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
            entries
            footer
        }
        .padding(16)
        .onAppear { focus = firstField }
        .onChange(of: editor.focusRequests) { focus = firstField }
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

    private func box(_ label: String, text: Binding<String>, example: String, field: Field) -> some View {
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
