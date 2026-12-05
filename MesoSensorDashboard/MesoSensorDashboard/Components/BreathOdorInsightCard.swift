//
//  BreathOdorInsightCard.swift
//  MesoSensorDashboard
//

import SwiftUI

struct BreathOdorInsightCard: View {
    @ObservedObject var bleManager: BluetoothManager

    private struct UIConstants {
        static let cardTitle = "Breath Odor Insight"
        static let playIconName = "play.fill"
        static let stopIconName = "square.fill"
        static let lowBatteryIconName = "battery.25"
        static let titleFontSize: CGFloat = 18.0
        static let statusFontSize: CGFloat = 13.0
        static let iconFontSize: CGFloat = 14.0
        static let buttonSize: CGFloat = 38.0
        static let buttonCornerRadius: CGFloat = 10.0
        static let cardCornerRadius: CGFloat = 16.0
        static let cardPaddingHorizontal: CGFloat = 16.0
        static let cardPaddingVertical: CGFloat = 14.0
        static let headerSpacing: CGFloat = 8.0
        static let guidanceSpacing: CGFloat = 6.0
        static let guidanceTopPadding: CGFloat = 2.0
        static let spinnerScale: CGFloat = 0.7
        static let disabledButtonOpacity: Double = 0.45
        static let enabledButtonOpacity: Double = 1.0
        static let stopButtonBackgroundOpacity: Double = 0.85
        static let playButtonBackgroundOpacity: Double = 0.60
        static let cardBackgroundOpacity: Double = 0.40
        static let cardBorderOpacity: Double = 0.50
        static let cardBorderWidth: CGFloat = 1.0
        static let animationDuration: Double = 0.3
    }

    private var isTesting: Bool {
        bleManager.breathTestState != .idle && bleManager.breathTestState != .completed
    }

    private var isBatteryBlocked: Bool {
        !isTesting && bleManager.isMesoNoseBatteryTooLowForTest
    }

    /// Derives active guidance text matching BreathTestState or pre-flight battery guard
    private var activeGuidanceText: String? {
        switch bleManager.breathTestState {
        case .coldBootWarmup:
            return MesoNoseUIStrings.wakingAndPreheating
        case .warmingUp:
            return MesoNoseUIStrings.warmingUpBlocked
        case .blowNow:
            return MesoNoseUIStrings.blowNow
        case .processing:
            return MesoNoseUIStrings.analyzingBreath
        case .completed:
            return MesoNoseUIStrings.analysisComplete
        case .timeout:
            return MesoNoseUIStrings.noBreathDetected
        case .idle:
            if bleManager.isMesoNoseBatteryTooLowForTest {
                return MesoNoseUIStrings.batteryTooLowForTest
            }
            return nil
        }
    }

    /// Color coding for dynamic guidance text
    private var activeGuidanceColor: Color {
        switch bleManager.breathTestState {
        case .coldBootWarmup, .warmingUp, .processing:
            return Color.orange
        case .blowNow:
            return Color.blue
        case .completed:
            return Color.green
        case .timeout:
            return Color.red
        case .idle:
            return bleManager.isMesoNoseBatteryTooLowForTest ? Color.orange : Color.appSecondaryText
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: UIConstants.headerSpacing) {
            // Header Row: Title + Compact Square Toggle Button
            HStack(alignment: .center) {
                Text(UIConstants.cardTitle)
                    .font(.system(size: UIConstants.titleFontSize, weight: .bold, design: .rounded))
                    .foregroundColor(Color.appPrimaryText)

                Spacer()

                Button(action: {
                    withAnimation(.easeInOut) {
                        if isTesting {
                            bleManager.cancelBreathTest()
                        } else {
                            bleManager.triggerBreathTest()
                        }
                    }
                }) {
                    Image(systemName: isTesting ? UIConstants.stopIconName : UIConstants.playIconName)
                        .font(.system(size: UIConstants.iconFontSize, weight: .bold, design: .rounded))
                        .foregroundColor(isTesting ? Color.white : Color.appPrimaryText)
                        .frame(width: UIConstants.buttonSize, height: UIConstants.buttonSize)
                        .background(
                            isTesting
                                ? Color.red.opacity(UIConstants.stopButtonBackgroundOpacity)
                                : Color.white.opacity(UIConstants.playButtonBackgroundOpacity)
                        )
                        .cornerRadius(UIConstants.buttonCornerRadius)
                }
                .disabled((!bleManager.isConnected && !isTesting) || isBatteryBlocked)
                .opacity(isBatteryBlocked ? UIConstants.disabledButtonOpacity : UIConstants.enabledButtonOpacity)
            }

            // Live Dynamic Guidance / Status Evaluation Text
            if let guidanceText = activeGuidanceText {
                HStack(spacing: UIConstants.guidanceSpacing) {
                    if bleManager.breathTestState == .coldBootWarmup ||
                       bleManager.breathTestState == .warmingUp ||
                       bleManager.breathTestState == .processing {
                        ProgressView()
                            .scaleEffect(UIConstants.spinnerScale)
                    } else if isBatteryBlocked {
                        Image(systemName: UIConstants.lowBatteryIconName)
                            .font(.system(size: UIConstants.statusFontSize, weight: .semibold))
                            .foregroundColor(activeGuidanceColor)
                    }
                    
                    Text(guidanceText)
                        .font(.system(size: UIConstants.statusFontSize, weight: .semibold, design: .rounded))
                        .foregroundColor(activeGuidanceColor)
                        .multilineTextAlignment(.leading)
                }
                .padding(.top, UIConstants.guidanceTopPadding)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, UIConstants.cardPaddingHorizontal)
        .padding(.vertical, UIConstants.cardPaddingVertical)
        .background(Color.white.opacity(UIConstants.cardBackgroundOpacity))
        .cornerRadius(UIConstants.cardCornerRadius)
        .overlay(
            RoundedRectangle(cornerRadius: UIConstants.cardCornerRadius)
                .stroke(
                    isBatteryBlocked ? Color.orange.opacity(UIConstants.cardBorderOpacity) : Color.white.opacity(UIConstants.cardBorderOpacity),
                    lineWidth: UIConstants.cardBorderWidth
                )
        )
        .animation(.smooth(duration: UIConstants.animationDuration), value: bleManager.breathTestState)
        .animation(.smooth(duration: UIConstants.animationDuration), value: isBatteryBlocked)
    }
}
