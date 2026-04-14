import Foundation
import SwiftUI
import AppKit
import Combine
import AVFoundation

private final class SystemVolumeDucker {
    private struct VolumeState {
        let outputVolume: Int
        let isMuted: Bool
    }

    private var savedState: VolumeState?
    private let duckedVolume = 5

    func beginDictation() {
        guard savedState == nil else { return }

        guard let state = currentState() else {
            print("Could not read current system volume.")
            return
        }

        savedState = state

        if !setMuted(false) {
            print("Could not clear mute before ducking system volume.")
        }

        if !setOutputVolume(min(state.outputVolume, duckedVolume)) {
            print("Could not duck system volume.")
        }
    }

    func endDictation() {
        guard let savedState else { return }

        if !setOutputVolume(savedState.outputVolume) {
            print("Could not restore previous system volume.")
        }

        if !setMuted(savedState.isMuted) {
            print("Could not restore previous mute state.")
        }

        self.savedState = nil
    }

    private func currentState() -> VolumeState? {
        let script = """
        set volumeSettings to get volume settings
        return (output volume of volumeSettings as text) & "," & (output muted of volumeSettings as text)
        """

        guard let output = runAppleScript(script) else { return nil }
        let parts = output.split(separator: ",", maxSplits: 1).map(String.init)
        guard parts.count == 2, let volume = Int(parts[0]) else { return nil }
        return VolumeState(outputVolume: volume, isMuted: parts[1].trimmingCharacters(in: .whitespacesAndNewlines) == "true")
    }

    @discardableResult
    private func setOutputVolume(_ volume: Int) -> Bool {
        runAppleScript("set volume output volume \(max(0, min(100, volume)))") != nil
    }

    @discardableResult
    private func setMuted(_ muted: Bool) -> Bool {
        runAppleScript("set volume \(muted ? "with" : "without") output muted") != nil
    }

