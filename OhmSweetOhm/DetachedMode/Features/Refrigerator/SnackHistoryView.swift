import SwiftUI

struct SnackHistoryView: View {
    /// Nil shows today's cards plus the list of previous days.
    var day: Date? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(\.calendar) private var calendar
    @EnvironmentObject private var seedStore: SeedStore
    @AppStorage(AppPreferences.yampacaNameKey) private var petName = AppPreferences.defaultPetName

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let days = SnackHistory.days(from: seedStore.seeds, calendar: calendar)
            let shownDate = day ?? context.date
            let records = days.first { calendar.isDate($0.date, inSameDayAs: shownDate) }?.seeds ?? []
            VStack(spacing: 16) {
                header
                ScrollView {
                    LazyVStack(spacing: 22) {
                        if let error = seedStore.storageError {
                            Text(error).font(.caption).foregroundStyle(.white)
                        }
                        if records.isEmpty {
                            emptyDay
                        } else {
                            ForEach(records) { seed in
                                SnackHistoryCard(seed: seed, isToday: calendar.isDate(shownDate, inSameDayAs: context.date))
                            }
                        }
                        if day == nil {
                            let previous = days.filter { !calendar.isDate($0.date, inSameDayAs: context.date) }
                            if !previous.isEmpty { previousDays(previous, now: context.date) }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                    .padding(.bottom, 32)
                }
                .scrollIndicators(.hidden)
            }
        }
        .background {
            LinearGradient(colors: [Colors.Orange.start, Colors.Orange.end],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()
        }
        .toolbar(.hidden, for: .navigationBar)
        .preferredColorScheme(.light)
        .accessibilityIdentifier(day == nil ? "snack-history-screen" : "snack-history-day-screen")
    }

    private var header: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Colors.Text.secondary)
                    .frame(width: 44, height: 44)
                    .background(Colors.speechBackground, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(day == nil ? "홈으로 돌아가기" : "전체 간식 기록으로 돌아가기")
            Spacer(minLength: 4)
            Text(day.map(historyDate) ?? "\(AppPreferences.normalizedPetName(petName))의 간식 기록")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Colors.Text.onColor)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 4)
            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }

    private var emptyDay: some View {
        VStack(spacing: 12) {
            Image(systemName: "fork.knife.circle")
                .font(.system(size: 36))
                .accessibilityHidden(true)
            Text(day == nil ? "오늘은 아직 먹은 간식이 없어요" : "이날 먹은 간식이 없어요")
                .font(.system(size: 17, weight: .bold))
            Text("간식을 주면 함께 나눈 이야기가\n여기에 차곡차곡 남아요.")
                .font(.system(size: 14))
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(Colors.Text.secondary)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .padding(.horizontal, 20)
        .background(Colors.hintBackground, in: RoundedRectangle(cornerRadius: 28))
    }

    private func previousDays(_ days: [SnackHistoryDay], now: Date) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(days) { group in
                NavigationLink { SnackHistoryView(day: group.date) } label: {
                    HStack(spacing: 12) {
                        Text(calendar.isDate(group.date, inSameDayAs: calendar.date(byAdding: .day, value: -1, to: now)!)
                             ? "어제" : historyDate(group.date))
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(Colors.Text.secondary)
                        Spacer(minLength: 8)
                        ForEach([SnackKind.carrot, .onion, .hay], id: \.self) { snack in
                            let count = group.count(of: snack)
                            if count > 0 {
                                Image(snack.assetName)
                                    .resizable().scaledToFit()
                                    .frame(width: 34, height: 34)
                                    .overlay(alignment: .bottomTrailing) {
                                        if count > 1 {
                                            Text("x\(count)")
                                                .font(.system(size: 12, weight: .heavy, design: .rounded))
                                                .foregroundStyle(Colors.Orange.main)
                                                .padding(.horizontal, 2)
                                                .background(.white.opacity(0.9), in: Capsule())
                                                .offset(x: 6, y: 3)
                                        }
                                    }
                            }
                        }
                    }
                    .frame(minHeight: 58)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(historyDate(group.date)), \(summary(group))")
                .accessibilityHint("눌러서 이날 먹은 간식과 이야기를 확인해요")
                .accessibilityIdentifier("snack-history-day-link")
                if group.id != days.last?.id { HistoryDashedLine() }
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 10)
        .background(Colors.hintBackground, in: RoundedRectangle(cornerRadius: 24))
    }

    private func summary(_ day: SnackHistoryDay) -> String {
        SnackKind.allCases.compactMap { snack in
            let count = day.count(of: snack)
            return count > 0 ? "\(snack.title) \(count)개" : nil
        }.joined(separator: ", ")
    }
}

private struct SnackHistoryCard: View {
    let seed: Seed
    let isToday: Bool
    @Environment(\.calendar) private var calendar

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 17, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
                Image(seed.snack.assetName)
                    .resizable().scaledToFit()
                    .frame(width: 56, height: 56)
                    .accessibilityHidden(true)
                Spacer(minLength: 0)
            }
            HistoryDashedLine()
            Text("\(historyDate(seed.occurredAt))에 만들어졌어요")
                .font(.system(size: 13, weight: .medium))
                .padding(.trailing, 90)
            HistoryDashedLine()
            Text(FeedingMemoryContent.text(for: seed))
                .font(Fonts.evidence(size: 18))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.trailing, 140)
            HistoryDashedLine()
            Spacer(minLength: 30)
        }
        .foregroundStyle(Colors.Text.secondary)
        .padding(.horizontal, 24)
        .padding(.top, 20)
        .padding(.bottom, 18)
        .frame(maxWidth: .infinity, minHeight: 230, alignment: .topLeading)
        .background(Colors.hintBackground)
        .overlay(alignment: .bottomTrailing) {
            Image(FeedingMemoryContent.artwork(for: seed.emotion))
                .resizable().scaledToFit()
                .frame(width: 165, height: 165, alignment: .bottom)
                .offset(x: 5, y: 8)
                .allowsHitTesting(false)
                .accessibilityLabel("그때의 감정: \(seed.emotion.modelName)")
        }
        .clipShape(RoundedRectangle(cornerRadius: 28))
        .shadow(color: Colors.Text.accent.opacity(0.30), radius: 0, x: 0, y: 8)
        .accessibilityIdentifier("eaten-snack-card")
    }

    private var title: String {
        if isToday { return "오늘 먹은 \(seed.snack.title)" }
        let date = seed.consumedAt ?? seed.occurredAt
        return "\(calendar.component(.day, from: date))일에 먹은 \(seed.snack.title)"
    }
}

private struct HistoryDashedLine: View {
    var body: some View {
        Rectangle()
            .fill(Colors.Text.tertiary.opacity(0.55))
            .frame(height: 1)
            .mask {
                GeometryReader { geometry in
                    Path { path in
                        path.move(to: .zero)
                        path.addLine(to: CGPoint(x: geometry.size.width, y: 0))
                    }
                    .stroke(style: StrokeStyle(lineWidth: 2, dash: [3, 4]))
                }
            }
            .accessibilityHidden(true)
    }
}

private func historyDate(_ date: Date) -> String {
    date.formatted(.dateTime.month(.wide).day().locale(Locale(identifier: "ko_KR")))
}

#Preview {
    NavigationStack { SnackHistoryView() }
        .environmentObject(SeedStore())
}
