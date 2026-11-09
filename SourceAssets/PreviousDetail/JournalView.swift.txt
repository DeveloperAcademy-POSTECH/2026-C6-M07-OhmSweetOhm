import SwiftUI
import PhotosUI

private enum JournalLayout {
    static let panelInsets = EdgeInsets(top: 208, leading: 14, bottom: 12, trailing: 14)
    static let orbSize: CGFloat = 166
    static let orbCenterY: CGFloat = 148
    static let heroHeight: CGFloat = 246
}

/// Presentation only: the owning app supplies memories, mission results and heard phrases.
struct JournalView: View {
    @ObservedObject var store: MemoryStore
    let memoryID: String
    @Environment(\.dismiss) private var dismiss
    @State private var primaryPhoto: PhotosPickerItem?
    @State private var missionPhoto: PhotosPickerItem?
    @State private var importing = false
    @State private var photoError: String?
    private var memory: Memory? { store.memories.first(where: { $0.id == memoryID }) }

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                navigationHeader
                if let memory {
                    ZStack(alignment: .top) {
                        journalPanel(memory)
                            .frame(maxWidth: 620)
                            .padding(JournalLayout.panelInsets)
                        hero(memory).zIndex(1).allowsHitTesting(false)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ContentUnavailableView("기억을 찾을 수 없어요", systemImage: "sparkles",
                                           description: Text("수납장으로 돌아가 다른 구슬을 살펴봐 주세요."))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background {
                GeometryReader { background in
                    Image("JournalCloseBackdrop").resizable().scaledToFill()
                        .frame(width: background.size.width, height: background.size.height).clipped()
                }.ignoresSafeArea()
            }
        }
        .foregroundStyle(Palette.ink)
        .toolbar(.hidden, for: .navigationBar)
        .task(id: primaryPhoto) {
            if let primaryPhoto { await importPhoto(primaryPhoto, mission: false) }
        }
        .task(id: missionPhoto) {
            if let missionPhoto { await importPhoto(missionPhoto, mission: true) }
        }
        .alert("사진을 넣지 못했어요", isPresented: Binding(get: { photoError != nil }, set: { if !$0 { photoError = nil } })) {
            Button("확인") { photoError = nil }
        } message: { Text(photoError ?? "") }
    }

    private var navigationHeader: some View {
        HStack {
            PageIconButton(symbol: "chevron.left", label: "이전 화면으로 돌아가기",
                           identifier: "closeJournal", fill: Palette.cream) { dismiss() }
            Spacer()
        }
        .overlay {
            journalHeading.allowsHitTesting(false)
        }
        .padding(.horizontal, AppLayout.pageInset).padding(.vertical, 8)
    }

