//
//  BluetoothManager+BreathTestCompletionPipeline.swift
//  MesoSensorDashboard
//
//  Created by Thomas Ai Mak on 12/10/26.
//

import Foundation
// MARK: - Breath Test Completion Pipeline

extension BluetoothManager {
    
    @MainActor
    func handleBreathTestCompletion(
        didSucceed: Bool,
        failureReason: String? = nil
    ) {
        AppLogger
            .writeLog(
                "[TRACE]: handleBreathTestCompletion called (Success: \(didSucceed)). Current state = \(self.breathTestState)"
            )
        
        // Guard against re-entrant calls if already in a terminal state
        guard
            self.breathTestState != .completed
                && self.breathTestState != .timeout
        else {
            AppLogger
                .writeLog(
                    "[TRACE]: handleBreathTestCompletion skipped - already completed/timed out."
                )
            return
        }
        
        // 1. Cancel pending timers and work items
        self.preheatWorkItem?
            .cancel()
        self.preheatWorkItem = nil
        self.postTestPurgeWorkItem?
            .cancel()
        self.postTestPurgeWorkItem = nil
        self.blowTimeoutTimer?
            .invalidate()
        self.blowTimeoutTimer = nil
        
        self.lastTestCompletedDate = nil
        self.breathTestState = didSucceed ? .completed : .timeout
        
        // 2. Log completion or specific failure reason
        if didSucceed {
            AppLogger
                .writeLog(
                    MesoNoseLogMessages
                        .testFinished(
                            succeeded: true
                        )
                )
        } else {
            let reason = failureReason ?? BMConstants.defaultFailureReason
            AppLogger
                .writeLog(
                    "[TRACE]: Breath evaluation failed with reason: \(reason)"
                )
            AppLogger
                .writeLog(
                    MesoNoseLogMessages
                        .testFinished(
                            succeeded: false
                        )
                )
        }
        
        // 3. Queue firmware teardown delay (Ultra Low Power mode switch)
        DispatchQueue.main
            .asyncAfter(
                deadline:
                        .now() + AppConfig.firmwareTeardownDelay
            ) { [weak self] in
                guard let self = self else {
                    return
                }
                AppLogger
                    .writeLog(
                        "[TRACE]: Teardown delay elapsed. Dispatching set_ultra_low_sampling_mode."
                    )
                self.setSamplingMode()
                
                // 4. Reset state back to .idle after UI display hold window
                DispatchQueue.main
                    .asyncAfter(
                        deadline:
                                .now() + BMConstants.uiDisplayHoldDurationSeconds
                    ) { [weak self] in
                        guard let self = self else {
                            return
                        }
                        if self.breathTestState == .completed
                            || self.breathTestState == .timeout
                        {
                            AppLogger
                                .writeLog(
                                    "[TRACE]: Auto-resetting breathTestState back to .idle."
                                )
                            self.breathTestState = .idle
                            self.statusText = MesoNoseUIStrings.connectedReady
                        }
                    }
            }
    }
    var allBreathSamples: [MesoNoseSample] {
        var uniqueSamples: [MesoNoseSample] = []
        
        for sample in mesoNoseSamples {
            let hasValidPtcResult = !sample.ptcResult.isEmpty &&
            sample.ptcResult != MesoNoseResult.none.rawValue &&
            sample.ptcResult != MesoNoseResult.invalidExhalation.rawValue
            let hasPositiveBreathDrop = sample.breathDropDelta > MesoNoseConstants.zeroDouble
            
            guard hasValidPtcResult || hasPositiveBreathDrop else {
                continue
            }
            
            let isDuplicate = uniqueSamples.contains { existing in
                existing.voc == sample.voc &&
                existing.breathDropDelta == sample.breathDropDelta &&
                existing.ptcResult == sample.ptcResult
            }
            
            if !isDuplicate {
                uniqueSamples
                    .append(
                        sample
                    )
            }
        }
        
        return uniqueSamples
    }
}
