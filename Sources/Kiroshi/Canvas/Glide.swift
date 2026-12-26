import KiroshiCore
import QuartzCore

/// Everything that can glide. Sizes never do: each step would resize the program inside.
struct Layout: Equatable {
    var camera = Camera()
    var origins: [UUID: CGPoint] = [:]

    /// Starts new panes where they will end, so they do not fly in.
    func adding(_ other: Layout) -> Layout {
        Layout(camera: camera, origins: origins.merging(other.origins) { mine, _ in mine })
    }
}

struct Glide {
    let start: Layout
    let end: Layout
    let startedAt: CFTimeInterval

    func layout(at progress: Double) -> Layout {
        let eased = 1 - pow(1 - progress, 3)
        let origins = end.origins.map { id, target in
            let origin = start.origins[id] ?? target
            return (id, CGPoint(x: origin.x + (target.x - origin.x) * eased, y: origin.y + (target.y - origin.y) * eased))
        }
        return Layout(
            camera: start.camera.gliding(to: end.camera, progress: eased),
            origins: Dictionary(uniqueKeysWithValues: origins)
        )
    }
}
