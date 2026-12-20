import AVFoundation
import AppKit
import CoreGraphics
@preconcurrency import ScreenCaptureKit

@MainActor
final class VideoRecorder: NSObject, AVCaptureFileOutputRecordingDelegate {
    private let directory: URL
    private var onFinish: ((URL?) -> Void)?
    private var outputURL: URL?
    private var modernRecorder: AnyObject?
    private var modernStop: (() -> Void)?
    private var modernActive = false

    private let legacySession = AVCaptureSession()
    private let legacyOutput = AVCaptureMovieFileOutput()

    init(directory: URL) {
        self.directory = directory
        super.init()
    }

    var isRecording: Bool {
        modernActive || legacyOutput.isRecording
    }

    func start(onFinish: @escaping (URL?) -> Void) -> Bool {
        guard !isRecording else { return false }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        outputURL = directory.appendingPathComponent("SnapLite-\(Self.timestamp()).mp4")
        self.onFinish = onFinish

        if #available(macOS 15.0, *) {
            let url = outputURL
            let recorder = ModernVideoRecorder(outputURL: url) { [weak self] result in
                self?.modernRecorder = nil
                self?.modernStop = nil
                self?.modernActive = false
                self?.finish(url: result)
            }
            modernRecorder = recorder
            modernStop = { [weak recorder] in recorder?.stop() }
            modernActive = true
            Task { @MainActor [weak self, weak recorder] in
                guard let self, let recorder else { return }
                if !(await recorder.start()) {
                    self.modernRecorder = nil
                    self.modernStop = nil
                    self.modernActive = false
                    self.finish(url: nil)
                }
            }
            return true
        }
        return startLegacyCapture()
    }

    func stop() {
        if modernActive {
            modernStop?()
            return
        }
        guard legacyOutput.isRecording else { return }
        legacyOutput.stopRecording()
    }

    private func startLegacyCapture() -> Bool {
        let displayID = CGMainDisplayID()
        guard let input = AVCaptureScreenInput(displayID: displayID),
              legacySession.canAddInput(input),
              legacySession.canAddOutput(legacyOutput),
              let outputURL else {
            finish(url: nil)
            return false
        }
        input.minFrameDuration = CMTime(value: 1, timescale: 30)
        legacySession.addInput(input)
        legacySession.addOutput(legacyOutput)
        legacySession.startRunning()
        legacyOutput.startRecording(to: outputURL, recordingDelegate: self)
        return true
    }

    nonisolated func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL, from connections: [AVCaptureConnection], error: Error?) {
        Task { @MainActor [weak self] in
            self?.legacySession.stopRunning()
            self?.legacySession.inputs.forEach { self?.legacySession.removeInput($0) }
            self?.legacySession.outputs.forEach { self?.legacySession.removeOutput($0) }
            self?.finish(url: error == nil ? outputFileURL : nil)
        }
    }

    private func finish(url: URL?) {
        let callback = onFinish
        onFinish = nil
        callback?(url)
    }

    private static func timestamp() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter.string(from: Date())
    }
}

@available(macOS 15.0, *)
@MainActor
private final class ModernVideoRecorder: NSObject, SCRecordingOutputDelegate {
    private let outputURL: URL?
    private let onFinish: (URL?) -> Void
    private var stream: SCStream?
    private var output: SCRecordingOutput?
    private var finished = false

    init(outputURL: URL?, onFinish: @escaping (URL?) -> Void) {
        self.outputURL = outputURL
        self.onFinish = onFinish
        super.init()
    }

    func start() async -> Bool {
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            guard let display = content.displays.first(where: { $0.displayID == CGMainDisplayID() }) ?? content.displays.first,
                  let outputURL,
                  display.width > 0,
                  display.height > 0 else { return false }

            let filter = SCContentFilter(display: display, excludingWindows: [])
            let configuration = SCStreamConfiguration()
            configuration.width = display.width
            configuration.height = display.height
            configuration.minimumFrameInterval = CMTime(value: 1, timescale: 30)
            configuration.pixelFormat = kCVPixelFormatType_32BGRA
            configuration.showsCursor = true
            configuration.capturesAudio = false

            let recordingConfiguration = SCRecordingOutputConfiguration()
            recordingConfiguration.outputURL = outputURL
            recordingConfiguration.videoCodecType = AVVideoCodecType.h264
            recordingConfiguration.outputFileType = AVFileType.mp4
            let output = SCRecordingOutput(configuration: recordingConfiguration, delegate: self)
            let stream = SCStream(filter: filter, configuration: configuration, delegate: nil)
            try stream.addRecordingOutput(output)
            self.stream = stream
            self.output = output
            try await stream.startCapture()
            return true
        } catch {
            return false
        }
    }

    func stop() {
        guard let stream else { return }
        Task { @MainActor [weak self] in
            try? await stream.stopCapture()
            self?.stream = nil
            self?.output = nil
        }
    }

    nonisolated func recordingOutputDidStartRecording(_ recordingOutput: SCRecordingOutput) {}

    nonisolated func recordingOutput(_ recordingOutput: SCRecordingOutput, didFailWithError error: Error) {
        Task { @MainActor [weak self] in
            self?.complete(url: nil)
        }
    }

    nonisolated func recordingOutputDidFinishRecording(_ recordingOutput: SCRecordingOutput) {
        Task { @MainActor [weak self] in
            self?.complete(url: self?.outputURL)
        }
    }

    private func complete(url: URL?) {
        guard !finished else { return }
        finished = true
        onFinish(url)
    }
}
