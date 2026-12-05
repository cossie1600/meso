//
//  VotreAirDashboardView.swift
//  MesoSensorDashboard
//

import SwiftUI

struct VotreAirDashboardView: View {
    @ObservedObject var bleManager: BluetoothManager
    @State private var highlightedSampleID: Date? = nil
    
    @AppStorage(TemperatureUI.unitStorageKey) private var selectedTempUnitRaw: String = TemperatureUI.defaultUnit.rawValue

    private var preferredTemperatureUnit: TemperatureUnit {
        TemperatureUnit(rawValue: selectedTempUnitRaw) ?? TemperatureUI.defaultUnit
    }

    private var formattedTemperature: String {
        TemperatureUI.format(
            celsiusValue: latestSample?.temp,
            unit: preferredTemperatureUnit
        )
    }
    private struct UIConstants {
        static let sectionTitle = "YOUR AIR INSIGHTS"
        static let seeAllText = "See All"
        static let dashboardCardLimit: Int = 3

        static let sectionTitleFontSize: CGFloat = 12.0
        static let seeAllFontSize: CGFloat = 13.0
        
        static let mainVStackSpacing: CGFloat = 20.0
        static let cardsVStackSpacing: CGFloat = 14.0
        static let sectionVStackSpacing: CGFloat = 12.0
        
        static let outerPadding: CGFloat = 16.0
        static let bottomScrollViewPadding: CGFloat = 24.0
        
        static let newResultHighlightDuration: Double = 3.0
    }

    private var latestSample: MesoNoseSample? {
        bleManager.mesoNoseSamples.first
    }

    private var formattedHumidity: String {
        if let rh = latestSample?.humidity, rh > MesoNoseConstants.zeroDouble {
            return String(format: "%.1f%% RH", rh)
        }
        return "--% RH"
    }
    
    private var batteryState: BatteryDisplayState {
            guard bleManager.isConnected else {
                return .unknown
            }

            if bleManager.isExternalPower {
                return .externalPower
            }

            guard let battery = bleManager.mesoNoseBattery ?? latestSample?.battery else {
                return .unknown
            }

            return .battery(level: battery)
        }

    private var recentBreathSamples: [MesoNoseSample] {
        Array(bleManager.allBreathSamples.prefix(UIConstants.dashboardCardLimit))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: UIConstants.mainVStackSpacing) {
                    // Header Bar with Top-Right Settings Gear Link
                    VotreAirHeaderView(
                        temperatureText: formattedTemperature,
                        humidityText: formattedHumidity,
                        batteryText: batteryState.text,
                        batteryIconName: batteryState.iconName,
                        batteryColor: batteryState.iconColor
                    )

                    // Translucent Action Card
                    BreathOdorInsightCard(bleManager: bleManager)

                    Spacer(minLength: 20)

                    // Your Air Insights Section
                    if !bleManager.allBreathSamples.isEmpty {
                        VStack(alignment: .leading, spacing: UIConstants.sectionVStackSpacing) {
                            // Section Header with "See All"
                            HStack {
                                Text(UIConstants.sectionTitle)
                                    .font(.system(size: UIConstants.sectionTitleFontSize, weight: .bold, design: .rounded))
                                    .foregroundColor(Color.appSecondaryText)

                                Spacer()

                                NavigationLink(destination: AirQualityHistoryView(bleManager: bleManager)) {
                                    Text(UIConstants.seeAllText)
                                        .font(.system(size: UIConstants.seeAllFontSize, weight: .semibold, design: .rounded))
                                        .foregroundColor(Color.appPrimaryText)
                                }
                            }
                            .padding(.horizontal, 4)

                            VStack(spacing: UIConstants.cardsVStackSpacing) {
                                ForEach(recentBreathSamples, id: \.timestamp) { sample in
                                    let isNewResult = (sample.timestamp == highlightedSampleID)
                                    
                                    MesoNoseResultCard(sample: sample)
                                        .scaleEffect(isNewResult ? 1.03 : 1.0)
                                        .shadow(color: isNewResult ? Color.green.opacity(0.40) : Color.clear, radius: 8)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12)
                                                .stroke(isNewResult ? Color.green : Color.clear, lineWidth: 2)
                                        )
                                        .animation(.easeInOut(duration: 0.4), value: isNewResult)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, UIConstants.outerPadding)
                .padding(.top, UIConstants.outerPadding)
                .padding(.bottom, UIConstants.bottomScrollViewPadding)
            }
            .globalAppBackground()
            .onChange(of: bleManager.breathTestState) { _, newState in
                if newState == .completed, let newestSample = bleManager.allBreathSamples.first {
                    withAnimation {
                        highlightedSampleID = newestSample.timestamp
                    }
                    
                    DispatchQueue.main.asyncAfter(deadline: .now() + UIConstants.newResultHighlightDuration) {
                        withAnimation {
                            highlightedSampleID = nil
                        }
                    }
                }
            }
        }
    }
}
// MARK: - Battery Presentation State
enum BatteryDisplayState {
    case battery(level: Int)
    case externalPower
    case unknown

    private struct BatteryStrings {
        static let percentFormat = "%d%%"
        static let usbLabel = "USB"
        static let unknownLabel = "--%"
        static let boltIcon = "bolt.fill"
        static let slashIcon = "battery.slash"
        static let icon100 = "battery.100"
        static let icon75 = "battery.75"
        static let icon50 = "battery.50"
        static let icon25 = "battery.25"
    }

    private struct BatteryThresholds {
        static let highStart: Int = 75
        static let mediumStart: Int = 50
        static let lowStart: Int = 25
    }

    var text: String {
        switch self {
        case .battery(let level):
            return String(format: BatteryStrings.percentFormat, level)
        case .externalPower:
            return BatteryStrings.usbLabel
        case .unknown:
            return BatteryStrings.unknownLabel
        }
    }

    var iconName: String {
        switch self {
        case .externalPower:
            return BatteryStrings.boltIcon
        case .unknown:
            return BatteryStrings.slashIcon
        case .battery(let level):
            switch level {
            case BatteryThresholds.highStart...MesoNoseConstants.maxValidBatteryPercent:
                return BatteryStrings.icon100
            case BatteryThresholds.mediumStart..<BatteryThresholds.highStart:
                return BatteryStrings.icon75
            case BatteryThresholds.lowStart..<BatteryThresholds.mediumStart:
                return BatteryStrings.icon50
            default:
                return BatteryStrings.icon25
            }
        }
    }

    var iconColor: Color {
        switch self {
        case .externalPower:
            return Color.yellow
        case .unknown:
            return Color.appSecondaryText
        case .battery(let level):
            if level <= MesoNoseConstants.minTestStartBatteryPercent {
                return Color.red
            } else if level <= MesoNoseConstants.lowBatteryWarningPercent {
                return Color.orange
            }
            return Color.appSecondaryText
        }
    }
}
