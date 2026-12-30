import SwiftUI
import WysepkaCore

struct LiveView: View {
    @ObservedObject var model: IslandModel
    let activity: LiveActivity

    var body: some View {
        Wings(notch: model.notch, wing: IslandLayout.wing(for: activity, notch: model.notch)) {
            ActivityGlyph(model: model, activity: activity, size: model.notch.height - 10)
        } trailing: {
            switch activity {
            case .nowPlaying:
                SoundView(
                    equalizer: model.equalizer, isPlaying: model.media?.isPlaying == true,
                    color: model.mediaTint)
                    .frame(width: 22, height: 15)
            case .timer:
                if let timer = model.timer {
                    CountdownText(timer: timer)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(Palette.sand)
                        .padding(.trailing, 6)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(label)
    }

    private var label: String {
        switch activity {
        case .nowPlaying: return tr("Now playing", "Teraz odtwarzane") + ": \(model.media?.title ?? "")"
        case .timer: return tr("Timer", "Minutnik")
        }
    }
}

struct BannerView: View {
    @ObservedObject var model: IslandModel
    let banner: Banner

    private var notch: NotchMetrics { model.notch }

    var body: some View {
        VStack(spacing: 0) {
            Wings(notch: notch, wing: IslandLayout.wing(for: banner)) { leading } trailing: { trailing }
            if IslandLayout.dropHeight(for: banner) > 0 {
                drop
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.horizontal, 16)
                    .frame(height: IslandLayout.dropHeight(for: banner), alignment: .top)
            }
        }
        .font(.system(size: 13, weight: .semibold, design: .rounded))
    }

    // MARK: Left

    @ViewBuilder private var leading: some View {
        switch banner {
        case .volume(let level, let muted):
            symbol(Self.speaker(level: level, muted: muted), muted ? Palette.secondary : .white)
        case .brightness(let level):
            symbol(level < 0.4 ? "sun.min.fill" : "sun.max.fill", Palette.sand)
        case .battery(let event, _):
            Text(Self.batteryText(event)).lineLimit(1).minimumScaleFactor(0.7).padding(.leading, 12)
        case .audioDevice(_, let kind):
            symbol(kind.symbol, Palette.lagoon)
        case .track:
            symbol("music.note", model.mediaTint)
        case .unlocked:
            symbol("lock.open.fill", .white)
        case .timerFinished:
            Text(tr("Time's up", "Koniec")).foregroundStyle(Palette.sand).padding(.leading, 12)
        }
    }

    // MARK: Right

    @ViewBuilder private var trailing: some View {
        switch banner {
        case .volume(let level, let muted):
            LevelBar(level: muted ? 0 : level, color: Palette.foam)
                .frame(width: 70, height: 5)
                .padding(.trailing, 8)
        case .brightness(let level):
            LevelBar(level: level, color: Palette.sand)
                .frame(width: 70, height: 5)
                .padding(.trailing, 8)
        case .battery(let event, let percent):
            HStack(spacing: 5) {
                Text("\(percent)%").monospacedDigit()
                BatteryGlyph(percent: percent, color: Self.batteryColor(event))
            }
            .foregroundStyle(Self.batteryColor(event))
        case .audioDevice:
            symbol("checkmark.circle.fill", Palette.palm)
        case .track:
            SoundView(equalizer: model.equalizer, isPlaying: true, color: model.mediaTint)
                .frame(width: 22, height: 15)
        case .unlocked:
            symbol("checkmark", Palette.palm)
        case .timerFinished:
            symbol("bell.and.waves.left.and.right.fill", Palette.sand)
        }
    }

    // MARK: Below

    @ViewBuilder private var drop: some View {
        switch banner {
        case .track(let title, let artist):
            (Text(title) + Text(artist.isEmpty ? "" : "  \(artist)").foregroundColor(Palette.secondary))
        case .audioDevice(let name, _):
            Text(name)
        default:
            EmptyView()
        }
    }

    private func symbol(_ name: String, _ color: Color) -> some View {
        Image(systemName: name)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(color)
            .contentTransition(.symbolEffect(.replace))
    }

    static func speaker(level: Double, muted: Bool) -> String {
        if muted || level <= 0 { return "speaker.slash.fill" }
        if level < 0.34 { return "speaker.wave.1.fill" }
        return level < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"
    }

    private static func batteryText(_ event: BatteryEvent) -> String {
        switch event {
        case .pluggedIn: return tr("Charging", "Ładowanie")
        case .unplugged: return tr("On battery", "Na baterii")
        case .full: return tr("Charged", "Naładowana")
        case .low: return tr("Low battery", "Niski stan")
        case .critical: return tr("Plug in now", "Podłącz teraz")
        }
    }

    private static func batteryColor(_ event: BatteryEvent) -> Color {
        switch event {
        case .pluggedIn, .full: return Palette.palm
        case .unplugged: return .white
        case .low: return Palette.sand
        case .critical: return Palette.coral
        }
    }
}

extension AudioDeviceKind {
    var symbol: String {
        switch self {
        case .headphones: return "headphones"
        case .speaker: return "laptopcomputer"
        case .display: return "display"
        case .airplay: return "airplayaudio"
        case .usb: return "hifispeaker.fill"
        case .other: return "speaker.wave.2.fill"
        }
    }
}
