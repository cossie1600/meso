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
            celsiusValue: bleManager.settledHeaderTempC,
            unit: preferredTemperatureUnit
        )
    }

    private struct UIConstants {
        static let sectionTitle = "YOUR AIR INSIGHTS"
        static let seeAllText = "See All"
        static let humidityFormat = "%.1f%% RH"
        static let humidityPlaceholder = "--% RH"
        static let dashboardCardLimit: Int = 3

        static let sectionTitleFontSize: CGFloat = 12.0
        static let seeAllFontSize: CGFloat = 13.0
        
        static let mainVStackSpacing: CGFloat = 20.0
        static let cardsVStackSpacing: CGFloat = 14.0
        static let sectionVStackSpacing: CGFloat = 12.0
        
        static let outerPadding: CGFloat = 16.0
        static let bottomScrollViewPadding: CGFloat = 24.0
        static let headerHorizontalPadding: CGFloat = 4.0
        static let sectionSpacerMinLength: CGFloat = 20.0
        
        static let highlightScaleActive: CGFloat = 1.03
        static let highlightScaleNormal: CGFloat = 1.0
        static let highlightShadowOpacity: Double = 0.40
        static let highlightShadowRadius: CGFloat = 8.0
        static let cardCornerRadius: CGFloat = 12.0
        static let highlightBorderWidth: CGFloat = 2.0
        static let noBorderWidth: CGFloat = 0.0
        static let highlightAnimationDuration: Double = 0.4
        static let newResultHighlightDuration: Double = 3.0
    }

    private var formattedHumidity: String {
        if let rh = bleManager.settledHeaderHumidity, rh > MesoNoseConstants.zeroDouble {
            return String(format: UIConstants.humidityFormat, rh)
        }
        return UIConstants.humidityPlaceholder
    }
    
    private var batteryState: BatteryDisplayState {
        guard bleManager.isConnected else {
            return .unknown
        }

        if bleManager.isExternalPower {
            return .charging(level: bleManager.settledHeaderBattery)
        }

        guard let battery = bleManager.settledHeaderBattery else {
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
                    VotreAirHeaderView(
                        temperatureText: formattedTemperature,
                        humidityText: formattedHumidity,
                        batteryText: batteryState.text,
                        batteryIconName: batteryState.iconName,
                        batteryColor: batteryState.iconColor
                    )

                    BreathOdorInsightCard(bleManager: bleManager)

                    Spacer(minLength: UIConstants.sectionSpacerMinLength)

                    if !bleManager.allBreathSamples.isEmpty {
                        VStack(alignment: .leading, spacing: UIConstants.sectionVStackSpacing) {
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
                            .padding(.horizontal, UIConstants.headerHorizontalPadding)

                            VStack(spacing: UIConstants.cardsVStackSpacing) {
                                ForEach(recentBreathSamples, id: \.timestamp) { sample in
                                    let isNewResult = (sample.timestamp == highlightedSampleID)
                                    
                                    MesoNoseResultCard(sample: sample)
                                        .scaleEffect(isNewResult ? UIConstants.highlightScaleActive : UIConstants.highlightScaleNormal)
                                        .shadow(
                                            color: isNewResult ? Color.green.opacity(UIConstants.highlightShadowOpacity) : Color.clear,
                                            radius: UIConstants.highlightShadowRadius
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: UIConstants.cardCornerRadius)
                                                .stroke(
                                                    isNewResult ? Color.green : Color.clear,
                                                    lineWidth: isNewResult ? UIConstants.highlightBorderWidth : UIConstants.noBorderWidth
                                                )
                                        )
                                        .animation(.easeInOut(duration: UIConstants.highlightAnimationDuration), value: isNewResult)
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
    case charging(level: Int?)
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
        case .charging(let level):
            if let level {
                return String(format: BatteryStrings.percentFormat, level)
            }
            return ""
        case .unknown:
            return BatteryStrings.unknownLabel
        }
    }

    var iconName: String {
        switch self {
        case .charging:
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
        case .charging:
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
