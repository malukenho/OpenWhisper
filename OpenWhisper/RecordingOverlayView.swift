import SwiftUI
import Combine

// MARK: - Bubble overlay (Wispr Flow style)

struct RecordingOverlayView: View {
    @ObservedObject var manager: TranscriptionManager

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(manager.jobs.enumerated()), id: \.element.id) { index, job in
                BubbleRowView(job: job)
                if index < manager.jobs.count - 1 {
                    Rectangle()
                        .fill(Color.white.opacity(0.10))
                        .frame(height: 0.5)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color(white: 0.09).opacity(0.96))
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }
}

// MARK: - Per-job bubble row (Wispr Flow style)

struct BubbleRowView: View {
    @ObservedObject var job: TranscriptionJob

    @State private var audioLevels: [CGFloat] = [0.3, 0.5, 0.8, 0.6, 0.4, 0.7, 0.5]
    @State private var timerSub: AnyCancellable?

    var body: some View {
        HStack(spacing: 10) {
            // Target app icon
            Group {
                if let icon = job.appIcon {
                    Image(nsImage: icon)
                        .resizable()
                        .interpolation(.high)
                } else {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Color.white.opacity(0.15))
                }
            }
            .frame(width: 22, height: 22)
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))

            // State visualization
            stateView
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: 40)
        .onAppear {
            let pub = Timer.publish(every: 0.1, on: .main, in: .default).autoconnect()
            timerSub = pub.sink { _ in
                guard case .recording = job.state else { return }
                let level = job.recorder.updateMeters()
                let v = CGFloat(max(0.08, (level + 60) / 60))
                withAnimation(.spring(response: 0.12, dampingFraction: 0.5)) {
                    audioLevels = Array(audioLevels.dropFirst()) + [v]
                }
            }
        }
        .onDisappear {
            timerSub?.cancel()
            timerSub = nil
        }
    }

    @ViewBuilder
    private var stateView: some View {
        switch job.state {
        case .recording:
            HStack(alignment: .center, spacing: 3) {
                ForEach(0..<7, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(Color.white)
                        .frame(width: 2.5, height: max(4, audioLevels[i] * 28))
                }
            }
            .frame(height: 28)

        case .queued:
            HStack(alignment: .center, spacing: 3) {
                ForEach(0..<7, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(Color.white.opacity(0.22))
                        .frame(width: 2.5, height: 5)
                }
            }
            .frame(height: 28)

        case .transcribing, .postProcessing:
            ProgressView()
                .progressViewStyle(.circular)
                .tint(.white.opacity(0.80))
                .scaleEffect(0.72)
        }
    }
}

// MARK: - Shimmer text (shared for transcribing / post-processing states)

struct ShimmerText: View {
    let message: String
    var fontSize: CGFloat = 12

    var body: some View {
        TimelineView(.animation) { timeline in
            let duration: TimeInterval = 1.5
            let elapsed = timeline.date.timeIntervalSinceReferenceDate
            let phase = CGFloat(elapsed.truncatingRemainder(dividingBy: duration) / duration)

            Text(message)
                .font(.system(size: fontSize, weight: .medium))
                .foregroundColor(.white.opacity(0.3))
                .overlay(
                    GeometryReader { geo in
                        let width = geo.size.width
                        let maskWidth = width * 0.7
                        Text(message)
                            .font(.system(size: fontSize, weight: .medium))
                            .foregroundColor(.white)
                            .mask(
                                LinearGradient(
                                    gradient: Gradient(colors: [.clear, .white, .clear]),
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                                .frame(width: maskWidth)
                                .offset(x: -maskWidth + (phase * (width + maskWidth)))
                            )
                    }
                )
        }
    }
}
