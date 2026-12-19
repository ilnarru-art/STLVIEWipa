import SwiftUI
import SceneKit

struct SceneViewer: UIViewRepresentable {
    let scene: SCNScene
    var showWireframe: Bool
    var showGrid: Bool

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = scene
        view.allowsCameraControl = true       // вращение, зум и перемещение жестами
        view.autoenablesDefaultLighting = false
        view.antialiasingMode = .multisampling4X
        view.backgroundColor = UIColor.systemBackground
        view.defaultCameraController.interactionMode = .orbitTurntable
        view.defaultCameraController.inertiaEnabled = true
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        view.scene = scene
        view.debugOptions = showWireframe ? [.renderAsWireframe] : []
        scene.rootNode.childNode(withName: "grid", recursively: false)?.isHidden = !showGrid
    }
}

enum SceneBuilder {
    static func makeScene(from mesh: STLMesh, color: UIColor) -> SCNScene {
        let scene = SCNScene()
        scene.background.contents = UIColor.clear

        let (geometry, _) = mesh.makeGeometry()
        let material = SCNMaterial()
        material.diffuse.contents = color
        material.specular.contents = UIColor(white: 0.6, alpha: 1)
        material.shininess = 0.4
        material.lightingModel = .blinn
        material.isDoubleSided = true
        geometry.materials = [material]

        let modelNode = SCNNode(geometry: geometry)
        modelNode.name = "model"
        scene.rootNode.addChildNode(modelNode)

        // Сетка-пол
        let floor = SCNFloor()
        floor.reflectivity = 0
        let floorMat = SCNMaterial()
        floorMat.diffuse.contents = UIColor.secondarySystemBackground
        floorMat.lightingModel = .constant
        floor.materials = [floorMat]
        let gridNode = SCNNode(geometry: floor)
        gridNode.name = "grid"
        gridNode.position = SCNVector3(0, -1.05, 0)
        scene.rootNode.addChildNode(gridNode)

        // Камера
        let camera = SCNCamera()
        camera.zNear = 0.01
        camera.zFar = 100
        camera.fieldOfView = 45
        let cameraNode = SCNNode()
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(0, 1.2, 4.2)
        cameraNode.look(at: SCNVector3Zero)
        scene.rootNode.addChildNode(cameraNode)

        // Освещение
        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 450
        scene.rootNode.addChildNode(ambient)

        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .directional
        key.light?.intensity = 900
        key.eulerAngles = SCNVector3(-0.7, 0.6, 0)
        scene.rootNode.addChildNode(key)

        let fill = SCNNode()
        fill.light = SCNLight()
        fill.light?.type = .directional
        fill.light?.intensity = 400
        fill.eulerAngles = SCNVector3(-0.3, -2.4, 0)
        scene.rootNode.addChildNode(fill)

        return scene
    }
}
