import SwiftUI

/// The sky and the mountain for one time of day, decoded off the main thread. Only the current
/// time of day stays in memory; loading starts under the launch mark.
@MainActor
final class ClimbPictures {
    static let shared = ClimbPictures()

    struct Pair: Equatable {
        let time: ClimbTime
        let sky: UIImage
        let mountain: UIImage
    }

    private(set) var current: Pair?
    private var loading: (time: ClimbTime, task: Task<Pair?, Never>)?

    func load(_ time: ClimbTime) async -> Pair? {
        if let current, current.time == time { return current }
        if let loading, loading.time == time { return await loading.task.value }
        let task = Task { await Self.decode(time) }
        loading = (time, task)
        let pair = await task.value
        // A newer time of day may have been asked for meanwhile.
        if loading?.time == time {
            loading = nil
            if let pair { current = pair }
        }
        return pair
    }

    /// Full size, or smaller for the theme preview, which keeps its own copy.
    static func decode(_ time: ClimbTime, width: CGFloat? = nil) async -> Pair? {
        async let sky = picture("ClimbSky\(time.rawValue)", width: width)
        async let mountain = picture("ClimbMountain\(time.rawValue)", width: width)
        guard let sky = await sky, let mountain = await mountain else { return nil }
        return Pair(time: time, sky: sky, mountain: mountain)
    }

    private static func picture(_ name: String, width: CGFloat?) async -> UIImage? {
        guard let image = UIImage(named: name) else { return nil }
        guard let width else { return await image.byPreparingForDisplay() }
        return await image.byPreparingThumbnail(ofSize: CGSize(width: width, height: image.size.height / image.size.width * width))
    }
}
