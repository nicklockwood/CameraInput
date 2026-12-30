//
//  CameraInputTests.swift
//  CameraInputTests
//
//  Copyright © 2026 Nick Lockwood.
//

#if os(macOS)

import AppKit
import CameraInput
import SwiftUI
import XCTest

final class CameraInputTests: XCTestCase {
    func testTrackpadAndMouseWheelUseDifferentDefaults() throws {
        var input = CameraScroll()
        XCTAssertEqual(
            input.action(for: try scrollEvent(x: 15, y: 10)),
            .pan(CGSize(width: 15, height: 10))
        )
        XCTAssertEqual(input.action(for: try scrollEvent(y: 1, unit: .line)), .zoom(exp(0.01)))
    }

    func testOptionScrollKeepsZoomingThroughMomentum() throws {
        var input = CameraScroll()
        let optionScroll = try scrollEvent(y: 18, flags: .maskAlternate)
        XCTAssertEqual(input.action(for: optionScroll), .zoom(exp(0.18)))
        XCTAssertNil(input.action(for: try scrollEvent()))
        let momentum = try scrollEvent(y: 4, momentum: true)
        XCTAssertEqual(input.action(for: momentum), .zoom(exp(0.04)))
        XCTAssertEqual(input.action(for: try scrollEvent(y: 4)), .pan(CGSize(width: 0, height: 4)))
    }

    @MainActor
    func testViewRoutesScrollToPanAndZoom() async throws {
        var drags = [Drag]()
        var zooms = [CGFloat]()
        let view = CameraInputView(input: CameraInput(
            drag: { drags.append(Drag(delta: $0, panning: $1)) },
            zoom: { zooms.append($0) }
        ))

        view.scrollWheel(with: try scrollEvent(x: 12, y: -8))
        let shiftWheel = try scrollEvent(y: 2, unit: .line, flags: .maskShift)
        view.scrollWheel(with: shiftWheel)
        view.scrollWheel(with: try scrollEvent(x: -20, y: 5, flags: .maskAlternate))
        view.scrollWheel(with: try scrollEvent())

        // AppKit can turn Shift-wheel into horizontal scrolling before delivering the event.
        let shiftDelta = CGSize(width: shiftWheel.scrollingDeltaX * 10, height: shiftWheel.scrollingDeltaY * 10)
        XCTAssertEqual(drags, [
            Drag(delta: CGSize(width: 12, height: -8), panning: true),
            Drag(delta: shiftDelta, panning: true),
        ])
        XCTAssertEqual(zooms, [exp(-0.20)])
    }

    @MainActor
    func testDragWithoutSelectionUsesMouseDeltasAndModifiers() async throws {
        var drags = [Drag]()
        let view = CameraInputView(input: CameraInput(drag: { drags.append(Drag(delta: $0, panning: $1)) }))

        view.mouseDown(with: try mouseEvent(.leftMouseDown, at: .zero))
        view.mouseDragged(with: try dragEvent(dx: 1, dy: -1))
        view.mouseDragged(with: try dragEvent(dx: 2, dy: 3, flags: .maskAlternate))
        view.mouseDragged(with: try dragEvent(dx: -4, dy: 5, flags: .maskShift))
        view.mouseUp(with: try mouseEvent(.leftMouseUp, at: .zero))
        view.rightMouseDragged(with: try dragEvent(.rightMouseDragged, dx: 7, dy: -8))

        XCTAssertEqual(drags, [
            Drag(delta: CGSize(width: 1, height: -1), panning: false),
            Drag(delta: CGSize(width: 2, height: 3), panning: true),
            Drag(delta: CGSize(width: -4, height: 5), panning: true),
            Drag(delta: CGSize(width: 7, height: -8), panning: true),
        ])
    }

    @MainActor
    func testSmallMouseMovementRemainsAClickInViewCoordinates() async throws {
        var taps = [CGPoint]()
        let view = CameraInputView(input: CameraInput(
            drag: { _, _ in XCTFail("A click should not move the camera") },
            tap: { taps.append($0) }
        ))
        view.frame.size = CGSize(width: 100, height: 100)

        view.mouseDown(with: try mouseEvent(.leftMouseDown, at: CGPoint(x: 20, y: 70)))
        view.mouseDragged(with: try mouseEvent(.leftMouseDragged, at: CGPoint(x: 21, y: 69)))
        let mouseUp = try mouseEvent(.leftMouseUp, at: CGPoint(x: 21, y: 69))
        view.mouseUp(with: mouseUp)
        view.mouseUp(with: mouseUp)

        XCTAssertEqual(taps, [CGPoint(x: 21, y: 31)])
    }

    @MainActor
    func testDoubleClickTakesPrecedenceOverSingleClick() throws {
        var doubleTaps = [CGPoint]()
        let view = CameraInputView(input: CameraInput(
            drag: { _, _ in XCTFail("A click should not move the camera") },
            doubleTap: { doubleTaps.append($0) },
            tap: { _ in XCTFail("A double-click should not also select the model") }
        ))
        view.frame.size = CGSize(width: 100, height: 100)
        let point = CGPoint(x: 20, y: 70)

        for count in 1 ... 4 {
            view.mouseDown(with: try mouseEvent(.leftMouseDown, at: point, clickCount: count))
            view.mouseUp(with: try mouseEvent(.leftMouseUp, at: point, clickCount: count))
        }

        XCTAssertEqual(doubleTaps, [CGPoint(x: 20, y: 30), CGPoint(x: 20, y: 30)])
    }

