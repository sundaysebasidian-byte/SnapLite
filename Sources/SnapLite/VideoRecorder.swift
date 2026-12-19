import AVFoundation
import AppKit
import CoreGraphics

@MainActor
final class VideoRecorder: NSObject, AVCaptureFileOutputRecordingDelegate {
    private let session = AVCaptureSession()
    private let output = AVCaptureMovieFileOutput()
    private let directory: URL
    private var onFinish: ((URL?) -> Void)?

    init(directory: URL) {
        self.directory = directory
        super.init()
    }

    var isRecording: Bool { output.isRecording }

    func start(onFinish: @escaping (URL?) -> Void) -> Bool {
        guard !isRecording else { return false }
        let displayID = CGMainDisplayID()
        guard let input = AVCaptureScreenInput(displayID: displayID) else { return false }
        input.minFrameDuration = CMTime(value: 1, timescale: 30)
        guard session.canAddInput(input), session.canAddOutput(output) else { return false }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("SnapLite-\(Self.timestamp()).mov")
        session.addInput(input)
        session.addOutput(output)
        self.onFinish = onFinish
        session.startRunning()
        output.startRecording(to: url, recordingDelegate: self)
        return true
    }

    func stop() {
        guard isRecording else { return }
        output.stopRecording()
    }

    nonisolated func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL, from connections: [AVCaptureConnection], error: Error?) {
        let succeeded = error == nil
        Task { @MainActor [weak self] in
            self?.finishRecording(url: outputFileURL, succeeded: succeeded)
        }
    }

    private func finishRecording(url outputFileURL: URL, succeeded: Bool) {
        session.stopRunning()
        session.inputs.forEach { session.removeInput($0) }
        session.outputs.forEach { session.removeOutput($0) }
        let url = succeeded ? outputFileURL : nil
        onFinish?(url)
        onFinish = nil
    }

    private static func timestamp() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter.string(from: Date())
    }
}
