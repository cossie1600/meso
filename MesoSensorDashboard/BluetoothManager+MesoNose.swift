//
//  BluetoothManager+MesoNose.swift
//  MesoSensorDashboard
//

import CoreBluetooth
import Foundation
import SwiftData
import SwiftUI

// MARK: - BluetoothManager MesoNose Extension

extension BluetoothManager {
    
    var mesoNosePeripheral: CBPeripheral? {
        return connectedPeripherals.values
            .first {
                $0.name?
                    .hasPrefix(
                        AppConfig.mesoNoseBluetoothName
                    ) == true || $0.identifier == savedMesoNoseUUID
            }
    }
    
    var isMesoNoseBatteryTooLowForTest: Bool {
        guard mesoNosePeripheral != nil, !isExternalPower else {
            return false
        }
        guard let battery = mesoNoseBattery else {
            return false
        }
        return battery <= MesoNoseConstants.minTestStartBatteryPercent
    }
    
    func sendMesoNoseCommand(
        _ command: AppConfig.MesoNoseCommand
    ) {
        self.lastSentCommand = command
        
        guard let peripheral = mesoNosePeripheral else {
            AppLogger
                .writeLog(
                    MesoNoseLogMessages
                        .cannotSendCommand(
                            command.description
                        )
                )
            return
        }
        
        var targetChar = writeCharacteristics[peripheral.identifier]
        
        if targetChar == nil {
            targetChar = peripheral.services?
                .flatMap {
                    $0.characteristics ?? []
                }
                .first {
                    $0.properties
                        .contains(
                            .writeWithoutResponse
                        )
                    || $0.properties.contains(
                        .write
                    )
                }
            
            if let foundChar = targetChar {
                writeCharacteristics[peripheral.identifier] = foundChar
            }
        }
        
        guard let char = targetChar else {
            AppLogger
                .writeLog(
                    MesoNoseLogMessages
                        .writeCharNotCached(
                            command.description,
                            uuid: peripheral.identifier.uuidString
                        )
                )
            self.pendingMesoNoseCommand = command
            return
        }
        
        if let data = command.payload.data(
            using: .utf8
        ) {
            let writeType: CBCharacteristicWriteType =
            char.properties
                .contains(
                    .writeWithoutResponse
                )
            ? .withoutResponse : .withResponse
            peripheral
                .writeValue(
                    data,
                    for: char,
                    type: writeType
                )
            AppLogger
                .writeLog(
                    MesoNoseLogMessages
                        .sentCommand(
                            command.payload,
                            name: peripheral.name ?? AppConfig.mesoNoseBluetoothName,
                            desc: command.description
                        )
                )
        }
    }
    
    func disconnectMesoNose() {
        guard let peripheral = mesoNosePeripheral else {
            return
        }
        ignoredMesoNoseUUID = peripheral.identifier
        savedMesoNoseUUID = nil
        isPairingModeActive = false
        hasReceivedLiveTelemetry = false
        isInitialBurstSettling = false
        mesoNoseBattery = nil
        settledHeaderTempC = nil
        settledHeaderHumidity = nil
        settledHeaderBattery = nil
        activeHardwareError = nil
        isExternalPower = false
        centralManager?
            .cancelPeripheralConnection(
                peripheral
            )
        connectedPeripherals
            .removeValue(
                forKey: peripheral.identifier
            )
        writeCharacteristics
            .removeValue(
                forKey: peripheral.identifier
            )
        statusText = MesoNoseUIStrings.deviceUnpaired
        AppLogger
            .writeLog(
                MesoNoseLogMessages.unpaired
            )
    }
    
    func startPairingMesoNose() {
        DispatchQueue.main
            .async { [weak self] in
                guard let self = self else {
                    return
                }
                
                self.savedMesoNoseUUID = nil
                self.ignoredMesoNoseUUID = nil
                self.isPairingModeActive = true
                self.statusText = MesoNoseUIStrings.searchingNearby
                AppLogger
                    .writeLog(
                        MesoNoseLogMessages.pairingModeActive
                    )
                
                self.startScanning()
            }
    }
    
    func stopSampling() {
        setSamplingMode(
            mode: .stopped
        )
    }
    
    func setActiveSamplingMode() {
        setSamplingMode(
            mode: .active3s
        )
    }
    
    func setUltraLowSamplingMode() {
        setSamplingMode(
            mode: .ulp5m
        )
    }
    
