import Foundation
import RealityKit
import CoreGraphics
import AppKit

@MainActor
final class ProceduralAssetFactory {
    private var materialCache: [String: PhysicallyBasedMaterial] = [:]
    private var tileMeshCache: [String: MeshResource] = [:]
    
    // MARK: - Tile Meshes (Beveled Stone Slabs with Subtle Height & Damage Variations)
    
    func meshForTile(type: TileType, variant: Int) -> MeshResource {
        let key = "\(type.rawValue)_\(variant)"
        if let cached = tileMeshCache[key] {
            return cached
        }
        
        let size = AppConfiguration.tileSize
        let baseHeight = AppConfiguration.tileHeight
        
        let heightVariation: Float
        let cornerRadius: Float
        
        switch type {
        case .rune:
            heightVariation = Float(variant % 2) * 0.0018
            cornerRadius = 0.008
        case .ruined:
            heightVariation = -0.0025 + Float(variant % 3) * 0.0015
            cornerRadius = 0.014
        case .ember:
            heightVariation = 0.001 + Float(variant % 2) * 0.0012
            cornerRadius = 0.009
        }
        
        let mesh = MeshResource.generateBox(
            width: size,
            height: baseHeight + heightVariation,
            depth: size,
            cornerRadius: cornerRadius
        )
        tileMeshCache[key] = mesh
        return mesh
    }
    
    // MARK: - Materials (Pooled PBR with Procedural Textures)
    
    func materialForTile(type: TileType, variant: Int) -> PhysicallyBasedMaterial {
        let key = "tile_\(type.rawValue)_\(variant)"
        if let cached = materialCache[key] {
            return cached
        }
        
        var material = PhysicallyBasedMaterial()
        let texSize = 256
        
        if let albedoImage = generateStoneAlbedoCGImage(size: texSize, type: type, variant: variant),
           let albedoTex = try? TextureResource(image: albedoImage, options: .init(semantic: .color)) {
            material.baseColor = .init(texture: .init(albedoTex))
        } else {
            material.baseColor = .init(tint: NSColor(red: 0.14, green: 0.14, blue: 0.17, alpha: 1.0))
        }
        
        if let roughImage = generateRoughnessCGImage(size: texSize, type: type, variant: variant),
           let roughTex = try? TextureResource(image: roughImage, options: .init(semantic: .raw)) {
            material.roughness = .init(texture: .init(roughTex))
        } else {
            material.roughness = .init(floatLiteral: type == .ruined ? 0.88 : 0.68)
        }
        
        if let normalImage = generateNormalCGImage(size: texSize, type: type, variant: variant),
           let normalTex = try? TextureResource(image: normalImage, options: .init(semantic: .normal)) {
            material.normal = .init(texture: .init(normalTex))
        }
        
        switch type {
        case .rune:
            material.metallic = .init(floatLiteral: 0.18)
            if let emissiveImage = generateRuneEmissiveCGImage(size: texSize, variant: variant),
               let emissiveTex = try? TextureResource(image: emissiveImage, options: .init(semantic: .color)) {
                material.emissiveColor = .init(texture: .init(emissiveTex))
                material.emissiveIntensity = 1.65
            }
        case .ruined:
            material.metallic = .init(floatLiteral: 0.05)
            material.emissiveColor = .init(color: .black)
            material.emissiveIntensity = 0.0
        case .ember:
            material.metallic = .init(floatLiteral: 0.12)
            if let emissiveImage = generateEmberEmissiveCGImage(size: texSize, variant: variant),
               let emissiveTex = try? TextureResource(image: emissiveImage, options: .init(semantic: .color)) {
                material.emissiveColor = .init(texture: .init(emissiveTex))
                material.emissiveIntensity = 2.1
            }
        }
        
        materialCache[key] = material
        return material
    }
    
    func materialForStatusOverlay(_ status: TileStatus) -> PhysicallyBasedMaterial? {
        guard status != .normal else { return nil }
        let key = "overlay_\(status.rawValue)"
        if let cached = materialCache[key] {
            return cached
        }
        
        var mat = PhysicallyBasedMaterial()
        let tint: NSColor
        let emissive: NSColor
        let intensity: Float
        
        switch status {
        case .normal:
            return nil
        case .selected:
            tint = NSColor(red: 0.88, green: 0.70, blue: 0.30, alpha: 0.85)
            emissive = NSColor(red: 0.95, green: 0.74, blue: 0.28, alpha: 1.0)
            intensity = 2.4
        case .availableMovement:
            tint = NSColor(red: 0.22, green: 0.62, blue: 0.98, alpha: 0.80)
            emissive = NSColor(red: 0.20, green: 0.65, blue: 1.0, alpha: 1.0)
            intensity = 2.0
        case .specialTile:
            tint = NSColor(red: 0.64, green: 0.28, blue: 0.96, alpha: 0.80)
            emissive = NSColor(red: 0.68, green: 0.30, blue: 1.0, alpha: 1.0)
            intensity = 2.1
        case .obstacle:
            tint = NSColor(red: 0.38, green: 0.36, blue: 0.35, alpha: 0.90)
            emissive = NSColor(red: 0.25, green: 0.22, blue: 0.20, alpha: 1.0)
            intensity = 0.4
        case .restrictedArea:
            tint = NSColor(red: 0.90, green: 0.20, blue: 0.22, alpha: 0.82)
            emissive = NSColor(red: 0.95, green: 0.18, blue: 0.20, alpha: 1.0)
            intensity = 2.2
        }
        
        mat.baseColor = .init(tint: tint)
        mat.emissiveColor = .init(color: emissive)
        mat.emissiveIntensity = intensity
        mat.roughness = .init(floatLiteral: 0.25)
        mat.blending = .transparent(opacity: .init(floatLiteral: 0.82))
        
        materialCache[key] = mat
        return mat
    }
    
