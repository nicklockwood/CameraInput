//
//  CameraInputExampleApp.swift
//  CameraInputExample
//
//  Copyright © 2026 Nick Lockwood.
//

import CameraInput
import RealityKit
import SwiftUI

@main
struct CameraInputExampleApp: App {
    var body: some SwiftUI.Scene {
        WindowGroup {
            CameraDemo()
        }
        #if os(visionOS)
        .windowStyle(.volumetric)
        .defaultSize(width: 0.65, height: 0.65, depth: 0.65, in: .meters)
        #endif
    }
}

private struct CameraDemo: View {
    @State private var model = Entity()
    @State private var rotation = simd_quatf(angle: 0.35, axis: [1, 0, 0])
    @State private var position = SIMD3<Float>.zero
    @State private var zoom: Float = 1

    var body: some View {
        RealityView { content in
            let cube = ModelEntity(
                mesh: .generateBox(size: 0.3, cornerRadius: 0.02),
                materials: [SimpleMaterial(color: .systemTeal, roughness: 0.55, isMetallic: false)]
            )
            let marker = ModelEntity(
                mesh: .generateSphere(radius: 0.07),
                materials: [SimpleMaterial(color: .systemOrange, roughness: 0.4, isMetallic: false)]
            )
            marker.position = [0.12, 0.12, 0.12]
            model.addChild(cube)
            model.addChild(marker)
            #if os(visionOS)
            model.components.set(InputTargetComponent())
            model.components.set(CollisionComponent(shapes: [.generateBox(size: [0.3, 0.3, 0.3])]))
            #else
            content.camera = .virtual
            let camera = PerspectiveCamera()
            camera.position.z = 0.8
            content.add(camera)
            #endif
            if #available(visionOS 2.0, *) {
                let keyLight = DirectionalLight()
                keyLight.light.intensity = 1500
                keyLight.look(at: .zero, from: [2, 3, 4], relativeTo: nil)
                content.add(keyLight)

                let fillLight = DirectionalLight()
                fillLight.light.intensity = 650
                fillLight.look(at: .zero, from: [-3, 1, -2], relativeTo: nil)
                content.add(fillLight)
            }
            content.add(model)
        } update: { _ in
            model.orientation = rotation
            model.position = position
            model.scale = SIMD3(repeating: zoom)
        }
        .modifier(CameraInput(
            drag: { delta, panning in
                if panning {
                    position += SIMD3(Float(delta.width), -Float(delta.height), 0) * 0.001
                } else {
                    let pitch = simd_quatf(angle: Float(delta.height) * 0.007, axis: [1, 0, 0])
                    let yaw = simd_quatf(angle: Float(delta.width) * 0.007, axis: [0, 1, 0])
                    rotation = simd_normalize(yaw * pitch * rotation)
                }
            },
            zoom: { factor in
                #if os(visionOS)
                let maximum: Float = 1.2
                #else
                let maximum: Float = 2
                #endif
                zoom = min(maximum, max(0.4, zoom * Float(factor)))
            },
            rotate: { radians in
                rotation = simd_normalize(simd_quatf(angle: Float(radians), axis: [0, 0, 1]) * rotation)
            }
        ))
        .accessibilityLabel("3D model")
    }
}
