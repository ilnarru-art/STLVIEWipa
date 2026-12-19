import SwiftUI
import SceneKit
import simd
import UniformTypeIdentifiers

struct ContentView: View {
    @State private var scene: SCNScene?
    @State private var fileName: String?
    @State private var triangleCount = 0
    @State private var dimensions: SIMD3<Float>?
    @State private var showImporter = false
    @State private var isLoading = false
    @State private var status = ""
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
                if isLoading {
                    ProgressView("Загрузка…")
                        .padding(24)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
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
        .sheet(isPresented: $showImporter) {
            DocumentPicker(
                onPick: { url in
                    showImporter = false
                    load(url: url)
                },
                onCancel: { showImporter = false }
            )
            .ignoresSafeArea()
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

            Button("Показать тестовый куб") {
                show(mesh: Self.demoCube(), name: "Тестовый куб")
            }
            .font(.footnote)

            if !status.isEmpty {
                Text(status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            Text("Сборка \(Self.buildLabel)")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .padding(.top, 8)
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

    // MARK: - Загрузка

    private func load(url: URL) {
        isLoading = true
        status = "Выбран файл: \(url.lastPathComponent)"
        let accessing = url.startAccessingSecurityScopedResource()

        // Чтение и разбор — в фоне, чтобы большие файлы не подвешивали интерфейс.
        DispatchQueue.global(qos: .userInitiated).async {
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            let outcome: Result<(STLMesh, Int), Error> = Result {
                let data = try Self.readCoordinated(url: url)
                return (try STLParser.parse(data: data), data.count)
            }
            DispatchQueue.main.async {
                switch outcome {
                case .success(let (mesh, bytes)):
                    status = "Загружено: \(bytes) байт, \(mesh.triangleCount) треугольников"
                    show(mesh: mesh, name: url.lastPathComponent)
                case .failure(let error):
                    isLoading = false
                    status = "Ошибка: \(error.localizedDescription)"
                    errorMessage = "\(url.lastPathComponent)\n\(error.localizedDescription)"
                }
            }
        }
    }

    private func show(mesh: STLMesh, name: String) {
        let bb = mesh.boundingBox
        scene = SceneBuilder.makeScene(from: mesh, color: UIColor(modelColor))
        fileName = name
        triangleCount = mesh.triangleCount
        dimensions = bb.max - bb.min
        isLoading = false
    }

    /// Чтение через NSFileCoordinator: нужно для файлов из iCloud Drive и сторонних провайдеров.
    private static func readCoordinated(url: URL) throws -> Data {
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

    private static var buildLabel: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(v) (\(b))"
    }

    /// Куб из 12 треугольников — чтобы проверить отображение без файла.
    private static func demoCube() -> STLMesh {
        let p: [SIMD3<Float>] = [
            [0,0,0],[1,0,0],[1,1,0],[0,1,0],
            [0,0,1],[1,0,1],[1,1,1],[0,1,1]
        ]
        let faces: [[Int]] = [
            [0,2,1],[0,3,2], [4,5,6],[4,6,7],
            [0,1,5],[0,5,4], [2,3,7],[2,7,6],
            [1,2,6],[1,6,5], [3,0,4],[3,4,7]
        ]
        var vertices = [SIMD3<Float>]()
        var normals = [SIMD3<Float>]()
        for f in faces {
            let a = p[f[0]], b = p[f[1]], c = p[f[2]]
            let n = simd_normalize(simd_cross(b - a, c - a))
            vertices += [a, b, c]
            normals += [n, n, n]
        }
        return STLMesh(vertices: vertices, normals: normals)
    }
}
