import RealityKit
import UIKit
import simd

@MainActor enum RunnerGeometry {
    static func material(_ color: UIColor, metal: Float = 0.1, roughness: Float = 0.46) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: color)
        material.metallic = .init(floatLiteral: metal)
        material.roughness = .init(floatLiteral: roughness)
        return material
    }

    @discardableResult
    static func ellipsoid(_ parent: Entity, at position: SIMD3<Float>, size: SIMD3<Float>, material: any Material) -> ModelEntity {
        let node = ModelEntity(mesh: .generateSphere(radius: 1), materials: [material])
        node.scale = size
        node.position = position
        parent.addChild(node)
        return node
    }

    @discardableResult
    static func box(_ parent: Entity, at position: SIMD3<Float>, size: SIMD3<Float>, material: any Material,
                    radius: Float = 0.015) -> ModelEntity {
        let node = ModelEntity(mesh: .generateBox(size: size, cornerRadius: radius), materials: [material])
        node.position = position
        parent.addChild(node)
        return node
    }

    @discardableResult
    static func surface(_ parent: Entity, at position: SIMD3<Float>, rings: [SIMD3<Float>], material: any Material) -> ModelEntity {
        // Each ring describes height, horizontal radius and depth radius. Closed ends are explicit rings.
        let segments = 40
        var vertices: [SIMD3<Float>] = []
        var indices: [UInt32] = []
        for ring in rings {
            for i in 0...segments {
                let angle = Float(i) / Float(segments) * .pi * 2
                vertices.append([cos(angle) * ring.y, ring.x, sin(angle) * ring.z])
            }
        }
        for row in 0..<(rings.count - 1) {
            for col in 0..<segments {
                let a = UInt32(row * (segments + 1) + col)
                let b = a + UInt32(segments + 1)
                indices.append(contentsOf: [a, b, a + 1, a + 1, b, b + 1])
            }
        }
        var mesh = MeshDescriptor(name: "Tailored surface")
        mesh.positions = .init(vertices)
        mesh.primitives = .triangles(indices)
        let resource: MeshResource
        do { resource = try MeshResource.generate(from: [mesh]) }
        catch { resource = .generateSphere(radius: 0.12) }
        let node = ModelEntity(mesh: resource, materials: [material])
        node.position = position
        parent.addChild(node)
        return node
    }

    @discardableResult
    static func band(_ parent: Entity, at position: SIMD3<Float>, radius: Float, thickness: Float,
                     material: any Material, depth: Float = 1) -> ModelEntity {
        let around = 48
        let tube = 10
        var vertices: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        var indices: [UInt32] = []
        for i in 0...around {
            let a = Float(i) / Float(around) * 2 * .pi
            for j in 0...tube {
                let b = Float(j) / Float(tube) * 2 * .pi
                let r = radius + thickness * cos(b)
                vertices.append([r * cos(a), thickness * sin(b), r * sin(a) * depth])
                normals.append(simd_normalize(SIMD3(cos(b) * cos(a), sin(b), cos(b) * sin(a) / depth)))
            }
        }
        for i in 0..<around {
            for j in 0..<tube {
                let a = UInt32(i * (tube + 1) + j)
                let b = a + UInt32(tube + 1)
                indices.append(contentsOf: [a, a + 1, b, a + 1, b + 1, b])
            }
        }
        var mesh = MeshDescriptor(name: "Precision band")
        mesh.positions = .init(vertices)
        mesh.normals = .init(normals)
        mesh.primitives = .triangles(indices)
        let resource = (try? MeshResource.generate(from: [mesh])) ?? .generateSphere(radius: radius)
        let node = ModelEntity(mesh: resource, materials: [material])
        node.position = position
        parent.addChild(node)
        return node
    }

    static func joint(_ parent: Entity, at position: SIMD3<Float>) -> Entity {
        let node = Entity()
        node.position = position
        parent.addChild(node)
        return node
    }
}
