//
//  MesoNoseUIStrings.swift
//  MesoSensorDashboard
//
//  Created by Thomas Ai Mak on 12/10/26.
//

import Foundation
import SwiftUI

enum MesoNoseFirmwareError: String {
    case batteryCriticallyLow = "BATTERY_CRITICALLY_LOW"
    case batteryTooLowForTest = "BATTERY_TOO_LOW_FOR_TEST"
}

enum MesoNoseFirmwareStatus: String {
    case breathTestStarted = "BREATH_TEST_STARTED"
    case breathTestComplete = "BREATH_TEST_COMPLETE"
}

enum MesoNoseFirmwareState: String {
    case coldBootWarmingUp = "COLD_BOOT_WARMING_UP"
    case warmupComplete = "WARMUP_COMPLETE"
    case warmingUp = "WARMING_UP"
    case readyPleaseBlow = "READY_PLEASE_BLOW"
    case testingSensingBreath = "TESTING_SENSING_BREATH"
    case recoveringCalculatingT50 = "RECOVERING_CALCULATING_T50"
    case exhalationTooWeak = "EXHALATION_TOO_WEAK"
    case tryAgainLater = "TRY_AGAIN_LATER"
    case timeout = "TIMEOUT"
    case profileULP = "PROFILE_ULP"
    case profileLP = "PROFILE_LP"
    case environmentOutOfRange = "ENVIRONMENT_OUT_OF_RANGE"
}

/// Exact parity with C++ BreathResult enum in breath_kinetics_engine.h / .cpp
enum MesoNoseResult: String, CaseIterable, Sendable {
    case none = "NONE"
    case invalidExhalation = "INVALID_EXHALATION"
    case dryMouthHydrate = "DRY_MOUTH_HYDRATE"
    case dryMouthVscBuildup = "DRY_MOUTH_VSC_BUILDUP"
    case balancedBreath = "BALANCED_BREATH"
    case settleBreath = "SETTLE_BREATH"
    case settleBeverageFoodOdor = "SETTLE_BEVERAGE_FOOD_ODOR"
    case someBeverageFoodOdor = "SOME_BEVERAGE_FOOD_ODOR"
    case noticeableMalodor = "NOTICEABLE_MALODOR"
    case strongMalodor = "STRONG_MALODOR"

    var title: String {
        switch self {
        case .none, .invalidExhalation:
            return MesoNoseUIStrings.ResultTitles.none
        case .dryMouthHydrate:
            return MesoNoseUIStrings.ResultTitles.dryMouthHydrate
        case .dryMouthVscBuildup:
            return MesoNoseUIStrings.ResultTitles.dryMouthVscBuildup
        case .settleBreath:
            return MesoNoseUIStrings.ResultTitles.settleBreath
        case .settleBeverageFoodOdor:
            return MesoNoseUIStrings.ResultTitles.settleBeverageFoodOdor
        case .balancedBreath:
            return MesoNoseUIStrings.ResultTitles.freshBalancedBreath
        case .someBeverageFoodOdor:
            return MesoNoseUIStrings.ResultTitles.someBeverageFoodOdor
        case .noticeableMalodor:
            return MesoNoseUIStrings.ResultTitles.noticeableMalodor
        case .strongMalodor:
            return MesoNoseUIStrings.ResultTitles.strongMalodor
        }
    }

    var description: String {
        switch self {
        case .none, .invalidExhalation:
            return MesoNoseUIStrings.ResultDescriptions.none
        case .dryMouthHydrate:
            return MesoNoseUIStrings.ResultDescriptions.dryMouthHydrate
        case .dryMouthVscBuildup:
            return MesoNoseUIStrings.ResultDescriptions.dryMouthVscBuildup
        case .settleBreath:
            return MesoNoseUIStrings.ResultDescriptions.settleBreath
        case .settleBeverageFoodOdor:
            return MesoNoseUIStrings.ResultDescriptions.settleBeverageFoodOdor
        case .balancedBreath:
            return MesoNoseUIStrings.ResultDescriptions.freshBalancedBreath
        case .someBeverageFoodOdor:
            return MesoNoseUIStrings.ResultDescriptions.someBeverageFoodOdor
        case .noticeableMalodor:
            return MesoNoseUIStrings.ResultDescriptions.noticeableMalodor
        case .strongMalodor:
            return MesoNoseUIStrings.ResultDescriptions.strongMalodor
        }
    }

    var themeColor: Color {
        switch self {
        case .balancedBreath, .settleBreath:
            return .green
        case .someBeverageFoodOdor, .settleBeverageFoodOdor, .dryMouthHydrate:
            return .blue
        case .dryMouthVscBuildup, .noticeableMalodor:
            return .orange
        case .strongMalodor:
            return .purple
        case .none, .invalidExhalation:
            return .gray
        }
    }
}

