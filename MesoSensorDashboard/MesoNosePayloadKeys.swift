//
//  MesoNosePayloadKeys.swift
//  MesoSensorDashboard
//
//  Created by Thomas Ai Mak on 12/10/26.
//

import Foundation

struct MesoNosePayloadKeys {
    static let status = "status"
    static let state = "state"
    static let temp = "temp"
    static let rh = "rh"
    static let press = "press"
    static let voc = "voc"
    static let co2 = "co2"
    static let ptcResult = "ptc_result"
    static let rxCmd = "rx_cmd"
    static let dH = "dH"
    static let gDrop = "gDrop"
    static let breathDropDelta = "breath_drop_delta"
    static let selectivityRatio = "selectivity_ratio"
    static let recoveryLagSec = "recovery_lag_sec"
    static let breathMin = "breath_min"
    static let seconds = "seconds"
    static let remainingSec = "remaining_sec"
    static let battery = "battery"
    static let error = "error"
    static let voltage = "voltage"
    static let soc = "soc"

    static let allValidKeys: Set<String> = [
        temp, rh, press, voc, co2, ptcResult, status,
        state, rxCmd, dH, gDrop, breathDropDelta, selectivityRatio,
        recoveryLagSec, breathMin, seconds, remainingSec, battery,
        error, voltage, soc,
    ]
}
