import AppKit
import FileOpsKit
import SwiftUI

extension FileOperationsController {
    /// Plans merging the incoming folder into the existing one (off the main thread: it reads
    /// files of equal size), then shows the report. Cancel skips the folder.
    func askMerge(_ conflict: Conflict) async -> ConflictDecision {
        let source = conflict.source, existing = conflict.existing
        let plan = await Task.detached(priority: .userInitiated) {
            FolderMerge.plan(merging: source, into: existing)
        }.value
        guard let window else { return .skip }
        return await withCheckedContinuation { continuation in
            let host = NSHostingController(rootView: MergeReportView(name: existing.lastPathComponent, plan: plan))
            let sheet = NSWindow(contentViewController: host)
            host.rootView.onClose = { [weak window, weak sheet] choices in
                if let sheet {
                    window?.endSheet(sheet)
                }
                continuation.resume(returning: choices.map(ConflictDecision.merge) ?? .skip)
            }
            window.beginSheet(sheet)
        }
    }
}

/// The merge report: what will be added, what is identical, and a choice for each item that
/// differs (the newer one wins by default).
struct MergeReportView: View {
    let name: String
    let plan: MergePlan
    /// The choices, or nil when cancelled.
    var onClose: ([String: MergeChoice]?) -> Void = { _ in }
    @State private var choices: [String: MergeChoice]

    init(name: String, plan: MergePlan) {
        self.name = name
        self.plan = plan
        _choices =
            State(initialValue: Dictionary(uniqueKeysWithValues: plan.conflicts.map { ($0.path, $0.newerChoice) }))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Merge “\(name)”").font(.title2)
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                count("New items", plan.added.count)
                count("Identical files, left as they are", plan.identical.count)
                count("Items that differ", plan.conflicts.count)
            }
            if !plan.conflicts.isEmpty {
                HStack {
                    Text("For each item that differs:").foregroundStyle(.secondary)
                    Spacer()
                    Menu("Set All") {
                        Button("Keep the Newer") {
                            choices = Dictionary(uniqueKeysWithValues: plan.conflicts.map { ($0.path, $0.newerChoice) })
                        }
                        ForEach(MergeChoice.allCases, id: \.self) { choice in
                            Button(Self.title(choice)) { setAll(choice) }
                        }
                    }
                    .fixedSize()
                }
                List(plan.conflicts, id: \.path) { conflict in
                    ConflictRow(conflict: conflict, choice: binding(conflict.path))
                }
                .frame(minHeight: 220)
            }
            HStack {
                Spacer()
                Button("Cancel") { onClose(nil) }.keyboardShortcut(.cancelAction)
                Button("Merge") { onClose(choices) }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 640)
    }

    private func count(_ label: LocalizedStringKey, _ value: Int) -> some View {
        GridRow {
            Text(label).foregroundStyle(.secondary)
            Text("\(value)").monospacedDigit()
        }
    }

    private func binding(_ path: String) -> Binding<MergeChoice> {
        Binding { choices[path] ?? .keepExisting } set: { choices[path] = $0 }
    }

    private func setAll(_ choice: MergeChoice) {
        for conflict in plan.conflicts {
            choices[conflict.path] = choice
        }
    }

    static func title(_ choice: MergeChoice) -> String {
        switch choice {
        case .keepExisting: String(localized: "Keep Existing")
        case .replace: String(localized: "Replace")
        case .keepBoth: String(localized: "Keep Both")
        }
    }
}

/// An item on both sides: dates and sizes of each, and what to do.
private struct ConflictRow: View {
    let conflict: MergePlan.Conflict
    @Binding var choice: MergeChoice

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(conflict.path).lineLimit(1).truncationMode(.middle)
                Text("Incoming: \(Self.describe(conflict.incomingModified, conflict.incomingSize))")
                    .font(.caption).foregroundStyle(.secondary)
                Text("Existing: \(Self.describe(conflict.existingModified, conflict.existingSize))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Picker("", selection: $choice) {
                ForEach(MergeChoice.allCases, id: \.self) { choice in
                    Text(MergeReportView.title(choice)).tag(choice)
                }
            }
            .labelsHidden()
            .fixedSize()
        }
    }

    static func describe(_ date: Date?, _ size: Int64) -> String {
        let when = date?.formatted(date: .abbreviated, time: .shortened) ?? String(localized: "Unknown date")
        return "\(when), \(ByteCountFormatter.string(fromByteCount: size, countStyle: .file))"
    }
}
