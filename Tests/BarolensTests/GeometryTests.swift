import Testing
import Foundation
@testable import Barolens

@Test func negativeDisplayAndRetinaCoordinates() {
    let display = CGRect(x: -1920, y: 200, width: 1920, height: 1080)
    let rect = CGRect(x: -1800, y: 400, width: 800, height: 500)
    #expect(BarolensGeometry.captureRect(global: rect, display: display) == CGRect(x: 120, y: 380, width: 800, height: 500))
    #expect(BarolensGeometry.pixels(points: rect.size, scale: 1.5) == CGSize(width: 1200, height: 750))
    #expect(BarolensGeometry.localRect(CGRect(x: 0.1, y: 0.2, width: 0.5, height: 0.1), size: rect.size) == CGRect(x: 80, y: 100, width: 400, height: 50))
}

@Test func clampOversizedWindow() {
    #expect(BarolensGeometry.clamped(CGRect(x: -100, y: 200, width: 900, height: 800), to: CGRect(x: 0, y: 0, width: 800, height: 600)) == CGRect(x: 0, y: 0, width: 800, height: 600))
}

@Test func captureLayoutIgnoresUnrelatedNotificationsButDetectsStreamChanges() {
    let display = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
    let region = CGRect(x: -1600, y: 200, width: 800, height: 500)
    let current = CaptureLayout(displayID: 1, displayFrame: display, globalRect: region, scale: 2)
    #expect(current == CaptureLayout(displayID: 1, displayFrame: display, globalRect: region, scale: 2))
    #expect(current != CaptureLayout(displayID: 2, displayFrame: display, globalRect: region, scale: 2))
    #expect(current != CaptureLayout(displayID: 1, displayFrame: display.offsetBy(dx: 100, dy: 0), globalRect: region, scale: 2))
    #expect(current != CaptureLayout(displayID: 1, displayFrame: display, globalRect: region.offsetBy(dx: 1, dy: 0), scale: 2))
    #expect(current != CaptureLayout(displayID: 1, displayFrame: display, globalRect: region.insetBy(dx: 1, dy: 0), scale: 2))
    #expect(current != CaptureLayout(displayID: 1, displayFrame: display, globalRect: region, scale: 1))
}

@Test func captureTargetFollowsBodyInsteadOfFocusedDisplay() {
    let main = CGRect(x: 0, y: 0, width: 1440, height: 900)
    let secondary = CGRect(x: -1920, y: 120, width: 1920, height: 1080)
    let onSecondary = CGRect(x: -1100, y: 280, width: 800, height: 500)
    let crossing = CGRect(x: -600, y: 280, width: 800, height: 500)
    let even = CGRect(x: -400, y: 280, width: 800, height: 500)
    #expect(CaptureLayout.displayIndex(for: onSecondary, frames: [main, secondary], preferred: 0) == 1)
    #expect(CaptureLayout.displayIndex(for: crossing, frames: [main, secondary], preferred: 0) == 1)
    #expect(CaptureLayout.displayIndex(for: even, frames: [main, secondary], preferred: 1) == 1)
    #expect(CaptureLayout.displayIndex(for: onSecondary, frames: [main], preferred: 0) == nil)
}

@Test func captureStartupRetriesTemporaryDisplayMismatchWithoutRetryingPermission() {
    #expect(CaptureError.shouldRetryStartup(after: CaptureError.displayUnavailable, attempt: 0))
    #expect(!CaptureError.shouldRetryStartup(after: CaptureError.displayUnavailable, attempt: 1))
    #expect(!CaptureError.shouldRetryStartup(after: CaptureError.permissionRequired, attempt: 0))
    #expect(!CaptureError.shouldRetryStartup(after: CancellationError(), attempt: 0))
}
