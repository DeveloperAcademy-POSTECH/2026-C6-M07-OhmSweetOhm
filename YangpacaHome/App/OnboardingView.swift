import SwiftUI

struct OnboardingView: View {
    let completion: () -> Void
    @State private var page = 0
    var body: some View {
        VStack(spacing: 24) {
            HStack { Text("YANGPACA").font(.system(size: 11, weight: .bold)).tracking(3); Spacer(); Text("\(page + 1) / 3").font(.caption) }.padding(.top, 18)
            Spacer()
            Image("CharacterFallback").resizable().scaledToFit().frame(maxHeight: 290)
            VStack(spacing: 16) {
                Text(["낯선 세계에서, 너에게", "iPhone은 나의 번역기", "함께한 순간이 구슬로"][page])
                    .font(.system(size: 28, weight: .bold, design: .rounded)).multilineTextAlignment(.center)
                Text(["이세계에서 워프해 온 양파카.\n지구는 아직 모르지만, 너는 알고 싶어.", "iPhone을 양파카 하드웨어에 Attach하면\n양파카의 말이 너의 언어로 전해져요.", "Detach하면 10분 동안 기억을 담아요.\n홈에서 기억 구슬과 다음 워프의 소원을 만나세요."][page])
                    .font(.system(size: 15)).multilineTextAlignment(.center).lineSpacing(7)
            }
            if page == 1 {
                Text("실제 연결 시 카메라·마이크 권한이 필요해요.\n현재 체험 모드에서는 권한을 요청하지 않아요.").font(.system(size: 11)).opacity(0.6).multilineTextAlignment(.center)
            }
            Spacer()
            HStack(spacing: 7) { ForEach(0..<3) { i in Capsule().fill(i == page ? Palette.orange : Palette.ink.opacity(0.12)).frame(width: i == page ? 22 : 6, height: 6) } }
            Button { if page < 2 { page += 1 } else { completion() } } label: {
                Text(page == 2 ? "양파카의 세계로" : "다음").frame(maxWidth: .infinity).padding(18)
            }.buttonStyle(OrangeButton())
        }.padding(28).foregroundStyle(Palette.ink).background(Palette.cream)
    }
}
