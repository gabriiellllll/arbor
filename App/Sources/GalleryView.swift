import AppKit
import Observation
import SwiftUI
import UniformTypeIdentifiers

/// The images of the active panel's folder, or of a pinned folder while browsing elsewhere.
@MainActor
@Observable
final class GalleryModel {
    var activeFolder: URL? {
        didSet { refresh() }
    }

    private(set) var pinnedFolder: URL?
    private(set) var images: [URL] = []
    /// A click on an image: select it in its panel.
    @ObservationIgnored var onSelect: ((URL) -> Void)?

    var shownFolder: URL? {
        pinnedFolder ?? activeFolder
    }

    func togglePin() {
        pinnedFolder = pinnedFolder == nil ? activeFolder : nil
        refresh()
    }

    // ponytail: listed when the shown folder changes; images added meanwhile appear on the next change.
    private func refresh() {
        images = shownFolder.map(Self.images(in:)) ?? []
    }

    /// The visible image files of `folder`, in Finder name order.
    nonisolated static func images(in folder: URL) -> [URL] {
        let keys: [URLResourceKey] = [.contentTypeKey, .isDirectoryKey]
        let files = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: keys, options: .skipsHiddenFiles
        )) ?? []
        return files.filter { url in
            guard let values = try? url.resourceValues(forKeys: Set(keys)), values.isDirectory == false else {
                return false
            }
            return values.contentType?.conforms(to: .image) ?? false
        }
        .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }
}

/// The inspector's gallery: thumbnails of the shown folder's images, and a pin.
struct GalleryView: View {
    let model: GalleryModel
    let selected: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(model.shownFolder?.lastPathComponent ?? "").font(.headline).lineLimit(1)
                Spacer()
                Button {
                    model.togglePin()
                } label: {
                    Image(systemName: model.pinnedFolder == nil ? "pin" : "pin.fill")
                }
                .buttonStyle(.borderless)
                .help(model.pinnedFolder == nil ? "Pin the gallery to this folder" : "Unpin the gallery")
                .accessibilityIdentifier("galleryPin")
            }
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 6)], spacing: 6) {
                    ForEach(model.images, id: \.self) { url in
                        GalleryThumbnail(url: url, isSelected: url.standardizedFileURL == selected?.standardizedFileURL)
                            .onTapGesture { model.onSelect?(url) }
                    }
                }
            }
        }
        .padding([.horizontal, .bottom])
        .padding(.top, 8)
    }
}

private struct GalleryThumbnail: View {
    let url: URL
    let isSelected: Bool
    @State private var image: NSImage?

    var body: some View {
        Image(nsImage: image ?? FileIcons.icon(name: url.lastPathComponent, isFolder: false))
            .resizable()
            .scaledToFit()
            .frame(width: 72, height: 72)
            .padding(2)
            .background(isSelected ? Color.accentColor.opacity(0.3) : .clear, in: RoundedRectangle(cornerRadius: 4))
            .help(url.lastPathComponent)
            .accessibilityElement()
            .accessibilityLabel(url.lastPathComponent)
            .accessibilityIdentifier("gallery.\(url.lastPathComponent)")
            .accessibilityAddTraits(.isButton)
            .task(id: url) { image = await Thumbnails.image(for: url, size: 72, scale: 2) }
    }
}
