import SwiftUI
import Wording

@main
struct RollCreditsApp: App {
    @State private var game: Game?

    init() {
        Wording.language = LaunchPlan.current.language ?? .ofTheDevice
        LaunchPlan.watchWords()
        Typeface.register()
        _game = State(initialValue: Game.start())
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if let game {
                    RootView().opensDoors(game).environment(game).environment(game.stage)
                } else {
                    VStack(spacing: px(12)) {
                        Text(say("Roll Credits")).font(.title(34, heavy: true))
                        Text(say("This device cannot run Metal graphics, which the stage needs.")).font(.label(17)).foregroundStyle(Theme.dim)
                    }
                    .foregroundStyle(.white).frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.black)
                }
            }
            .preferredColorScheme(.dark)
            .cinema()
            .tint(.white)
            #if os(macOS)
            .frame(minWidth: 900, minHeight: 540)
            #endif
        }
        #if os(macOS)
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1280, height: 760)
        #elseif os(visionOS)
        .defaultSize(width: 1600, height: 900)
        #endif
        #if !os(tvOS)
        .commands { GoMenu(game: game) }
        #endif
    }
}
