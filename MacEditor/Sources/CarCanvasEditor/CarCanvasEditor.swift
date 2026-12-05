import AppKit
import SwiftUI
import UniformTypeIdentifiers
import WallpaperCore

@main
struct CarCanvasEditorApp: App {
    @NSApplicationDelegateAdaptor(EditorDelegate.self) private var delegate
    var body: some Scene {
        WindowGroup("CarCanvas · 壁纸编辑器") {
            EditorView()
                .frame(minWidth: 760, minHeight: 520)
        }
        .defaultSize(width: 1000, height: 680)
    }
}

final class EditorDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
}

private enum Appearance: String, CaseIterable, Identifiable {
    case day = "日间", night = "夜间"
    var id: String { rawValue }
}

struct EditorView: View {
    @AppStorage("buick.width") private var width = String(BuickEnvisionPlus2026.panelWidth)
    @AppStorage("buick.height") private var height = String(BuickEnvisionPlus2026.panelHeight)
    @AppStorage("buick.dayColor") private var dayColor = ""
    @AppStorage("buick.nightColor") private var nightColor = ""
    @AppStorage("buick.nightDim") private var nightDim = 0.35
    @State private var source: CGImage?
    @State private var isTransparentMode = false
    @State private var reference: CGImage?
    @State private var appearance: Appearance = .day
    @State private var centerX = 0.5
    @State private var centerY = 0.5
    @State private var flatten = false
    @State private var preview: CGImage?
    @State private var alpha: AlphaReport?
    @State private var status = "已预设 2026 款整屏参数；CarPlay 壁纸请按实际缓存尺寸校准。"
    @State private var error: String?

    private var size: PixelSize? {
        guard let w = Int(width), let h = Int(height) else { return nil }
        return try? PixelSize(width: w, height: h)
    }
    private var currentColor: RGB? { color(for: appearance) }
    private func color(for mode: Appearance) -> RGB? {
        RGB(hex: mode == .day ? dayColor : nightColor)
    }
    private var ready: Bool { size != nil && (isTransparentMode || (source != nil && (!flatten || currentColor != nil))) }
    private var pairReady: Bool { size != nil && (isTransparentMode || (source != nil && (!flatten || (color(for: .day) != nil && color(for: .night) != nil)))) }

