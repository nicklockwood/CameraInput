//
//  CameraInput.swift
//  CameraInput
//
//  Copyright © 2026 Nick Lockwood.
//  Distributed under the MIT license.
//

#if os(macOS) || os(iOS) || os(tvOS) || os(visionOS)

import SwiftUI

/// Sends standard camera gestures to the renderer or scene controller.
@MainActor
public struct CameraInput: ViewModifier {
    /// Receives a screen-space delta in points and whether the user is panning.
    public var drag: (CGSize, Bool) -> Void
    /// Receives a multiplicative zoom factor.
    public var zoom: (CGFloat) -> Void
    /// Receives a rotation about the view axis in radians.
    public var rotate: (CGFloat) -> Void
    /// Receives a tap in view coordinates on macOS, iOS and tvOS.
    public var tap: ((CGPoint) -> Void)?

    public init(
        drag: @escaping (CGSize, Bool) -> Void,
        zoom: @escaping (CGFloat) -> Void = { _ in },
        rotate: @escaping (CGFloat) -> Void = { _ in },
        tap: ((CGPoint) -> Void)? = nil
    ) {
        self.drag = drag
        self.zoom = zoom
        self.rotate = rotate
        self.tap = tap
    }

    public func body(content: Content) -> some View {
        #if os(visionOS)
        content.modifier(SpatialCameraInput(input: self))
        #else
        content.overlay { CameraInputOverlay(input: self) }
        #endif
    }
}

#if os(macOS)

import AppKit

private struct CameraInputOverlay: NSViewRepresentable {
    let input: CameraInput

    func makeNSView(context _: Context) -> CameraInputView {
        CameraInputView(input: input)
    }

    func updateNSView(_ view: CameraInputView, context _: Context) {
        view.input = input
    }
}

/// Interprets AppKit scroll events for views that handle their own pointer gestures.
public struct CameraScroll {
    public enum Action: Equatable {
        case pan(CGSize)
        case zoom(CGFloat)
    }

    private var zooming = false

    public init() {}

    public static func pans(with flags: NSEvent.ModifierFlags) -> Bool {
        flags.contains(.option) || flags.contains(.shift)
    }

    public mutating func action(for event: NSEvent) -> Action? {
        let x = event.scrollingDeltaX, y = event.scrollingDeltaY
        guard x != 0 || y != 0 else { return nil }
        let precise = event.hasPreciseScrollingDeltas
        // Keep the scroll action through momentum, even if the Option key is released.
        if event.momentumPhase.isEmpty {
            let flags = event.modifierFlags
            zooming = flags.contains(.option) || (!precise && !flags.contains(.shift))
        }
        if zooming {
            let delta = abs(y) >= abs(x) ? y : x
            return .zoom(exp(delta * 0.01))
        }
        let pointsPerUnit: CGFloat = precise ? 1 : 10
        return .pan(CGSize(width: x * pointsPerUnit, height: y * pointsPerUnit))
    }
}

public final class CameraInputView: NSView {
    public var input: CameraInput
    private var scroll = CameraScroll()
    private var tapStart: CGPoint?

    public override var isFlipped: Bool { true }
    public override var acceptsFirstResponder: Bool { true }

    public init(input: CameraInput) {
        self.input = input
        super.init(frame: .zero)
    }

    public required init?(coder _: NSCoder) {
        nil
    }

    public override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        tapStart = input.tap == nil ? nil : convert(event.locationInWindow, from: nil)
    }

    public override func mouseDragged(with event: NSEvent) {
        let delta: CGSize
        if let start = tapStart {
            let point = convert(event.locationInWindow, from: nil)
            delta = CGSize(width: point.x - start.x, height: point.y - start.y)
            guard hypot(delta.width, delta.height) >= 3 else { return }
            tapStart = nil
        } else {
            delta = CGSize(width: event.deltaX, height: event.deltaY)
        }
        input.drag(delta, CameraScroll.pans(with: event.modifierFlags))
    }

    public override func mouseUp(with event: NSEvent) {
        if tapStart != nil {
            tapStart = nil
            input.tap?(convert(event.locationInWindow, from: nil))
        }
    }

    public override func rightMouseDragged(with event: NSEvent) {
        input.drag(CGSize(width: event.deltaX, height: event.deltaY), true)
    }

    public override func scrollWheel(with event: NSEvent) {
        switch scroll.action(for: event) {
        case let .pan(delta): input.drag(delta, true)
        case let .zoom(factor): input.zoom(factor)
        case nil: break
        }
    }

    public override func magnify(with event: NSEvent) {
        input.zoom(1 + event.magnification)
    }

    public override func rotate(with event: NSEvent) {
        input.rotate(CGFloat(event.rotation) * .pi / 180)
    }
}

#elseif os(iOS) || os(tvOS)

import UIKit

private struct CameraInputOverlay: UIViewRepresentable {
    let input: CameraInput

    func makeUIView(context _: Context) -> CameraInputView {
        CameraInputView(input: input)
    }

    func updateUIView(_ view: CameraInputView, context _: Context) {
        view.input = input
    }
}