    func isUltraLowSamplingMode() -> Bool {
        return currentSamplingMode == .ulp5m
    }
    
    func triggerBreathTest() {
        DispatchQueue.main
            .async { [weak self] in
                guard let self = self else {
                    return
                }
                
                AppLogger
                    .writeLog(
                        "[TRACE]: triggerBreathTest invoked. Current State: \(self.breathTestState)"
                    )
                
                if self.breathTestState == .coldBootWarmup {
                    self.breathTestState = .idle
                    self.statusText = MesoNoseUIStrings.connectedReady
                    AppLogger.writeLog(MesoNoseLogMessages.warmupComplete)
                }
                
                if self.isMesoNoseBatteryTooLowForTest {
                    self.activeHardwareError = .batteryTooLowForTest
                    self.statusText = MesoNoseUIStrings.batteryTooLowForTest
                    AppLogger
                        .writeLog(
                            "[GUARD]: Blocked triggerBreathTest() - battery (\(self.mesoNoseBattery ?? MesoNoseConstants.zeroInt)%) <= \(MesoNoseConstants.minTestStartBatteryPercent)%."
                        )
                    return
                }
                self.activeHardwareError = nil
                
                guard
                    self.breathTestState == .idle
                        || self.breathTestState == .completed
                        || self.breathTestState == .timeout
                else {
                    AppLogger
                        .writeLog(
                            "[TRACE]: triggerBreathTest blocked because state is \(self.breathTestState)"
                        )
                    return
                }
                
                self.cancelInitialBurstTimer()
                self.preheatWorkItem?
                    .cancel()
                self.preheatWorkItem = nil
                self.postTestPurgeWorkItem?
                    .cancel()
                self.postTestPurgeWorkItem = nil
                self.blowTimeoutTimer?
                    .invalidate()
                self.blowTimeoutTimer = nil
                
                self.breathTestState = .warmingUp
                self.statusText = MesoNoseUIStrings.wakingAndPreheating
                
                let workItem = DispatchWorkItem { [weak self] in
                    guard let self = self, self.breathTestState == .warmingUp else {
                        AppLogger
                            .writeLog(
                                "[TRACE]: Preheat work item aborted. State changed."
                            )
                        return
                    }
                    
                    self.statusText = MesoNoseUIStrings.heatingSensorPlate
                    AppLogger
                        .writeLog(
                            MesoNoseLogMessages.preheatComplete
                        )
                    self.sendMesoNoseCommand(
                        .triggerBreathTest
                    )
                }
                
                self.preheatWorkItem = workItem
                DispatchQueue.main
                    .asyncAfter(
                        deadline:
                                .now() + AppConfig.preheatDuration,
                        execute: workItem
                    )
            }
    }
    
    func processFirmwareStateTransition(
        _ stateString: String
    ) {
        AppLogger
            .writeLog(
                "[TRACE]: Detected Firmware State Transition -> \(stateString)"
            )
        
        switch stateString {
        case MesoNoseFirmwareState.readyPleaseBlow.rawValue:
            transitionToBlowNow()
            
        case MesoNoseFirmwareState.testingSensingBreath.rawValue:
            guard breathTestState == .blowNow || breathTestState == .warmingUp
            else {
                AppLogger
                    .writeLog(
                        "[TRACE]: Ignored TESTING_SENSING_BREATH because local test is no longer active (\(breathTestState))."
                    )
                return
            }
            self.blowTimeoutTimer?
                .invalidate()
            self.breathTestState = .processing
            
        case MesoNoseFirmwareState.recoveringCalculatingT50.rawValue:
            guard breathTestState == .processing else {
                AppLogger
                    .writeLog(
                        "[TRACE]: Ignored RECOVERING_CALCULATING_T50 because state is \(breathTestState)."
                    )
                return
            }
            self.breathTestState = .processing
            
        case MesoNoseFirmwareState.timeout.rawValue,
            MesoNoseFirmwareState.environmentOutOfRange.rawValue,
            MesoNoseFirmwareState.exhalationTooWeak.rawValue:
            handleBreathTestCompletion(
                didSucceed: false,
                failureReason: stateString
            )
            
        default:
            break
        }
    }
    
