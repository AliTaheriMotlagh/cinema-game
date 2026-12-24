import SwiftUI

@main
struct RollCreditsApp: App {
    @State private var game = Game.start()

    var body: some Scene {
        WindowGroup {
            Group {
                if let game {
                    RootView().environment(game).environment(game.stage)
                } else {
                    VStack(spacing: 12) {
                        Text("Roll Credits").font(.title(34, heavy: true))
                        Text("This device cannot run Metal graphics, which the stage needs.").font(.label(17)).foregroundStyle(Theme.dim)
                    }
                    .foregroundStyle(.white).frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.black)
                }
            }
            .preferredColorScheme(.dark)
            .statusBarHidden()
            .persistentSystemOverlays(.hidden)
            .tint(.white)
        }
    }
}
