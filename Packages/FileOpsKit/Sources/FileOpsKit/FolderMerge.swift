import Foundation

/// What to do with an incoming item whose path already holds a different item.
public enum MergeChoice: String, CaseIterable, Equatable, Sendable {
    case keepExisting, replace, keepBoth
}

/// What merging one folder into another would do. Paths are relative to the folders.
public struct MergePlan: Equatable, Sendable {
    public struct Conflict: Equatable, Sendable {
        public let path: String
        public let incomingModified: Date?
        public let existingModified: Date?
        public let incomingSize: Int64
        public let existingSize: Int64

        /// Replace when the incoming item is newer, else keep the existing one.
        public var newerChoice: MergeChoice {
            (incomingModified ?? .distantPast) > (existingModified ?? .distantPast) ? .replace : .keepExisting
        }
    }

    /// Items only in the incoming folder (a folder counts once, with its contents).
    public var added: [String] = []
    /// Files with the same content on both sides: left as they are.
    public var identical: [String] = []
    public var conflicts: [Conflict] = []
}

public enum FolderMerge {
    /// Compares `source` with `destination`, recursing into folders found on both sides.
    /// Reads files of equal size to tell identical ones apart.
    public static func plan(merging source: URL, into destination: URL) -> MergePlan {
        var plan = MergePlan()
        walk(source, destination, prefix: "", into: &plan)
        return plan
    }

    private static func walk(_ source: URL, _ destination: URL, prefix: String, into plan: inout MergePlan) {
        let manager = FileManager.default
        let names = ((try? manager.contentsOfDirectory(atPath: source.path)) ?? [])
            .filter { $0 != ".DS_Store" }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        for name in names {
            let incoming = source.appendingPathComponent(name)
            let existing = destination.appendingPathComponent(name)
            let path = prefix + name
            guard let there = info(existing) else {
                plan.added.append(path)
                continue
            }
            let here = info(incoming)
            if here?.isFolder == true, there.isFolder {
                walk(incoming, existing, prefix: path + "/", into: &plan)
            } else if here?.isFolder == false, !there.isFolder, here?.size == there.size,
                      manager.contentsEqual(atPath: incoming.path, andPath: existing.path)
            {
                plan.identical.append(path)
            } else {
                plan.conflicts.append(MergePlan.Conflict(
                    path: path, incomingModified: here?.modified, existingModified: there.modified,
                    incomingSize: here?.size ?? 0, existingSize: there.size
                ))
            }
        }
    }

    /// Whether a folder holds nothing but folders (and Finder's .DS_Store files).
    static func holdsNoFiles(_ folder: URL) -> Bool {
        let items = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isDirectoryKey])
        while let item = items?.nextObject() as? URL {
            if item.lastPathComponent != ".DS_Store", (try? item.resourceValues(forKeys: [.isDirectoryKey]))?
                .isDirectory != true
            {
                return false
            }
        }
        return true
    }

    private struct Info {
        let isFolder: Bool
        let size: Int64
        let modified: Date?
    }

    private static func info(_ url: URL) -> Info? {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey]
        guard let values = try? url.resourceValues(forKeys: keys), let isFolder = values.isDirectory else {
            return nil
        }
        return Info(isFolder: isFolder, size: Int64(values.fileSize ?? 0), modified: values.contentModificationDate)
    }
}