    func plinthStoneMaterial() -> PhysicallyBasedMaterial {
        let key = "plinth_obsidian"
        if let cached = materialCache[key] { return cached }
        
        var mat = PhysicallyBasedMaterial()
        mat.baseColor = .init(tint: NSColor(red: 0.08, green: 0.08, blue: 0.10, alpha: 1.0))
        mat.roughness = .init(floatLiteral: 0.78)
        mat.metallic = .init(floatLiteral: 0.15)
        materialCache[key] = mat
        return mat
    }
    
    func goldTrimMaterial() -> PhysicallyBasedMaterial {
        let key = "trim_muted_gold"
        if let cached = materialCache[key] { return cached }
        
        var mat = PhysicallyBasedMaterial()
        mat.baseColor = .init(tint: NSColor(red: 0.52, green: 0.41, blue: 0.21, alpha: 1.0))
        mat.roughness = .init(floatLiteral: 0.42)
        mat.metallic = .init(floatLiteral: 0.85)
        materialCache[key] = mat
        return mat
    }
    
    // MARK: - CoreGraphics Procedural Texture Generators
    
    private func generateStoneAlbedoCGImage(size: Int, type: TileType, variant: Int) -> CGImage? {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        
        // Base dark basalt / obsidian tone
        let baseTone: CGFloat
        switch type {
        case .rune: baseTone = 0.13 + CGFloat(variant % 3) * 0.015
        case .ruined: baseTone = 0.17 + CGFloat(variant % 4) * 0.018
        case .ember: baseTone = 0.11 + CGFloat(variant % 2) * 0.012
        }
        
        ctx.setFillColor(red: baseTone, green: baseTone * 0.98, blue: baseTone * 1.08, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
        
        // Procedural mineral grain & weathered speckles
        // A seed that is the same on every launch (`hashValue` is not), so a tile looks the same every time (F5-123).
        var seed = UInt64((variant + 1) * 7919) &+ type.rawValue.unicodeScalars.reduce(UInt64(0)) { $0 &* 31 &+ UInt64($1.value) }
        func nextRand() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat((seed >> 33) & 0xFFFF) / 65535.0
        }
        
        for _ in 0..<900 {
            let x = nextRand() * CGFloat(size)
            let y = nextRand() * CGFloat(size)
            let r = 1.0 + nextRand() * 4.5
            let shade = baseTone + (nextRand() - 0.5) * 0.11
            ctx.setFillColor(red: shade, green: shade, blue: shade * 1.05, alpha: 0.55)
            ctx.fillEllipse(in: CGRect(x: x, y: y, width: r, height: r))
        }
        
        // Carved inner border bevel
        let inset: CGFloat = 16
        ctx.setStrokeColor(red: 0.06, green: 0.06, blue: 0.08, alpha: 0.85)
        ctx.setLineWidth(4.0)
        ctx.stroke(CGRect(x: inset, y: inset, width: CGFloat(size) - inset * 2, height: CGFloat(size) - inset * 2))
        
        // Ruined cracks
        if type == .ruined {
            ctx.setStrokeColor(red: 0.05, green: 0.05, blue: 0.06, alpha: 0.9)
            ctx.setLineWidth(2.5)
            for c in 0..<(3 + variant % 3) {
                ctx.beginPath()
                var cx = CGFloat(size) * (0.2 + 0.6 * nextRand())
                var cy = CGFloat(size) * (0.2 + 0.6 * nextRand())
                ctx.move(to: CGPoint(x: cx, y: cy))
                for _ in 0..<(4 + c) {
                    cx += (nextRand() - 0.5) * 44
                    cy += (nextRand() - 0.5) * 44
                    ctx.addLine(to: CGPoint(x: cx, y: cy))
                }
                ctx.strokePath()
            }
        }
        
        return ctx.makeImage()
    }
    