    func handleMesoNosePacket(
        _ text: String
    ) {
        guard let data = text.data(
            using: .utf8
        ),
              let jsonObj = try? JSONSerialization.jsonObject(
                with: data
              )
                as? [String: Any]
        else {
            return
        }
        
        DispatchQueue.main
            .async { [weak self] in
                guard let self = self else {
                    return
                }
                
                AppLogger
                    .writeLog(
                        "[TRACE]: Ingesting MesoNose Packet -> \(text)"
                    )
                
                // Ingestion: Parse Battery & Detect External Power Safely
                if let isChargingNow = jsonObj["charging"] as? Bool {
                    self.isExternalPower = isChargingNow
                }

                if let sample = MesoNoseSample(jsonString: text),
                   let bat = sample.battery {
                    if bat >= MesoNoseConstants.minValidBatteryPercent && bat <= MesoNoseConstants.maxValidBatteryPercent {
                        self.mesoNoseBattery = bat
                        if !self.isInitialBurstSettling {
                            self.settledHeaderBattery = bat
                        }
                        if bat > MesoNoseConstants.minTestStartBatteryPercent &&
                            (self.activeHardwareError == .batteryTooLowForTest || self.activeHardwareError == .batteryCriticallyLow) {
                            self.activeHardwareError = nil
                        }
                    } else {
                        // -1 sentinel: no physical battery detected
                        self.mesoNoseBattery = nil
                        self.settledHeaderBattery = nil
                    }
                }
                
                // 0. Handle firmware error payloads (e.g. low-battery cutoff or pre-test voltage sag guard)
                if let errorStr = jsonObj[MesoNosePayloadKeys.error] as? String {
                    if let socVal = jsonObj[MesoNosePayloadKeys.soc] as? Int {
                        self.mesoNoseBattery = socVal
                        self.isInitialBurstSettling = false
                        self.settledHeaderBattery = socVal
                        self.isExternalPower = false
                    }
                    if let firmwareError = MesoNoseFirmwareError(
                        rawValue: errorStr
                    ) {
                        self.activeHardwareError = firmwareError
                        switch firmwareError {
                        case .batteryCriticallyLow:
                            self.mesoNoseBattery = MesoNoseConstants.minValidBatteryPercent
                            self.statusText = MesoNoseUIStrings.batteryCriticallyLow
                        case .batteryTooLowForTest:
                            self.statusText = MesoNoseUIStrings.batteryTooLowForTest
                        }
                    }
                    if self.breathTestState != .idle {
                        self.handleBreathTestCompletion(
                            didSucceed: false,
                            failureReason: errorStr
                        )
                    }
                    return
                }
                
                // 1. Handle status flags using MesoNoseFirmwareStatus
                if let statusStr = jsonObj[MesoNosePayloadKeys.status] as? String,
                   let status = MesoNoseFirmwareStatus(
                    rawValue: statusStr
                   )
                {
                    AppLogger
                        .writeLog(
                            "[TRACE]: Detected Firmware Status Flag -> \(status.rawValue)"
                        )
                    switch status {
                    case .breathTestStarted:
                        AppLogger
                            .writeLog(
                                MesoNoseLogMessages.testStarted
                            )
                        self.statusText = MesoNoseUIStrings.breathTestInitiated
                        return
                        
                    case .breathTestComplete:
                        AppLogger
                            .writeLog(
                                MesoNoseLogMessages.testCompleted
                            )
                        self.statusText = MesoNoseUIStrings.analysisComplete
                        break
                    }
                }
                
                // 2. Handle state transitions using MesoNoseFirmwareState
                if let stateStr = jsonObj[MesoNosePayloadKeys.state] as? String,
                   let state = MesoNoseFirmwareState(
                    rawValue: stateStr
                   )
                {
                    AppLogger
                        .writeLog(
                            "[TRACE]: Detected Firmware State Transition -> \(state.rawValue)"
                        )
                    switch state {
                    case .environmentOutOfRange:
                        self.statusText = MesoNoseUIStrings.environmentOutOfRange
                        self.handleBreathTestCompletion(
                            didSucceed: false,
                            failureReason: state.rawValue
                        )
                        return
                        
                    case .coldBootWarmingUp:
                        self.breathTestState = .coldBootWarmup
                        if let remainingSec = jsonObj[
                            MesoNosePayloadKeys.remainingSec
                        ] as? Int {
                            let mins =
                            remainingSec / MesoNoseConstants.secondsPerMinute
                            let secs =
                            remainingSec % MesoNoseConstants.secondsPerMinute
                            self.statusText = MesoNoseUIStrings
                                .warmingUpFormatted(
                                    mins: mins,
                                    secs: secs
                                )
                        } else {
                            self.statusText =
                            MesoNoseUIStrings.sensorWarmingUpColdBoot
                        }
                        return
                        
                    case .warmupComplete:
                        AppLogger
                            .writeLog(
                                MesoNoseLogMessages.warmupComplete
                            )
                        self.breathTestState = .idle
                        self.statusText = MesoNoseUIStrings.connectedReady
                        return
                        
                    case .warmingUp:
                        self.breathTestState = .warmingUp
                        self.statusText = MesoNoseUIStrings.heatingSensorPlate
                        return
                        
                    case .readyPleaseBlow:
                        AppLogger
                            .writeLog(
                                MesoNoseLogMessages.readyBlow
                            )
                        self.transitionToBlowNow()
                        return
                        
                    case .testingSensingBreath:
                        self.blowTimeoutTimer?
                            .invalidate()
                        self.blowTimeoutTimer = nil
                        self.breathTestState = .processing
                        self.statusText = MesoNoseUIStrings.analyzingBreath
                        return
                        
                    case .recoveringCalculatingT50:
                        self.blowTimeoutTimer?
                            .invalidate()
                        self.blowTimeoutTimer = nil
                        self.breathTestState = .processing
                        self.statusText = MesoNoseUIStrings.calculatingT50
                        return
                        
                    case .exhalationTooWeak:
                        AppLogger
                            .writeLog(
                                MesoNoseLogMessages.exhalationTooWeak
                            )
                        self.statusText = MesoNoseUIStrings.exhalationTooWeak
                        self.handleBreathTestCompletion(
                            didSucceed: false,
                            failureReason: state.rawValue
                        )
                        return
                        
                    case .tryAgainLater:
                        AppLogger
                            .writeLog(
                                MesoNoseLogMessages.tryAgainLater
                            )
                        self.statusText = MesoNoseUIStrings.tryAgainLater
                        self.handleBreathTestCompletion(
                            didSucceed: false,
                            failureReason: state.rawValue
                        )
                        return
                        
                    case .timeout:
                        AppLogger
                            .writeLog(
                                MesoNoseLogMessages.timeout
                            )
                        self.statusText = MesoNoseUIStrings.noBreathDetected
                        self.handleBreathTestCompletion(
                            didSucceed: false,
                            failureReason: state.rawValue
                        )
                        return
                        
                    case .profileULP:
                        self.currentSamplingMode = .ulp5m
                        return
                        
                    case .profileLP:
                        self.currentSamplingMode = .active3s
                        return
                    }
                }
                
                // 3. Handle Sample Payload & PTC Results
                guard let sample = MesoNoseSample(
                    jsonString: text
                ) else {
                    return
                }
                
                guard
                    sample.temp > MesoNoseConstants.zeroDouble
                        && sample.humidity > MesoNoseConstants.zeroDouble
                else {
                    return
                }
                
                let hasValidBreathResult =
                sample.breathDropDelta > MesoNoseConstants.zeroDouble
                || (
                    sample.ptcResult != MesoNoseResult.none.rawValue
                    && !sample.ptcResult.isEmpty
                )
                
                let isTransientWarmupSpike =
                sample.voc < MesoNoseConstants.transientWarmupVocFloor
                && !hasValidBreathResult
                
                if isTransientWarmupSpike {
                    AppLogger
                        .writeLog(
                            "[TRACE]: Dropped transient warmup spike [VOC: \(sample.voc)]"
                        )
                    return
                }
                
                // Mark live telemetry as received over BLE
                self.hasReceivedLiveTelemetry = true
                self.saveMesoNoseToDatabase(
                    sample
                )
                
                if hasValidBreathResult {
                    // Check if the top sample in memory is identical to avoid UI duplicates
                    let isDuplicateInMemory =
                    self.mesoNoseSamples.first
                        .map {
                            $0.voc == sample.voc
                            && $0.breathDropDelta == sample.breathDropDelta
                            && $0.ptcResult == sample.ptcResult
                        } ?? false
                    
                    if !isDuplicateInMemory {
                        self.statusText = MesoNoseUIStrings.analysisComplete
                        self.mesoNoseSamples
                            .insert(
                                sample,
                                at: MesoNoseConstants.zeroInt
                            )
                        
                        // Commit completed breath test telemetry to header immediately
                        self.isInitialBurstSettling = false
                        self.settledHeaderTempC = sample.temp
                        self.settledHeaderHumidity = sample.humidity
                        if let currentBat = sample.battery ?? self.mesoNoseBattery {
                            self.settledHeaderBattery = currentBat
                        }
                        
                        self.handleBreathTestCompletion(
                            didSucceed: true
                        )
                    } else {
                        AppLogger
                            .writeLog(
                                "[TRACE]: Skipped in-memory duplicate result insertion."
                            )
                    }
                } else if self.breathTestState != .blowNow
                            && self.breathTestState != .processing
                {
                    AppLogger
                        .writeLog(
                            "[TRACE]: Ingested Ambient Telemetry Sample [Temp: \(sample.temp), RH: \(sample.humidity), VOC: \(sample.voc)]"
                        )
                    self.mesoNoseSamples
                        .insert(
                            sample,
                            at: MesoNoseConstants.zeroInt
                        )
                    
                    // Buffer silently during 15s initial burst; commit to header only once settled
                    if !self.isInitialBurstSettling {
                        self.settledHeaderTempC = sample.temp
                        self.settledHeaderHumidity = sample.humidity
                        if let currentBat = sample.battery ?? self.mesoNoseBattery {
                            self.settledHeaderBattery = currentBat
                        }
                    }
                    
                    if self.breathTestState == .coldBootWarmup {
                        self.breathTestState = .idle
                        self.statusText = MesoNoseUIStrings.connectedReady
                        AppLogger.writeLog(MesoNoseLogMessages.warmupComplete)
                    }
                }
            }
    }
    
