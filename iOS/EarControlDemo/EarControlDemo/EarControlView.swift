//
//  EarControlView.swift
//  EarControl
//
//  Created by chaem on 9/17/26.
//

import SwiftUI

struct EarControlView: View {
    @StateObject private var ble = EarControlBLEManager()
    @State private var angle = 90.0

    var body: some View {
        VStack(spacing: 28) {
            Image(systemName: "rotate.3d")
                .font(.system(size: 56))
                .foregroundStyle(.blue)

            Text("\(Int(angle))°")
                .font(.system(size: 64, weight: .bold, design: .rounded))

            Text(ble.status)
                .foregroundStyle(
                    ble.isConnected ? .green : .secondary
                )

            VStack(spacing: 12) {
                Slider(
                    value: $angle,
                    in: 0...180,
                    step: 1
                )

                HStack {
                    Text("0°")
                    Spacer()
                    Text("90°")
                    Spacer()
                    Text("180°")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Button {
                ble.scanAndConnect()
            } label: {
                Label(
                    ble.isConnected ? "다시 연결" : "OhmServo 찾기",
                    systemImage: "antenna.radiowaves.left.and.right"
                )
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)

            Spacer()
        }
        .padding(24)
        .navigationTitle("서보 제어")
        .onChange(of: angle) { newAngle in
            ble.send(angle: UInt8(newAngle))
        }
    }
}

#Preview {
    NavigationStack {
        EarControlView()
    }
}
