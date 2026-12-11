//
//  MesoNoseLogMessages.swift
//  MesoSensorDashboard
//
//  Created by Thomas Ai Mak on 12/10/26.
//

import Foundation

struct MesoNoseLogMessages {
    static func cannotSendCommand(
        _ cmd: String
    ) -> String {
        "Cannot send '\(cmd)': Meso Nose device not found in connected peripherals."
    }
    static func writeCharNotCached(
        _ cmd: String,
        uuid: String
    ) -> String {
        "Write characteristic for Meso Nose (\(uuid)) not cached yet. Queueing command '\(cmd)'..."
    }
    static func sentCommand(
        _ payload: String,
        name: String,
        desc: String
    )
    -> String
    {
        "Sent Meso Nose Command [\(payload)] to \(name): \(desc)"
    }
    static let unpaired =
    "Meso Nose unpaired. Sitting quietly in unpaired state."
    static let pairingModeActive =
    "Pairing Mode active: Searching for closest Meso Nose..."
    static let warmupBlocked =
    "Breath test blocked: Pendant is currently in 5-minute cold boot warmup."
    static let preheatComplete =
    "Pre-heat complete. Triggering Breath Test command..."
    static let testStarted = "Ingestion: Firmware reported BREATH_TEST_STARTED."
    static let testCompleted =
    "Ingestion: Firmware reported BREATH_TEST_COMPLETE."
    static let warmupComplete =
    "Firmware reported WARMUP_COMPLETE. Enabling Breath Test capability."
    static let readyBlow =
    "Received READY_PLEASE_BLOW from hardware. Transitioning to BLOW NOW!"
    static let exhalationTooWeak = "Received EXHALATION_TOO_WEAK from hardware."
    static let tryAgainLater = "Received TRY_AGAIN_LATER from hardware."
    static let timeout = "Received TIMEOUT from hardware."
    static let blowTimeoutStarted =
    "BLOW NOW active. Starting hardware response timeout guard..."
    static let blowWindowTimedOut =
    "Blow window timed out with no hardware evaluation packet. Auto-recovering..."
    static let testCancelledUser =
    "Breath test explicitly cancelled by user. Hardware reset to ULP mode."
    static func testFinished(
        succeeded: Bool
    ) -> String {
        "Breath test finished (\(succeeded ? "Success" : "Timeout/Weak")). Queueing active moisture purge..."
    }
    static let activatingPurge = "Activating active purge..."
    static let purgeCompleted =
    "Post-test purge completed. Hardware reverted to ULP mode (5m)."
}
