import SwiftUI
import Combine

struct PersistentPeelView: View {
    @ObservedObject var manager: TranscriptionManager

    private var recordingJob: TranscriptionJob? {
        manager.jobs.first(where: { $0.state == .recording })
    }

    private var transcribingCount: Int {
        manager.jobs.count { job in
            if case .postProcessing = job.state { return true }
            return job.state == .transcribing
        }
    }

    private var queuedCount: Int {
        manager.jobs.count { $0.state == .queued }
    }

    var body: some View {
        ZStack {
            Color.clear

            if manager.shouldExpandPersistentPeel {
                expandedPeel
            } else {
                collapsedPeel
            }
        }
        .contentShape(Rectangle())
        .onHover { manager.setPeelHovered($0) }
        .animation(.spring(response: 0.28, dampingFraction: 0.82), value: manager.shouldExpandPersistentPeel)
    }

    private var collapsedPeel: some View {
        Button(action: manager.toggleRecording) {
            Capsule()
                .fill(Color.black.opacity(0.72))
                .overlay(
                    Capsule()
                        .stroke(Color.white.opacity(0.18), lineWidth: 1)
                )
                .frame(width: 44, height: 8)
                .frame(width: 60, height: 18)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help("Start dictation")
    }

    @ViewBuilder
    private var expandedPeel: some View {
        if let recordingJob {
            recordingPeel(for: recordingJob)
        } else if !manager.jobs.isEmpty {
            processingPeel
        } else {
            idlePeel
        }
    }

    private var idlePeel: some View {
        Button(action: manager.toggleRecording) {
            peelShell {
                HStack(spacing: 12) {
                    Circle()
                        .fill(Color.white.opacity(0.12))
                        .frame(width: 30, height: 30)
                        .overlay(
                            Image(systemName: "mic.fill")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(.white)
                        )

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Start dictating")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white)
                        Text("Click here or hold FN")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.white.opacity(0.58))
                    }

                    Spacer(minLength: 0)
                }
            }
        }
        .buttonStyle(.plain)
        .help("Start dictation")
    }

    private func recordingPeel(for job: TranscriptionJob) -> some View {
        peelShell {
            HStack(spacing: 12) {
                PeelControlButton(symbol: "xmark", background: Color.white.opacity(0.15), action: manager.cancelRecording)

                PeelWaveformView(recorder: job.recorder)
                    .frame(maxWidth: .infinity)

                PeelControlButton(symbol: "stop.fill", background: Color.red.opacity(0.92), action: manager.toggleRecording)
            }
        }
    }

    private var processingPeel: some View {
        peelShell {
            HStack(spacing: 12) {
                PeelQueueStack(jobs: manager.jobs)

                VStack(alignment: .leading, spacing: 2) {
                    Text(transcribingCount > 0 ? "Processing dictation" : "Queued for Whisper")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(.white)

                    Text(statusSubtitle)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.white.opacity(0.58))
                }

                Spacer(minLength: 0)

                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(.white.opacity(0.9))
                    .scaleEffect(0.7)
            }
        }
    }

    private var statusSubtitle: String {
        if queuedCount > 0 && transcribingCount > 0 {
            return "\(transcribingCount) active, \(queuedCount) queued"
        }
        if queuedCount > 0 {
            return "\(queuedCount) item\(queuedCount == 1 ? "" : "s") waiting"
        }
        return "Transcribing and post-processing"
    }

    private func peelShell<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 27, style: .continuous)

        return content()
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(shape.fill(Color.black.opacity(0.94)))
            .overlay(shape.stroke(Color.white.opacity(0.16), lineWidth: 1))
            .clipShape(shape)
            .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
            .contentShape(shape)
    }
}

private struct PeelControlButton: View {
    let symbol: String
    let background: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(background)
                .frame(width: 28, height: 28)
                .overlay(
                    Image(systemName: symbol)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                )
        }
        .buttonStyle(.plain)
    }
}

private struct PeelWaveformView: View {
    let recorder: AudioRecorder

    @State private var levels: [CGFloat] = [0.18, 0.34, 0.56, 0.74, 0.90, 0.74, 0.56, 0.34, 0.18]
    @State private var timerSub: AnyCancellable?

    var body: some View {
        HStack(alignment: .center, spacing: 4) {
            ForEach(0..<levels.count, id: \.self) { index in
                Capsule()
                    .fill(Color.white)
                    .frame(width: 4, height: max(6, levels[index] * 24))
            }
        }
        .frame(height: 28)
        .onAppear {
            let publisher = Timer.publish(every: 0.09, on: .main, in: .common).autoconnect()
            timerSub = publisher.sink { _ in
                let level = recorder.updateMeters()
                let normalized = CGFloat(max(0.14, min(1.0, (level + 60) / 60)))
                let next = max(0.14, normalized)
                withAnimation(.spring(response: 0.18, dampingFraction: 0.58)) {
                    levels = Array(levels.dropFirst()) + [next]
                }
            }
        }
        .onDisappear {
            timerSub?.cancel()
            timerSub = nil
        }
    }
}

private struct PeelQueueStack: View {
    let jobs: [TranscriptionJob]

    private let iconSize: CGFloat = 22
    private let overlap: CGFloat = 8

    var body: some View {
        let visibleJobs = Array(jobs.prefix(3))

        ZStack(alignment: .leading) {
            ForEach(Array(visibleJobs.enumerated()), id: \.element.id) { index, job in
                iconView(for: job)
                    .offset(x: CGFloat(index) * (iconSize - overlap))
                    .zIndex(Double(visibleJobs.count - index))
            }

            if jobs.count > 3 {
                Text("+\(jobs.count - 3)")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(
                        Capsule()
                            .fill(Color.white.opacity(0.14))
                    )
                    .offset(x: CGFloat(visibleJobs.count) * (iconSize - overlap) + 4)
            }
        }
        .frame(width: max(30, CGFloat(visibleJobs.count) * (iconSize - overlap) + 18), alignment: .leading)
    }

    @ViewBuilder
    private func iconView(for job: TranscriptionJob) -> some View {
        if let icon = job.appIcon {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .frame(width: iconSize, height: iconSize)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(Color.black, lineWidth: 1.5)
                )
        } else {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.white.opacity(0.16))
                .frame(width: iconSize, height: iconSize)
        }
    }
}
