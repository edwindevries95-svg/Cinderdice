import Foundation
import RealityKit
import AppKit

@MainActor
final class BoardScene {
    let rootEntity = Entity()
    let boardAnchor = Entity()
    let tilesContainer = Entity()
    let piecesContainer = Entity()
    let diceContainer = Entity()
    let atmosphereContainer = Entity()
    let cameraRig = Entity()
    
    private var tileEntities: [GridCoordinate: ModelEntity] = [:]
    private var highlightOverlays: [GridCoordinate: ModelEntity] = [:]
    private var hoverRingEntity: ModelEntity?
    /// The ash and dust particles alone, so they can be switched off without the lights (F5-123).
    private let particleEntity = Entity()
    
    private let assetFactory = ProceduralAssetFactory()
    private let interactionManager = TileInteractionManager()
    
    init() {
        TileMetadataComponent.registerComponent()
        setupHierarchy()
        buildPhysicalStonePlinth()
        buildAtmosphericParticlesAndLighting()
        setupFixedIsometricCamera()
    }
    
    private func setupHierarchy() {
        rootEntity.name = "CinderdiceRoot"
        boardAnchor.name = "FloatingTabletopBoard"
        tilesContainer.name = "Tiles10x10Container"
        piecesContainer.name = "PiecesContainer"
        diceContainer.name = "DiceContainer"
        atmosphereContainer.name = "ArcaneAtmosphere"
        
        rootEntity.addChild(atmosphereContainer)
        rootEntity.addChild(boardAnchor)
        boardAnchor.addChild(tilesContainer)
        boardAnchor.addChild(piecesContainer)
        boardAnchor.addChild(diceContainer)
        rootEntity.addChild(cameraRig)
    }
    
    // MARK: - Physical Tabletop Frame, Carved Plinth & Corner Pillars
    
