import FilmScience
import Foundation
import StageModel
import StageShared
import simd

/// Every light in the scene, in GPU form, with the names needed to read a meter back lamp by lamp.
struct LightingPlan {
    var lights: [LightUniforms] = []
    var ids: [String] = []
    var shadowCount = 0
    var sunDirection = SIMD3<Float>(0, 1, 0)
    /// Average colour of the sky, in cd/m².
    var skyColor = SIMD3<Float>.zero
    var groundColor = SIMD3<Float>.zero
    /// Sunlight above the atmosphere, in thousands of lux, for painting the sky.
    var skySun: Float = 0
    /// Round a hall: whatever is brighter than this, in cd/m², is the day outside the door.
    var outside: Float?
    var night = SIMD4<Float>.zero

    /// How a white wall across the street looks in open shade, and how far the lights in its windows have come on.
    func beyond(exposure: Float) -> SIMD4<Float> {
        let wall = (skyColor + groundColor) * 0.5, brightness = simd_dot(wall, SIMD3(0.2126, 0.7152, 0.0722))
        // Rooms are lit from dusk, when the street falls under a few hundred candelas, and count for nothing at noon.
        let dark = 1 - log2(max(brightness, 1e-3) / 12) / log2(30)
        return SIMD4(wall * exposure, min(max(dark, 0), 1))
    }

    mutating func add(_ light: LightUniforms, id: String) {
        guard lights.count < Int(STAGE_MAX_LIGHTS) else { return }
        lights.append(light)
        ids.append(id)
    }
}

/// A flame that somebody carries about.
struct Flame {
    var id: String
    var position: SIMD3<Float>
    var lumens: Double
}

struct LightingBuilder {
    let state: StageState
    let manifest: SetManifest
    /// Multiplies cd/m² to give exposed values.
    let exposure: Float
    /// Where the action is: shadows get their resolution there.
    let interest: SIMD3<Float>
    /// Illuminance measured on each grip piece last frame, in lux.
    let received: [String: SIMD3<Float>]
    var flames: [Flame] = []

    private static let maxHalfAngle: Double = 70 * .pi / 180

    func build() -> LightingPlan {
        var plan = LightingPlan()
        addSunAndSky(to: &plan)
        for light in state.lights where light.isOn && light.dimmer > 0.001 { addLamp(light, to: &plan) }
        for practical in manifest.practicals(without: state.struck) { addPractical(practical, to: &plan) }
        for piece in state.grip where piece.kind != .flag { addBoard(piece, to: &plan) }
        // A flame as tall as a thumb, which throws no shadow of its own: the hand that holds it is too near.
        for flame in flames where flame.lumens > 0 {
            add(id: flame.id, position: flame.position, direction: SIMD3(0, -1, 0), size: SIMD2(0.03, 0.03), candela: flame.lumens / (4 * .pi), colour: ColorScience.lampColor(kelvin: 1900),
                beam: SIMD4(0, 0, 1, 0), halfAngle: Self.maxHalfAngle, isOmni: true, castsShadow: false, to: &plan)
        }
        return plan
    }

    // MARK: Sun and sky

    private var sun: (altitude: Double, azimuth: Double) {
        let (altitude, azimuth) = (manifest.sun ?? SunModel()).position(hour: state.atmosphere.hour)
        return (altitude, azimuth - (manifest.facing ?? 0))
    }

