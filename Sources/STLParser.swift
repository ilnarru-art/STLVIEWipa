import Foundation
import SceneKit
import simd

enum STLError: LocalizedError {
    case invalidFile
    case empty

    var errorDescription: String? {
        switch self {
        case .invalidFile: return "Не удалось прочитать STL-файл."
        case .empty: return "В файле нет треугольников."
        }
    }
}

struct STLMesh {
    var vertices: [SIMD3<Float>]   // 3 вершины на треугольник
    var normals: [SIMD3<Float>]    // нормаль на вершину
    var triangleCount: Int { vertices.count / 3 }

    var boundingBox: (min: SIMD3<Float>, max: SIMD3<Float>) {
        var mn = SIMD3<Float>(repeating: .greatestFiniteMagnitude)
        var mx = SIMD3<Float>(repeating: -.greatestFiniteMagnitude)
        for v in vertices {
            mn = pointwiseMin(mn, v)
            mx = pointwiseMax(mx, v)
        }
        return (mn, mx)
    }
}

enum STLParser {
    static func parse(data: Data) throws -> STLMesh {
        if isBinary(data) {
            return try parseBinary(data)
        } else {
            return try parseASCII(data)
        }
    }

    // Бинарный STL: 80 байт заголовок + 4 байта число треугольников + 50 байт на треугольник.
    private static func isBinary(_ data: Data) -> Bool {
        guard data.count >= 84 else { return false }
        let count = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 80, as: UInt32.self) }
        let triangles = Int(UInt32(littleEndian: count))
        let expected = 84 + triangles * 50
        // Размер совпадает (или в конце есть лишние байты) — это бинарный файл,
        // даже если заголовок начинается со "solid" (так делают многие слайсеры и CAD).
        if triangles > 0 && expected <= data.count { return true }
        // Иначе, если в начале нет "solid", считаем бинарным (parseBinary сообщит об ошибке).
        if let head = String(data: data.prefix(5), encoding: .ascii), head.lowercased() == "solid" {
            return false
        }
        return true
    }

    private static func parseBinary(_ data: Data) throws -> STLMesh {
        guard data.count >= 84 else { throw STLError.invalidFile }
        let rawCount = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 80, as: UInt32.self) }
        let count = Int(UInt32(littleEndian: rawCount))
        guard count > 0 else { throw STLError.empty }
        guard data.count >= 84 + count * 50 else { throw STLError.invalidFile }

        var vertices = [SIMD3<Float>]()
        var normals = [SIMD3<Float>]()
        vertices.reserveCapacity(count * 3)
        normals.reserveCapacity(count * 3)

        data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            func f(_ offset: Int) -> Float {
                Float(bitPattern: UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: offset, as: UInt32.self)))
            }
            for i in 0..<count {
                let base = 84 + i * 50
                let v0 = SIMD3<Float>(f(base + 12), f(base + 16), f(base + 20))
                let v1 = SIMD3<Float>(f(base + 24), f(base + 28), f(base + 32))
                let v2 = SIMD3<Float>(f(base + 36), f(base + 40), f(base + 44))
                let n = faceNormal(v0, v1, v2)
                vertices.append(contentsOf: [v0, v1, v2])
                normals.append(contentsOf: [n, n, n])
            }
        }
        return STLMesh(vertices: vertices, normals: normals)
    }

    private static func parseASCII(_ data: Data) throws -> STLMesh {
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .ascii) else {
            throw STLError.invalidFile
        }
        var vertices = [SIMD3<Float>]()
        for line in text.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("vertex") else { continue }
            let parts = trimmed.split(whereSeparator: { $0 == " " || $0 == "\t" })
            guard parts.count >= 4,
                  let x = Float(parts[1]), let y = Float(parts[2]), let z = Float(parts[3]) else { continue }
            vertices.append(SIMD3<Float>(x, y, z))
        }
        guard vertices.count >= 3 else { throw STLError.empty }
        vertices = Array(vertices.prefix(vertices.count - vertices.count % 3))

        var normals = [SIMD3<Float>]()
        normals.reserveCapacity(vertices.count)
        for i in stride(from: 0, to: vertices.count, by: 3) {
            let n = faceNormal(vertices[i], vertices[i + 1], vertices[i + 2])
            normals.append(contentsOf: [n, n, n])
        }
        return STLMesh(vertices: vertices, normals: normals)
    }

    private static func faceNormal(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>) -> SIMD3<Float> {
        let n = simd_cross(b - a, c - a)
        let len = simd_length(n)
        return len > 0 ? n / len : SIMD3<Float>(0, 0, 1)
    }
}

extension STLMesh {
    /// Строит SCNGeometry. Модель центрируется в начале координат и масштабируется до размера ~2 единиц.
    func makeGeometry() -> (geometry: SCNGeometry, radius: Float) {
        let bb = boundingBox
        let center = (bb.min + bb.max) / 2
        let size = bb.max - bb.min
        let maxDim = max(size.x, max(size.y, size.z))
        let scale: Float = maxDim > 0 ? 2.0 / maxDim : 1.0

        let centered = vertices.map { ($0 - center) * scale }

        let vertexSource = SCNGeometrySource(
            data: centered.withUnsafeBufferPointer { Data(buffer: $0) },
            semantic: .vertex,
            vectorCount: centered.count,
            usesFloatComponents: true,
            componentsPerVector: 3,
            bytesPerComponent: MemoryLayout<Float>.size,
            dataOffset: 0,
            dataStride: MemoryLayout<SIMD3<Float>>.stride
        )
        let normalSource = SCNGeometrySource(
            data: normals.withUnsafeBufferPointer { Data(buffer: $0) },
            semantic: .normal,
            vectorCount: normals.count,
            usesFloatComponents: true,
            componentsPerVector: 3,
            bytesPerComponent: MemoryLayout<Float>.size,
            dataOffset: 0,
            dataStride: MemoryLayout<SIMD3<Float>>.stride
        )
        let indices = (0..<UInt32(centered.count)).map { $0 }
        let element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
        let geometry = SCNGeometry(sources: [vertexSource, normalSource], elements: [element])
        return (geometry, 1.8)
    }
}
