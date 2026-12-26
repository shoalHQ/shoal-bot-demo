import CoreGraphics
import XCTest
@testable import ShoalBot

@MainActor
final class MessageSpringPhysicsTests: XCTestCase {
    func testComputeImpulseResistsFartherItemsMoreAndOpposesScrollDelta() {
        let params = MessageSpringParameters.default
        let anchorY: CGFloat = 500

        let nearImpulse = MessageSpringEngine.computeImpulse(
            scrollDelta: 20,
            itemMidY: 520,
            anchorY: anchorY,
            params: params
        )
        let farImpulse = MessageSpringEngine.computeImpulse(
            scrollDelta: 20,
            itemMidY: 120,
            anchorY: anchorY,
            params: params
        )

        // Positive scroll delta pushes items negatively (lagging behind finger)
        XCTAssertLessThan(nearImpulse, 0)
        XCTAssertLessThan(farImpulse, nearImpulse)

        // Reversed scroll delta reverses impulse direction
        let upwardImpulse = MessageSpringEngine.computeImpulse(
            scrollDelta: -20,
            itemMidY: 120,
            anchorY: anchorY,
            params: params
        )
        XCTAssertGreaterThan(upwardImpulse, 0)
    }

    func testSoftClampStaysWithinLimit() {
        let limit: CGFloat = 14
        XCTAssertLessThanOrEqual(MessageSpringEngine.softClamp(10_000, limit: limit), limit)
        XCTAssertGreaterThanOrEqual(MessageSpringEngine.softClamp(-10_000, limit: limit), -limit)
        XCTAssertLessThan(MessageSpringEngine.softClamp(limit * 2, limit: limit), limit)
        XCTAssertGreaterThan(MessageSpringEngine.softClamp(-limit * 2, limit: limit), -limit)
        XCTAssertEqual(MessageSpringEngine.softClamp(0, limit: limit), 0, accuracy: 0.0001)
    }

    func testSpringStepConvergesSmoothlyToRest() {
        let params = MessageSpringParameters.default
        var offset: CGFloat = 12
        var velocity: CGFloat = 0
        var settled = false

        for _ in 0..<180 {
            let next = MessageSpringEngine.step(
                offset: offset,
                velocity: velocity,
                dt: 1.0 / 60.0,
                params: params
            )
            offset = next.offset
            velocity = next.velocity
            if next.isAtRest {
                settled = true
                break
            }
        }

        XCTAssertTrue(settled)
        XCTAssertEqual(offset, 0, accuracy: 0.0001)
        XCTAssertEqual(velocity, 0, accuracy: 0.0001)
    }

    func testEngineRespectsReduceMotionAndNonUserScrollAndReset() {
        let engine = MessageSpringEngine()
        let id = UUID()
        _ = engine.state(for: id)
        engine.updateRowMidY(id: id, midY: 120)

        // Seed baseline offset
        engine.applyScrollOffset(0, viewportHeight: 800, isUserDriven: true, reduceMotion: false)

        // Non-user-driven scroll injects no impulse
        engine.applyScrollOffset(24, viewportHeight: 800, isUserDriven: false, reduceMotion: false)
        XCTAssertEqual(engine.currentOffset(for: id), 0, accuracy: 0.0001)

        // User-driven scroll injects impulse
        engine.applyScrollOffset(48, viewportHeight: 800, isUserDriven: true, reduceMotion: false)
        XCTAssertNotEqual(engine.currentOffset(for: id), 0)

        // Reduce motion zeroes immediately
        engine.applyScrollOffset(72, viewportHeight: 800, isUserDriven: true, reduceMotion: true)
        XCTAssertEqual(engine.currentOffset(for: id), 0, accuracy: 0.0001)

        // Re-inject then reset()
        engine.applyScrollOffset(96, viewportHeight: 800, isUserDriven: true, reduceMotion: false)
        XCTAssertNotEqual(engine.currentOffset(for: id), 0)
        engine.reset()
        XCTAssertEqual(engine.currentOffset(for: id), 0, accuracy: 0.0001)
    }
}
