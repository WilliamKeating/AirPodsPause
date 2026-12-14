import Foundation
import PauseCore
import XCTest

final class ReconnectTests: XCTestCase {
  let pair = Headphones(id: DeviceID("02:00:00:00:00:01")!, name: "Headphones")
  let other = Headphones(id: DeviceID("02:00:00:00:00:02")!, name: "Headphones")
  let now = Date(timeIntervalSince1970: 1000)

  func testWaitForDisconnectAndVerifyLink() {
    var r = Reconnect(target: pair, lastDisconnect: now, now: now)
    let id = pair.id.address
    XCTAssertEqual(r.step(address: id, connected: true, now: now), .wait)
    XCTAssertEqual(r.step(address: id, connected: false, now: now + 1), .wait)
    XCTAssertEqual(r.step(address: id, connected: false, now: now + 3), .open)
    XCTAssertEqual(r.step(address: id, connected: false, now: now + 4), .wait)
    XCTAssertEqual(r.step(address: id, connected: true, now: now + 5), .wait)
    XCTAssertEqual(r.step(address: id, connected: true, now: now + 6), .connected)
  }

  func testRejectWrongPairAndLateRequest() {
    var r = Reconnect(target: pair, lastDisconnect: nil, now: now)
    XCTAssertEqual(r.step(address: other.id.address, connected: false, now: now), .failed)
    XCTAssertEqual(r.step(address: pair.id.address, connected: false, now: now + 20), .failed)
  }

  func testFalseSuccessAndTimeout() {
    var r = Reconnect(target: pair, lastDisconnect: nil, now: now)
    let id = pair.id.address
    XCTAssertEqual(r.step(address: id, connected: false, now: now), .open)
    XCTAssertEqual(r.step(address: id, connected: true, now: now + 1), .wait)
    XCTAssertEqual(r.step(address: id, connected: false, now: now + 1.5), .wait)
    XCTAssertEqual(r.step(address: id, connected: false, now: now + 15), .failed)
  }

  func testTimerRequiresConsentAndActualDisconnect() {
    var pause = Pause()
    pause.start(.until(now), for: pair)
    pause.reconnectAtEnd = true
    XCTAssertNil(pause.restoreTarget(at: now))
    pause.recordDisconnect(for: other.id)
    XCTAssertNil(pause.restoreTarget(at: now))
    pause.recordDisconnect(for: pair.id)
    XCTAssertNil(pause.restoreTarget(at: now - 1))
    XCTAssertEqual(pause.restoreTarget(at: now), pair)
    XCTAssertNil(pause.restoreTarget(at: now + 30))
    pause.reconnectAtEnd = false
    XCTAssertNil(pause.restoreTarget(at: now))
  }

  func testExpiryChoiceDoesNotSurviveReplacementOrQuit() {
    var pause = Pause()
    pause.start(.until(now), for: pair)
    pause.recordDisconnect(for: pair.id)
    pause.reconnectAtEnd = true
    pause.start(.until(now + 2), for: pair)
    XCTAssertNil(pause.restoreTarget(at: now + 2))
    XCTAssertTrue(pause.didDisconnect)
    pause.start(.manual, for: other)
    XCTAssertFalse(pause.didDisconnect)
    pause.stop()
    XCTAssertNil(pause.restoreTarget(at: now))
  }
}
