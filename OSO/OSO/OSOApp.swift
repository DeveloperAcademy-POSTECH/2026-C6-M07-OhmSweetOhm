//
//  OSOApp.swift
//  OSO
//
//  Created by unsistty on 9/12/26.
//

import SwiftUI
import SwiftData

@main
struct OSOApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    private let modelContainer: ModelContainer
    @StateObject private var intimacyManager: IntimacyManager
    @StateObject private var petActionController: PetActionController
    @StateObject private var trainingManager: TrainingManager
    @StateObject private var walkSessionManager: WalkSessionManager

    init() {
        #if DEBUG
        TrainingMVPDiagnostics.validatePureRules()
        #endif

        do {
            let container = try ModelContainer(for: PetRelationshipState.self)
            let context = container.mainContext
            let descriptor = FetchDescriptor<PetRelationshipState>()

            if try context.fetchCount(descriptor) == 0 {
                context.insert(PetRelationshipState())
                try context.save()
            }

            modelContainer = container
            let intimacyManager = IntimacyManager(modelContext: context)
            let petActionController = PetActionController()
            let trainingManager = TrainingManager(
                intimacyManager: intimacyManager,
                petActionController: petActionController
            )
            _intimacyManager = StateObject(wrappedValue: intimacyManager)
            _petActionController = StateObject(wrappedValue: petActionController)
            _trainingManager = StateObject(wrappedValue: trainingManager)
            _walkSessionManager = StateObject(
                wrappedValue: WalkSessionManager(trainingManager: trainingManager)
            )
        } catch {
            fatalError("Unable to initialize relationship storage: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(intimacyManager)
                .environmentObject(petActionController)
                .environmentObject(trainingManager)
                .environmentObject(walkSessionManager)
        }
        .modelContainer(modelContainer)
    }
}
