import ARKit
import SceneKit
import SwiftUI
import UIKit
import Vision

extension ARCameraView.Coordinator {
    func moveSheepToTrainingWaitPosition() {
        guard
            let sceneView,
            let sheepContainer,
            let frame = sceneView.session.currentFrame
        else { return }

        stopTrainingWait()
        stopRoaming()

        let waitPoint = CGPoint(
            x: sceneView.bounds.width * 0.34,
            y: sceneView.bounds.height * 0.52
        )
        let raycastTarget = sceneView.raycastQuery(
            from: waitPoint,
            allowing: .existingPlaneGeometry,
            alignment: .horizontal
        ).flatMap { query in
            sceneView.session.raycast(query).first(where: { result in
                guard let placementPlaneIdentifier else { return true }
                return result.anchor?.identifier == placementPlaneIdentifier
            })
        }

        let target: simd_float4x4
        if let raycastTarget {
            target = uprightFacingTransform(
                position: raycastTarget.worldTransform.columns.3,
                cameraPosition: frame.camera.transform.columns.3
            )
        } else if let homeTransform {
            target = uprightFacingTransform(
                position: homeTransform.columns.3,
                cameraPosition: frame.camera.transform.columns.3
            )
        } else {
            return
        }

        // Show the book on the recognized floor as soon as the paw button
        // is tapped; the sheep can arrive beside it afterward.
        placeTrainingBook(beside: target)
        isWaitingAtTrainingMenu = false
        isRoamingWalking = true
        setWalking(true)
        let distance = simd_distance(
            sheepContainer.presentation.simdPosition,
            SIMD3<Float>(
                target.columns.3.x,
                target.columns.3.y,
                target.columns.3.z
            )
        )
        let duration = min(3.0, max(1.4, TimeInterval(distance / 0.22)))
        walkSheep(to: target, duration: duration)

        trainingWaitTask = Task { @MainActor [weak self] in
            guard let self else { return }
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled,
                  isTrainingMenuPresentedRequested else { return }

            isRoamingWalking = false
            isWaitingAtTrainingMenu = true
            setWalking(isWalkingRequested)
            playCuriousLook()
            trainingWaitTask = nil
        }
    }
    func stopTrainingWait() {
        trainingWaitTask?.cancel()
        trainingWaitTask = nil
        trainingBookTimeoutTask?.cancel()
        trainingBookTimeoutTask = nil
        isWaitingAtTrainingMenu = false
        isRoamingWalking = false
        foldTrainingBook()
        setWalking(isWalkingRequested)
    }
    func placeTrainingBook(beside sheepTransform: simd_float4x4) {
        guard let sceneView else { return }

        trainingBookTimeoutTask?.cancel()
        trainingBookNode?.removeFromParentNode()

        let book = SCNNode()
        book.name = "ARTrainingBook"

        let cover = SCNBox(
            width: 0.32,
            height: 0.012,
            length: 0.21,
            chamferRadius: 0.012
        )
        let coverMaterial = SCNMaterial()
        coverMaterial.lightingModel = .physicallyBased
        coverMaterial.diffuse.contents = UIColor(
            red: 0.96,
            green: 0.43,
            blue: 0.18,
            alpha: 1
        )
        coverMaterial.roughness.contents = 0.72
        cover.materials = [coverMaterial]
        let coverNode = SCNNode(geometry: cover)
        coverNode.position.y = 0.008
        book.addChildNode(coverNode)

        let pages = SCNBox(
            width: 0.30,
            height: 0.010,
            length: 0.195,
            chamferRadius: 0.010
        )
        let pageMaterial = SCNMaterial()
        pageMaterial.lightingModel = .physicallyBased
        pageMaterial.diffuse.contents = UIColor(
            red: 1,
            green: 0.97,
            blue: 0.87,
            alpha: 1
        )
        pageMaterial.roughness.contents = 0.92
        pages.materials = [pageMaterial]
        let pagesNode = SCNNode(geometry: pages)
        pagesNode.position.y = 0.019
        book.addChildNode(pagesNode)

        let label = SCNPlane(width: 0.27, height: 0.165)
        label.cornerRadius = 0.008
        let labelMaterial = SCNMaterial()
        labelMaterial.diffuse.contents = trainingBookCoverImage()
        labelMaterial.isDoubleSided = true
        labelMaterial.lightingModel = .constant
        label.materials = [labelMaterial]
        let labelNode = SCNNode(geometry: label)
        labelNode.eulerAngles.x = -.pi / 2
        labelNode.position.y = 0.025
        book.addChildNode(labelNode)

        var bookTransform = sheepTransform
        let localOffset = SIMD4<Float>(0.35, 0, 0.04, 1)
        bookTransform.columns.3 = simd_mul(sheepTransform, localOffset)
        book.simdTransform = bookTransform
        book.opacity = 1
        book.scale = SCNVector3(0.82, 0.82, 0.82)
        sceneView.scene.rootNode.addChildNode(book)
        trainingBookNode = book
        addTrainingActionButtons(to: book)

        let appear = SCNAction.group([
            .scale(to: 1, duration: 0.20),
            .moveBy(x: 0, y: 0.018, z: 0, duration: 0.20)
        ])
        appear.timingMode = .easeOut
        book.runAction(appear, forKey: "trainingBookAppear")
        scheduleTrainingBookTimeout()
    }
    func scheduleTrainingBookTimeout() {
        trainingBookTimeoutTask?.cancel()
        trainingBookTimeoutTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(10))
            guard
                !Task.isCancelled,
                let self,
                isTrainingMenuPresentedRequested
            else { return }