    private func buildPhysicalStonePlinth() {
        let span = AppConfiguration.totalBoardSpan
        let frameMargin: Float = 0.14
        let outerSize = span + frameMargin * 2.0
        let plinthHeight = AppConfiguration.basePlinthThickness
        
        // 1. Recessed Dark Obsidian Sub-bed directly under tiles
        let bedMesh = MeshResource.generateBox(width: span + 0.02, height: 0.02, depth: span + 0.02)
        var bedMat = PhysicallyBasedMaterial()
        bedMat.baseColor = .init(tint: NSColor(red: 0.03, green: 0.03, blue: 0.04, alpha: 1.0))
        bedMat.roughness = .init(floatLiteral: 0.9)
        let bedEntity = ModelEntity(mesh: bedMesh, materials: [bedMat])
        bedEntity.position = SIMD3<Float>(0, -0.01, 0)
        boardAnchor.addChild(bedEntity)
        
        // 2. Main Heavy Carved Stone Plinth (gives clear physical thickness)
        let plinthMesh = MeshResource.generateBox(
            width: outerSize,
            height: plinthHeight,
            depth: outerSize,
            cornerRadius: 0.018
        )
        let plinthEntity = ModelEntity(mesh: plinthMesh, materials: [assetFactory.plinthStoneMaterial()])
        plinthEntity.position = SIMD3<Float>(0, -(plinthHeight / 2.0) - 0.015, 0)
        boardAnchor.addChild(plinthEntity)
        
        // 3. Stepped Lower Pedestal Base
        let lowerStepMesh = MeshResource.generateBox(
            width: outerSize * 0.92,
            height: 0.06,
            depth: outerSize * 0.92,
            cornerRadius: 0.012
        )
        let lowerStepEntity = ModelEntity(mesh: lowerStepMesh, materials: [assetFactory.plinthStoneMaterial()])
        lowerStepEntity.position = SIMD3<Float>(0, -plinthHeight - 0.04, 0)
        boardAnchor.addChild(lowerStepEntity)
        
        // 4. Muted Gold Arcane Inlay Trim along the stone border
        let trimThickness: Float = 0.008
        let trimSpan = span + 0.045
        let trimOffsets: [(SIMD3<Float>, SIMD3<Float>)] = [
            (SIMD3<Float>(trimSpan, trimThickness, trimThickness), SIMD3<Float>(0, 0.004, trimSpan / 2.0)),
            (SIMD3<Float>(trimSpan, trimThickness, trimThickness), SIMD3<Float>(0, 0.004, -trimSpan / 2.0)),
            (SIMD3<Float>(trimThickness, trimThickness, trimSpan), SIMD3<Float>(trimSpan / 2.0, 0.004, 0)),
            (SIMD3<Float>(trimThickness, trimThickness, trimSpan), SIMD3<Float>(-trimSpan / 2.0, 0.004, 0))
        ]
        for (size, pos) in trimOffsets {
            let trimMesh = MeshResource.generateBox(size: size, cornerRadius: 0.002)
            let trimEntity = ModelEntity(mesh: trimMesh, materials: [assetFactory.goldTrimMaterial()])
            trimEntity.position = pos
            boardAnchor.addChild(trimEntity)
        }
        
        // 5. Four Corner Architectural Mini-Pillars with Arcane Runic Crystals
        let cornerOffset = (outerSize / 2.0) - 0.055
        let corners: [SIMD3<Float>] = [
            SIMD3<Float>(-cornerOffset, 0, -cornerOffset),
            SIMD3<Float>( cornerOffset, 0, -cornerOffset),
            SIMD3<Float>(-cornerOffset, 0,  cornerOffset),
            SIMD3<Float>( cornerOffset, 0,  cornerOffset)
        ]
        
        var crystalMat = PhysicallyBasedMaterial()
        crystalMat.baseColor = .init(tint: NSColor(red: 0.45, green: 0.22, blue: 0.88, alpha: 0.9))
        crystalMat.emissiveColor = .init(color: NSColor(red: 0.55, green: 0.25, blue: 0.98, alpha: 1.0))
        crystalMat.emissiveIntensity = 2.2
        
        for corner in corners {
            let pillar = ModelEntity(
                mesh: MeshResource.generateCylinder(height: 0.09, radius: 0.036),
                materials: [assetFactory.plinthStoneMaterial()]
            )
            pillar.position = SIMD3<Float>(corner.x, 0.03, corner.z)
            boardAnchor.addChild(pillar)
            
            let cap = ModelEntity(
                mesh: MeshResource.generateBox(size: SIMD3<Float>(0.082, 0.016, 0.082), cornerRadius: 0.004),
                materials: [assetFactory.goldTrimMaterial()]
            )
            cap.position = SIMD3<Float>(corner.x, 0.078, corner.z)
            boardAnchor.addChild(cap)
            
            let crystal = ModelEntity(
                mesh: MeshResource.generateBox(size: SIMD3<Float>(0.022, 0.022, 0.022), cornerRadius: 0.004),
                materials: [crystalMat]
            )
            crystal.position = SIMD3<Float>(corner.x, 0.105, corner.z)
            crystal.orientation = simd_quatf(angle: .pi / 4, axis: SIMD3<Float>(0.3, 1.0, 0.3))
            boardAnchor.addChild(crystal)
        }
        
        // 6. Hover Indicator Frame
        let hoverMesh = MeshResource.generateBox(
            width: AppConfiguration.tileSize + 0.006,
            height: 0.006,
            depth: AppConfiguration.tileSize + 0.006,
            cornerRadius: 0.003
        )
        var hoverMat = PhysicallyBasedMaterial()
        hoverMat.baseColor = .init(tint: NSColor(red: 0.85, green: 0.72, blue: 0.40, alpha: 0.45))
        hoverMat.emissiveColor = .init(color: NSColor(red: 0.85, green: 0.72, blue: 0.40, alpha: 1.0))
        hoverMat.emissiveIntensity = 1.2
        hoverMat.blending = .transparent(opacity: .init(floatLiteral: 0.45))
        
        let hoverEntity = ModelEntity(mesh: hoverMesh, materials: [hoverMat])
        hoverEntity.isEnabled = false
        boardAnchor.addChild(hoverEntity)
        self.hoverRingEntity = hoverEntity
    }
    