    private func addSunAndSky(to plan: inout LightingPlan) {
        let (altitude, azimuth) = sun
        let cloud = state.atmosphere.cloud
        func direction(_ altitude: Double, _ azimuth: Double) -> SIMD3<Float> {
            let a = altitude * .pi / 180, z = azimuth * .pi / 180
            return SIMD3(Float(cos(a) * sin(z)), Float(sin(a)), Float(-cos(a) * cos(z)))
        }
        plan.sunDirection = direction(max(altitude, -8), azimuth)
        plan.skySun = Float(128 * (altitude > -10 ? 1 : 0) * (1 - 0.35 * cloud))
        plan.night = SIMD4(SIMD3<Float>(0.55, 0.62, 0.9) * 1.6e-5, Float(cloud))

        let skyLux = SunModel.skyIlluminance(altitude: altitude) * (1 + 0.9 * cloud * max(0, min(1, altitude / 20)))
        let blue = altitude > 0 ? mix(9500, 6700, cloud) : 11000
        let sky = SIMD3<Float>(ColorScience.lampColor(kelvin: blue)) * Float(max(skyLux, 0.6) / .pi)
        plan.skyColor = sky
        plan.outside = manifest.hall == nil ? nil : max(0.3 * simd_dot(sky, SIMD3(0.2126, 0.7152, 0.0722)), 400)
        let sunLux = SunModel.sunIlluminance(altitude: altitude) * pow(1 - cloud, 2.2)
        plan.groundColor = (sky + SIMD3<Float>(repeating: Float(sunLux * max(0, sin(altitude * .pi / 180)) / .pi))) * 0.2

        // The picture house was built by the compass and has no window: no sun gets in there, whatever the clock says.
        let isOpen = manifest.isExterior || manifest.practicals.contains(where: \.isWindow) || manifest.facing == nil
        if sunLux > 1, isOpen {
            // Cloud and dust widen the disc, which softens shadows.
            let size = Float(0.0047 + 0.09 * pow(cloud, 1.5))
            addDistant(id: "sky.sun", towards: plan.sunDirection, lux: sunLux, colour: ColorScience.lampColor(kelvin: SunModel.sunKelvin(altitude: altitude)), size: size, to: &plan)
        } else if manifest.hall == nil, manifest.isExterior || manifest.practicals.contains(where: \.isWindow) {
            // Inside a studio there is no moon. What shines through the window there is a lamp.
            addDistant(id: "sky.moon", towards: direction(48, azimuth + 200), lux: 0.35, colour: RGB(0.72, 0.95, 1.55), size: 0.006, to: &plan)
        }
    }

