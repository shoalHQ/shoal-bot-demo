import Foundation
import Observation
import QuartzCore
import SwiftUI

struct MessageSpringParameters: Sendable {
    var stiffness: CGFloat = 210
    var damping: CGFloat = 26
    var resistanceFactor: CGFloat = 1500
    var maxScrollResistance: CGFloat = 0.34
    var maxDisplacement: CGFloat = 14
    var restEpsilonOffset: CGFloat = 0.08
    var restEpsilonVelocity: CGFloat = 0.8

    static let `default` = MessageSpringParameters()
}

/// Isolated per-row observable state so 60–120Hz spring ticks only update the tiny
/// offset leaf wrapper without invalidating `ChatView` or `MarkdownMessageView`.
@MainActor
@Observable
final class SpringRowState {
    var offsetY: CGFloat = 0
}

@MainActor
final class MessageSpringEngine {
    let params: MessageSpringParameters

    private var states: [UUID: SpringRowState] = [:]
    private var rowMidY: [UUID: CGFloat] = [:]
    private var offsets: [UUID: CGFloat] = [:]
    private var velocities: [UUID: CGFloat] = [:]
    private var lastContentOffsetY: CGFloat?
    nonisolated(unsafe) private var displayLink: CADisplayLink?
    private var lastTickTimestamp: CFTimeInterval?

    init(params: MessageSpringParameters = .default) {
        self.params = params
    }

    deinit {
        displayLink?.invalidate()
    }

    // MARK: - Pure Physics Helpers (Unit-Testable)

    nonisolated static func computeImpulse(
        scrollDelta: CGFloat,
        itemMidY: CGFloat,
        anchorY: CGFloat,
        params: MessageSpringParameters = .default
    ) -> CGFloat {
        let distance = abs(itemMidY - anchorY)
        let resistance = min(distance / params.resistanceFactor, params.maxScrollResistance)
        return -scrollDelta * resistance
    }

    nonisolated static func softClamp(_ value: CGFloat, limit: CGFloat) -> CGFloat {
        guard limit > 0 else { return 0 }
        return limit * tanh(value / limit)
    }

    nonisolated static func step(
        offset: CGFloat,
        velocity: CGFloat,
        dt: CGFloat,
        params: MessageSpringParameters = .default
    ) -> (offset: CGFloat, velocity: CGFloat, isAtRest: Bool) {
        let clampedDT = min(max(dt, 0), 1.0 / 30.0)
        let force = -params.stiffness * offset - params.damping * velocity
        let nextVelocity = velocity + force * clampedDT
        let nextOffset = offset + nextVelocity * clampedDT

        if abs(nextOffset) <= params.restEpsilonOffset && abs(nextVelocity) <= params.restEpsilonVelocity {
            return (0, 0, true)
        }
        return (nextOffset, nextVelocity, false)
    }

    // MARK: - Row Registration

    func state(for id: UUID) -> SpringRowState {
        if let existing = states[id] {
            return existing
        }
        let created = SpringRowState()
        states[id] = created
        return created
    }

    func updateRowMidY(id: UUID, midY: CGFloat) {
        rowMidY[id] = midY
    }

    func currentOffset(for id: UUID) -> CGFloat {
        offsets[id] ?? 0
    }

    // MARK: - Scroll Impulse Injection