    // MARK: - Lighting, Volumetric Under-Glow & Floating Ash/Arcane Particles
    
    private func buildAtmosphericParticlesAndLighting() {
        // 1. Primary Dramatic Key Light (Warm Amber-Gold Rim/Top Angle)
        let keyLight = DirectionalLight()
        keyLight.light.color = NSColor(red: 0.98, green: 0.86, blue: 0.70, alpha: 1.0)
        keyLight.light.intensity = 2200
        keyLight.shadow = DirectionalLightComponent.Shadow(maximumDistance: 6.0, depthBias: 1.5)
        keyLight.look(at: .zero, from: SIMD3<Float>(1.8, 2.8, 1.6), relativeTo: nil)
        atmosphereContainer.addChild(keyLight)
        
        // 2. Cool Arcane Violet/Blue Fill Light from opposite angle
        let fillLight = PointLight()
        fillLight.light.color = NSColor(red: 0.45, green: 0.30, blue: 0.95, alpha: 1.0)
        fillLight.light.intensity = 950
        fillLight.light.attenuationRadius = 5.0
        fillLight.position = SIMD3<Float>(-1.7, 1.4, -1.5)
        atmosphereContainer.addChild(fillLight)
        
        // 3. Soft Mystical Under-Glow beneath the Floating Tabletop
        let underGlowLight = PointLight()
        underGlowLight.light.color = NSColor(red: 0.52, green: 0.22, blue: 0.90, alpha: 1.0)
        underGlowLight.light.intensity = 1400
        underGlowLight.light.attenuationRadius = 3.2
        underGlowLight.position = SIMD3<Float>(0, -0.45, 0)
        atmosphereContainer.addChild(underGlowLight)
        
        // 4. Subtle Glowing Arcane Aura Disc underneath the Plinth
        let auraMesh = MeshResource.generatePlane(width: 2.8, depth: 2.8)
        var auraMat = PhysicallyBasedMaterial()
        auraMat.baseColor = .init(tint: NSColor(red: 0.25, green: 0.10, blue: 0.45, alpha: 0.18))
        auraMat.emissiveColor = .init(color: NSColor(red: 0.45, green: 0.18, blue: 0.85, alpha: 1.0))
        auraMat.emissiveIntensity = 0.9
        auraMat.blending = .transparent(opacity: .init(floatLiteral: 0.22))
        let auraEntity = ModelEntity(mesh: auraMesh, materials: [auraMat])
        auraEntity.position = SIMD3<Float>(0, -0.26, 0)
        atmosphereContainer.addChild(auraEntity)
        
        // 5. Floating Ash & Arcane Dust Particle System (RealityKit ParticleEmitterComponent)
        var particles = ParticleEmitterComponent()
        particles.emitterShape = .box
        particles.emitterShapeSize = SIMD3<Float>(2.6, 1.2, 2.6)
        particles.birthLocation = .volume
        particles.mainEmitter.birthRate = 28
        particles.mainEmitter.lifeSpan = 7.5
        particles.mainEmitter.size = 0.0055
        particles.mainEmitter.sizeVariation = 0.003
        particles.mainEmitter.speed = 0.025
        particles.mainEmitter.speedVariation = 0.015
        particles.mainEmitter.acceleration = SIMD3<Float>(0.002, 0.006, -0.002)
        particles.mainEmitter.color = .evolving(
            start: .single(NSColor(red: 0.95, green: 0.55, blue: 0.22, alpha: 0.55)),
            end: .single(NSColor(red: 0.55, green: 0.30, blue: 0.95, alpha: 0.0))
        )
        particles.mainEmitter.blendMode = .additive
        
        particleEntity.position = SIMD3<Float>(0, 0.2, 0)
        particleEntity.components.set(particles)
        atmosphereContainer.addChild(particleEntity)
    }
    
    /// Switches the floating ash and dust on or off; the lights stay (F5-123: off with Reduce Motion).
    func setParticlesEnabled(_ enabled: Bool) {
        particleEntity.isEnabled = enabled
    }

    // MARK: - Fixed Isometric Camera Framing
    
