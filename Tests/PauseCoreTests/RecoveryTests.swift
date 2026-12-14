import Foundation
import PauseCore
import XCTest

final class RecoveryTests: XCTestCase {
  let id = DeviceID("02-00-00-00-00-01")!
  let now = Date(timeIntervalSince1970: 200000)
  let sample =
    "[1] srDiscDevice btAddress 02:00:00:00:00:01 nbNm Headphones isNb yes ts1 Idle ts2 Watch fw 1 sc 2 nbInEar InEar nbLh 0 fd yes nbSt Idle prevFailConnect Invalid"
  let refusal =
    "IsHeadphonePrerequisiteMet: Skip, Wx 02:00:00:00:00:01 reason manually disconnect previously"

  func testFreshObservationsCanRecoverDaysLater() {
    var state = RecoveryEvidence(target: id)
    state.observe(sample, at: now)
    state.observe(refusal, at: now)
    let daysLater = now + 3 * 86400
    XCTAssertFalse(state.ready(at: daysLater))
    state.observe(sample, at: daysLater)
    XCTAssertFalse(state.ready(at: daysLater))
    state.observe(refusal, at: daysLater)
    XCTAssertTrue(state.ready(at: daysLater + 1))
  }

  func testBusyOutOfEarOrDifferentDeviceIsIgnored() {
    for (key, value) in [
      ("nbSt Idle", "nbSt A2DP"), ("nbSt Idle", "nbSt SCO"), ("ts1 Idle", "ts1 High"),
      ("ts2 Watch", "ts2 Connecting"), ("nbInEar InEar", "nbInEar Out"), ("isNb yes", "isNb no"),
      ("02:00:00:00:00:01", "02:00:00:00:00:AB"),
    ] {
      var state = RecoveryEvidence(target: id)
      state.observe(sample.replacingOccurrences(of: key, with: value), at: now)
      state.observe(refusal, at: now)
      XCTAssertFalse(state.ready(at: now))
    }
  }

  func testFreshBusyReportOrClearedFlagCancelsRecovery() {
    for message in [
      sample.replacingOccurrences(of: "nbSt Idle", with: "nbSt A2DP"),
      "Setting IsManualDisconnectLastTime 02:00:00:00:00:01 yes -> no",
      "Skip, Wx 02:00:00:00:00:01 reason other",
    ] {
      var state = RecoveryEvidence(target: id)
      state.observe(sample, at: now)
      state.observe(refusal, at: now)
      XCTAssertTrue(state.ready(at: now))
      state.observe(message, at: now + 1)
      XCTAssertFalse(state.ready(at: now + 1))
    }
  }
}