    @MainActor
    func testSingleClickStillSelectsWhenDoubleClickIsEnabled() async throws {
        let selected = expectation(description: "Single click after the double-click interval")
        let view = CameraInputView(input: CameraInput(
            drag: { _, _ in XCTFail("A click should not move the camera") },
            doubleTap: { _ in XCTFail("A single click should not zoom") },
            tap: { _ in selected.fulfill() }
        ))

        view.mouseDown(with: try mouseEvent(.leftMouseDown, at: .zero))
        view.mouseUp(with: try mouseEvent(.leftMouseUp, at: .zero))

        await fulfillment(of: [selected], timeout: NSEvent.doubleClickInterval + 1)
    }

    @MainActor
    func testDragPastClickThresholdIncludesMovementSinceMouseDown() async throws {
        var drags = [Drag]()
        let view = CameraInputView(input: CameraInput(
            drag: { drags.append(Drag(delta: $0, panning: $1)) },
            tap: { _ in XCTFail("A drag should not select the model") }
        ))
        view.frame.size = CGSize(width: 100, height: 100)

        view.mouseDown(with: try mouseEvent(.leftMouseDown, at: CGPoint(x: 10, y: 90)))
        view.mouseDragged(with: try mouseEvent(.leftMouseDragged, at: CGPoint(x: 11, y: 89)))
        XCTAssertTrue(drags.isEmpty)
        view.mouseDragged(with: try mouseEvent(.leftMouseDragged, at: CGPoint(x: 10, y: 87)))
        view.mouseDragged(with: try dragEvent(dx: 4, dy: -2))
        view.mouseUp(with: try mouseEvent(.leftMouseUp, at: CGPoint(x: 14, y: 89)))

        XCTAssertEqual(drags, [
            Drag(delta: CGSize(width: 0, height: 3), panning: false),
            Drag(delta: CGSize(width: 4, height: -2), panning: false),
        ])
    }

    @MainActor
    func testTrackpadMagnificationAndRotationUseZoomFactorsAndRadians() async throws {
        var zooms = [CGFloat]()
        var rotations = [CGFloat]()
        let view = CameraInputView(input: CameraInput(
            drag: { _, _ in XCTFail("Magnification and rotation should not drag the camera") },
            zoom: { zooms.append($0) },
            rotate: { rotations.append($0) }
        ))
        let event = TrackpadGestureEvent()

        view.magnify(with: event)
        view.rotate(with: event)

        XCTAssertEqual(zooms, [1.25])
        XCTAssertEqual(rotations.count, 1)
        XCTAssertEqual(try XCTUnwrap(rotations.first), -.pi / 6, accuracy: 1e-10)
    }

    @MainActor
    func testSwiftUIOverlayUsesUpdatedCallbacks() async throws {
        var zooms = [CGFloat]()
        let initial = CameraInput(
            drag: { _, _ in },
            zoom: { _ in XCTFail("The previous callback should not receive new events") }
        )
        let hostingView = NSHostingView(rootView: Color.clear.modifier(initial))
        hostingView.frame.size = CGSize(width: 100, height: 100)
        hostingView.layoutSubtreeIfNeeded()
        let overlay = try XCTUnwrap(cameraInputView(in: hostingView))
        XCTAssertTrue(overlay.acceptsFirstResponder)

        let updated = CameraInput(drag: { _, _ in }, zoom: { zooms.append($0) })
        hostingView.rootView = Color.clear.modifier(updated)
        hostingView.layoutSubtreeIfNeeded()
        overlay.scrollWheel(with: try scrollEvent(y: 2, unit: .line))

        XCTAssertEqual(zooms, [exp(0.02)])
    }

    @MainActor
    private func cameraInputView(in view: NSView) -> CameraInputView? {
        if let view = view as? CameraInputView { return view }
        return view.subviews.lazy.compactMap { self.cameraInputView(in: $0) }.first
    }

    private func scrollEvent(
        x: Int32 = 0, y: Int32 = 0, unit: CGScrollEventUnit = .pixel,
        flags: CGEventFlags = [], momentum: Bool = false
    ) throws -> NSEvent {
        let event = try XCTUnwrap(CGEvent(
            scrollWheelEvent2Source: nil, units: unit, wheelCount: 2, wheel1: y, wheel2: x, wheel3: 0
        ))
        event.flags = flags
        if momentum {
            event.setIntegerValueField(.scrollWheelEventMomentumPhase, value: 2)
        }
        return try XCTUnwrap(NSEvent(cgEvent: event))
    }

    private func mouseEvent(_ type: NSEvent.EventType, at point: CGPoint, clickCount: Int = 1) throws -> NSEvent {
        try XCTUnwrap(NSEvent.mouseEvent(
            with: type, location: point, modifierFlags: [], timestamp: 0,
            windowNumber: 0, context: nil, eventNumber: 0, clickCount: clickCount, pressure: 1
        ))
    }

    private func dragEvent(
        _ type: CGEventType = .leftMouseDragged, dx: Int64, dy: Int64, flags: CGEventFlags = []
    ) throws -> NSEvent {
        let event = try XCTUnwrap(CGEvent(
            mouseEventSource: nil, mouseType: type, mouseCursorPosition: .zero,
            mouseButton: type == .rightMouseDragged ? .right : .left
        ))
        event.setIntegerValueField(.mouseEventDeltaX, value: dx)
        event.setIntegerValueField(.mouseEventDeltaY, value: dy)
        event.flags = flags
        return try XCTUnwrap(NSEvent(cgEvent: event))
    }

    private struct Drag: Equatable {
        let delta: CGSize
        let panning: Bool
    }

    private final class TrackpadGestureEvent: NSEvent {
        override var magnification: CGFloat { 0.25 }
        override var rotation: Float { -30 }
    }
}

#endif