    var body: some View {
        HSplitView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(BuickEnvisionPlus2026.modelName).font(.title2.weight(.semibold))
                    Spacer()
                    Picker("预览", selection: $appearance) {
                        ForEach(Appearance.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented).frame(width: 160)
                }
                Text("EYEMAX 30 英寸 6K · 整屏预设 6008 × 934").font(.caption).foregroundStyle(.secondary)
                previewArea
                if let alpha {
                    HStack {
                        Label("Alpha \(alpha.minimum)–\(alpha.maximum)", systemImage: "checkerboard.rectangle")
                        Spacer()
                        Text("预览像素：透明 \(alpha.transparent) · 半透明 \(alpha.translucent) · 不透明 \(alpha.opaque)")
                    }.font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
                Text(status).font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }.padding(20).frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    GroupBox("车机尺寸与取色") {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(BuickEnvisionPlus2026.displayName).font(.subheadline.weight(.medium))
                            Text("整屏 6008 × 934 px · 车机 \(BuickEnvisionPlus2026.infotainmentVersion)")
                                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            Button("恢复 2026 款整屏默认尺寸", systemImage: "arrow.counterclockwise") {
                                width = String(BuickEnvisionPlus2026.panelWidth)
                                height = String(BuickEnvisionPlus2026.panelHeight)
                                status = "已恢复 6008 × 934 整屏预设。"
                            }
                            .disabled(size == BuickEnvisionPlus2026.panelSize)
                            Text(size == BuickEnvisionPlus2026.panelSize
                                 ? "当前：整屏预设（非实测 CarPlay 缓存）"
                                 : "当前：自定义壁纸输出尺寸")
                                .font(.caption).foregroundStyle(.secondary)
                            Text("CarPlay 可能只使用屏幕的一部分；请按 iOS 缓存真实像素校准。")
                                .font(.caption).foregroundStyle(.secondary)
                            Button("导入车机参考截图…", systemImage: "photo") { importReference() }
                            if let reference {
                                Text("截图 \(reference.width) × \(reference.height)").font(.caption.monospacedDigit())
                                Button("使用截图像素尺寸") {
                                    width = String(reference.width); height = String(reference.height)
                                }
                                Text("仅当截图恰好是完整 CarPlay 壁纸区域时使用。").font(.caption).foregroundStyle(.secondary)
                                referenceView(reference)
                                Text("点击截图中的纯色背景，为当前日/夜模式取色。").font(.caption).foregroundStyle(.secondary)
                            }
                            HStack {
                                TextField("宽 px", text: $width)
                                Text("×").foregroundStyle(.secondary)
                                TextField("高 px", text: $height)
                            }.textFieldStyle(.roundedBorder)
                            if size == nil {
                                Text("请填入真实的壁纸像素尺寸").font(.caption).foregroundStyle(.secondary)
                            }
                            colorField("日间", value: $dayColor)
                            colorField("夜间", value: $nightColor)
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(4)
                    }
                    GroupBox("壁纸处理") {
                        VStack(alignment: .leading, spacing: 10) {
                            Button("导入壁纸…", systemImage: "photo.on.rectangle") { importSource() }
                            Button("生成透明度测试图", systemImage: "checkerboard.rectangle") { makeProbe() }
                                .disabled(size == nil)
                            Button("生成 100% 全透明背景", systemImage: "square.dashed") { makeTransparent() }
                                .disabled(size == nil)
                            if isTransparentMode {
                                Label("全透明模式 · 所有像素 Alpha = 0", systemImage: "checkmark.circle")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Toggle("用原车颜色填充透明区域", isOn: $flatten)
                                .disabled(isTransparentMode)
                            Text(isTransparentMode ? "全透明模式不受背景色、裁剪及夜间降亮影响。" : (flatten ? "填充后输出为不透明 PNG。" : "保留透明通道；背景色仅用于预览。"))
                                .font(.caption).foregroundStyle(.secondary)
                            HStack {
                                Text("横向裁剪")
                                Slider(value: $centerX, in: 0...1).accessibilityLabel("横向裁剪").disabled(isTransparentMode)
                            }
                            HStack {
                                Text("纵向裁剪")
                                Slider(value: $centerY, in: 0...1).accessibilityLabel("纵向裁剪").disabled(isTransparentMode)
                            }
                            HStack {
                                Text("夜间降亮")
                                Slider(value: $nightDim, in: 0...0.85).accessibilityLabel("夜间降亮").disabled(isTransparentMode)
                                Text("\(Int(nightDim * 100))%").monospacedDigit()
                            }
                            Button("重置裁剪位置") { centerX = 0.5; centerY = 0.5 }
                                .disabled(isTransparentMode)
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(4)
                    }
                    GroupBox("导出") {
                        VStack(alignment: .leading, spacing: 10) {
                            Button("导出当前 PNG…", systemImage: "square.and.arrow.up") { exportCurrent() }
                                .disabled(!ready)
                            Button("同时导出日间 / 夜间 PNG…", systemImage: "square.and.arrow.up.on.square") { exportPair() }
                                .disabled(!pairReady)
                            Button("导出 100% 全透明 PNG…", systemImage: "square.and.arrow.up") { exportTransparent() }
                                .disabled(size == nil)
                            Text("导出后可传至 iPhone，在 CarCanvas 中分别选择 Light / Dark 缓存。")
                                .font(.caption).foregroundStyle(.secondary)
                            Text("本工具不会修改系统缓存，也不会控制车机日夜切换。").font(.caption).foregroundStyle(.secondary)
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(4)
                    }
                }.padding(14)
            }.frame(minWidth: 300, idealWidth: 330, maxWidth: 380)
        }
        .onAppear {
            let initial = BuickEnvisionPlus2026.initialDimensions(width: width, height: height)
            if width != initial.0 { width = initial.0 }
            if height != initial.1 { height = initial.1 }
        }
        .onChange(of: width) { _, _ in refresh() }
        .onChange(of: height) { _, _ in refresh() }
        .onChange(of: appearance) { _, _ in refresh() }
        .onChange(of: centerX) { _, _ in refresh() }
        .onChange(of: centerY) { _, _ in refresh() }
        .onChange(of: nightDim) { _, _ in refresh() }
        .onChange(of: flatten) { _, _ in refresh() }
        .onChange(of: dayColor) { _, _ in refresh() }
        .onChange(of: nightColor) { _, _ in refresh() }
        .alert("CarCanvas", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("好") { error = nil }
        } message: { Text(error ?? "") }
    }

