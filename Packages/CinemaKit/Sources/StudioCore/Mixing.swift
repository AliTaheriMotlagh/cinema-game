import FilmScience
import Foundation
import StageModel
import simd

/// Moves smoothly from one setup to another, so a player can watch an answer being built instead of seeing it appear.
public extension Setup {
    func mixed(with other: Setup, _ amount: Double) -> Setup {
        let t = min(max(amount, 0), 1)
        guard t > 0 else { return self }
        guard t < 1 else { return other }
        // Things that cannot be half done change at the midpoint.
        var out = t < 0.5 ? self : other
        out.state.camera = state.camera.mixed(with: other.state.camera, t)
        out.state.lights = Self.pair(state.lights, other.state.lights, t) { $0.mixed(with: $1, t) }
        out.state.grip = Self.pair(state.grip, other.state.grip, t) { a, b in
            var g = t < 0.5 ? a : b
            g.position = simd_mix(a.position, b.position, SIMD3(repeating: Float(t)))
            g.yaw = Turn.mix(a.yaw, b.yaw, Float(t))
            g.pitch = Turn.mix(a.pitch, b.pitch, Float(t))
            g.width = a.width + (b.width - a.width) * Float(t)
            g.height = a.height + (b.height - a.height) * Float(t)
            return g
        }
        out.state.actors = Self.pair(state.actors, other.state.actors, t) { a, b in
            var actor = t < 0.5 ? a : b
            actor.position = simd_mix(a.position, b.position, SIMD3(repeating: Float(t)))
            actor.facing = Turn.mix(a.facing, b.facing, Float(t))
            actor.wardrobe = a.wardrobe + (b.wardrobe - a.wardrobe) * t
            actor.powder = a.powder + (b.powder - a.powder) * t
            return actor
        }
        out.state.atmosphere = Atmosphere(
            hour: Self.mix(state.atmosphere.hour, other.state.atmosphere.hour, t), cloud: Self.mix(state.atmosphere.cloud, other.state.atmosphere.cloud, t),
            haze: Self.mix(state.atmosphere.haze, other.state.atmosphere.haze, t), wetness: Self.mix(state.atmosphere.wetness, other.state.atmosphere.wetness, t)
        )
        for group in Set(state.paint.keys).union(other.state.paint.keys) {
            let a = state.paint[group] ?? .one, b = other.state.paint[group] ?? .one
            out.state.paint[group] = a + (b - a) * t
        }
        out.grade = grade.mixed(with: other.grade, t)
        if let a = key, let b = other.key { out.key = a.mixed(with: b, t) }
        return out
    }

    private static func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }

    /// Pairs items by id. Items that exist on one side only come or go at the midpoint.
    private static func pair<Item: Identifiable>(_ a: [Item], _ b: [Item], _ t: Double, _ blend: (Item, Item) -> Item) -> [Item] {
        (t < 0.5 ? a : b).map { item in
            guard let one = a.first(where: { $0.id == item.id }), let two = b.first(where: { $0.id == item.id }) else { return item }
            return blend(one, two)
        }
    }
}

enum Turn {
    /// The short way round.
    static func mix(_ a: Float, _ b: Float, _ t: Float) -> Float {
        let turn = (b - a).remainder(dividingBy: 2 * .pi)
        return a + turn * t
    }
}

public extension CameraState {
    /// Glass and iris move in stops, so a pull looks even from end to end.
    func mixed(with other: CameraState, _ t: Double) -> CameraState {
        func ratio(_ a: Double, _ b: Double) -> Double { a > 0 && b > 0 ? a * pow(b / a, t) : a + (b - a) * t }
        var c = t < 0.5 ? self : other
        c.position = simd_mix(position, other.position, SIMD3(repeating: Float(t)))
        c.yaw = Turn.mix(yaw, other.yaw, Float(t))
        c.pitch = Turn.mix(pitch, other.pitch, Float(t))
        c.roll = Turn.mix(roll, other.roll, Float(t))
        c.focalLength = ratio(focalLength, other.focalLength)
        c.focusDistance = ratio(focusDistance, other.focusDistance)
        c.whiteBalance = ratio(whiteBalance, other.whiteBalance)
        c.exposure.tStop = ratio(exposure.tStop, other.exposure.tStop)
        c.exposure.shutterAngle = ratio(exposure.shutterAngle, other.exposure.shutterAngle)
        c.exposure.exposureIndex = ratio(exposure.exposureIndex, other.exposure.exposureIndex)
        c.exposure.neutralDensity = exposure.neutralDensity + (other.exposure.neutralDensity - exposure.neutralDensity) * t
        c.diffusion = diffusion + (other.diffusion - diffusion) * t
        return c
    }
}

extension FilmLight {
    func mixed(with other: FilmLight, _ t: Double) -> FilmLight {
        var l = t < 0.5 ? self : other
        l.position = simd_mix(position, other.position, SIMD3(repeating: Float(t)))
        l.yaw = Turn.mix(yaw, other.yaw, Float(t))
        l.pitch = Turn.mix(pitch, other.pitch, Float(t))
        l.dimmer = max(dimmer, 1e-4) * pow(max(other.dimmer, 1e-4) / max(dimmer, 1e-4), t)
        l.kelvin = kelvin + (other.kelvin - kelvin) * t
        l.beam = beam + (other.beam - beam) * t
        return l
    }
}

extension Grade {
    func mixed(with other: Grade, _ t: Double) -> Grade {
        var g = t < 0.5 ? self : other
        func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * t }
        g.lift = lift + (other.lift - lift) * t
        g.gamma = gamma + (other.gamma - gamma) * t
        g.gain = gain + (other.gain - gain) * t
        g.contrast = mix(contrast, other.contrast)
        g.saturation = mix(saturation, other.saturation)
        g.temperature = mix(temperature, other.temperature)
        g.tint = mix(tint, other.tint)
        g.exposure = mix(exposure, other.exposure)
        g.lookStrength = look == other.look ? mix(lookStrength, other.lookStrength) : t < 0.5 ? lookStrength * (1 - 2 * t) : other.lookStrength * (2 * t - 1)
        return g
    }
}

extension KeySettings {
    func mixed(with other: KeySettings, _ t: Double) -> KeySettings {
        var k = self
        for path in [\KeySettings.strength, \.tolerance, \.softness, \.spill, \.plateExposure, \.plateBlur, \.plateScale, \.blackLift, \.grainMatch] as [WritableKeyPath<KeySettings, Double>] {
            k[keyPath: path] = self[keyPath: path] + (other[keyPath: path] - self[keyPath: path]) * t
        }
        return k
    }
}