    private func setupFixedIsometricCamera() {
        let camera = PerspectiveCamera()
        camera.camera.fieldOfViewInDegrees = 36
        
        let pitchRad = AppConfiguration.cameraPitchDegrees * .pi / 180.0
        let yawRad = AppConfiguration.cameraYawDegrees * .pi / 180.0
        let dist = AppConfiguration.cameraDistance
        
        let y = dist * sin(pitchRad)
        let horizontalDist = dist * cos(pitchRad)
        let x = horizontalDist * sin(yawRad)
        let z = horizontalDist * cos(yawRad)
        
        camera.position = SIMD3<Float>(x, y, z)
        camera.look(at: SIMD3<Float>(0, -0.04, 0), from: camera.position, relativeTo: nil)
        cameraRig.addChild(camera)
    }
    
    // MARK: - Build & Sync All 100 Individual Interactive Tiles
    
    func syncTiles(_ tiles: [TileData]) {
        for tile in tiles {
            let entity: ModelEntity
            if let existing = tileEntities[tile.coordinate] {
                entity = existing
            } else {
                let mesh = assetFactory.meshForTile(type: tile.type, variant: tile.variantIndex)
                let mat = assetFactory.materialForTile(type: tile.type, variant: tile.variantIndex)
                entity = ModelEntity(mesh: mesh, materials: [mat])
                entity.name = "Tile_\(tile.coordinate.label)"
                
                // Enable individual collision & macOS cursor hover/click targeting
                entity.generateCollisionShapes(recursive: false)
                entity.components.set(InputTargetComponent(allowedInputs: .all))
                entity.components.set(TileMetadataComponent(coordinate: tile.coordinate, tileID: tile.id))
                
                tilesContainer.addChild(entity)
                tileEntities[tile.coordinate] = entity
            }
            
            // Update mesh & material in case tile was edited
            entity.model?.mesh = assetFactory.meshForTile(type: tile.type, variant: tile.variantIndex)
            entity.model?.materials = [assetFactory.materialForTile(type: tile.type, variant: tile.variantIndex)]
            
            let elevationLift: Float = (tile.status == .selected) ? 0.008 : 0.0
            entity.position = interactionManager.worldPosition(
                for: tile.coordinate,
                heightOffset: tile.heightOffset + elevationLift
            )
            
            updateStatusOverlay(for: tile, basePosition: entity.position)
        }
    }
    
    private func updateStatusOverlay(for tile: TileData, basePosition: SIMD3<Float>) {
        if tile.status == .normal {
            highlightOverlays[tile.coordinate]?.isEnabled = false
            return
        }
        
        guard let overlayMaterial = assetFactory.materialForStatusOverlay(tile.status) else { return }
        
        let overlay: ModelEntity
        if let existing = highlightOverlays[tile.coordinate] {
            overlay = existing
        } else {
            let mesh = MeshResource.generateBox(
                width: AppConfiguration.tileSize + 0.003,
                height: 0.004,
                depth: AppConfiguration.tileSize + 0.003,
                cornerRadius: 0.002
            )
            overlay = ModelEntity(mesh: mesh, materials: [overlayMaterial])
            tilesContainer.addChild(overlay)
            highlightOverlays[tile.coordinate] = overlay
        }
        
        overlay.model?.materials = [overlayMaterial]
        overlay.position = SIMD3<Float>(
            basePosition.x,
            basePosition.y + (AppConfiguration.tileHeight / 2.0) + 0.0025,
            basePosition.z
        )
        overlay.isEnabled = true
    }
    
    func setHoveredCoordinate(_ coordinate: GridCoordinate?) {
        guard let hoverEntity = hoverRingEntity else { return }
        guard let coord = coordinate, let tileEntity = tileEntities[coord] else {
            hoverEntity.isEnabled = false
            return
        }
        hoverEntity.position = SIMD3<Float>(
            tileEntity.position.x,
            tileEntity.position.y + (AppConfiguration.tileHeight / 2.0) + 0.0035,
            tileEntity.position.z
        )
        hoverEntity.isEnabled = true
    }
}