    private var previewArea: some View {
        GeometryReader { geometry in
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(Color(nsColor: .controlBackgroundColor))
                if let preview {
                    let fitted = fit(preview, into: geometry.size, padding: 18)
                    ZStack {
                        if !isTransparentMode, let color = currentColor {
                            Color(cgColor: color.cgColor)
                        } else {
                            Checkerboard()
                        }
                        Image(decorative: preview, scale: 1)
                            .resizable().frame(width: fitted.width, height: fitted.height)
                    }
                    .frame(width: fitted.width, height: fitted.height)
                    .clipped()
                    .overlay { Rectangle().strokeBorder(Color.secondary.opacity(0.35), lineWidth: 1) }
                } else {
                    ContentUnavailableView("导入壁纸开始编辑", systemImage: "photo.on.rectangle",
                                           description: Text("先校准屏幕尺寸，再选择图片。"))
                }
            }
        }
    }

    private func referenceView(_ image: CGImage) -> some View {
        GeometryReader { geometry in
            let fitted = fit(image, into: geometry.size)
            Image(decorative: image, scale: 1)
                .resizable().frame(width: fitted.width, height: fitted.height)
                .contentShape(Rectangle())
                .gesture(SpatialTapGesture().onEnded { value in
                    perform {
                        let point = CGPoint(x: value.location.x / fitted.width, y: value.location.y / fitted.height)
                        let sampled = try WallpaperCore.sample(image, at: point)
                        if appearance == .day { dayColor = sampled.hex } else { nightColor = sampled.hex }
                        status = "已提取\(appearance.rawValue)背景色：\(sampled.hex)"
                    }
                })
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }.frame(height: 136)
    }

    private func fit(_ image: CGImage, into area: CGSize, padding: CGFloat = 0) -> CGSize {
        let scale = min(max(1, area.width - padding * 2) / CGFloat(image.width),
                        max(1, area.height - padding * 2) / CGFloat(image.height))
        return CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
    }

    private func colorField(_ label: String, value: Binding<String>) -> some View {
        HStack {
            Text(label).frame(width: 38, alignment: .leading)
            RoundedRectangle(cornerRadius: 4)
                .fill(RGB(hex: value.wrappedValue).map { Color(cgColor: $0.cgColor) } ?? .clear)
                .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(Color.secondary, lineWidth: 1) }
                .frame(width: 24, height: 20)
            TextField("#RRGGBB", text: value).textFieldStyle(.roundedBorder)
                .accessibilityLabel(label + "背景色")
        }
    }

    private func openImage() -> URL? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        return panel.runModal() == .OK ? panel.url : nil
    }

    private func importReference() {
        guard let url = openImage() else { return }
        perform {
            reference = try WallpaperCore.load(url)
            status = "已导入参考截图；选择日/夜模式后点击背景取色。"
        }
    }

    private func importSource() {
        guard let url = openImage() else { return }
        perform {
            source = try WallpaperCore.load(url)
            isTransparentMode = false
            centerX = 0.5; centerY = 0.5
            status = "已导入 \(url.lastPathComponent)"
            refresh()
        }
    }

    private func makeProbe() {
        guard let size else { return }
        perform {
            source = try WallpaperCore.alphaProbe(size: size)
            isTransparentMode = false
            centerX = 0.5; centerY = 0.5; flatten = false; appearance = .day
            status = "从左至右：0%、25%、50%、100% 不透明度。"
            refresh()
        }
    }

    private func makeTransparent() {
        guard size != nil else { return }
        source = nil
        isTransparentMode = true
        flatten = false
        centerX = 0.5; centerY = 0.5
        status = "已生成 100% 全透明背景；导出使用当前尺寸。"
        refresh()
    }

    private func render(_ mode: Appearance, at size: PixelSize) throws -> CGImage {
        if isTransparentMode { return try WallpaperCore.transparentImage(size: size) }
        guard let source else { throw WallpaperError.unreadableImage }
        if flatten && color(for: mode) == nil { throw WallpaperError.renderFailed }
        return try WallpaperCore.render(source, size: size,
                                        center: CGPoint(x: centerX, y: centerY),
                                        dim: mode == .night ? nightDim : 0,
                                        background: flatten ? color(for: mode) : nil)
    }

    private func refresh() {
        guard ready, let size else { preview = nil; alpha = nil; return }
        do {
            let image = try render(appearance, at: size.preview(maxEdge: 720))
            preview = image
            alpha = try WallpaperCore.alphaReport(image)
        } catch {
            preview = nil; alpha = nil; status = error.localizedDescription
        }
    }

    private func checkedPNG(_ mode: Appearance, size: PixelSize) throws -> Data {
        if isTransparentMode { return try WallpaperCore.transparentPNG(size: size) }
        return try WallpaperCore.checkedPNG(render(mode, at: size), size: size)
    }

    private func exportCurrent() {
        guard ready, let size else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = isTransparentMode ? "Buick-Envision-Plus-Transparent.png" : (appearance == .day ? "Buick-Envision-Plus-Light.png" : "Buick-Envision-Plus-Dark.png")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        perform {
            try checkedPNG(appearance, size: size).write(to: url, options: .atomic)
            status = "已导出 \(size.width) × \(size.height) PNG；通过 Alpha 回读检查。"
        }
    }

    private func exportTransparent() {
        guard let size else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "Buick-Envision-Plus-Transparent.png"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        perform {
            try WallpaperCore.transparentPNG(size: size).write(to: url, options: .atomic)
            status = "已导出 \(size.width) × \(size.height) 全透明 PNG；所有像素 Alpha = 0。"
        }
    }

    private func exportPair() {
        guard pairReady, let size else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false
        panel.prompt = "选择导出目录"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        perform {
            let light = try checkedPNG(.day, size: size)
            let dark = try checkedPNG(.night, size: size)
            let folder = url.appendingPathComponent("Buick-Envision-Plus-" + UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
            do {
                try light.write(to: folder.appendingPathComponent("Light.png"), options: .atomic)
                try dark.write(to: folder.appendingPathComponent("Dark.png"), options: .atomic)
            } catch {
                try? FileManager.default.removeItem(at: folder)
                throw error
            }
            status = "日间 / 夜间 PNG 已导出，均通过 Alpha 回读检查。"
            NSWorkspace.shared.activateFileViewerSelecting([folder])
        }
    }

    private func perform(_ action: () throws -> Void) {
        do { try action() } catch { self.error = error.localizedDescription }
    }
}

private struct Checkerboard: View {
    var body: some View {
        Canvas { context, size in
            let step: CGFloat = 12
            for y in 0..<Int(ceil(size.height / step)) {
                for x in 0..<Int(ceil(size.width / step)) {
                    let rect = CGRect(x: CGFloat(x) * step, y: CGFloat(y) * step, width: step, height: step)
                    context.fill(Path(rect), with: .color((x + y).isMultiple(of: 2) ? .gray.opacity(0.22) : .gray.opacity(0.42)))
                }
            }
        }
    }
}