    private func runAppleScript(_ script: String) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script]

        let outputPipe = Pipe()
        let errorPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = errorPipe

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            print("Failed to run osascript: \(error)")
            return nil
        }

        let errorData = errorPipe.fileHandleForReading.readDataToEndOfFile()
        if process.terminationStatus != 0 {
            let message = String(data: errorData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Unknown AppleScript error"
            print("AppleScript volume command failed: \(message)")
            return nil
        }

        let outputData = outputPipe.fileHandleForReading.readDataToEndOfFile()
        return String(data: outputData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private final class DictationCuePlayer {
    private let startPlayer: AVAudioPlayer?
    private let stopPlayer: AVAudioPlayer?

    init(bundle: Bundle = .main) {
        startPlayer = Self.makePlayer(named: "dictation-start", bundle: bundle)
        stopPlayer = Self.makePlayer(named: "dictation-stop", bundle: bundle)
    }

    func playStart() {
        play(startPlayer, label: "dictation-start.wav")
    }

    func playStop() {
        play(stopPlayer, label: "dictation-stop.wav")
    }

    private func play(_ player: AVAudioPlayer?, label: String) {
        guard let player else {
            print("Missing dictation cue: \(label)")
            return
        }

        player.stop()
        player.currentTime = 0
        player.play()
    }

    private static func makePlayer(named name: String, bundle: Bundle) -> AVAudioPlayer? {
        let resourceURL =
            bundle.url(forResource: name, withExtension: "wav") ??
            bundle.url(forResource: name, withExtension: "wav", subdirectory: "Resources")

        guard let resourceURL else {
            print("Could not find bundled dictation cue: \(name).wav")
            return nil
        }

        do {
            let player = try AVAudioPlayer(contentsOf: resourceURL)
            player.prepareToPlay()
            return player
        } catch {
            print("Could not load dictation cue \(name).wav: \(error)")
            return nil
        }
    }
}

class TranscriptionManager: ObservableObject {
    enum RecordingMode {
        case none
        case pushToTalk
        case handsFree
    }

    // All active jobs: recording, queued, transcribing, post-processing
    @Published var jobs: [TranscriptionJob] = []
    @Published var history: [TranscriptionEntry] = []
    @Published var currentMode: RecordingMode = .none

    // Computed state used by the menu bar and hotkey logic
    var isRecording: Bool { jobs.contains { $0.state == .recording } }
    var isTranscribing: Bool {
        jobs.contains { job in
            if case .postProcessing = job.state { return true }
            return job.state == .transcribing
        }
    }

    // Persistent binary paths
    @AppStorage("whisperPath") var whisperPath: String = "/opt/homebrew/bin/whisper"
    @AppStorage("ffmpegPath") var ffmpegPath: String = "/opt/homebrew/bin/ffmpeg"
    @AppStorage("copyToClipboardEnabled") var copyToClipboardEnabled: Bool = true

    // Whisper configuration
    @AppStorage("whisperModel") var whisperModel: String = "base"
    @AppStorage("whisperLanguage") var whisperLanguage: String = ""
    @AppStorage("whisperInitialPrompt") var whisperInitialPrompt: String = ""

    @Published var isPeelHovered: Bool = false

    private var isFnKeyCurrentlyPressed = false
    private var lastFnDownTime: Date = Date.distantPast
    private var pttStopTimer: Timer?
    private var peelHoverExitWorkItem: DispatchWorkItem?
    // Ensures only one whisper process runs at a time
    private var isTranscriptionRunning = false

    private let gemini = GeminiService()
    private let rulesStore = PostProcessingStore.shared
    private let cuePlayer = DictationCuePlayer()
    private let volumeDucker = SystemVolumeDucker()

    var dictationStats: DictationStats {
        DictationStats(entries: history)
    }

    var shouldExpandPersistentPeel: Bool { isPeelHovered || !jobs.isEmpty }

    var isAccessibilityTrusted: Bool {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        return AXIsProcessTrustedWithOptions(options as CFDictionary)
    }

    private let whisper = WhisperService()
    private var overlayWindow: NSWindow?
    private var eventMonitor: Any?

    // Screen where recording was triggered — drives correct overlay placement per monitor
    private var overlayTargetScreen: NSScreen?

    init() {
        loadHistory()
    }

    func toggleRecording() {
        if isRecording {
            stopAndTranscribe()
        } else {
            start()
        }
    }

    func cancelRecording() {
        guard let job = jobs.first(where: { $0.state == .recording }) else { return }
        _ = job.recorder.stopRecording()
        volumeDucker.endDictation()
        removeJob(job)
        cuePlayer.playStop()
    }

    func getAudioLevel() -> Float {
        return jobs.first(where: { $0.state == .recording })?.recorder.updateMeters() ?? -160
    }

    func setPeelHovered(_ hovered: Bool) {
        peelHoverExitWorkItem?.cancel()

        if hovered {
            guard !isPeelHovered else { return }
            isPeelHovered = true
            updateOverlay()
            return
        }

        let collapseWorkItem = DispatchWorkItem { [weak self] in
            guard let self, self.isPeelHovered else { return }
            self.isPeelHovered = false
            self.updateOverlay()
        }

        peelHoverExitWorkItem = collapseWorkItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: collapseWorkItem)
    }

    func refreshFloatingUI() {
        updateOverlay()
    }

    // MARK: - Recording

    private func start() {
        let targetApp = NSWorkspace.shared.frontmostApplication
        let job = TranscriptionJob(targetApp: targetApp)

        // Capture the focused AX element's window and PID *before* we take focus.
        // This lets us target the exact browser window / terminal tab and paste
        // in the background without bringing the app to the front.
        let (axWindow, pid) = Self.captureAXTarget()
        job.targetWindow = axWindow
        job.targetPID = pid > 0 ? pid : (targetApp?.processIdentifier ?? 0)

        AVCaptureDevice.requestAccess(for: .audio) { granted in
            DispatchQueue.main.async {
                guard granted else {
                    print("Microphone access denied.")
                    return
                }
                self.volumeDucker.beginDictation()
                self.cuePlayer.playStart()
                job.recorder.startRecording()
                // Capture the display where the user is working so the overlay lands on the right monitor
                let mouseScreen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })
                self.overlayTargetScreen = mouseScreen ?? NSScreen.main
                self.objectWillChange.send()
                self.jobs.append(job)
                self.updateOverlay()
            }
        }
    }

    /// Walks the Accessibility tree to find the focused window and its owning PID.
    /// Returns `(nil, 0)` gracefully if accessibility permissions are missing.
    private static func captureAXTarget() -> (window: AXUIElement?, pid: pid_t) {
        let sysWide = AXUIElementCreateSystemWide()
        var focusedRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
                sysWide, kAXFocusedUIElementAttribute as CFString, &focusedRef) == .success,
              let focused = focusedRef else { return (nil, 0) }

        let focusedElement = focused as! AXUIElement

        // PID of the focused element's process
        var pid: pid_t = 0
        AXUIElementGetPid(focusedElement, &pid)

        // Walk up to the enclosing window
        var windowRef: CFTypeRef?
        var window: AXUIElement?
        if AXUIElementCopyAttributeValue(
                focusedElement, kAXWindowAttribute as CFString, &windowRef) == .success,
           let w = windowRef {
            window = (w as! AXUIElement)
        }

        return (window, pid)
    }

    private func stopAndTranscribe() {
        guard let job = jobs.first(where: { $0.state == .recording }) else { return }

        // Discard recordings shorter than 1 second — too brief to be intentional
        guard Date().timeIntervalSince(job.startedAt) >= 1.0 else {
            _ = job.recorder.stopRecording()
            volumeDucker.endDictation()
            removeJob(job)
            cuePlayer.playStop()
            return
        }

        job.audioURL = job.recorder.stopRecording()
        volumeDucker.endDictation()
        cuePlayer.playStop()
        setJobState(job, .queued)
        processNextQueued()
    }

    // MARK: - Queue

    /// Returns (creating if needed) the persistent directory for saved audio recordings.
    private func audioStorageDirectory() -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("OpenWhisper/Recordings")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Starts transcribing the next queued job if no transcription is already running.
    private func processNextQueued() {
        guard !isTranscriptionRunning,
              let job = jobs.first(where: { $0.state == .queued }) else { return }
        guard let audioURL = job.audioURL else {
            // Audio file missing — drop the job silently
            removeJob(job)
            processNextQueued()
            return
        }

        // Copy the recording to persistent storage BEFORE whisper deletes the temp file.
        let dest = audioStorageDirectory().appendingPathComponent("\(job.id.uuidString).wav")
        try? FileManager.default.copyItem(at: audioURL, to: dest)
        job.savedAudioURL = dest

        isTranscriptionRunning = true
        setJobState(job, .transcribing)

        whisper.transcribe(
            audioURL: audioURL,
            whisperPath: whisperPath,
            ffmpegPath: ffmpegPath,
            model: whisperModel,
            language: whisperLanguage,
            initialPrompt: whisperInitialPrompt
        ) { text in
            DispatchQueue.main.async {
                if let text = text, !text.isEmpty {
                    self.applyPostProcessing(to: text, job: job)
                } else {
                    self.isTranscriptionRunning = false
                    self.removeJob(job)
                    self.processNextQueued()
                }
            }
        }
    }

    // MARK: - Post-processing

    private func applyPostProcessing(to text: String, job: TranscriptionJob) {
        let bundleID = job.targetApp?.bundleIdentifier
        let rule = rulesStore.rule(for: bundleID)

        switch rule?.action {
        case .shortcut(let name):
            setJobState(job, .postProcessing("Running Shortcut"))
            runShortcut(name: name, input: text, job: job)
        case .gemini(let prompt):
            let apiKey = rulesStore.geminiAPIKey
            guard !apiKey.isEmpty else {
                print("Gemini API key not configured, inserting raw text.")
                insertText(text, originalText: text, source: nil, job: job)
                return
            }
            setJobState(job, .postProcessing("Processing with Gemini"))
            Task {
                do {
                    let result = try await self.gemini.process(text: text, prompt: prompt, apiKey: apiKey)
                    await MainActor.run { self.insertText(result, originalText: text, source: "Gemini AI", job: job) }
                } catch {
                    print("[Gemini] Error: \(error.localizedDescription)")
                    await MainActor.run { self.insertText(text, originalText: text, source: nil, job: job) }
                }
            }
        case .fileTagging:
            let tagged = FileTaggingService.apply(text)
            insertText(tagged, originalText: text, source: tagged != text ? "@ File Tagging" : nil, job: job)
        default:
            insertText(text, originalText: text, source: nil, job: job)
        }
    }

    private func runShortcut(name: String, input: String, job: TranscriptionJob) {
        // Use per-job temp file name to avoid collisions between concurrent shortcuts
        let tmpURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("whisper_input_\(job.id.uuidString).txt")
        do {
            try input.write(to: tmpURL, atomically: true, encoding: .utf8)
        } catch {
            print("Failed to write shortcut input: \(error)")
            insertText(input, originalText: input, source: nil, job: job)
            return
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        process.arguments = ["run", name, "--input-path", tmpURL.path]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.terminationHandler = { [weak self] _ in
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let plain = Self.plainText(from: data).trimmingCharacters(in: .whitespacesAndNewlines)
            DispatchQueue.main.async {
                if plain.isEmpty {
                    self?.insertText(input, originalText: input, source: nil, job: job)
                } else {
                    self?.insertText(plain, originalText: input, source: "Shortcut: \(name)", job: job)
                }
            }
            try? FileManager.default.removeItem(at: tmpURL)
        }
        do {
            try process.run()
        } catch {
            print("Failed to run shortcut: \(error)")
            insertText(input, originalText: input, source: nil, job: job)
        }
    }

    /// Converts raw Data that may be RTF, RTFD, or plain UTF-8 text into a plain String.
    private static func plainText(from data: Data) -> String {
        if let attributed = try? NSAttributedString(data: data,
                                                    options: [.documentType: NSAttributedString.DocumentType.rtf],
                                                    documentAttributes: nil) {
            return attributed.string
        }
        if let attributed = try? NSAttributedString(data: data,
                                                    options: [.documentType: NSAttributedString.DocumentType.rtfd],
                                                    documentAttributes: nil) {
            return attributed.string
        }
        return String(data: data, encoding: .utf8) ?? ""
    }

    // MARK: - Text insertion

    private func insertText(_ text: String, originalText: String, source: String?, job: TranscriptionJob) {
        let isDifferent = text != originalText
        addToHistory(originalText, processedText: isDifferent ? text : nil, processingSource: source, audioURL: job.savedAudioURL)

        print("Transcription: \(text)")
        NSSound(named: "Glass")?.play()

        let savedItems: [NSPasteboardItem]? = copyToClipboardEnabled ? nil : {
            NSPasteboard.general.pasteboardItems?.map { item in
                let copy = NSPasteboardItem()
                for type in item.types {
                    if let data = item.data(forType: type) { copy.setData(data, forType: type) }
                }
                return copy
            }
        }()

        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)

        // Activate the target app so it regains keyboard focus, then raise the
        // specific window within it (e.g. the right browser tab / iTerm2 pane).
        job.targetApp?.activate(options: .activateIgnoringOtherApps)
        if let window = job.targetWindow {
            AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        }

        // Wait long enough for the app to become active and restore its focused field.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            let source = CGEventSource(stateID: .combinedSessionState)
            let vDown = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: true)
            vDown?.flags = .maskCommand
            let vUp = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: false)
            vUp?.flags = .maskCommand

            // Post Cmd+V to the session tap so it reaches the now-active app.
            vDown?.post(tap: .cgAnnotatedSessionEventTap)
            vUp?.post(tap: .cgAnnotatedSessionEventTap)

            self.isTranscriptionRunning = false
            self.removeJob(job)
            self.processNextQueued()

            if let saved = savedItems {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    let pb = NSPasteboard.general
                    pb.clearContents()
                    if !saved.isEmpty { pb.writeObjects(saved) }
                }
            }
        }
    }

    // MARK: - Overlay

    private func updateOverlay() {
        updatePersistentPeelOverlay()
        overlayWindow?.orderFrontRegardless()
    }

    private func updatePersistentPeelOverlay() {
        let expanded = shouldExpandPersistentPeel
        let isRecording = jobs.contains { $0.state == .recording }
        let isBusy = !jobs.isEmpty

        let width: CGFloat
        let height: CGFloat

        if expanded {
            width = isRecording ? 184 : (isBusy ? 210 : 176)
            height = 56
        } else {
            width = 60
            height = 18
        }

        let screen = preferredOverlayScreen()
        let targetFrame = NSRect(
            x: screen.frame.minX + (screen.frame.width - width) / 2,
            y: screen.frame.minY + 3,
            width: width,
            height: height
        )
        let level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)

        if overlayWindow == nil {
            let window = makeOverlayWindow(width: width, height: height, level: level)
            overlayWindow = window
            overlayWindow?.setFrame(targetFrame, display: false)
        } else {
            overlayWindow?.setFrame(targetFrame, display: true, animate: true)
        }
    }

    private func makeOverlayWindow(width: CGFloat, height: CGFloat, level: NSWindow.Level) -> NSWindow {
        let window = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: width, height: height),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.level = level
        window.hasShadow = false
        window.isFloatingPanel = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.hidesOnDeactivate = false
        window.isMovableByWindowBackground = false
        window.isReleasedWhenClosed = false
        window.acceptsMouseMovedEvents = true
        window.contentView = NSHostingView(rootView: PersistentPeelView(manager: self))
        return window
    }

    private func preferredOverlayScreen() -> NSScreen {
        if !jobs.isEmpty, let overlayTargetScreen {
            return overlayTargetScreen
        }

        if let mouseScreen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) {
            return mouseScreen
        }

        return NSScreen.screens.first ?? NSScreen.main!
    }

    // MARK: - Helpers

    /// Updates a job's state and notifies the manager's observers so the UI refreshes.
    private func setJobState(_ job: TranscriptionJob, _ state: JobState) {
        objectWillChange.send()
        job.state = state
        updateOverlay()
    }

    private func removeJob(_ job: TranscriptionJob) {
        objectWillChange.send()
        jobs.removeAll { $0.id == job.id }
        updateOverlay()
    }

    private func addToHistory(_ text: String, processedText: String? = nil, processingSource: String? = nil, audioURL: URL? = nil) {
        let entry = TranscriptionEntry(text: text, processedText: processedText, processingSource: processingSource, date: Date(), audioURL: audioURL)
        history.insert(entry, at: 0)
        saveHistory()
    }

    private func saveHistory() {
        if let encoded = try? JSONEncoder().encode(history) {
            UserDefaults.standard.set(encoded, forKey: "transcriptionHistory")
        }
    }

    private func loadHistory() {
        if let data = UserDefaults.standard.data(forKey: "transcriptionHistory"),
           let decoded = try? JSONDecoder().decode([TranscriptionEntry].self, from: data) {
            history = decoded
        }
    }

    /// Deletes the persistent audio file for a single entry (if any).
    func deleteEntryAudio(_ entry: TranscriptionEntry) {
        if let url = entry.audioURL {
            try? FileManager.default.removeItem(at: url)
        }
    }

    /// Deletes all persisted audio files for the current history.
    func clearAllAudio() {
        for entry in history { deleteEntryAudio(entry) }
    }

    // MARK: - Hotkey

    func setupHotkey() {
        print("Setting up FN key monitor...")

        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
        }

        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        let isTrusted = AXIsProcessTrustedWithOptions(options as CFDictionary)
        print("Accessibility permissions trusted: \(isTrusted)")

        eventMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            guard let self = self else { return }
            let isFnDown = event.modifierFlags.contains(.function)
            if isFnDown && !self.isFnKeyCurrentlyPressed {
                self.isFnKeyCurrentlyPressed = true
                self.handleFnDown()
            } else if !isFnDown && self.isFnKeyCurrentlyPressed {
                self.isFnKeyCurrentlyPressed = false
                self.handleFnUp()
            }
        }
    }

    private func handleFnDown() {
        let now = Date()
        let doublePressThreshold: TimeInterval = 0.4

        DispatchQueue.main.async {
            self.pttStopTimer?.invalidate()
            self.pttStopTimer = nil

            if self.isRecording && self.currentMode == .handsFree {
                print("Stopping hands-free recording...")
                self.stopAndTranscribe()
                self.currentMode = .none
            } else if now.timeIntervalSince(self.lastFnDownTime) < doublePressThreshold {
                print("Double press detected! Switching to hands-free mode.")
                self.currentMode = .handsFree
                if !self.isRecording {
                    self.start()
                }
            } else {
                print("FN Down: Starting PTT recording...")
                self.currentMode = .pushToTalk
                if !self.isRecording {
                    self.start()
                }
            }
            self.lastFnDownTime = now
        }
    }

    private func handleFnUp() {
        DispatchQueue.main.async {
            if self.currentMode == .pushToTalk {
                print("FN Up: Waiting to see if it's a double-press...")
                self.pttStopTimer?.invalidate()
                self.pttStopTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: false) { [weak self] _ in
                    guard let self = self else { return }
                    DispatchQueue.main.async {
                        if self.currentMode == .pushToTalk {
                            print("PTT timer expired: Stopping recording...")
                            self.stopAndTranscribe()
                            self.currentMode = .none
                        }
                    }
                }
            }
        }
    }
}
