import Foundation
import PauseCore
import XCTest

final class PauseTests: XCTestCase {
  let pair = Headphones(id: DeviceID("02:00:00:00:00:AB")!, name: "Headphones")
  let other = Headphones(id: DeviceID("02:00:00:00:00:CD")!, name: "Headphones")
  let now = Date(timeIntervalSince1970: 1000)
  var pause = Pause()

  func testManualUntilResumed() {
    XCTAssertFalse(pause.shouldDisconnect(pair.id.address, connected: true))
    pause.start(.manual, for: pair)
    XCTAssertTrue(pause.shouldDisconnect(pair.id.address, connected: true, now: .distantFuture))
    pause.stop()
    XCTAssertFalse(pause.active())
    XCTAssertNil(pause.target)
    XCTAssertFalse(pause.shouldDisconnect(pair.id.address, connected: true, uptime: 1e9))
  }

  func testTimedExpiryAndWake() {
    for n in [15, 30, 60, 120] {
      let end = now.addingTimeInterval(Double(n * 60))
      pause.start(.until(end), for: pair)
      XCTAssertTrue(pause.active(at: now))
      XCTAssertFalse(pause.shouldDisconnect(pair.id.address, connected: true, now: end))
      XCTAssertFalse(pause.active(at: .distantFuture))
    }
  }

  func testReplacingTimerAndManualPause() {
    pause.start(.until(now), for: pair)
    pause.start(.manual, for: pair)
    XCTAssertTrue(pause.active(at: now))
    pause.start(.until(now), for: pair)
    XCTAssertFalse(pause.active(at: now))
  }

  func testNoFallbackToAnotherPair() {
    XCTAssertNil(Headphones.selection(in: [other], saved: pair.id.address))
    XCTAssertNil(Headphones.selection(in: [other], saved: "invalid"))
    XCTAssertNil(Headphones.selection(in: [], saved: nil))
    XCTAssertNil(Headphones.selection(in: [pair, other], saved: nil))
    XCTAssertEqual(Headphones.selection(in: [pair], saved: nil), pair)
    XCTAssertEqual(Headphones.selection(in: [other, pair], saved: pair.id.address), pair)
  }

  func testIdentityAndMalformedAddresses() {
    pause.start(.manual, for: pair)
    for value in [
      nil, "", "00:00:00:00:00:00", "ff-ff-ff-ff-ff-ff", "02:00:00:0:00:ab", "02:00:00:00:00:GH",
    ] {
      XCTAssertNil(DeviceID(value))
      XCTAssertFalse(pause.shouldDisconnect(value, connected: true))
    }
    XCTAssertFalse(pause.shouldDisconnect(other.id.address, connected: true))
    XCTAssertTrue(pause.shouldDisconnect("02-00-00-00-00-ab", connected: true))
  }

  func testDuplicateEventsAndReconnect() {
    pause.start(.manual, for: pair)
    XCTAssertTrue(pause.shouldDisconnect(pair.id.address, connected: true, uptime: 1))
    XCTAssertFalse(pause.shouldDisconnect(pair.id.address, connected: true, uptime: 1.2))
    XCTAssertTrue(pause.shouldDisconnect(pair.id.address, connected: true, uptime: 2))
    XCTAssertFalse(pause.shouldDisconnect(pair.id.address, connected: false, uptime: 2.1))
    XCTAssertTrue(pause.shouldDisconnect(pair.id.address, connected: true, uptime: 2.2))
  }
}
