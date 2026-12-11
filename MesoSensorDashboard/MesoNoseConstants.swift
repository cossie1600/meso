//
//  MesoNoseConstants.swift
//  MesoSensorDashboard
//
//  Created by Thomas Ai Mak on 12/10/26.
//

import Foundation

struct MesoNoseConstants {
    static let zeroFloat: Float = 0.0
    static let zeroDouble: Double = 0.0
    static let zeroInt: Int = 0
    static let minValidBatteryPercent: Int = 0
    static let maxValidBatteryPercent: Int = 100
    static let secondsPerMinute: Int = 60
    // Transient cold-boot heating floor (near-zero short circuits < 1000 ohms)
    static let transientWarmupVocFloor: Int = 1_000
    // Blow guard timeout: 30s firmware wait + 2s BLE notification transport buffer
    static let blowWindowTimeoutSeconds: TimeInterval = 32.0
    
    static let minTestStartBatteryPercent: Int = 10      // Matches BatteryConfig::MIN_BREATH_TEST_START_PCT
    static let lowBatteryWarningPercent: Int = 20        // Header icon amber threshold
    static let mediumBatteryPercent: Int = 50
    static let highBatteryPercent: Int = 75
}
