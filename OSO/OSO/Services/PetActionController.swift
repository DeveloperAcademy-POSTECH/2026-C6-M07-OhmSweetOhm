import Combine
import Foundation

@MainActor
final class PetActionController: ObservableObject {
    @Published private(set) var currentAction: PetAction?
    private var resetTask: Task<Void, Never>?

    func perform(_ action: PetAction, duration: TimeInterval = 1.2) {
        resetTask?.cancel()
        currentAction = action

        resetTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled, self?.currentAction == action else { return }
            self?.currentAction = nil
        }
    }
}