    func applyScrollOffset(
        _ offsetY: CGFloat,
        viewportHeight: CGFloat,
        isUserDriven: Bool,
        reduceMotion: Bool
    ) {
        let previous = lastContentOffsetY
        lastContentOffsetY = offsetY

        if reduceMotion {
            zeroAllOffsets()
            return
        }

        guard let previous else { return }
        let delta = offsetY - previous
        guard isUserDriven, abs(delta) > 0.05 else { return }
        // Ignore large programmatic jumps (bot switches, scrollTo bottom, keyboard layout snaps)
        guard abs(delta) <= 180 else { return }

        let anchorY = delta >= 0 ? viewportHeight * 0.65 : viewportHeight * 0.35
        var injected = false

        for (id, midY) in rowMidY {
            guard midY >= -220 && midY <= viewportHeight + 220 else { continue }
            let impulse = Self.computeImpulse(
                scrollDelta: delta,
                itemMidY: midY,
                anchorY: anchorY,
                params: params
            )
            guard abs(impulse) > 0.01 else { continue }
            let combined = (offsets[id] ?? 0) + impulse
            let clamped = Self.softClamp(combined, limit: params.maxDisplacement)
            offsets[id] = clamped
            velocities[id] = (velocities[id] ?? 0) * 0.85
            if let rowState = states[id], abs(rowState.offsetY - clamped) > 0.01 {
                rowState.offsetY = clamped
            }
            injected = true
        }

        if injected {
            startDisplayLinkIfNeeded()
        }
    }

    func reset() {
        lastContentOffsetY = nil
        rowMidY.removeAll(keepingCapacity: true)
        zeroAllOffsets()
    }

    private func zeroAllOffsets() {
        stopDisplayLink()
        for (id, value) in offsets where value != 0 {
            states[id]?.offsetY = 0
        }
        offsets.removeAll(keepingCapacity: true)
        velocities.removeAll(keepingCapacity: true)
    }

    // MARK: - Display Link Loop (Stops Automatically at Rest)

    private func startDisplayLinkIfNeeded() {
        guard displayLink == nil else { return }
        let proxy = DisplayLinkProxy { [weak self] link in
            self?.tick(link)
        }
        let link = CADisplayLink(target: proxy, selector: #selector(DisplayLinkProxy.handleTick(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        displayLink = link
        lastTickTimestamp = nil
    }

    private func stopDisplayLink() {
        displayLink?.invalidate()
        displayLink = nil
        lastTickTimestamp = nil
    }

    private func tick(_ link: CADisplayLink) {
        let now = link.timestamp
        let dt: CGFloat
        if let last = lastTickTimestamp {
            dt = CGFloat(min(max(now - last, 1.0 / 240.0), 1.0 / 30.0))
        } else {
            dt = 1.0 / 60.0
        }
        lastTickTimestamp = now

        var hasActiveRow = false
        let activeIds = Array(offsets.keys)
        for id in activeIds {
            let currentOffset = offsets[id] ?? 0
            let currentVelocity = velocities[id] ?? 0
            let result = Self.step(
                offset: currentOffset,
                velocity: currentVelocity,
                dt: dt,
                params: params
            )
            if result.isAtRest {
                offsets.removeValue(forKey: id)
                velocities.removeValue(forKey: id)
                if let rowState = states[id], rowState.offsetY != 0 {
                    rowState.offsetY = 0
                }
            } else {
                offsets[id] = result.offset
                velocities[id] = result.velocity
                if let rowState = states[id], abs(rowState.offsetY - result.offset) > 0.01 {
                    rowState.offsetY = result.offset
                }
                hasActiveRow = true
            }
        }

        if !hasActiveRow {
            stopDisplayLink()
        }
    }
}

@MainActor
private final class DisplayLinkProxy: NSObject {
    private let handler: (CADisplayLink) -> Void

    init(handler: @escaping (CADisplayLink) -> Void) {
        self.handler = handler
    }

    @objc func handleTick(_ link: CADisplayLink) {
        handler(link)
    }
}

// MARK: - View Modifier

struct SpringScrollRowModifier: ViewModifier {
    let id: UUID
    let engine: MessageSpringEngine

    func body(content: Content) -> some View {
        SpringOffsetLeaf(state: engine.state(for: id)) {
            content
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.frame(in: .named("chatScroll")).midY
        } action: { midY in
            engine.updateRowMidY(id: id, midY: midY)
        }
    }
}

private struct SpringOffsetLeaf<Content: View>: View {
    let state: SpringRowState
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .offset(y: state.offsetY)
    }
}