            trainingBookTimeoutTask = nil
            foldTrainingBook()
            onTrainingMenuDismissRequested?()
        }
    }
    func foldTrainingBook() {
        trainingBookTimeoutTask?.cancel()
        trainingBookTimeoutTask = nil
        guard let book = trainingBookNode else { return }
        trainingBookNode = nil

        let buttons = book.childNodes.filter {
            $0.name?.hasPrefix("TrainingAction:") == true
        }
        for (index, button) in buttons.enumerated() {
            button.removeAction(forKey: "trainingActionPop")
            let delay = SCNAction.wait(duration: Double(index) * 0.025)
            let tuck = SCNAction.group([
                .move(to: SCNVector3(0, 0.045, 0), duration: 0.18),
                .scale(to: 0.02, duration: 0.18),
                .fadeOut(duration: 0.13)
            ])
            tuck.timingMode = .easeIn
            button.runAction(.sequence([delay, tuck]))
        }

        let closeDelay = SCNAction.wait(duration: 0.24)
        let close = SCNAction.group([
            .scale(to: 0.12, duration: 0.24),
            .fadeOut(duration: 0.20),
            .moveBy(x: 0, y: -0.018, z: 0, duration: 0.22)
        ])
        close.timingMode = .easeIn
        book.runAction(
            .sequence([closeDelay, close, .removeFromParentNode()]),
            forKey: "trainingBookFold"
        )
    }
    func addTrainingActionButtons(to book: SCNNode) {
        let angles: [Float] = [65, 32, 0, -32, -65]

        for (index, action) in PetCamTrainingAction.allCases.enumerated() {
            let plane = SCNPlane(width: 0.31, height: 0.092)
            plane.cornerRadius = 0.046
            let material = SCNMaterial()
            material.diffuse.contents = trainingActionButtonImage(title: action.title)
            material.lightingModel = .constant
            material.isDoubleSided = true
            material.writesToDepthBuffer = false
            plane.materials = [material]

            let button = SCNNode(geometry: plane)
            button.name = "TrainingAction:\(action.rawValue)"
            button.renderingOrder = 80
            button.constraints = [SCNBillboardConstraint()]

            let radians = angles[index] * .pi / 180
            let target = SCNVector3(
                -0.28 + (cos(radians) * 0.38),
                0.48 + (sin(radians) * 0.38),
                0.025
            )
            button.position = SCNVector3(0, 0.045, 0)
            button.scale = SCNVector3(0.02, 0.02, 0.02)
            button.opacity = 0
            book.addChildNode(button)

            let delay = SCNAction.wait(duration: 0.20 + (Double(index) * 0.075))
            let pop = SCNAction.group([
                .move(to: target, duration: 0.38),
                .scale(to: 1, duration: 0.34),
                .fadeIn(duration: 0.20)
            ])
            pop.timingMode = .easeOut
            let settle = SCNAction.sequence([
                .scale(to: 1.07, duration: 0.10),
                .scale(to: 1, duration: 0.12)
            ])
            button.runAction(
                .sequence([delay, pop, settle]),
                forKey: "trainingActionPop"
            )
        }
    }
    func trainingActionButtonImage(title: String) -> UIImage {
        let size = CGSize(width: 620, height: 184)
        return UIGraphicsImageRenderer(size: size).image { context in
            let bounds = CGRect(origin: .zero, size: size).insetBy(dx: 7, dy: 7)
            let path = UIBezierPath(roundedRect: bounds, cornerRadius: 88)
            UIColor.white.withAlphaComponent(0.90).setFill()
            path.fill()
            UIColor.white.setStroke()
            path.lineWidth = 7
            path.stroke()

            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            paragraph.lineBreakMode = .byClipping
            (title as NSString).draw(
                in: CGRect(x: 34, y: 54, width: 552, height: 76),
                withAttributes: [
                    .font: UIFont.systemFont(ofSize: 48, weight: .bold),
                    .foregroundColor: UIColor(white: 0.24, alpha: 1),
                    .paragraphStyle: paragraph
                ]
            )
        }
    }
    @objc
    func handleSceneTap(_ recognizer: UITapGestureRecognizer) {
        guard
            isTrainingMenuPresentedRequested,
            let sceneView
        else { return }

        let location = recognizer.location(in: sceneView)
        guard let hit = sceneView.hitTest(location).first(where: { result in
            trainingAction(from: result.node) != nil
        }), let action = trainingAction(from: hit.node) else { return }

        hit.node.runAction(
            .sequence([
                .scale(to: 0.90, duration: 0.07),
                .scale(to: 1.06, duration: 0.09)
            ])
        )
        foldTrainingBook()
        onTrainingActionTapped?(action)
    }
    func trainingAction(from node: SCNNode) -> PetCamTrainingAction? {
        var candidate: SCNNode? = node
        while let current = candidate {
            if let name = current.name,
               name.hasPrefix("TrainingAction:"),
               let action = PetCamTrainingAction(
                   rawValue: String(name.dropFirst("TrainingAction:".count))
               ) {
                return action
            }
            candidate = current.parent
        }
        return nil
    }
    func trainingBookCoverImage() -> UIImage {
        let size = CGSize(width: 540, height: 330)
        return UIGraphicsImageRenderer(size: size).image { context in
            UIColor(
                red: 1,
                green: 0.98,
                blue: 0.91,
                alpha: 1
            ).setFill()
            context.fill(CGRect(origin: .zero, size: size))

            UIColor.black.withAlphaComponent(0.10).setStroke()
            context.cgContext.setLineWidth(3)
            context.cgContext.move(to: CGPoint(x: size.width / 2, y: 18))
            context.cgContext.addLine(to: CGPoint(x: size.width / 2, y: size.height - 18))
            context.cgContext.strokePath()

            let symbol = UIImage(
                systemName: "pawprint.fill",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 78, weight: .bold)
            )?.withTintColor(
                UIColor(red: 0.96, green: 0.43, blue: 0.18, alpha: 1),
                renderingMode: .alwaysOriginal
            )
            symbol?.draw(in: CGRect(x: 96, y: 78, width: 92, height: 92))

            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            ("훈련 노트" as NSString).draw(
                in: CGRect(x: 286, y: 117, width: 220, height: 70),
                withAttributes: [
                    .font: UIFont.systemFont(ofSize: 42, weight: .bold),
                    .foregroundColor: UIColor(white: 0.22, alpha: 1),
                    .paragraphStyle: paragraph
                ]
            )
        }
    }
}