    private func transitionToBlowNow() {
        DispatchQueue.main
            .async { [weak self] in
                guard let self = self else {
                    return
                }
                AppLogger
                    .writeLog(
                        "[TRACE]: Executing transitionToBlowNow(). Setting state = .blowNow"
                    )
                self.breathTestState = .blowNow
                self.statusText = MesoNoseUIStrings.blowNow
                self.startBlowTimeoutGuard()
            }
    }
    
    private func startBlowTimeoutGuard() {
        self.blowTimeoutTimer?
            .invalidate()
        
        AppLogger
            .writeLog(
                MesoNoseLogMessages.blowTimeoutStarted
            )
        
        self.blowTimeoutTimer = Timer
            .scheduledTimer(
                withTimeInterval: MesoNoseConstants.blowWindowTimeoutSeconds,
                repeats: false
            ) { [weak self] _ in
                DispatchQueue.main
                    .async {
                        guard let self = self else {
                            return
                        }
                        
                        if self.breathTestState == .blowNow
                            || self.breathTestState == .processing
                        {
                            AppLogger
                                .writeLog(
                                    MesoNoseLogMessages.blowWindowTimedOut
                                )
                            self.statusText = MesoNoseUIStrings.noBreathDetected
                            self.handleBreathTestCompletion(
                                didSucceed: false,
                                failureReason: MesoNoseFirmwareState.timeout.rawValue
                            )
                        }
                    }
            }
    }
    
