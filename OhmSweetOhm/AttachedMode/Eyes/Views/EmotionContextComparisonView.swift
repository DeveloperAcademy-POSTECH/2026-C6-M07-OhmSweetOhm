// EmotionContextComparisonView.swift
// 로컬 규칙과 Apple Intelligence 문맥 판단을 선택하고 실제 입력·출력·표정 전달 결과를 비교합니다.
// 모델 결과와 화면의 표정 적용은 별도 단계입니다. 같은 요청 번호의 진단 기록과 최종 표정 상태를 함께 보여 줍니다.
// 이 화면의 발화·문맥 기록은 앱 메모리에만 있으며 새 대화를 시작하면 비교 기록과 대화 문맥을 초기화합니다.

import SwiftUI

struct EmotionContextComparisonView: View {
    @ObservedObject var reasoner: AppleEmotionReasoner
    @ObservedObject var intelligence: EmotionIntelligenceController
    @ObservedObject var presentation: EmotionPresentationController
    @ObservedObject var speech: GreetingSpeechController
    let onModeChanged: (AppleEmotionReasoner.Mode) -> Void
    let onClassifierChanged: (SpeechClassifierModel) -> Void
    let onNewConversation: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("반응 방식") {
                    Picker("모드", selection: Binding(get: { reasoner.mode }, set: onModeChanged)) {
                        ForEach(AppleEmotionReasoner.Mode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("context-reaction-mode")
                    if reasoner.mode == .createML {
                        Picker("Create ML 모델", selection: Binding(
                            get: { reasoner.speechClassifierModel }, set: onClassifierChanged)) {
                            ForEach(SpeechClassifierModel.allCases) { model in
                                Text(model.title).tag(model)
                            }
                        }
                        .accessibilityIdentifier("create-ml-model-selection")
                    }
                    Text(reasoner.availabilityMessage)
                        .accessibilityIdentifier("context-model-availability")
                    Button("모델 준비 상태 다시 확인", action: reasoner.refreshAvailability)
                    Text("Apple AI와 Create ML은 일반 이야기의 감정을 모델로 판단합니다. Create ML은 확정된 발화의 명시적인 감정 표현을 우선합니다. 직접 상호작용과 제스처는 기존 규칙을 사용해요.")
                        .font(.caption)
                    Button("새 대화 시작", action: onNewConversation)
                        .accessibilityIdentifier("context-new-conversation")
                }

                Section("발화 → 감정 출력 시간") {
                    value("최근 출력", intelligence.latestOutputDescription)
                    if let timing = intelligence.latestFeedbackTiming {
                        Text(timing.outputSummary)
                            .font(.callout.monospacedDigit())
                            .accessibilityIdentifier("speech-to-emotion-latency")
                    } else {
                        Text("이야기를 하면 감정 결과를 받은 뒤 초 단위 시간이 나타납니다.")
                    }
                    Text("발화 시작 기준에는 말한 길이가 포함됩니다. 반응 지연은 ‘말끝 → 감정 출력’을 확인하세요. 음성 시작·끝은 마이크 활동 감지 추정값이며, 감정 출력은 앱이 판단 결과를 받은 시점입니다.")
                        .font(.caption).foregroundStyle(.secondary)
                }

                Section("지금 인식하고 표시하는 내용") {
                    value("인식된 말", speech.recognizedText)
                    value("최근 발화", intelligence.heardUtterance)
                    value("발화 확정 상태", speech.completionStatus)
                    value("판단 상태", intelligence.status)
                    value("판단 시간", intelligence.listeningTimingStatus)
                    value("기본 표정", presentation.displayedEmotion.modelName)
                    value("경청 표정", presentation.listeningEmotion?.modelName ?? "없음")
                    value("표정 적용 상태", presentation.listeningReactionStatus)
                    if let requestID = presentation.lastPresentedListeningRequestID {
                        value("최근 경청 표정 반영 요청", "#\(requestID)")
                    }
                    if let message = speech.message {
                        Text(message).foregroundStyle(.secondary)
                    }
                }

                Section("모델 최근 판단 · 최대 8건") {
                    if reasoner.evaluations.isEmpty {
                        Text("모델 모드에서 이야기하면 입력과 판단 결과가 나타납니다. 로컬 모드는 모델을 호출하지 않아요.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(reasoner.evaluations) { evaluation in
                        evaluationRow(evaluation)
                    }
                }

                Section("같은 이야기로 비교해 보세요") {
                    Text("오늘 발표하다가 말을 잊었어. 근데 친구들이 괜찮다고 해줘서 지금은 마음이 놓였어.")
                    Text("오늘 정말 좋았는데… 사실은 하나도 안 좋았어.")
                    Text("친구가 화났대. 나는 그냥 그 얘기를 듣고 있었어.")
                    Text("슬픈 영화를 봤는데 나는 재밌었어.")
                    Text("모드를 바꾸거나 새 대화를 시작하면 이전 대화 문맥을 초기화합니다. 같은 이야기를 각각 말해 결과와 대기 시간을 비교하세요.")
                        .font(.caption)
                }
            }
            .textSelection(.enabled)
            .navigationTitle("문맥 비교")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("완료") { dismiss() }
                }
            }
            .task { reasoner.refreshAvailability() }
        }
    }

    private func value(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            if text.isEmpty {
                Text("아직 없음")
            } else {
                Text(text)
            }
        }
    }

    private func evaluationRow(_ evaluation: AppleEmotionReasoner.Evaluation) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("요청 #\(evaluation.requestID ?? 0)").font(.headline)
                Spacer()
                Text(evaluation.startedAt, style: .time).font(.caption)
            }
            value("이전 확정 발화", evaluation.input.historyDescription)
            value("판단한 현재 문장", evaluation.input.utterance)
            value("새로 추가된 구간", evaluation.input.latestSegment ?? "")
            Text(evaluation.input.speechFinal ? "앱에서 확정한 발화" : "진행 중인 발화")
                .font(.caption)
            if let judgment = evaluation.judgment {
                value("모델 선택", "\(judgment.state.rawValue) · \(judgment.emotion.modelName)")
                value("현재 문장의 판단 근거", judgment.evidence)
                if !judgment.explanation.isEmpty {
                    value("모델의 짧은 설명", judgment.explanation)
                } else {
                    Text("간결 출력 · 속도를 위해 판단 이유 문장 생성 생략")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            value("모델 처리 결과", evaluation.outcome)
            if let elapsed = evaluation.elapsed {
                Text(String(format: "모델 판단 %.2f초", elapsed)).font(.caption.monospacedDigit())
            }
            if let trace = intelligence.diagnosticTraces.first(where: { $0.id == evaluation.requestID }) {
                if let timing = trace.feedbackTiming {
                    value("발화 → 감정 출력 실측", timing.outputSummary)
                }
                value("표정 전달 검사", trace.outcome ?? trace.phase.rawValue)
            }
            Text("모델의 판단과 실제 화면 표정은 다를 수 있어요. 화면 적용·보류 상태는 위의 ‘지금 인식하고 표시하는 내용’에서 확인하세요.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
    }
}
