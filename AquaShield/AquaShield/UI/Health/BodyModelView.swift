//
//  BodyModelView.swift
//  AquaShield
//
//  A stylized, neutral mannequin built from simple shapes in code (no scanned or realistic body). Drag to turn it,
//  tap a part to log a symptom there. Parts already logged are tinted. VoiceOver users get the same regions as a
//  list of buttons below (see `BodyRegionList`); the 3D view itself is hidden from VoiceOver.
//

import RealityKit
import SwiftUI
import UIKit

struct BodyModelView: View {
    /// Regions with at least one logged symptom (tinted).
    let logged: Set<BodyRegion>
    let onTap: (BodyRegion, BodySide) -> Void

    @State private var root = Entity()
    @State private var yaw: Float = 0
    @State private var dragStartYaw: Float?

    private var side: BodySide { cos(yaw) >= 0 ? .front : .back }

    var body: some View {
        VStack(spacing: DS.Space.s) {
            RealityView { content in
                content.camera = .virtual
                Self.build(into: root)
                content.add(root)
                let camera = Entity()
                camera.components.set(PerspectiveCameraComponent(fieldOfViewInDegrees: 40))
                camera.look(at: [0, 0.18, 0], from: [0, 0.22, 2.6], relativeTo: nil)
                content.add(camera)
                let light = DirectionalLight()
                light.light.intensity = 2_500
                light.look(at: .zero, from: [0.6, 1.2, 2], relativeTo: nil)
                content.add(light)
            } update: { _ in
                root.transform.rotation = simd_quatf(angle: yaw, axis: [0, 1, 0])
                for region in BodyRegion.allCases {
                    for part in root.children where part.name.hasPrefix(region.rawValue + ".") {
                        guard let model = part as? ModelEntity else { continue }
                        let color: UIColor = logged.contains(region) ? UIColor(Color.statusWatch) : UIColor(DS.Colors.accent).withAlphaComponent(0.85)
                        model.model?.materials = [SimpleMaterial(color: color, roughness: 0.6, isMetallic: false)]
                    }
                }
            }
            .gesture(
                SpatialTapGesture().targetedToAnyEntity().onEnded { value in
                    guard let region = BodyRegion(rawValue: String(value.entity.name.split(separator: ".").first ?? "")) else { return }
                    onTap(region, side)
                }
            )
            .simultaneousGesture(
                DragGesture(minimumDistance: 8).onChanged { value in
                    let start = dragStartYaw ?? yaw
                    dragStartYaw = start
                    yaw = start + Float(value.translation.width) * 0.012
                }
                .onEnded { _ in dragStartYaw = nil }
            )
            .frame(height: 360)
            .background(DS.Colors.surface, in: RoundedRectangle(cornerRadius: DS.Corner.large))
            .accessibilityHidden(true)

            HStack {
                Button { withAnimation { yaw = 0 } } label: { Label("Front", systemImage: "person.fill") }
                    .buttonStyle(DS.SecondaryButtonStyle())
                    .disabled(side == .front)
                Button { withAnimation { yaw = .pi } } label: { Label("Back", systemImage: "person.fill.turn.left") }
                    .buttonStyle(DS.SecondaryButtonStyle())
                    .disabled(side == .back)
            }
            .accessibilityHidden(true)
            Text(side == .front ? String(localized: "Showing the front. Drag to turn, tap a part to log it.")
                                : String(localized: "Showing the back. Drag to turn, tap a part to log it."))
                .font(DS.Typography.footnote)
                .foregroundStyle(DS.Colors.textSecondary)
                .accessibilityHidden(true)
        }
    }

    // MARK: Mannequin

    /// Adds named, tappable parts ("region.n") to `root`. Arms are spread slightly so every part is easy to hit.
    @MainActor
    static func build(into root: Entity) {
        guard root.children.isEmpty else { return }
        func add(_ region: BodyRegion, _ i: Int, _ mesh: MeshResource, at p: SIMD3<Float>,
                 rotation: simd_quatf = simd_quatf(angle: 0, axis: [0, 0, 1]), scale: SIMD3<Float> = .one) {
            let part = ModelEntity(mesh: mesh, materials: [SimpleMaterial(color: .systemTeal, isMetallic: false)])
            part.name = "\(region.rawValue).\(i)"
            part.position = p
            part.orientation = rotation
            part.scale = scale
            part.generateCollisionShapes(recursive: false)
            part.components.set(InputTargetComponent())
            root.addChild(part)
        }
        // Head (face) with a cap on top (scalp).
        add(.face, 0, .generateSphere(radius: 0.11), at: [0, 0.80, 0])
        add(.scalp, 0, .generateSphere(radius: 0.105), at: [0, 0.87, -0.01], scale: [1, 0.6, 1])
        // Torso.
        add(.torso, 0, .generateBox(width: 0.36, height: 0.52, depth: 0.2, cornerRadius: 0.07), at: [0, 0.42, 0])
        // Arms, angled down about 30°.
        let arm = MeshResource.generateCylinder(height: 0.48, radius: 0.045)
        let tilt: Float = .pi / 3
        add(.arms, 0, arm, at: [-0.39, 0.52, 0], rotation: simd_quatf(angle: tilt, axis: [0, 0, 1]))
        add(.arms, 1, arm, at: [0.39, 0.52, 0], rotation: simd_quatf(angle: -tilt, axis: [0, 0, 1]))
        // Hands at the ends of the arms.
        let reach = 0.24 * sin(tilt) + 0.39, drop = 0.24 * cos(tilt)
        add(.hands, 0, .generateSphere(radius: 0.055), at: [-reach - 0.03, 0.52 - drop - 0.03, 0])
        add(.hands, 1, .generateSphere(radius: 0.055), at: [reach + 0.03, 0.52 - drop - 0.03, 0])
        // Legs and feet.
        let leg = MeshResource.generateCylinder(height: 0.62, radius: 0.065)
        add(.legs, 0, leg, at: [-0.1, -0.16, 0])
        add(.legs, 1, leg, at: [0.1, -0.16, 0])
        let foot = MeshResource.generateBox(width: 0.1, height: 0.06, depth: 0.2, cornerRadius: 0.025)
        add(.feet, 0, foot, at: [-0.1, -0.5, 0.04])
        add(.feet, 1, foot, at: [0.1, -0.5, 0.04])
    }
}

/// The same regions as plain buttons: for VoiceOver, Switch Control, and anyone who prefers a list.
struct BodyRegionList: View {
    let logged: Set<BodyRegion>
    let onTap: (BodyRegion) -> Void

    var body: some View {
        TileGrid(columns: 2, spacing: DS.Space.s) {
            ForEach(BodyRegion.allCases) { region in
                Button { onTap(region) } label: {
                    HStack {
                        Text(region.title).font(DS.Typography.subheadline)
                        Spacer()
                        if logged.contains(region) {
                            Image(systemName: "circle.fill").foregroundStyle(Color.statusWatch).accessibilityHidden(true)
                        }
                    }
                    .frame(minHeight: DS.Size.tapTarget)
                    .padding(.horizontal, DS.Space.m)
                    .background(DS.Colors.surfaceRaised, in: RoundedRectangle(cornerRadius: DS.Corner.medium))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(region.title)
                .accessibilityValue(logged.contains(region) ? String(localized: "Has a logged symptom") : "")
                .accessibilityHint(String(localized: "Log a symptom here"))
                .accessibilityIdentifier("health.region.\(region.rawValue)")
            }
        }
    }
}