    private func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }

    private func addDistant(id: String, towards: SIMD3<Float>, lux: Double, colour: RGB, size: Float, to plan: inout LightingPlan) {
        var light = LightUniforms()
        light.position = SIMD4(towards * 100, 1000)
        light.radiance = SIMD4(SIMD3<Float>(colour) * Float(lux / .pi) * exposure, 1)
        light.direction = SIMD4(-towards, Float(LIGHT_KIND_SUN))
        let (right, up) = Self.axes(-towards)
        light.right = SIMD4(right, size)
        light.up = SIMD4(up, size)
        let half: Float = manifest.isExterior ? 9 : max(5, simd_length(manifest.high - manifest.low) * 0.55)
        // Move in whole texels so shadow edges do not crawl when the camera moves.
        let grid = half / 256
        var centre = manifest.isExterior ? interest : (manifest.low + manifest.high) / 2
        centre = (centre / grid).rounded(.toNearestOrEven) * grid
        let near: Float = 0, far: Float = 70
        let view = simd_float4x4.look(from: centre + towards * 35, along: -towards, up: up)
        light.shadowMatrix = .orthographic(halfWidth: half, halfHeight: half, near: near, far: far) * view
        light.shadow = SIMD4(Float(plan.shadowCount), near, far, 1 / half)
        plan.shadowCount += 1
        plan.add(light, id: id)
    }

    // MARK: Lamps

    private func addLamp(_ lamp: FilmLight, to plan: inout LightingPlan) {
        let size = lamp.faceSize
        let isBare = lamp.kind.shape == .spot && !lamp.isSoftened
        let half = isBare ? lamp.beam / 2 * .pi / 180 : Self.maxHalfAngle
        var beam = SIMD4<Float>(Float(cos(half * 0.62)), Float(cos(min(half * 1.15, Self.maxHalfAngle))), 1, 0)
        if !isBare {
            beam = lamp.hasGrid ? SIMD4(Float(cos(0.2)), Float(cos(0.75)), 1, 2) : SIMD4(Float(cos(0.85)), Float(cos(Self.maxHalfAngle)), 1, 0)
        }
        add(id: lamp.id, position: lamp.facePosition, direction: lamp.direction, size: size, candela: lamp.candela, colour: lamp.colour,
            beam: beam, halfAngle: lamp.hasGrid ? 0.78 : min(half * 1.18, Self.maxHalfAngle), isOmni: lamp.kind.shape == .lantern, castsShadow: true, to: &plan)
    }

    private func addPractical(_ practical: Practical, to plan: inout LightingPlan) {
        if practical.isWindow {
            addWindow(practical, to: &plan)
            return
        }
        let setting = state.practicals[practical.id] ?? PracticalSetting()
        guard setting.isOn, setting.dimmer > 0.001 else { return }
        let lumens = practical.lumens * setting.dimmer
        // Filament lamps redden as they are dimmed.
        let kelvin = practical.kelvin < 3400 ? practical.kelvin - 700 * (1 - setting.dimmer) : practical.kelvin
        let isOmni = practical.beam >= 300
        let half = min(practical.beam / 2 * .pi / 180, Self.maxHalfAngle)
        let candela = isOmni ? lumens / (4 * .pi) : lumens / (2 * .pi * (1 - cos(half)))
        add(id: practical.id, position: practical.position, direction: practical.direction, size: SIMD2(practical.width, practical.height),
            candela: candela, colour: ColorScience.lampColor(kelvin: kelvin),
            beam: SIMD4(Float(cos(half * 0.6)), Float(cos(half)), practical.isMany == true ? 0 : 1, 0), halfAngle: half, isOmni: isOmni,
            castsShadow: practical.castsShadow, to: &plan)
    }

    private func addWindow(_ window: Practical, to plan: inout LightingPlan) {
        let luminance = simd_max(plan.skyColor * 0.9 + plan.groundColor * 0.25, SIMD3(repeating: 0))
        let setting = state.practicals[window.id] ?? PracticalSetting()
        let level = Float(setting.isOn ? setting.dimmer : 0)
        guard luminance.max() * level > 0.02 else { return }
        let area = window.width * window.height
        let candela = Double(simd_dot(luminance, SIMD3(0.2126, 0.7152, 0.0722)) * level) * area
        let colour = RGB(luminance) / max(ColorScience.luminance(RGB(luminance)), 1e-6)
        add(id: window.id, position: window.position, direction: window.direction, size: SIMD2(window.width, window.height), candela: candela,
            colour: colour, beam: SIMD4(Float(cos(0.95)), Float(cos(Self.maxHalfAngle)), 1, 0), halfAngle: Self.maxHalfAngle, isOmni: false,
            castsShadow: window.castsShadow, to: &plan)
    }

    /// Bounce boards and silks give back light they receive.
    private func addBoard(_ piece: GripPiece, to plan: inout LightingPlan) {
        guard let lux = received[piece.id], lux.max() > 0.01 else { return }
        let gain: Float = piece.kind == .bounce ? 0.82 : 0.42
        let radiance = lux * gain / .pi
        let brightness = Double(simd_dot(radiance, SIMD3(0.2126, 0.7152, 0.0722)))
        let area = Double(piece.width * piece.height)
        // A silk glows on the side away from the light that hits it.
        let direction = piece.kind == .bounce ? piece.normal : -piece.normal
        add(id: piece.id, position: piece.position + direction * 0.02, direction: direction, size: SIMD2(Double(piece.width), Double(piece.height)),
            candela: brightness * area, colour: RGB(radiance) / max(brightness, 1e-6),
            beam: SIMD4(Float(cos(0.95)), Float(cos(Self.maxHalfAngle)), 1, 0), halfAngle: Self.maxHalfAngle, isOmni: false, castsShadow: false, to: &plan)
    }

    private func add(
        id: String, position: SIMD3<Float>, direction: SIMD3<Float>, size: SIMD2<Double>, candela: Double, colour: RGB,
        beam: SIMD4<Float>, halfAngle: Double, isOmni: Bool, castsShadow: Bool, to plan: inout LightingPlan
    ) {
        guard candela > 1e-4 else { return }
        let area = size.x * size.y * (isOmni ? .pi / 4 : 1)
        // Beyond this the lamp adds less than a twentieth of a lux.
        let range = Float(min(60, max(3, (candela / 0.05).squareRoot())))
        // An unshaded lamp throws its shadows towards the action.
        let facing = isOmni ? simd_normalize(interest - position + SIMD3(0, -0.3, 0.001)) : simd_normalize(direction)
        let (right, up) = Self.axes(facing)
        var light = LightUniforms()
        light.position = SIMD4(position, range)
        light.radiance = SIMD4(SIMD3<Float>(colour) * Float(candela / area) * exposure, 1)
        light.direction = SIMD4(facing, Float(isOmni ? LIGHT_KIND_OMNI : LIGHT_KIND_PANEL))
        light.right = SIMD4(right, Float(size.x / 2))
        light.up = SIMD4(up, Float(size.y / 2))
        light.beam = beam
        light.shadow = SIMD4(-1, 0, 0, 0)
        if castsShadow, plan.shadowCount < Int(STAGE_MAX_SHADOWS) {
            let near: Float = 0.1, far = min(range, 40), tangent = Float(tan(isOmni ? Self.maxHalfAngle : halfAngle)) * 1.02
            light.shadowMatrix = .perspective(tanX: tangent, tanY: tangent, near: near, far: far) * .look(from: position, along: facing, up: up)
            light.shadow = SIMD4(Float(plan.shadowCount), near, far, 1 / tangent)
            plan.shadowCount += 1
        }
        plan.add(light, id: id)
    }

    static func axes(_ forward: SIMD3<Float>) -> (right: SIMD3<Float>, up: SIMD3<Float>) {
        let helper: SIMD3<Float> = abs(forward.y) > 0.98 ? SIMD3(0, 0, -1) : SIMD3(0, 1, 0)
        let right = simd_normalize(simd_cross(forward, helper))
        return (right, simd_cross(right, forward))
    }
}

