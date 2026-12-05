import SwiftUI
import UIKit

/// OEM entries are explicitly curated in the asset manifest, never inferred
/// from filenames or scraped from an unverified source.
struct BundledWallpaper: Identifiable {
    struct Record: Decodable {
        let id: String
        let title: String
        let asset: String
        let source: String
        let license: String
    }

    enum Kind {
        case original(Record)
        case transparent, alphaProbe, black
    }

    let kind: Kind
    var id: String {
        switch kind {
        case .original(let record): return "oem:" + record.id
        case .transparent: return "test:transparent"
        case .alphaProbe: return "test:alpha"
        case .black: return "test:black"
        }
    }

    var title: String {
        switch kind {
        case .original(let record): return record.title
        case .transparent: return L("LIBRARY_TRANSPARENT")
        case .alphaProbe: return L("LIBRARY_ALPHA_PROBE")
        case .black: return L("LIBRARY_BLACK")
        }
    }

    static func originals() -> [BundledWallpaper] {
        guard let data = NSDataAsset(name: "BuickWallpaperCatalog")?.data,
              let records = try? JSONDecoder().decode([Record].self, from: data) else { return [] }
        var ids = Set<String>()
        return records.compactMap { record in
            guard !record.id.isEmpty, !record.title.isEmpty, !record.source.isEmpty,
                  !record.license.isEmpty, record.asset.hasPrefix("BuickOEM_"),
                  ids.insert(record.id).inserted,
                  UIImage(named: record.asset) != nil else { return nil }
            return BundledWallpaper(kind: .original(record))
        }
    }

    static let tests: [BundledWallpaper] = [.init(kind: .transparent),
                                            .init(kind: .alphaProbe), .init(kind: .black)]

    /// Test images are generated locally and do not claim to be OEM artwork.
    func image(size: CGSize) throws -> UIImage {
        if case .original(let record) = kind {
            guard let image = UIImage(named: record.asset) else { throw CCError.renderFailed }
            return image
        }
        guard size.width.isFinite, size.height.isFinite, size.width >= 1, size.height >= 1,
              size.width <= 16_384, size.height <= 16_384,
              size.width * size.height <= 32 * 1024 * 1024 else { throw CCError.renderFailed }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let c = renderer.cgContext
            let bounds = CGRect(origin: .zero, size: size)
            c.clear(bounds)
            switch kind {
            case .transparent: break
            case .black:
                c.setFillColor(UIColor.black.cgColor)
                c.fill(bounds)
            case .alphaProbe:
                for (index, alpha) in [CGFloat(0), 0.25, 0.5, 1].enumerated() {
                    let x = floor(size.width * CGFloat(index) / 4)
                    let end = floor(size.width * CGFloat(index + 1) / 4)
                    c.setFillColor(UIColor(red: 0.15, green: 0.65, blue: 0.95, alpha: alpha).cgColor)
                    c.fill(CGRect(x: x, y: 0, width: end - x, height: size.height))
                }
            case .original: break
            }
        }
    }
}

struct BundledWallpaperPicker: View {
    let onSelect: (BundledWallpaper) -> Void
    let onPhotos: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var originals: [BundledWallpaper] = []

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(L("LIBRARY_BUICK_TITLE")).font(.headline)
                    if originals.isEmpty {
                        ContentUnavailableView(L("LIBRARY_OEM_EMPTY"), systemImage: "photo.stack",
                                               description: Text(L("LIBRARY_OEM_EMPTY_HINT")))
                    } else { grid(originals) }
                    Text(L("LIBRARY_TEST_TITLE")).font(.headline)
                    Text(L("LIBRARY_TEST_HINT")).font(.caption).foregroundStyle(.secondary)
                    grid(BundledWallpaper.tests)
                    Button(action: onPhotos) {
                        Label(L("LIBRARY_PHOTOS"), systemImage: "photo.on.rectangle")
                            .frame(maxWidth: .infinity)
                    }.buttonStyle(.bordered)
                }.padding()
            }
            .navigationTitle(L("LIBRARY_TITLE"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("COMMON_CANCEL")) { dismiss() }
                }
            }
            .task { originals = BundledWallpaper.originals() }
        }
    }

    private func grid(_ items: [BundledWallpaper]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 135), spacing: 12)], spacing: 12) {
            ForEach(items) { item in
                Button { onSelect(item) } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        ZStack {
                            Canvas { context, size in
                                let step: CGFloat = 10
                                for y in 0..<Int(ceil(size.height / step)) {
                                    for x in 0..<Int(ceil(size.width / step)) {
                                        context.fill(Path(CGRect(x: CGFloat(x) * step, y: CGFloat(y) * step,
                                                                 width: step, height: step)),
                                                     with: .color(.gray.opacity((x + y).isMultiple(of: 2) ? 0.18 : 0.4)))
                                    }
                                }
                            }
                            if let image = try? item.image(size: CGSize(width: 240, height: 135)) {
                                Image(uiImage: image).resizable().scaledToFit()
                            }
                        }.aspectRatio(16 / 9, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        Text(item.title).font(.subheadline).foregroundStyle(.primary)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.buttonStyle(.plain)
            }
        }
    }
}