    private func generateRoughnessCGImage(size: Int, type: TileType, variant: Int) -> CGImage? {
        let colorSpace = CGColorSpaceCreateDeviceGray()
        guard let ctx = CGContext(
            data: nil,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }
        
        let baseRough: CGFloat = type == .ruined ? 0.88 : (type == .rune ? 0.64 : 0.72)
        ctx.setFillColor(gray: baseRough, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
        
        var seed = UInt64((variant + 11) * 104729)
        for _ in 0..<500 {
            seed = seed &* 2862933555777941757 &+ 3037000493
            let x = CGFloat((seed >> 32) % UInt64(size))
            let y = CGFloat((seed >> 16) % UInt64(size))
            let delta = (CGFloat(seed & 0xFF) / 255.0 - 0.5) * 0.25
            ctx.setFillColor(gray: min(1.0, max(0.2, baseRough + delta)), alpha: 0.6)
            ctx.fill(CGRect(x: x, y: y, width: 5, height: 5))
        }
        
        return ctx.makeImage()
    }
    
    private func generateNormalCGImage(size: Int, type: TileType, variant: Int) -> CGImage? {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        
        // Neutral tangent-space normal (0.5, 0.5, 1.0)
        ctx.setFillColor(red: 0.5, green: 0.5, blue: 1.0, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
        
        // Engraved border relief
        let inset: CGFloat = 16
        ctx.setStrokeColor(red: 0.35, green: 0.65, blue: 0.95, alpha: 1.0)
        ctx.setLineWidth(5.0)
        ctx.stroke(CGRect(x: inset, y: inset, width: CGFloat(size) - inset * 2, height: CGFloat(size) - inset * 2))
        
        return ctx.makeImage()
    }
    
    private func generateRuneEmissiveCGImage(size: Int, variant: Int) -> CGImage? {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        
        ctx.setFillColor(red: 0, green: 0, blue: 0, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
        
        let mid = CGFloat(size) / 2.0
        let isViolet = variant % 2 == 0
        if isViolet {
            ctx.setStrokeColor(red: 0.58, green: 0.25, blue: 0.96, alpha: 1.0)
        } else {
            ctx.setStrokeColor(red: 0.20, green: 0.62, blue: 0.98, alpha: 1.0)
        }
        ctx.setLineWidth(4.5)
        ctx.setLineCap(.round)
        
        // Outer arcane circle / diamond
        let radius: CGFloat = 68
        ctx.strokeEllipse(in: CGRect(x: mid - radius, y: mid - radius, width: radius * 2, height: radius * 2))
        
        // Unique geometric rune sigil per variant
        ctx.beginPath()
        switch variant % 4 {
        case 0:
            ctx.move(to: CGPoint(x: mid, y: mid - 48))
            ctx.addLine(to: CGPoint(x: mid, y: mid + 48))
            ctx.move(to: CGPoint(x: mid - 32, y: mid - 18))
            ctx.addLine(to: CGPoint(x: mid, y: mid + 14))
            ctx.addLine(to: CGPoint(x: mid + 32, y: mid - 18))
        case 1:
            ctx.move(to: CGPoint(x: mid, y: mid - 46))
            ctx.addLine(to: CGPoint(x: mid + 40, y: mid))
            ctx.addLine(to: CGPoint(x: mid, y: mid + 46))
            ctx.addLine(to: CGPoint(x: mid - 40, y: mid))
            ctx.closePath()
        case 2:
            ctx.move(to: CGPoint(x: mid - 30, y: mid - 42))
            ctx.addLine(to: CGPoint(x: mid + 30, y: mid + 42))
            ctx.move(to: CGPoint(x: mid + 30, y: mid - 42))
            ctx.addLine(to: CGPoint(x: mid - 30, y: mid + 42))
            ctx.move(to: CGPoint(x: mid - 42, y: mid))
            ctx.addLine(to: CGPoint(x: mid + 42, y: mid))
        default:
            ctx.move(to: CGPoint(x: mid, y: mid - 46))
            ctx.addLine(to: CGPoint(x: mid + 36, y: mid + 32))
            ctx.addLine(to: CGPoint(x: mid - 36, y: mid + 32))
            ctx.closePath()
        }
        ctx.strokePath()
        
        return ctx.makeImage()
    }
    
    private func generateEmberEmissiveCGImage(size: Int, variant: Int) -> CGImage? {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        
        ctx.setFillColor(red: 0, green: 0, blue: 0, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
        
        var seed = UInt64((variant + 3) * 31337)
        func nextRand() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat((seed >> 33) & 0xFFFF) / 65535.0
        }
        
        // Glowing magma & arcane veins
        for vein in 0..<4 {
            if vein == 0 && variant % 2 == 1 {
                ctx.setStrokeColor(red: 0.62, green: 0.22, blue: 0.92, alpha: 0.95)
            } else {
                ctx.setStrokeColor(red: 0.98, green: 0.42, blue: 0.10, alpha: 0.95)
            }
            ctx.setLineWidth(3.5)
            ctx.setLineCap(.round)
            
            ctx.beginPath()
            var x = CGFloat(size) * (0.18 + 0.64 * nextRand())
            var y = CGFloat(size) * (0.18 + 0.64 * nextRand())
            ctx.move(to: CGPoint(x: x, y: y))
            for _ in 0..<5 {
                x = min(CGFloat(size) - 22, max(22, x + (nextRand() - 0.5) * 65))
                y = min(CGFloat(size) - 22, max(22, y + (nextRand() - 0.5) * 65))
                ctx.addLine(to: CGPoint(x: x, y: y))
            }
            ctx.strokePath()
        }
        
        return ctx.makeImage()
    }
}