//
//  EarControlView.swift
//  EarControl
//
//  Created by chaem on 9/17/26.
//

import SwiftUI

struct EarControlView: View {
    @StateObject private var ble =
        EarControlBLEManager()

    private let columns = [
        GridItem(
            .flexible(),
            spacing: 12
        ),
        GridItem(
            .flexible(),
            spacing: 12
        )
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                connectionHeader

                emotionGrid

                zeroAlignmentButton
                
                connectButton
            }
            .padding(24)
        }
        .navigationTitle("귀 감정 제어")
    }

    private var connectionHeader:
        some View {
        VStack(spacing: 12) {
            Image(
                systemName:
                    "antenna.radiowaves.left.and.right"
            )
            .font(.system(size: 48))
            .foregroundStyle(
                ble.isConnected
                ? .green
                : .secondary
            )

            Text(ble.status)
                .font(.headline)
                .foregroundStyle(
                    ble.isConnected
                    ? .green
                    : .secondary
                )
                .multilineTextAlignment(.center)
        }
    }

    private var emotionGrid:
        some View {
        LazyVGrid(
            columns: columns,
            spacing: 12
        ) {
            ForEach(
                EarEmotionCommand.allCases
            ) { emotion in
                emotionButton(emotion)
            }
        }
    }

    private func emotionButton(
        _ emotion: EarEmotionCommand
    ) -> some View {
        Button {
            ble.send(emotion: emotion)
        } label: {
            VStack(spacing: 10) {
                Image(
                    systemName:
                        emotion.systemImage
                )
                .font(.title2)

                Text(emotion.title)
                    .font(.headline)

                Text(
                    "코드 \(emotion.rawValue)"
                )
                .font(.caption)
                .opacity(0.7)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 96)
        }
        .buttonStyle(.borderedProminent)
        .tint(
            ble.lastSentEmotion == emotion
            ? .blue
            : .gray
        )
        .disabled(!ble.isConnected)
    }
    
    private var zeroAlignmentButton: some View {
        Button {
            ble.alignToZero()
        } label: {
            Label(
                "양쪽 귀 0도 정렬",
                systemImage: "scope"
            )
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .tint(.orange)
        .disabled(!ble.isConnected)
    }

    private var connectButton:
        some View {
        Button {
            ble.scanAndConnect()
        } label: {
            Label(
                ble.isConnected
                ? "다시 연결"
                : "OhmServo 찾기",
                systemImage:
                    "arrow.clockwise"
            )
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
    }
}

#Preview {
    NavigationStack {
        EarControlView()
    }
}
