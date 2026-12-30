import SwiftUI
import WysepkaCore

struct ExpandedView: View {
    @ObservedObject var model: IslandModel
    let page: IslandPage

    var body: some View {
        VStack(spacing: 0) {
            topRow
            Group {
                switch page {
                case .media: MediaPage(model: model)
                case .timer: TimerPage(model: model)
                case .overview: OverviewPage(model: model)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 20)
            .padding(.top, 6)
            .padding(.bottom, 16)
        }
    }

    private var topRow: some View {
        HStack(spacing: 0) {
            HStack(spacing: 2) {
                tab(.media, "music.note", tr("Music", "Muzyka"))
                tab(.timer, "timer", tr("Timer", "Minutnik"))
                tab(.overview, "water.waves", tr("Overview", "Przegląd"))
            }
            Spacer(minLength: model.notch.width)
            HStack(spacing: 6) {
                if let battery = model.battery {
                    Text("\(battery.percent)%")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(battery.isPluggedIn ? Palette.palm : Palette.secondary)
                }
                RoundButton(
                    symbol: "gearshape.fill", label: tr("Settings", "Ustawienia"), size: 24
                ) { model.actions.openSettings() }
            }
        }
        .padding(.horizontal, 14)
        .frame(height: model.notch.height)
    }

    private func tab(_ target: IslandPage, _ symbol: String, _ label: String) -> some View {
        Button {
            model.update { $0.select(target) }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(target == page ? .white : Palette.secondary)
                .frame(width: 30, height: 20)
                .background(target == page ? Palette.button : .clear, in: Capsule())
                .contentShape(Rectangle())
        }
        .buttonStyle(PressedStyle())
        .help(label)
        .accessibilityLabel(label)
        .accessibilityAddTraits(target == page ? .isSelected : [])
    }
}

// MARK: - Music

private struct MediaPage: View {
    @ObservedObject var model: IslandModel
    @State private var scrubbing: Double?

    var body: some View {
        if let media = model.media {
            HStack(spacing: 16) {
                Button { model.actions.openPlayer() } label: {
                    ArtworkView(image: model.artwork, size: 104)
                }
                .buttonStyle(PressedStyle())
                .help(tr("Open player", "Otwórz odtwarzacz"))
                .accessibilityLabel(tr("Open player", "Otwórz odtwarzacz"))

                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(media.title)
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                            Text(media.artist.isEmpty ? media.album : media.artist)
                                .font(.system(size: 13, weight: .medium, design: .rounded))
                                .foregroundStyle(Palette.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        SoundView(
                            equalizer: model.equalizer, isPlaying: media.isPlaying, color: model.mediaTint)
                            .frame(width: 32, height: 24)
                    }
                    Spacer(minLength: 2)
                    progress(media)
                    Spacer(minLength: 2)
                    controls(media)
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            VStack(spacing: 8) {
                WaveView(isMoving: false, color: Palette.lagoon).frame(width: 60, height: 14)
                Text(tr("Nothing is playing", "Nic teraz nie gra"))
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                Text(tr("Start music in any app and it will show up here.",
                        "Włącz muzykę w dowolnej aplikacji, a pojawi się tutaj."))
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(Palette.secondary)
            }
        }
    }

    private func progress(_ media: NowPlaying) -> some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            // Streams have no length, so there is nothing to seek in.
            if let duration = media.duration {
                let position = scrubbing.map { $0 * duration } ?? media.position(at: context.date)
                HStack(spacing: 8) {
                    time(position)
                    DragBar(
                        value: media.progress(at: context.date), color: model.mediaTint,
                        label: tr("Position", "Pozycja"), onDrag: { scrubbing = $0 },
                        onChange: { model.actions.seek($0 * duration) })
                    time(duration)
                }
            } else {
                HStack(spacing: 8) {
                    Capsule().fill(Palette.track).frame(height: 5)
                    time(media.position(at: context.date))
                }
            }
        }
    }

    private func time(_ seconds: TimeInterval) -> some View {
        Text(TimeText.clock(seconds))
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(Palette.secondary)
            .fixedSize()
    }

    private func controls(_ media: NowPlaying) -> some View {
        HStack(spacing: 14) {
            RoundButton(symbol: "backward.fill", label: tr("Previous", "Poprzedni")) {
                model.actions.previousTrack()
            }
            RoundButton(
                symbol: media.isPlaying ? "pause.fill" : "play.fill",
                label: media.isPlaying ? tr("Pause", "Wstrzymaj") : tr("Play", "Odtwórz"),
                size: 36, isProminent: true
            ) { model.actions.togglePlayPause() }
            RoundButton(symbol: "forward.fill", label: tr("Next", "Następny")) {
                model.actions.nextTrack()
            }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Timer

private struct TimerPage: View {
    @ObservedObject var model: IslandModel
    private static let presets = [1, 3, 5, 10, 15, 25, 45, 60]

    var body: some View {
        if let timer = model.timer {
            HStack(spacing: 18) {
                TimerRing(timer: timer, lineWidth: 6)
                    .overlay {
                        Image(systemName: "hourglass")
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundStyle(Palette.sand)
                    }
                    .frame(width: 84, height: 84)
                CountdownText(timer: timer)
                    .font(.system(size: 44, weight: .semibold, design: .rounded))
                    .frame(maxWidth: .infinity, alignment: .leading)
                VStack(spacing: 8) {
                    pill(
                        timer.isRunning ? tr("Pause", "Wstrzymaj") : tr("Resume", "Wznów"),
                        Palette.sand, .black) { model.actions.toggleTimer() }
                    pill("+1 min", Palette.button, .white) { model.actions.extendTimer() }
                    pill(tr("Cancel", "Anuluj"), Palette.button, Palette.coral) {
                        model.actions.cancelTimer()
                    }
                }
                .frame(width: 96)
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text(tr("Set a timer", "Nastaw minutnik"))
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                LazyVGrid(columns: Array(repeating: GridItem(spacing: 8), count: 4), spacing: 8) {
                    ForEach(Self.presets, id: \.self) { minutes in
                        pill("\(minutes) min", Palette.button, .white, height: 32) {
                            model.actions.startTimer(TimeInterval(minutes * 60))
                        }
                    }
                }
            }
        }
    }

    private func pill(
        _ title: String, _ background: Color, _ foreground: Color, height: Double = 27,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(foreground)
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .background(background, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(PressedStyle())
    }
}

// MARK: - Overview

private struct OverviewPage: View {
    @ObservedObject var model: IslandModel

    var body: some View {
        VStack(spacing: 12) {
            TimelineView(.everyMinute) { context in
                HStack(alignment: .firstTextBaseline) {
                    Text(context.date, format: .dateTime.hour().minute())
                        .font(.system(size: 42, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                    Spacer()
                    Text(context.date, format: .dateTime.weekday(.wide).day().month(.wide))
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(Palette.secondary)
                }
            }
            if let output = model.output {
                HStack(spacing: 10) {
                    Image(systemName: output.kind.symbol)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Palette.lagoon)
                        .frame(width: 20)
                    Text(output.name)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    DragBar(
                        value: model.volume, color: Palette.foam,
                        label: tr("Volume", "Głośność"), isContinuous: true,
                        onChange: { model.actions.setVolume($0) })
                        .frame(width: 170)
                }
            }
        }
    }
}
