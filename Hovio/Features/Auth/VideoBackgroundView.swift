import AVFoundation
import SwiftUI

/// Owns the looping player. Muted before play, never touches the audio
/// session — a video background must never interrupt anyone's music.
@Observable
final class LoopingPlayerController {
    var didFail = false
    let player = AVQueuePlayer()
    private var looper: AVPlayerLooper?

    init(url: URL) {
        let item = AVPlayerItem(url: url)
        player.isMuted = true
        looper = AVPlayerLooper(player: player, templateItem: item)
        NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            self?.didFail = true
        }
    }

    func play() { player.play() }
    func pause() { player.pause() }
}

private struct PlayerLayerView: UIViewRepresentable {
    let player: AVQueuePlayer

    func makeUIView(context: Context) -> ContainerView {
        let view = ContainerView()
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: ContainerView, context: Context) {}

    final class ContainerView: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}

/// Looping muted video background — sign-up screen only (HOVIO.md §9).
/// Bundled locally, never streamed. Falls back to a static poster frame on
/// Reduce Motion or player failure, and pauses whenever the app isn't
/// active so a looping video doesn't drain battery in the background.
struct VideoBackgroundView: View {
    let videoResourceName: String
    let videoResourceExtension: String
    let posterImageName: String

    @State private var controller: LoopingPlayerController?
    @State private var reduceMotionEnabled = UIAccessibility.isReduceMotionEnabled
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            if shouldShowPoster {
                Image(posterImageName)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else if let controller {
                PlayerLayerView(player: controller.player)
            }
        }
        .ignoresSafeArea()
        .onAppear(perform: setUpIfNeeded)
        .onChange(of: scenePhase) { _, newPhase in
            guard !reduceMotionEnabled, controller?.didFail != true else { return }
            if newPhase == .active {
                controller?.play()
            } else {
                controller?.pause()
            }
        }
        .onReceive(
            NotificationCenter.default.publisher(for: UIAccessibility.reduceMotionStatusDidChangeNotification)
        ) { _ in
            reduceMotionEnabled = UIAccessibility.isReduceMotionEnabled
            if reduceMotionEnabled {
                controller?.pause()
            } else {
                controller?.play()
            }
        }
    }

    private var shouldShowPoster: Bool {
        reduceMotionEnabled || controller == nil || controller?.didFail == true
    }

    private func setUpIfNeeded() {
        guard controller == nil,
              let url = Bundle.main.url(forResource: videoResourceName, withExtension: videoResourceExtension)
        else { return }
        let newController = LoopingPlayerController(url: url)
        controller = newController
        if !reduceMotionEnabled {
            newController.play()
        }
    }
}
