import Flutter
import AVFoundation
import Photos
import UIKit

class SceneDelegate: FlutterSceneDelegate, AVAudioPlayerDelegate {
  private var journalAudioPlayer: AVAudioPlayer?

  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    if let controller = window?.rootViewController as? FlutterViewController {
      OneSayLiveActivityController.register(with: controller.binaryMessenger)
      registerJournalMediaChannel(with: controller.binaryMessenger)
    }
  }

  private func registerJournalMediaChannel(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "com.screenremind/journal_media",
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(FlutterError(code: "UNAVAILABLE", message: "Scene is unavailable", details: nil))
        return
      }
      let args = call.arguments as? [String: Any]
      switch call.method {
      case "saveImageToPhotos":
        guard let path = args?["path"] as? String else {
          result(FlutterError(code: "BAD_ARGS", message: "Missing image path", details: nil))
          return
        }
        self.saveImageToPhotos(path: path, result: result)
      case "playAudio":
        guard let path = args?["path"] as? String else {
          result(FlutterError(code: "BAD_ARGS", message: "Missing audio path", details: nil))
          return
        }
        self.playAudio(path: path, result: result)
      case "stopAudio":
        self.stopAudio()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func saveImageToPhotos(path: String, result: @escaping FlutterResult) {
    guard let image = UIImage(contentsOfFile: path) else {
      result(FlutterError(code: "IMAGE_NOT_FOUND", message: "Image not found", details: path))
      return
    }

    let saveBlock = {
      PHPhotoLibrary.shared().performChanges({
        PHAssetChangeRequest.creationRequestForAsset(from: image)
      }) { success, error in
        DispatchQueue.main.async {
          if success {
            result(true)
          } else {
            result(
              FlutterError(
                code: "SAVE_FAILED",
                message: error?.localizedDescription ?? "Failed to save image",
                details: nil
              )
            )
          }
        }
      }
    }

    if #available(iOS 14, *) {
      PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
        switch status {
        case .authorized, .limited:
          saveBlock()
        default:
          DispatchQueue.main.async {
            result(FlutterError(code: "PHOTO_DENIED", message: "Photo permission denied", details: nil))
          }
        }
      }
    } else {
      PHPhotoLibrary.requestAuthorization { status in
        if status == .authorized {
          saveBlock()
        } else {
          DispatchQueue.main.async {
            result(FlutterError(code: "PHOTO_DENIED", message: "Photo permission denied", details: nil))
          }
        }
      }
    }
  }

  private func playAudio(path: String, result: @escaping FlutterResult) {
    DispatchQueue.main.async {
      do {
        let url = URL(fileURLWithPath: path)
        guard FileManager.default.fileExists(atPath: url.path) else {
          result(FlutterError(code: "AUDIO_NOT_FOUND", message: "Audio not found", details: path))
          return
        }
        try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try AVAudioSession.sharedInstance().setActive(true)
        self.journalAudioPlayer?.stop()
        self.journalAudioPlayer = try AVAudioPlayer(contentsOf: url)
        self.journalAudioPlayer?.delegate = self
        self.journalAudioPlayer?.prepareToPlay()
        self.journalAudioPlayer?.play()
        result(nil)
      } catch {
        result(FlutterError(code: "PLAY_FAILED", message: error.localizedDescription, details: nil))
      }
    }
  }

  private func stopAudio() {
    journalAudioPlayer?.stop()
    journalAudioPlayer = nil
  }

  func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    if journalAudioPlayer === player {
      journalAudioPlayer = nil
    }
  }
}