    private var previewsNotes: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("--preview-journal-notes")
        #else
        false
        #endif
    }

    private func hero(_ memory: Memory) -> some View {
        GeometryReader { geometry in
            OrbView(memory: memory, showsSpecialBadge: false)
                .frame(width: JournalLayout.orbSize, height: JournalLayout.orbSize)
                .position(x: geometry.size.width * 0.50, y: JournalLayout.orbCenterY)
        }
        .frame(height: JournalLayout.heroHeight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(memory.isSpecial ? "양파카와 함께 위시를 이룬 특별 구슬" : "양파카와 함께한 시간을 담은 기억 구슬")
    }

    private func journalPanel(_ memory: Memory) -> some View {
        ScrollView {
            journal(memory)
        }
        .defaultScrollAnchor(previewsNotes ? .bottom : .top)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color(red: 1, green: 0.985, blue: 0.96))
        .clipShape(RoundedRectangle(cornerRadius: AppLayout.cornerRadius))
        .overlay(RoundedRectangle(cornerRadius: AppLayout.cornerRadius).stroke(Palette.ink.opacity(0.10), lineWidth: 1))
        .background {
            RoundedRectangle(cornerRadius: AppLayout.cornerRadius).fill(Palette.cream.opacity(0.7))
                .rotationEffect(.degrees(-1.3)).padding(.horizontal, 3).offset(y: -7)
        }
        .shadow(color: Palette.ink.opacity(0.07), radius: 12, y: 5)
    }

    private func journal(_ memory: Memory) -> some View {
        VStack(alignment: .leading, spacing: AppLayout.sectionSpacing) {
            VStack(spacing: 13) {
                Text(memory.title).font(.system(size: 21, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                journalDate(memory)
            }.frame(maxWidth: .infinity)
            Text(memory.note).font(.system(size: 16, weight: .medium, design: .rounded))
                .lineSpacing(8).fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            photoAlbum(memory)
            if importing {
                ProgressView("사진을 담고 있어요").font(.caption).tint(Palette.orange)
                    .frame(maxWidth: .infinity)
            }
            if memory.isSpecial { completedWish(memory) }
            let keywords = memory.keywords ?? (memory.isExample ? ["첫 만남", "지구인", "손 흔들기"] : [])
            if !keywords.isEmpty {
                separator
                VStack(alignment: .leading, spacing: 13) {
                    sectionTitle("이날의 키워드", symbol: "tag")
                    JournalPhraseLayout(spacing: 8) {
                        ForEach(Array(keywords.enumerated()), id: \.offset) { _, keyword in
                            Text(keyword).font(.system(size: 13, weight: .semibold, design: .rounded))
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, 13).padding(.vertical, 9)
                                .background(Palette.cream, in: Capsule())
                        }
                    }
                }
            }
            if let phrases = memory.heardPhrases, !phrases.isEmpty {
                separator
                VStack(alignment: .leading, spacing: 13) {
                    sectionTitle("지구인이 나한테 한 말", symbol: "quote.bubble")
                    JournalPhraseLayout(spacing: 8) {
                        ForEach(Array(phrases.enumerated()), id: \.offset) { _, phrase in
                            Text("“\(phrase)”").font(.system(size: 13, weight: .medium, design: .rounded))
                                .padding(.horizontal, 13).padding(.vertical, 9)
                                .background(Palette.cream.opacity(0.65), in: Capsule())
                        }
                    }
                }
            }

        }
        .padding(AppLayout.contentInset)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var journalHeading: some View {
        Text("양파카의 구슬")
            .font(AppLayout.pageTitle)
    }
    private func journalDate(_ memory: Memory) -> some View {
        Text(memory.date, format: .dateTime.year().month(.wide).day().weekday(.wide))
            .font(.system(size: 14, weight: .medium, design: .rounded))
            .foregroundStyle(Palette.ink.opacity(0.65))
    }

    private func photoAlbum(_ memory: Memory) -> some View {
        Group {
            if memory.isSpecial {
                GeometryReader { geometry in
                    let width = geometry.size.width
                    let photoWidth = width * 0.57
                    ZStack {
                        photoPicker(memory, mission: false)
                            .frame(width: photoWidth, height: photoWidth / 0.82)
                            .rotationEffect(.degrees(-8))
                            .position(x: width * 0.29, y: geometry.size.height * 0.53)
                        photoPicker(memory, mission: true)
                            .frame(width: photoWidth, height: photoWidth / 0.82)
                            .rotationEffect(.degrees(4))
                            .position(x: width * 0.71, y: geometry.size.height * 0.49)
                        photoTape.frame(width: 70, height: 13)
                            .rotationEffect(.degrees(-9))
                            .position(x: width * 0.54, y: 12)
                    }
                }
                .aspectRatio(1.23, contentMode: .fit)
                .padding(.vertical, 6)
            } else {
                photoPicker(memory, mission: false)
                    .aspectRatio(0.82, contentMode: .fit)
                    .frame(maxWidth: 220)
                    .overlay(alignment: .top) {
                        photoTape.frame(width: 60, height: 13).offset(y: -5)
                    }
                    .rotationEffect(.degrees(-5))
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
            }
        }
    }

    private var photoTape: some View {
        RoundedRectangle(cornerRadius: 2)
            .fill(Color(red: 1, green: 0.82, blue: 0.56).opacity(0.85))
            .allowsHitTesting(false).accessibilityHidden(true)
    }

    private func photoPicker(_ memory: Memory, mission: Bool) -> some View {
        PhotosPicker(selection: mission ? $missionPhoto : $primaryPhoto,
                     matching: .images, preferredItemEncoding: .automatic) {
            ZStack {
                Color.white
                Group {
                    if let image = photoImage(memory, mission: mission) {
                        GeometryReader { geometry in
                            Image(uiImage: image).resizable().scaledToFill()
                                .frame(width: geometry.size.width, height: geometry.size.height).clipped()
                        }
                    } else {
                        Rectangle().fill(Palette.cream)
                            .overlay(Image(systemName: "photo.badge.plus")
                                .font(.system(size: 25, weight: .light)).foregroundStyle(Palette.ink.opacity(0.35)))
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 3)).padding(5)
            }
            .clipShape(RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(Palette.ink.opacity(0.06), lineWidth: 1))
            .shadow(color: Palette.ink.opacity(0.13), radius: 7, y: 5)
        }
        .buttonStyle(.plain).disabled(importing)
        .accessibilityLabel(mission ? "위시를 이룬 순간 사진 선택" : "구슬 사진 선택")
        .accessibilityIdentifier(mission ? "missionPhotoPicker" : "orbPhotoPicker")
    }

    private func photoImage(_ memory: Memory, mission: Bool) -> UIImage? {
        if mission { return memory.missionPhotoFilename.flatMap { MemoryPhotoStorage.image(filename: $0) } }
        return MemoryPhotoStorage.image(for: memory)
    }
    private func completedWish(_ memory: Memory) -> some View {
        HStack(spacing: 12) {
            Image("CompletedWishlist").resizable().scaledToFit()
                .frame(width: 58, height: 58).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("성공한 위시리스트").font(.system(size: 11, weight: .bold)).foregroundStyle(Palette.orange)
                Text(memory.completedWishTitle ?? WarpWish.all.first(where: { $0.id == memory.response })?.title ?? "함께 해낸 작은 경험")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
            }
            Spacer(minLength: 0)
        }
        .padding(13).background(Palette.cream, in: RoundedRectangle(cornerRadius: 18))
    }
    private var separator: some View {
        Rectangle().fill(Palette.ink.opacity(0.08)).frame(height: 1)
    }
    private func sectionTitle(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol).font(.system(size: 15, weight: .bold, design: .rounded))
    }
    @MainActor private func importPhoto(_ item: PhotosPickerItem, mission: Bool) async {
        guard !importing else { return }
        importing = true
        defer { importing = false }
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                throw MemoryPhotoStorage.PhotoError.unreadable
            }
            try Task.checkCancellation()
            let oldFilename = mission ? memory?.missionPhotoFilename : memory?.photoFilename
            let filename = try MemoryPhotoStorage.save(data)
            if store.setPhoto(filename: filename, for: memoryID, mission: mission) {
                if let oldFilename { MemoryPhotoStorage.remove(oldFilename) }
            } else {
                MemoryPhotoStorage.remove(filename)
                throw MemoryPhotoStorage.PhotoError.unavailableMemory
            }
        } catch is CancellationError { }
        catch { photoError = error.localizedDescription }
    }
}

/// Content-sized quote chips; flows to the next row without horizontal scrolling.
private struct JournalPhraseLayout: Layout {
    var spacing: CGFloat
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(width: proposal.width ?? 320, subviews: subviews).size
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(width: bounds.width, subviews: subviews)
        for (index, point) in result.points.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y),
                                 proposal: ProposedViewSize(width: result.sizes[index].width, height: result.sizes[index].height))
        }
    }
    private func arrange(width: CGFloat, subviews: Subviews) -> (size: CGSize, points: [CGPoint], sizes: [CGSize]) {
        let width = max(1, width)
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        var points: [CGPoint] = [], sizes: [CGSize] = []
        for view in subviews {
            let size = view.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0 && x + size.width > width {
                x = 0; y += rowHeight + spacing; rowHeight = 0
            }
            points.append(CGPoint(x: x, y: y)); sizes.append(size)
            x += size.width + spacing; rowHeight = max(rowHeight, size.height)
        }
        return (CGSize(width: width, height: y + rowHeight), points, sizes)
    }
}
