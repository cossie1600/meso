//
//  AirQualityHistoryView.swift
//  MesoSensorDashboard
//

import SwiftUI

struct AirQualityHistoryView: View {
    @ObservedObject var bleManager: BluetoothManager

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if bleManager.allBreathSamples.isEmpty {
                    VStack(spacing: 8) {
                        Text("No Insights Recorded Yet")
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                            .foregroundColor(Color.appPrimaryText)
                        
                        Text("Take a breath test to start building your history.")
                            .font(.system(size: 13, design: .rounded))
                            .foregroundColor(Color.appSecondaryText)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, 40)
                } else {
                    ForEach(bleManager.allBreathSamples, id: \.timestamp) { sample in
                        MesoNoseResultCard(sample: sample)
                    }
                }
            }
            .padding(16)
        }
        .navigationTitle("All Insights")
        .navigationBarTitleDisplayMode(.inline)
        .globalAppBackground()
    }
}
