import SwiftUI
import PhotosUI
import FilmCore

struct ContentView: View {
    @StateObject private var model = AppModel()
    @State private var pickerItem: PhotosPickerItem?
    @State private var importing = false
    @State private var showPhotoPicker = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                PreviewView(model: model)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.black)
                Picker("종류", selection: $model.group) {
                    ForEach([FilmGroup.lightroom, .film], id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.vertical, 8)
                BrandChips(model: model)
                FilmGrid(model: model)
            }
            .navigationTitle("FilmSim")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { Task { await model.save() } } label: {
                        if model.saving { ProgressView() } else { Label("저장", systemImage: "square.and.arrow.down") }
                    }
                    .disabled(!model.canSave)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button { showPhotoPicker = true } label: { Label("사진 보관함에서", systemImage: "photo") }
                        Button { importing = true } label: { Label("파일에서 (RAW 포함)", systemImage: "folder") }
                    } label: { Label("사진 열기", systemImage: "plus") }
                }
            }
            .photosPicker(isPresented: $showPhotoPicker, selection: $pickerItem, matching: .images)
            .fileImporter(isPresented: $importing, allowedContentTypes: [.image]) { result in
                if case .success(let url) = result { Task { await model.open(file: url) } }
            }
            .onChange(of: pickerItem) { item in
                Task { await model.open(item) }
            }
            .alert("알림", isPresented: Binding(get: { model.loadError != nil || model.notice != nil },
                                              set: { if !$0 { model.loadError = nil; model.notice = nil } })) {
                Button("확인", role: .cancel) {}
            } message: {
                Text(model.loadError ?? model.notice ?? "")
            }
        }
    }
}

/// The photo with the chosen film. Hold a finger on it to see the original.
private struct PreviewView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        ZStack(alignment: .bottom) {
            if let image = model.showOriginal ? model.originalImage : model.result {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Text("오른쪽 위 + 버튼으로 사진을 여세요")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if !model.caption.isEmpty {
                Text(model.caption)
                    .font(.caption)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(.black.opacity(0.6), in: Capsule())
                    .foregroundStyle(.white)
                    .padding(8)
            }
            if model.rendering {
                ProgressView().tint(.white).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(12)
            }
        }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { _ in if model.photo != nil { model.showOriginal = true } }
            .onEnded { _ in model.showOriginal = false })
    }
}

private struct BrandChips: View {
    @ObservedObject var model: AppModel

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("전체", count: model.entries.filter { $0.group == model.group }.count, on: model.brand == nil) {
                    model.brand = nil
                }
                ForEach(model.chips) { c in
                    chip(c.name, count: c.count, on: model.brand == c.key) { model.brand = c.key }
                }
            }
            .padding(.horizontal)
        }
        .padding(.bottom, 8)
    }

    private func chip(_ title: String, count: Int, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text("\(title) \(count)")
                .font(.footnote)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(on ? Color.accentColor : Color(.secondarySystemBackground), in: Capsule())
                .foregroundStyle(on ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
    }
}

private struct FilmGrid: View {
    @ObservedObject var model: AppModel

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: 8) {
                FilmCard(model: model, entry: nil).frame(width: 112)
                ForEach(model.visible) { e in FilmCard(model: model, entry: e).frame(width: 112) }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 12)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// A thumbnail of the film on the colour chart; entry nil is the original.
private struct FilmCard: View {
    @ObservedObject var model: AppModel
    let entry: FilmEntry?
    @State private var thumb: UIImage?

    var body: some View {
        let on = model.selected == entry?.id
        Button { model.selected = entry?.id } label: {
            ZStack(alignment: .bottom) {
                Color(.secondarySystemBackground)
                if let thumb { Image(uiImage: thumb).resizable().scaledToFill() }
                VStack(spacing: 1) {
                    Text(entry?.name ?? "원본")
                        .font(.caption).lineLimit(1)
                    Text(entry.map { $0.kind.isEmpty ? $0.brandName : $0.brandName + " · " + $0.kind } ?? "보정 없음")
                        .font(.caption2).lineLimit(1)
                }
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.8), radius: 2, x: 0, y: 1)
                .padding(.horizontal, 4).padding(.vertical, 3)
                .frame(maxWidth: .infinity)
                .background(Color.black.opacity(0.3))
            }
            .aspectRatio(3 / 2, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.accentColor, lineWidth: on ? 3 : 0))
        }
        .buttonStyle(.plain)
        .task(id: model.thumbToken) { thumb = await model.thumbnail(for: entry) }
    }
}
