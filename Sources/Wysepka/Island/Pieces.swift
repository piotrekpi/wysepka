import SwiftUI
import WysepkaCore

/// A row beside the notch: something on the left, something on the right, nothing between.
struct Wings<Leading: View, Trailing: View>: View {
    let notch: NotchMetrics
    let wing: Double
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: 0) {
            leading.frame(width: wing)
            Spacer(minLength: notch.width)
            trailing.frame(width: wing)
        }
        .frame(height: notch.height)
    }
}

/// A small swell that moves while music plays and calms down when it stops.
struct WaveView: View {
    let isMoving: Bool
    let color: Color

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 24, paused: !isMoving)) { context in
            Wave(
                phase: context.date.timeIntervalSinceReferenceDate
                    .truncatingRemainder(dividingBy: 3600),
                height: isMoving ? 1 : 0.15
            )
            .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
        .animation(.easeInOut(duration: 0.4), value: isMoving)
    }
}

private struct Wave: Shape {
    let phase: Double
    var height: Double

    var animatableData: Double {
        get { height }
        set { height = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let samples = 28
        return Path { path in
            for index in 0...samples {
                let x = Double(index) / Double(samples)
                // Two swells of different length keep it from looking mechanical.
                let swell = 0.6 * sin(x * 9 + phase * 5.2) + 0.4 * sin(x * 15 - phase * 3.7)
                let envelope = sin(.pi * x)
                let offset = CGFloat(swell * envelope * height)
                let point = CGPoint(
                    x: rect.minX + rect.width * CGFloat(x),
                    y: rect.midY + rect.height / 2 * offset)
                index == 0 ? path.move(to: point) : path.addLine(to: point)
            }
        }
    }
}

/// The sound that is playing right now, low tones on the left.
struct SoundView: View {
    @ObservedObject var equalizer: Equalizer
    let isPlaying: Bool
    let color: Color

    var body: some View {
        if equalizer.isEnabled {
            GeometryReader { geometry in
                let width = Double(geometry.size.width) / (Double(equalizer.bars.count) * 1.6 - 0.6)
                HStack(spacing: width * 0.6) {
                    ForEach(equalizer.bars.indices, id: \.self) { index in
                        Capsule()
                            .fill(color)
                            .frame(
                                width: width,
                                height: max(width, Double(geometry.size.height) * equalizer.bars[index]))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .animation(.linear(duration: 0.05), value: equalizer.bars)
        } else {
            WaveView(isMoving: isPlaying, color: color)
        }
    }
}

struct ArtworkView: View {
    let image: NSImage?
    let size: Double

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    LinearGradient(
                        colors: [Palette.lagoon, Palette.lagoon.opacity(0.45)],
                        startPoint: .top, endPoint: .bottom)
                    Image(systemName: "music.note")
                        .font(.system(size: size * 0.45, weight: .semibold))
                        .foregroundStyle(.black.opacity(0.55))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
    }
}

struct TimerRing: View {
    let timer: Countdown
    var lineWidth = 2.5

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            ZStack {
                Circle().stroke(Palette.track, lineWidth: lineWidth)
                Circle()
                    .trim(from: 0, to: timer.fractionLeft(at: context.date))
                    .stroke(
                        Palette.sand, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .padding(lineWidth / 2)
        }
    }
}

struct CountdownText: View {
    let timer: Countdown

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            Text(TimeText.countdown(timer.remaining(at: context.date)))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }
}

/// The smallest form of an activity, used in the bubble and on the left wing.
struct ActivityGlyph: View {
    @ObservedObject var model: IslandModel
    let activity: LiveActivity
    let size: Double

    var body: some View {
        switch activity {
        case .nowPlaying:
            ArtworkView(image: model.artwork, size: size)
        case .timer:
            if let timer = model.timer {
                TimerRing(timer: timer)
                    .overlay {
                        Image(systemName: timer.isRunning ? "hourglass" : "pause.fill")
                            .font(.system(size: size * 0.42, weight: .bold))
                            .foregroundStyle(Palette.sand)
                    }
                    .frame(width: size, height: size)
            }
        }
    }
}

struct LevelBar: View {
    let level: Double
    let color: Color

    var body: some View {
        GeometryReader { geometry in
            let shortest = level > 0 ? Double(geometry.size.height) : 0
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.track)
                Capsule().fill(color)
                    .frame(width: max(shortest, Double(geometry.size.width) * level))
            }
        }
        .animation(.spring(response: 0.25, dampingFraction: 0.8), value: level)
    }
}

struct BatteryGlyph: View {
    let percent: Int
    let color: Color

    var body: some View {
        HStack(spacing: 1.5) {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .strokeBorder(color.opacity(0.45), lineWidth: 1.2)
                .overlay(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2.2, style: .continuous)
                        .fill(color)
                        .frame(width: max(2, 18 * Double(min(100, percent)) / 100))
                        .padding(2)
                }
                .frame(width: 22, height: 11.5)
            Capsule().fill(color.opacity(0.45)).frame(width: 1.6, height: 4.5)
        }
    }
}

struct RoundButton: View {
    let symbol: String
    let label: String
    var size = 30.0
    var isProminent = false
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size * 0.45, weight: .semibold))
                .foregroundStyle(isProminent ? .black : .white)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: size, height: size)
                .background(
                    isProminent ? Palette.foam : isHovered ? Palette.button : .clear, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(PressedStyle())
        .onHover { isHovered = $0 }
        .help(label)
        .accessibilityLabel(label)
    }
}

struct PressedStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.88 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// A bar that can be dragged. Reports the final value only, unless `isContinuous`.
struct DragBar: View {
    let value: Double
    let color: Color
    let label: String
    var isContinuous = false
    var onDrag: (Double?) -> Void = { _ in }
    let onChange: (Double) -> Void

    @State private var dragged: Double?
    @State private var isHovered = false

    var body: some View {
        GeometryReader { geometry in
            let thickness: Double = isHovered || dragged != nil ? 7 : 5
            let width = Double(geometry.size.width)
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.track)
                Capsule().fill(color)
                    .frame(width: max(thickness, width * (dragged ?? value)))
            }
            .frame(height: thickness)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        let new = min(1, max(0, Double(gesture.location.x) / width))
                        dragged = new
                        onDrag(new)
                        if isContinuous { onChange(new) }
                    }
                    .onEnded { _ in
                        if let dragged { onChange(dragged) }
                        dragged = nil
                        onDrag(nil)
                    })
        }
        .frame(height: 14)
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovered)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue("\(Int((value * 100).rounded()))%")
        .accessibilityAdjustableAction { direction in
            onChange(min(1, max(0, value + (direction == .increment ? 0.05 : -0.05))))
        }
    }
}
