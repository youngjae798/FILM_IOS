import SwiftUI
import PhotosUI
import Photos
import FilmCore

private let previewMax = 1800   // long side of the preview

/// The screen's state: the opened photo, the film list with its filters, the chosen film and the rendered preview.
@MainActor
final class AppModel: ObservableObject {
    let entries: [FilmEntry]
    @Published var loadError: String?
    @Published var notice: String?          // a short message after saving
    @Published private(set) var saving = false

    // list
    @Published var group: FilmGroup = .lightroom { didSet { if group != oldValue { brand = nil } } }
    @Published var brand: String? = nil           // full brand key, nil = every brand of the group
    @Published var query = ""

    // photo and result
    @Published private(set) var photo: PixelImage?          // the preview's pixels, untouched
    @Published private(set) var originalImage: UIImage?
    @Published private(set) var result: UIImage?
    @Published private(set) var rendering = false
    @Published var showOriginal = false                     // held down on the preview
    @Published var selected: Int? = nil { didSet { render() } }   // FilmEntry.id; nil = original

    // thumbnails
    @Published private(set) var thumbToken = UUID()         // changes with the thumbnail source
    private let thumbSource = PixelImage.chart()   // thumbnails always show the colour chart, never the opened photo
    private var thumbCache = [Int: UIImage]()
    private var renderGeneration = 0
    private var originalData: Data?                          // the photo file, read again at full size when saving

    init() {
        do {
            entries = FilmCatalog.entries(from: try FilmLibrary.load())
        } catch {
            entries = []
            loadError = "필름 데이터를 읽지 못했습니다: \(error)"
        }
    }

    // MARK: list

    var chips: [BrandChip] { FilmCatalog.brands(in: group, of: entries) }

    var visible: [FilmEntry] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return entries.filter { e in
            if e.group != group { return false }
            if let b = brand, e.brandKey != b { return false }
            return q.isEmpty || (e.name + " " + e.brandKey + " " + e.kind).lowercased().contains(q)
        }
    }

    var selectedEntry: FilmEntry? { selected.flatMap { id in entries.first { $0.id == id } } }

    var caption: String {
        guard photo != nil else { return "" }
        if showOriginal { return "원본" }
        guard let e = selectedEntry else { return "원본" }
        return e.brandKey + " " + e.name
    }

    // MARK: photo

    func open(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        loadError = nil
        guard let data = try? await item.loadTransferable(type: Data.self) else {
            loadError = "사진을 읽지 못했습니다."
            return
        }
        await open(data: data)
    }

    /// Opens the newest photo of the library at launch. Silent when access is denied or the library is empty.
    func openLatest() async {
        guard photo == nil else { return }
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        guard status == .authorized || status == .limited else { return }
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.fetchLimit = 1
        guard let asset = PHAsset.fetchAssets(with: .image, options: options).firstObject else { return }
        let data: Data? = await withCheckedContinuation { cont in
            let request = PHImageRequestOptions()
            request.isNetworkAccessAllowed = true
            request.version = .current
            request.deliveryMode = .highQualityFormat
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: request) { data, _, _, _ in
                cont.resume(returning: data)
            }
        }
        guard let data, photo == nil else { return }   // the user may have opened a photo meanwhile
        await open(data: data)
    }

    private func open(data: Data) async {
        let loaded = await Task.detached(priority: .userInitiated) { () -> PixelImage? in
            PixelImage.open(data: data, maxSide: previewMax)
        }.value
        guard let loaded else {
            loadError = "이 사진은 열 수 없습니다. iOS가 지원하지 않는 형식이거나 RAW 기종일 수 있습니다."
            return
        }
        originalData = data
        photo = loaded
        originalImage = loaded.uiImage()
        render()
    }

    // MARK: render

    /// Paints the chosen film on the preview; a newer request makes an older one that is still running unwanted.
    private func render() {
        renderGeneration += 1
        let generation = renderGeneration
        guard let photo else { result = nil; return }
        guard let entry = selectedEntry else { result = originalImage; rendering = false; return }
        rendering = true
        Task {
            let out = await Task.detached(priority: .userInitiated) {
                PixelImage(width: photo.width, height: photo.height,
                           rgba: FilmEngine.paint(src: photo.rgba, width: photo.width, film: entry.film))
            }.value
            guard generation == renderGeneration else { return }
            result = out.uiImage()
            rendering = false
        }
    }

    // MARK: save

    var canSave: Bool { originalData != nil && selectedEntry != nil && !saving }

    /// Paints the chosen film on the photo at full size and adds it to the photo library as a JPEG (quality 0.92).
    /// A 48-megapixel photo needs a few hundred MB while it is painted.
    func save() async {
        guard let data = originalData, let entry = selectedEntry, !saving else { return }
        saving = true
        defer { saving = false }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            loadError = "사진 보관함에 저장할 권한이 없습니다. 설정 > FilmSim에서 허용해 주세요."
            return
        }
        let jpeg = await Task.detached(priority: .userInitiated) { () -> Data? in
            autoreleasepool {
                guard let full = PixelImage.open(data: data, maxSide: Int.max) else { return nil }
                let out = PixelImage(width: full.width, height: full.height,
                                     rgba: FilmEngine.paint(src: full.rgba, width: full.width, film: entry.film))
                return out.jpegData(quality: 0.92)
            }
        }.value
        guard let jpeg else {
            loadError = "사진을 만들지 못했습니다."
            return
        }
        let name = AppModel.fileName(for: entry)
        do {
            try await PHPhotoLibrary.shared().performChanges {
                let options = PHAssetResourceCreationOptions()
                options.originalFilename = name
                PHAssetCreationRequest.forAsset().addResource(with: .photo, data: jpeg, options: options)
            }
            notice = "사진 보관함에 저장했습니다.\n\(name)"
        } catch {
            loadError = "저장하지 못했습니다: \(error.localizedDescription)"
        }
    }

    /// "FilmSim <brand> <film>.jpg" without characters a file name may not have.
    nonisolated static func fileName(for entry: FilmEntry) -> String {
        let bad = CharacterSet(charactersIn: "\\/:*?\"<>|")
        let base = "FilmSim " + entry.brandName + " " + entry.name
        return base.components(separatedBy: bad).joined(separator: "_") + ".jpg"
    }

    // MARK: thumbnails

    /// The thumbnail of a film (nil = the original) on the colour chart. Always 100%.
    func thumbnail(for entry: FilmEntry?) async -> UIImage? {
        let key = entry?.id ?? -1
        if let cached = thumbCache[key] { return cached }
        let token = thumbToken, src = thumbSource
        let out = await Task.detached(priority: .utility) { () -> PixelImage in
            guard let entry else { return src }
            return PixelImage(width: src.width, height: src.height,
                              rgba: FilmEngine.paint(src: src.rgba, width: src.width, film: entry.film))
        }.value
        guard token == thumbToken else { return nil }
        let image = out.uiImage()
        thumbCache[key] = image
        return image
    }
}
