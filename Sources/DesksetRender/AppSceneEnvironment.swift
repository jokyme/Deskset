import DesksetCore
import DesksetDraw

/// A projection's published drawing facts, with live versions from the app's existing resource services.
public final class AppSceneEnvironment: SceneEnvironment {
    private let scale: Double
    private let appearance: AppearanceStamp

    public init(scale: Double, appearance: SkinAppearance, appearanceName: String) {
        self.scale = scale
        self.appearance = AppearanceStamp(value: appearance, name: appearanceName)
    }

    public var stamp: EnvironmentStamp {
        EnvironmentStamp(scale: scale, fontGeneration: UInt64(Fonts.generation), appearance: appearance,
                         imageGeneration: DesksetDraw.Images.purgeGeneration)
    }

    public func imageStamp(_ path: String) -> ImageStamp? {
        DesksetDraw.Images.imageStamp(atPath: path)
    }
}
