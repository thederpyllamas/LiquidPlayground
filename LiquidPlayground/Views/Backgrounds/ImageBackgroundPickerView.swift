import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct ImageBackgroundPickerView: View {
    @Environment(SandboxStore.self) private var store
    @Environment(PersistenceManager.self) private var persistence

    @State private var selectedPhotoItem: PhotosPickerItem? = nil
    @State private var showFileImporter: Bool = false
    @State private var showCropper: Bool = false

    var body: some View {
        @Bindable var bindableStore = store

        VStack(alignment: .leading, spacing: 16) {
            GroupBox("Import Custom Backdrop") {
                VStack(spacing: 12) {
                    HStack(spacing: 10) {
                        PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                            Label("Photo Library", systemImage: "photo.on.rectangle")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glassProminent)
                        .tint(.cyan)

                        Button {
                            showFileImporter = true
                        } label: {
                            Label("Files", systemImage: "folder")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glass)
                    }

                    if let preview = store.activeCroppedImage {
                        HStack(spacing: 12) {
                            Image(uiImage: preview)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: 72, height: 72)
                                .clipShape(RoundedRectangle(cornerRadius: 12))

                            VStack(alignment: .leading, spacing: 6) {
                                Text("Custom Photo Active")
                                    .font(.subheadline.weight(.semibold))
                                Button {
                                    showCropper = true
                                } label: {
                                    Label("Adjust Full-Screen Crop", systemImage: "crop")
                                        .font(.caption.weight(.semibold))
                                }
                                .buttonStyle(.glass)
                            }
                            Spacer()
                        }
                    } else {
                        Text("Import any PNG, JPEG, or HEIC photo to refract through Liquid Glass, Mercury, or Stained Glass.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if store.activeCroppedImage != nil {
                GroupBox("Image Finishing") {
                    VStack(spacing: 10) {
                        finishingSlider("Background Blur", value: $bindableStore.photoState.finishing.blur, range: 0...1, format: "%.0f%%", scale: 100)
                        finishingSlider("Dim / Brightness", value: $bindableStore.photoState.finishing.brightness, range: -0.6...0.4, format: "%+.2f")
                        finishingSlider("Contrast", value: $bindableStore.photoState.finishing.contrast, range: 0.5...1.8, format: "%.2f")
                        finishingSlider("Saturation", value: $bindableStore.photoState.finishing.saturation, range: 0.0...2.0, format: "%.2f")
                    }
                }
            }
        }
        .onChange(of: selectedPhotoItem) { _, newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    applyPickedImage(image)
                }
            }
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.png, .jpeg, .heic, .image],
            allowsMultipleSelection: false
        ) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            if let data = try? Data(contentsOf: url), let image = UIImage(data: data) {
                applyPickedImage(image)
            }
        }
        .fullScreenCover(isPresented: $showCropper) {
            if let orig = store.originalPhotoImage {
                FullScreenCropperView(
                    sourceImage: orig,
                    initialIsLandscape: store.isLandscape,
                    portraitInitialTransform: store.photoState.portraitCrop,
                    landscapeInitialTransform: store.photoState.landscapeCrop
                ) { portTransform, landTransform, portImg, landImg in
                    let photoID = store.photoState.photoID ?? UUID()
                    store.photoState.photoID = photoID
                    store.photoState.portraitCrop = portTransform
                    store.photoState.landscapeCrop = landTransform
                    store.croppedPortraitImage = portImg
                    store.croppedLandscapeImage = landImg
                    store.backdropSource = .photo
                    store.isPhotoTextureDirty = true
                    store.isBackdropDirty = true
                    persistence.savePhotoSet(
                        id: photoID,
                        original: orig,
                        croppedPortrait: portImg,
                        croppedLandscape: landImg
                    )
                }
            }
        }
    }

    private func applyPickedImage(_ image: UIImage) {
        let newID = UUID()
        store.photoState.photoID = newID
        store.photoState.portraitCrop = CropTransform()
        store.photoState.landscapeCrop = CropTransform()
        store.originalPhotoImage = image
        store.croppedPortraitImage = image
        store.croppedLandscapeImage = image
        store.backdropSource = .photo
        store.isPhotoTextureDirty = true
        store.isBackdropDirty = true
        showCropper = true
    }

    private func finishingSlider(
        _ title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        format: String,
        scale: Double = 1.0
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title).font(.caption.weight(.medium))
                Spacer()
                Text(String(format: format, value.wrappedValue * scale))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Slider(value: Binding(
                get: { value.wrappedValue },
                set: {
                    value.wrappedValue = $0
                    store.isBackdropDirty = true
                }
            ), in: range)
        }
    }
}
