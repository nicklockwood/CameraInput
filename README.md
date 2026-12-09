[![Build](https://github.com/nicklockwood/CameraInput/actions/workflows/build.yml/badge.svg)](https://github.com/nicklockwood/CameraInput/actions/workflows/build.yml)
[![Platforms](https://img.shields.io/badge/platforms-macOS%20%7C%20iOS%20%7C%20tvOS%20%7C%20visionOS-lightgray.svg)]()
[![Swift 5.10](https://img.shields.io/badge/swift-5.10-red.svg?style=flat)](https://developer.apple.com/swift)
[![License](https://img.shields.io/badge/license-MIT-lightgrey.svg)](LICENSE.md)
[![Mastodon](https://img.shields.io/badge/mastodon-@nicklockwood@mastodon.social-636dff.svg)](https://mastodon.social/@nicklockwood)

**CameraInput** is a SwiftUI view modifier for adding camera controls to a 3D view. It translates mouse, trackpad, touch, and spatial gestures into drag, zoom, and rotation callbacks. It's designed to replicate the behavior of Apple's Quick Look / Preview camera controller.

The implementation is renderer-agnostic and can be used with SceneKit, RealityKit, Metal or any other 3D rendering solution.

The library consists of one Swift file. It supports macOS 12+, iOS and Mac Catalyst 15+, tvOS 15+, and visionOS 1+.

## Installation

Add this checkout as a local package in Xcode, or add it to the dependencies in your `Package.swift`. Add the `CameraInput` product to the target that uses it.

```swift
.package(path: "../CameraInput"),
```

You can also copy [CameraInput.swift](Sources/CameraInput.swift) and [LICENSE.md](LICENSE.md) into your project. When you copy the source file, omit `import CameraInput` from the examples below.

## Usage

Apply the modifier to the view that displays your model. A drag provides a delta in view points and a Boolean that indicates panning. Zoom sends a multiplier, and rotation is in radians.

```swift
import CameraInput

modelView.modifier(CameraInput(
    drag: { delta, panning in
        if panning {
            viewer.pan(by: delta)
        } else {
            viewer.orbit(by: delta)
        }
    },
    zoom: { viewer.zoom(by: $0) },
    rotate: { viewer.roll(by: $0) }
))
```

| Platform | Orbit | Pan | Zoom | Roll |
| --- | --- | --- | --- | --- |
| macOS | Drag | Trackpad scroll, Option-drag, Shift-drag, or right-drag | Pinch, Option-scroll, or mouse wheel | Trackpad twist |
| iOS and Mac Catalyst | One-finger drag | Two-finger drag, trackpad scroll, or Option-drag | Pinch, Option-scroll, or mouse wheel | Two-finger twist |
| tvOS | Swipe on the remote’s clickpad | Two-finger drag on compatible input | Double-click Select to zoom in or out | |
| visionOS | Pinch one hand and drag the model | | Pinch with both hands and move them together or apart | Twist with both hands |

On visionOS, apply the modifier to a `RealityView`. Give the model or one of its parents an `InputTargetComponent` and attach a `CollisionComponent` where gestures should land. You can attach a targeted `SpatialTapGesture` alongside the modifier for selection.

On macOS, iOS, and tvOS, pass a `tap` callback to handle selection, or embed a `CameraInputView` directly in an AppKit or UIKit view hierarchy. On macOS, `CameraScroll` also handles scroll events for views that manage their own pointer input.

## Example

Open [CameraInput.xcodeproj](CameraInput.xcodeproj) and run the `CameraInputExample` scheme. The example uses RealityKit on macOS 15+, iOS 18+, tvOS 26+, and visionOS 1+.

## Credits

CameraInput was created by Nick Lockwood and is distributed under the [MIT license](LICENSE.md).