struct MesoNoseUIStrings {
    static let environmentOutOfRange = "The air around your pendant feels a bit too chilly, warm, or humid for a clear reading. Stepping into a comfortable indoor space for a moment will help us get an accurate result."
    static let deviceUnpaired = "Pendant Unpaired"
    static let searchingNearby = "Searching for nearby pendant..."
    static let warmingUpBlocked = "Warming Up... Please wait before blowing."
    static let wakingAndPreheating = "Waking up... Please wait..."
    static let heatingSensorPlate = "Waking up the pendant..."
    static let breathTestInitiated = "Breath Odor Test Initiated"
    static let analysisComplete = "Breath Odor Analysis Completed"
    static let blowNow = "Blow at the bottom of the pendant now..."
    static let analyzingBreath = "Good Job! Breath is captured."
    static let calculatingT50 = "Analyzing the sample..."
    static let exhalationTooWeak =
        "Please try blow at the bottom of the pendant a little harder. No breath was captured."
    static let tryAgainLater =
        "The pendant needs a little time, please try again shortly."
    static let noBreathDetected = "No Breath is detected."
    static let testCancelled = "Action Cancelled."
    static let connectedReady = "Pendant is Ready."
    static let sensorWarmingUpColdBoot =
        "Waking up the pendent and warming it up..."

    static let statusSensorStabilizing = "Pendant Stabilizing..."
    static let statusSensorDisconnected = "Pendant Disconnected"
    static let promptConnectSensor =
        "Please make sure your Pendant is charged and paired in Settings."
    // need to remove when remove Breath Overlay View
    static let promptSensorStabilizing =
        "Test trigger unlocks automatically once ready."
    static let actionSearchAndConnect = "Search & Connect"

    static let batteryCriticallyLow =
        "Pendant battery is critically low. Please recharge."
    static let batteryTooLowForTest =
        "Battery is too low to run a breath test. Please charge your pendant first."
    
    static func warmingUpFormatted(
        mins: Int,
        secs: Int
    ) -> String {
        return String(
            format: "Pendant Warming Up (%dm %02ds)...",
            mins,
            secs
        )
    }
    
    struct ResultTitles {
        static let none = "No Reading Detected"
        static let dryMouthHydrate = "A Little Hydration Could Help"
        static let dryMouthVscBuildup = "A Bit Dry Right Now"
        static let freshBalancedBreath = "Fresh & Balanced Breath"
        static let settleBreath = "Delicate Flavor Notes"
        static let settleBeverageFoodOdor = "Settling Food Scents"
        static let someBeverageFoodOdor = "Lingering Food & Drink Scents"
        static let noticeableMalodor = "Time for a Quick Refresh"
        static let strongMalodor = "A Little Extra Care May Help"
    }
    
    struct ResultDescriptions {
        static let none =
        "We couldn't quite catch a breath sample. Taking a slow, deep breath and blowing steadily may help us get a clear reading."
        
        static let dryMouthHydrate =
        "Your mouth may feel a little dry right now. Enjoying a glass of water could be a wonderful way to refresh and hydrate."
        
        static let dryMouthVscBuildup =
        "Dryness can sometimes make breath odors linger a bit longer. Sipping water or taking a quick mouth rinse can help wash away buildup and keep your breath fresh."
        
        static let freshBalancedBreath =
        "Your breath feels clean, fresh, and perfectly balanced! You're good to go."
        
        static let settleBreath =
        "There may just be a delicate hint of recent food or drink on your breath—it's very subtle and nothing to worry about at all."
        
        static let settleBeverageFoodOdor =
        "A few gentle notes from recent food or drinks may still be lingering. A soft rinse or quick brush could help clear them away comfortably."
        
        static let someBeverageFoodOdor =
        "You may notice some lingering flavors from recent food or drinks. A gentle brush or quick rinse could be a great way to refresh your breath."
        
        static let noticeableMalodor =
        "Your breath could benefit from a quick refresh right now. A gentle brush, floss, or rinse may help bring back your natural balance."
        
        static let strongMalodor =
        "Your breath may need a little extra care today. Cleaning your tongue, along with brushing, flossing, or rinsing, can help bring back a fresh feel. If this continues for a few days despite your usual routine, speaking with a dentist can offer extra guidance."
    }
}

extension String {
    var isMesoNosePayload: Bool {
        let trimmed = self.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix(BMConstants.jsonObjectStart),
                trimmed.hasSuffix(BMConstants.jsonObjectEnd) else {
            return false
        }

        guard let data = trimmed.data(using: .utf8),
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return false
        }

        return !json.keys.filter { MesoNosePayloadKeys.allValidKeys.contains($0) }.isEmpty
    }
}