/// The part of a room that a light can reach at all, or where anybody would see it. What lies outside of it is drawn without
/// asking the light.
struct LightReach {
    /// Light on a white wall that nobody can tell from the dark: eight stops below middle grey.
    private static let unseen: Float = 0.0005
    private let place, ahead: SIMD3<Float>
    private let range, edge, side: Float
    private let isEverywhere, isRound: Bool

    init(_ light: LightUniforms) {
        place = SIMD3(light.position.x, light.position.y, light.position.z)
        ahead = SIMD3(light.direction.x, light.direction.y, light.direction.z)
        let isFar = light.direction.w == Float(LIGHT_KIND_SUN), brightness = max(light.radiance.x, light.radiance.y, light.radiance.z)
        // The light of a lamp falls with the square of the distance.
        range = isFar ? 0 : min(light.position.w, (brightness * 4 * light.right.w * light.up.w / (Float.pi * Self.unseen)).squareRoot())
        (isEverywhere, isRound) = (isFar && brightness > Self.unseen, light.direction.w == Float(LIGHT_KIND_OMNI))
        // The shader fades a beam out completely at this angle.
        edge = min(1, max(-1, light.beam.y))
        side = max(0, 1 - edge * edge).squareRoot()
    }

    func meets(_ low: SIMD3<Float>, _ high: SIMD3<Float>) -> Bool {
        if isEverywhere { return true }
        guard range > 0 else { return false }
        let nearest = simd_clamp(place, low, high)
        guard simd_distance_squared(nearest, place) <= range * range else { return false }
        if isRound { return true }
        let middle = (low + high) * 0.5, half = (high - low) * 0.5, gap = middle - place, along = simd_dot(gap, ahead)
        // Behind the glowing face there is no light.
        guard along + simd_dot(simd_abs(ahead), half) > 0 else { return false }
        // A ball round the thing against the cone of the beam.
        let across = max(0, simd_length_squared(gap) - along * along).squareRoot()
        return edge * across - side * along <= simd_length(half)
    }
}

extension SIMD3 where Scalar == Float {
    init(_ v: SIMD3<Double>) { self.init(Float(v.x), Float(v.y), Float(v.z)) }
}

extension SIMD3 where Scalar == Double {
    init(_ v: SIMD3<Float>) { self.init(Double(v.x), Double(v.y), Double(v.z)) }
}
