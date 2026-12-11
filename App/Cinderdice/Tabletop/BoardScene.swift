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
    let environmentContainer = Entity()
    let cameraRig = Entity()
    
    private var tileEntities: [GridCoordinate: ModelEntity] = [:]
    private var highlightOverlays: [GridCoordinate: ModelEntity] = [:]
    private var hoverRingEntity: ModelEntity?
    /// The ash and ember particles alone, so they can be switched off without the lights (F5-123).
    private let particleEntity = Entity()
    
    private let assetFactory = ProceduralAssetFactory()
    private let interactionManager: TileInteractionManager
    /// Tiles per side: 10 for the sandbox, the engine's square for the run's board (F5-123).
    let size: Int
    
    init(size: Int = AppConfiguration.gridColumns) {
        self.size = size
        interactionManager = TileInteractionManager(size: size)
        TileMetadataComponent.registerComponent()
        setupHierarchy()
        buildPhysicalStonePlinthAndSanctum()
        buildSurroundingRuinsDiorama()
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
        environmentContainer.name = "SurroundingRuins"
        
        rootEntity.addChild(environmentContainer)
        rootEntity.addChild(atmosphereContainer)
        rootEntity.addChild(boardAnchor)
        boardAnchor.addChild(tilesContainer)
        boardAnchor.addChild(piecesContainer)
        boardAnchor.addChild(diceContainer)
        rootEntity.addChild(cameraRig)
    }
    
    // MARK: - Stepped Tabletop Plinth, Sunken Sanctum Braziers & Corner Bastions
    
    private func buildPhysicalStonePlinthAndSanctum() {
        let span = AppConfiguration.boardSpan(size: size)
        let frameMargin: Float = 0.13
        let outerSize = span + frameMargin * 2.0
        let plinthHeight = AppConfiguration.basePlinthThickness
        
        // Recessed Obsidian Base under entire 10x10 grid
        let bedMesh = MeshResource.generateBox(width: span + 0.02, height: 0.04, depth: span + 0.02)
        var bedMat = PhysicallyBasedMaterial()
        bedMat.baseColor = .init(tint: NSColor(red: 0.03, green: 0.03, blue: 0.04, alpha: 1.0))
        bedMat.roughness = .init(floatLiteral: 0.92)
        let bedEntity = ModelEntity(mesh: bedMesh, materials: [bedMat])
        bedEntity.position = SIMD3<Float>(0, -0.035, 0)
        boardAnchor.addChild(bedEntity)
        
        // Heavy Carved Stone Plinth
        let plinthMesh = MeshResource.generateBox(
            width: outerSize,
            height: plinthHeight,
            depth: outerSize,
            cornerRadius: 0.018
        )
        let plinthEntity = ModelEntity(mesh: plinthMesh, materials: [assetFactory.plinthStoneMaterial()])
        plinthEntity.position = SIMD3<Float>(0, -(plinthHeight / 2.0) - 0.035, 0)
        boardAnchor.addChild(plinthEntity)
        
        // Muted Gold Perimeter Inlay
        let trimThickness: Float = 0.008
        let trimSpan = span + 0.04
        let trimOffsets: [(SIMD3<Float>, SIMD3<Float>)] = [
            (SIMD3<Float>(trimSpan, trimThickness, trimThickness), SIMD3<Float>(0, 0.002, trimSpan / 2.0)),
            (SIMD3<Float>(trimSpan, trimThickness, trimThickness), SIMD3<Float>(0, 0.002, -trimSpan / 2.0)),
            (SIMD3<Float>(trimThickness, trimThickness, trimSpan), SIMD3<Float>(trimSpan / 2.0, 0.002, 0)),
            (SIMD3<Float>(trimThickness, trimThickness, trimSpan), SIMD3<Float>(-trimSpan / 2.0, 0.002, 0))
        ]
        for (size, pos) in trimOffsets {
            let trimEntity = ModelEntity(
                mesh: MeshResource.generateBox(size: size, cornerRadius: 0.002),
                materials: [assetFactory.goldTrimMaterial()]
            )
            trimEntity.position = pos
            boardAnchor.addChild(trimEntity)
        }
        
        // Inner Sanctum Ember Braziers (4 corners of the sunken 6x6 arena)
        // The corners of the sunken arena: three steps from the middle on 10 × 10, one and a half on 7 × 7.
        let innerWallOffset = AppConfiguration.boardStep * (Float(size) / 2.0 - 2.0)
        let brazierCoords: [SIMD3<Float>] = [
            SIMD3<Float>(-innerWallOffset, 0.042, -innerWallOffset),
            SIMD3<Float>( innerWallOffset, 0.042, -innerWallOffset),
            SIMD3<Float>(-innerWallOffset, 0.042,  innerWallOffset),
            SIMD3<Float>( innerWallOffset, 0.042,  innerWallOffset)
        ]
        
        var emberFlameMat = PhysicallyBasedMaterial()
        emberFlameMat.baseColor = .init(tint: NSColor(red: 0.98, green: 0.45, blue: 0.12, alpha: 1.0))
        emberFlameMat.emissiveColor = .init(color: NSColor(red: 1.0, green: 0.38, blue: 0.08, alpha: 1.0))
        emberFlameMat.emissiveIntensity = 3.2
        
        for pos in brazierCoords {
            let brazierBase = ModelEntity(
                mesh: MeshResource.generateBox(size: SIMD3<Float>(0.048, 0.045, 0.048), cornerRadius: 0.004),
                materials: [assetFactory.plinthStoneMaterial()]
            )
            brazierBase.position = pos
            boardAnchor.addChild(brazierBase)
            
            let flame = ModelEntity(
                mesh: MeshResource.generateSphere(radius: 0.015),
                materials: [emberFlameMat]
            )
            flame.position = SIMD3<Float>(pos.x, pos.y + 0.028, pos.z)
            boardAnchor.addChild(flame)
        }
        
        // Hover Ring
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
    
    // MARK: - Surrounding Dark Fantasy Ruins & Watchtowers
    
    private func buildSurroundingRuinsDiorama() {
        var ruinStoneMat = PhysicallyBasedMaterial()
        ruinStoneMat.baseColor = .init(tint: NSColor(red: 0.09, green: 0.10, blue: 0.10, alpha: 1.0))
        ruinStoneMat.roughness = .init(floatLiteral: 0.92)
        
        var mossStoneMat = PhysicallyBasedMaterial()
        mossStoneMat.baseColor = .init(tint: NSColor(red: 0.11, green: 0.14, blue: 0.11, alpha: 1.0))
        mossStoneMat.roughness = .init(floatLiteral: 0.95)
        
        // Distant Broken Ruin Pillars & Outcrops floating around the tabletop
        let monolithSpecs: [(SIMD3<Float>, SIMD3<Float>)] = [
            (SIMD3<Float>(0.18, 0.34, 0.18), SIMD3<Float>( 1.35, -0.14, -0.45)),
            (SIMD3<Float>(0.26, 0.18, 0.22), SIMD3<Float>( 1.42, -0.22,  0.35)),
            (SIMD3<Float>(0.22, 0.26, 0.20), SIMD3<Float>(-1.38, -0.18, -0.30)),
            (SIMD3<Float>(0.30, 0.14, 0.28), SIMD3<Float>(-1.25, -0.24,  0.85)),
            (SIMD3<Float>(0.24, 0.22, 0.24), SIMD3<Float>( 0.45, -0.20, -1.42))
        ]
        
        for (index, (size, pos)) in monolithSpecs.enumerated() {
            let block = ModelEntity(
                mesh: MeshResource.generateBox(size: size, cornerRadius: 0.012),
                materials: [index % 2 == 0 ? ruinStoneMat : mossStoneMat]
            )
            block.position = pos
            environmentContainer.addChild(block)
        }
    }
    
    // MARK: - Lighting & Floating Ash/Ember Particles
    
    private func buildAtmosphericParticlesAndLighting() {
        let keyLight = DirectionalLight()
        keyLight.light.color = NSColor(red: 0.98, green: 0.86, blue: 0.70, alpha: 1.0)
        keyLight.light.intensity = 2250
        keyLight.shadow = DirectionalLightComponent.Shadow(maximumDistance: 6.0, depthBias: 1.5)
        keyLight.look(at: .zero, from: SIMD3<Float>(1.8, 2.9, 1.6), relativeTo: nil)
        atmosphereContainer.addChild(keyLight)
        
        let fillLight = PointLight()
        fillLight.light.color = NSColor(red: 0.48, green: 0.28, blue: 0.95, alpha: 1.0)
        fillLight.light.intensity = 1000
        fillLight.light.attenuationRadius = 5.0
        fillLight.position = SIMD3<Float>(-1.7, 1.4, -1.5)
        atmosphereContainer.addChild(fillLight)
        
        let underGlowLight = PointLight()
        underGlowLight.light.color = NSColor(red: 0.56, green: 0.22, blue: 0.92, alpha: 1.0)
        underGlowLight.light.intensity = 1500
        underGlowLight.light.attenuationRadius = 3.4
        underGlowLight.position = SIMD3<Float>(0, -0.45, 0)
        atmosphereContainer.addChild(underGlowLight)
        
        var particles = ParticleEmitterComponent()
        particles.emitterShape = .box
        particles.emitterShapeSize = SIMD3<Float>(2.8, 1.2, 2.8)
        particles.birthLocation = .volume
        particles.mainEmitter.birthRate = 30
        particles.mainEmitter.lifeSpan = 7.5
        particles.mainEmitter.size = 0.0055
        particles.mainEmitter.sizeVariation = 0.003
        particles.speed = 0.025
        particles.mainEmitter.acceleration = SIMD3<Float>(0.002, 0.006, -0.002)
        particles.mainEmitter.color = .evolving(
            start: .single(NSColor(red: 0.98, green: 0.52, blue: 0.18, alpha: 0.55)),
            end: .single(NSColor(red: 0.55, green: 0.30, blue: 0.95, alpha: 0.0))
        )
        particles.mainEmitter.blendMode = .additive
        
        particleEntity.position = SIMD3<Float>(0, 0.2, 0)
        particleEntity.components.set(particles)
        atmosphereContainer.addChild(particleEntity)
    }
    
    /// Switches the floating ash and embers on or off; the lights stay (F5-123: off with Reduce Motion).
    func setParticlesEnabled(_ enabled: Bool) {
        particleEntity.isEnabled = enabled
    }

    // MARK: - Fixed Diamond-Isometric Camera Rig
    
    private func setupFixedIsometricCamera() {
        let camera = PerspectiveCamera()
        camera.camera.fieldOfViewInDegrees = 35
        
        let pitchRad = AppConfiguration.cameraPitchDegrees * .pi / 180.0
        let yawRad = AppConfiguration.cameraYawDegrees * .pi / 180.0
        // A smaller board is framed as closely as the 10 × 10 one (F5-123).
        let dist = AppConfiguration.cameraDistance * max(0.6, AppConfiguration.boardSpan(size: size) / AppConfiguration.totalBoardSpan)
        
        let y = dist * sin(pitchRad)
        let horizontalDist = dist * cos(pitchRad)
        let x = horizontalDist * sin(yawRad)
        let z = horizontalDist * cos(yawRad)
        
        camera.position = SIMD3<Float>(x, y, z)
        camera.look(at: SIMD3<Float>(0, -0.05, 0), from: camera.position, relativeTo: nil)
        cameraRig.addChild(camera)
    }
    
    // MARK: - Sync All 100 Tiles
    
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
                
                entity.generateCollisionShapes(recursive: false)
                entity.components.set(InputTargetComponent(allowedInputTypes: .all))
                entity.components.set(TileMetadataComponent(coordinate: tile.coordinate, tileID: tile.id))
                
                tilesContainer.addChild(entity)
                tileEntities[tile.coordinate] = entity
            }
            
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