public final class CameraInputView: UIView, UIGestureRecognizerDelegate {
    public var input: CameraInput
    private lazy var selection = UITapGestureRecognizer(target: self, action: #selector(tap(_:)))

    #if os(tvOS)
    private var zoomedIn = false
    public override var canBecomeFocused: Bool { true }
    #endif

    public init(input: CameraInput) {
        self.input = input
        super.init(frame: .zero)
        let pan = UIPanGestureRecognizer(target: self, action: #selector(pan(_:)))
        #if os(tvOS)
        let doubleClick = UITapGestureRecognizer(target: self, action: #selector(toggleZoom))
        doubleClick.allowedPressTypes = [NSNumber(value: UIPress.PressType.select.rawValue)]
        doubleClick.numberOfTapsRequired = 2
        selection.require(toFail: doubleClick)
        addGestureRecognizer(doubleClick)
        let gestures: [UIGestureRecognizer] = [pan, selection]
        #else
        pan.maximumNumberOfTouches = 2
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinch(_:)))
        let rotate = UIRotationGestureRecognizer(target: self, action: #selector(rotate(_:)))
        let gestures: [UIGestureRecognizer] = [pan, pinch, rotate, selection]
        #endif
        for gesture in gestures {
            gesture.delegate = self
            addGestureRecognizer(gesture)
        }
        #if os(iOS)
        for mask: UIScrollTypeMask in [.continuous, .discrete] {
            let scroll = UIPanGestureRecognizer(target: self, action: #selector(scroll(_:)))
            scroll.allowedScrollTypesMask = mask
            scroll.allowedTouchTypes = []
            scroll.delegate = self
            addGestureRecognizer(scroll)
        }
        #endif
    }

    public required init?(coder _: NSCoder) {
        nil
    }

    public override func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        gesture !== selection || input.tap != nil
    }

    public func gestureRecognizer(
        _ gesture: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        !(gesture is UITapGestureRecognizer) && !(other is UITapGestureRecognizer)
    }

    @objc private func pan(_ gesture: UIPanGestureRecognizer) {
        let delta = gesture.translation(in: self)
        let panning = gesture.numberOfTouches == 2
        #if os(tvOS)
        input.drag(CGSize(width: delta.x, height: delta.y), panning)
        #else
        let option = gesture.modifierFlags.contains(.alternate)
        if panning, gesture.modifierFlags.contains(.shift), !option {
            input.zoom(exp(-delta.y * 0.01))
        } else {
            input.drag(CGSize(width: delta.x, height: delta.y), option || panning)
        }
        #endif
        gesture.setTranslation(.zero, in: self)
    }

    #if os(tvOS)

    @objc private func toggleZoom() {
        input.zoom(zoomedIn ? 0.5 : 2)
        zoomedIn.toggle()
    }

    #else

    @objc private func scroll(_ gesture: UIPanGestureRecognizer) {
        let delta = gesture.translation(in: self)
        let flags = gesture.modifierFlags
        if flags.contains(.alternate) || (gesture.allowedScrollTypesMask == .discrete && !flags.contains(.shift)) {
            let distance = abs(delta.y) >= abs(delta.x) ? delta.y : delta.x
            input.zoom(exp(distance * 0.01))
        } else {
            input.drag(CGSize(width: delta.x, height: delta.y), true)
        }
        gesture.setTranslation(.zero, in: self)
    }

    @objc private func pinch(_ gesture: UIPinchGestureRecognizer) {
        input.zoom(gesture.scale)
        gesture.scale = 1
    }

    @objc private func rotate(_ gesture: UIRotationGestureRecognizer) {
        input.rotate(gesture.rotation)
        gesture.rotation = 0
    }

    #endif

    @objc private func tap(_ gesture: UITapGestureRecognizer) {
        input.tap?(gesture.location(in: self))
    }
}

#elseif os(visionOS)

import RealityKit

private struct SpatialCameraInput: ViewModifier {
    let input: CameraInput
    @GestureState private var translation: CGSize?
    @GestureState private var magnification: CGFloat?
    @GestureState private var rotation: Double?

    func body(content: Content) -> some View {
        content
            .simultaneousGesture(DragGesture().targetedToAnyEntity().updating($translation) { value, state, _ in
                state = value.gestureValue.translation
            })
            .simultaneousGesture(MagnifyGesture().targetedToAnyEntity().updating($magnification) { value, state, _ in
                state = value.gestureValue.magnification
            })
            .simultaneousGesture(RotateGesture3D(constrainedToAxis: .z).targetedToAnyEntity().updating($rotation) {
                value, state, _ in
                let rotation = value.gestureValue.rotation
                state = rotation.angle.radians * (rotation.axis.z < 0 ? -1 : 1)
            })
            .onChange(of: translation) { previous, current in
                guard let current else { return }
                let previous = previous ?? .zero
                input.drag(CGSize(width: current.width - previous.width, height: current.height - previous.height), false)
            }
            .onChange(of: magnification) { previous, current in
                if let current { input.zoom(current / (previous ?? 1)) }
            }
            .onChange(of: rotation) { previous, current in
                if let current {
                    let delta = current - (previous ?? 0)
                    input.rotate(CGFloat(atan2(sin(delta), cos(delta))))
                }
            }
    }
}

#endif
#endif
