import SwiftUI
import SceneKit
import UniformTypeIdentifiers

extension UTType {
    static let stl = UTType(filenameExtension: "stl") ?? .data
}

struct ContentView: View {
    @State private var scene: SCNScene?
    @State private var fileName: String?
    @State private var triangleCount = 0
    @State private var dimensions: SIMD3<Float>?
    @State private var showImporter = false
    @State private var errorMessage: String?
    @State private var showWireframe = false
    @State private var showGrid = true
    @State private var modelColor: Color = Color(red: 0.35, green: 0.62, blue: 0.95)

    var body: some View {
        NavigationStack {
            ZStack {
                if let scene {
                    SceneViewer(scene: scene, showWireframe: showWireframe, showGrid: showGrid)
                        .ignoresSafeArea(edges: .bottom)
                } else {
                    emptyState
                }
            }
            .navigationTitle(fileName ?? "STL Viewer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showImporter = true
                    } label: {
                        Label("Открыть", systemImage: "folder")
                    }
                }
                if scene != nil {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Toggle(isOn: $showWireframe) {
                            Image(systemName: "square.grid.3x3")
                        }
                        .toggleStyle(.button)

                        Toggle(isOn: $showGrid) {
                            Image(systemName: "squareshape.split.2x2.dotted")
                        }
                        .toggleStyle(.button)

                        ColorPicker("Цвет", selection: $modelColor, supportsOpacity: false)
                            .labelsHidden()
                            .onChange(of: modelColor) { _, newColor in
                                applyColor(newColor)
                            }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if scene != nil { infoBar }
            }
            .fileImporter(
                isPresented: $showImporter,
                allowedContentTypes: [.item],
                allowsMultipleSelection: false
            ) { result in
                handleImport(result)
            }
            .alert("Ошибка", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
            .onOpenURL { url in
                load(url: url)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "cube.transparent")
                .font(.system(size: 72))
                .foregroundStyle(.secondary)
            Text("Откройте STL-файл")
                .font(.title2.weight(.semibold))
            Text("Поддерживаются бинарный и ASCII форматы")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button {
                showImporter = true
            } label: {
                Label("Выбрать файл", systemImage: "folder")
                    .padding(.horizontal, 8)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding()
    }

    private var infoBar: some View {
        HStack {
            Label("\(triangleCount.formatted()) треуг.", systemImage: "triangle")
            Spacer()
            if let d = dimensions {
                Text(String(format: "%.1f × %.1f × %.1f", d.x, d.y, d.z))
                    .monospacedDigit()
            }
        }
        .font(.footnote)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            if let url = urls.first { load(url: url) }
        case .failure(let error):
            errorMessage = error.localizedDescription
        }
    }

    private func load(url: URL) {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }

        do {
            let data = try readCoordinated(url: url)
            let mesh = try STLParser.parse(data: data)
            let bb = mesh.boundingBox
            let newScene = SceneBuilder.makeScene(from: mesh, color: UIColor(modelColor))
            scene = newScene
            fileName = url.lastPathComponent
            triangleCount = mesh.triangleCount
            dimensions = bb.max - bb.min
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Чтение через NSFileCoordinator: нужно для файлов из iCloud Drive и сторонних провайдеров.
    private func readCoordinated(url: URL) throws -> Data {
        var coordinationError: NSError?
        var result: Result<Data, Error>?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { readURL in
            result = Result { try Data(contentsOf: readURL) }
        }
        if let coordinationError { throw coordinationError }
        guard let result else { throw STLError.invalidFile }
        return try result.get()
    }

    private func applyColor(_ color: Color) {
        guard let node = scene?.rootNode.childNode(withName: "model", recursively: false) else { return }
        node.geometry?.firstMaterial?.diffuse.contents = UIColor(color)
    }
}