    func cancelBreathTest() {
        DispatchQueue.main
            .async { [weak self] in
                guard let self = self else {
                    return
                }
                
                AppLogger
                    .writeLog(
                        "[TRACE]: Executing cancelBreathTest(). Setting state = .idle"
                    )
                
                self.preheatWorkItem?
                    .cancel()
                self.preheatWorkItem = nil
                self.postTestPurgeWorkItem?
                    .cancel()
                self.postTestPurgeWorkItem = nil
                self.blowTimeoutTimer?
                    .invalidate()
                self.blowTimeoutTimer = nil
                self.cancelInitialBurstTimer()
                
                self.breathTestState = .idle
                self.statusText = MesoNoseUIStrings.testCancelled
                
                self.setSamplingMode()
                AppLogger
                    .writeLog(
                        MesoNoseLogMessages.testCancelledUser
                    )
            }
    }
    
    func commitLatestSettledHeaderTelemetry() {
        DispatchQueue.main
            .async { [weak self] in
                guard let self = self else {
                    return
                }
                if let latest = self.mesoNoseSamples.first(
                    where: {
                        $0.temp > MesoNoseConstants.zeroDouble && $0.humidity > MesoNoseConstants.zeroDouble
                    }) {
                    self.settledHeaderTempC = latest.temp
                    self.settledHeaderHumidity = latest.humidity
                }
                if let battery = self.mesoNoseBattery {
                    self.settledHeaderBattery = battery
                }
            }
    }
}
