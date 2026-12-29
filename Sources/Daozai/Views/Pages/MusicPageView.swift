import SwiftUI
import AppKit
import DaozaiCore

public struct MusicPageView: View {
    @ObservedObject var vm: DaozaiViewModel
    let palette: SkinPalette

    @State private var showVolumeSlider = false
    @State private var showOutputPicker = false

    private var activeOutputIcon: String {
        vm.audioOutputDevices.first(where: \.isDefault)?.transportKind.symbolName ?? "airplayaudio"
    }

    public var body: some View {
        let _ = vm.animationTime
        let track = vm.nowPlaying
        let pos = track.estimatedPosition(at: Date())
        let dur = max(1, track.duration)
        let ratio = track.duration > 0 ? max(0, min(1, pos / dur)) : 0

        ZStack {
            VStack(spacing: 8) {
                HStack(alignment: .center, spacing: 12) {
                    // Left: Artwork + Title/Artist + Seekable Progress bar
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 10) {
                            Button {
                                vm.activateMediaPlayer()
                            } label: {
                                artworkView(track: track)
                            }
                            .buttonStyle(.plain)
                            .help(track.hasTrack ? "点击唤起播放器" : "点击打开音乐播放器")

                            VStack(alignment: .leading, spacing: 3) {
                                Text(track.hasTrack ? track.title : vm.t("暂未播放音乐", "Not Playing"))
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(palette.primaryText)
                                    .lineLimit(1)
                                Text(track.hasTrack ? (track.artist.isEmpty ? track.sourceApp : track.artist) : vm.t("打开 Apple Music / 网易云 / Spotify", "Launch Apple Music / Spotify / NetEase"))
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(palette.secondaryText)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }

                        // Seekable Progress bar
                        VStack(spacing: 3) {
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(palette.trackBackground)
                                        .frame(height: 4.5)
                                    Capsule()
                                        .fill(palette.primaryText)
                                        .frame(width: max(4, geo.size.width * CGFloat(ratio)), height: 4.5)
                                }
                                .contentShape(Rectangle())
                                .gesture(
                                    DragGesture(minimumDistance: 0)
                                        .onEnded { val in
                                            guard track.duration > 0 else { return }
                                            let pct = max(0, min(1, Double(val.location.x / max(1, geo.size.width))))
                                            vm.mediaSeek(to: pct * track.duration)
                                        }
                                )
                            }
                            .frame(height: 9)

                            HStack {
                                Text(formatMMSS(pos))
                                Spacer()
                                Text(track.duration > 0 ? "-\(formatMMSS(max(0, track.duration - pos)))" : "--:--")
                            }
                            .font(.system(size: 9.5, design: .rounded).monospacedDigit())
                            .foregroundStyle(palette.dimText)
                        }
                    }
                    .frame(width: 196)

                    // Right: Live Synced Lyrics panel
                    lyricsPanel
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxHeight: .infinity)

                // Bottom transport, inline lyrics offset, audio output switcher & volume bar
                HStack(spacing: 8) {
                    HStack(spacing: 4) {
                        Button {
                            vm.settings.showIslandLyrics.toggle()
                        } label: {
                            Text(vm.t("岛上歌词", "Lyrics"))
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(vm.settings.showIslandLyrics ? .white : palette.secondaryText)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(
                                    Capsule().fill(
                                        vm.settings.showIslandLyrics
                                            ? DaozaiColors.accent(for: .music).opacity(0.85)
                                            : palette.buttonBackground
                                    )
                                )
                        }
                        .buttonStyle(.plain)

                        // Inline lyrics offset micro-adjust (-0.5s / +0.5s)
                        HStack(spacing: 2) {
                            Button { vm.adjustLyricsOffset(by: -0.5) } label: {
                                Image(systemName: "minus")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundStyle(palette.secondaryText)
                                    .frame(width: 15, height: 17)
                            }
                            .buttonStyle(.plain)
                            .help("歌词提前 0.5 秒")

                            Button { vm.resetLyricsOffset() } label: {
                                Text(offsetBadgeText)
                                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(abs(vm.settings.lyricsOffsetSeconds) > 0.05 ? DaozaiColors.accent(for: .music) : palette.dimText)
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                            .buttonStyle(.plain)
                            .help("点击重置歌词偏移为 0.0s")

                            Button { vm.adjustLyricsOffset(by: 0.5) } label: {
                                Image(systemName: "plus")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundStyle(palette.secondaryText)
                                    .frame(width: 15, height: 17)
                            }
                            .buttonStyle(.plain)
                            .help("歌词延后 0.5 秒")
                        }
                        .padding(.horizontal, 3)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(palette.buttonBackground.opacity(0.85)))
                    }

                    Spacer(minLength: 4)

                    HStack(spacing: 15) {
                        Button { vm.mediaPrevious() } label: {
                            Image(systemName: "backward.fill")
                                .font(.system(size: 13))
                                .foregroundStyle(palette.primaryText)
                        }
                        .buttonStyle(.plain)

                        Button { vm.mediaTogglePlayPause() } label: {
                            Image(systemName: track.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 15.5))
                                .foregroundStyle(palette.primaryText)
                                .frame(width: 28, height: 28)
                                .background(Circle().fill(palette.buttonBackground))
                        }
                        .buttonStyle(.plain)

                        Button { vm.mediaNext() } label: {
                            Image(systemName: "forward.fill")
                                .font(.system(size: 13))
                                .foregroundStyle(palette.primaryText)
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer(minLength: 4)

                    HStack(spacing: 6) {
                        if showVolumeSlider {
                            Slider(value: Binding(
                                get: { vm.systemMuted ? 0 : vm.systemVolume },
                                set: { vm.setVolume($0) }
                            ), in: 0...1)
                            .controlSize(.mini)
                            .frame(width: 52)
                        }

                        Button {
                            withAnimation(.easeInOut(duration: 0.16)) {
                                showOutputPicker = false
                                showVolumeSlider.toggle()
                            }
                        } label: {
                            Image(systemName: vm.systemMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                .font(.system(size: 11.5))
                                .foregroundStyle(showVolumeSlider ? DaozaiColors.blue : palette.secondaryText)
                                .frame(width: 22, height: 22)
                                .background(Circle().fill(palette.buttonBackground.opacity(0.75)))
                        }
                        .buttonStyle(.plain)
                        .help("调节音量")

                        Button {
                            vm.refreshAudioOutputs()
                            withAnimation(.easeInOut(duration: 0.18)) {
                                showVolumeSlider = false
                                showOutputPicker.toggle()
                            }
                        } label: {
                            Image(systemName: activeOutputIcon)
                                .font(.system(size: 11))
                                .foregroundStyle(showOutputPicker ? DaozaiColors.blue : palette.secondaryText)
                                .frame(width: 22, height: 22)
                                .background(Circle().fill(showOutputPicker ? DaozaiColors.blue.opacity(0.2) : palette.buttonBackground.opacity(0.75)))
                        }
                        .buttonStyle(.plain)
                        .help("切换音频输出设备")
                    }
                }
            }
            .opacity(showOutputPicker ? 0.16 : 1.0)
            .allowsHitTesting(!showOutputPicker)

            if showOutputPicker {
                audioOutputOverlay
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .padding(.horizontal, 4)
    }

    private var offsetBadgeText: String {
        let off = vm.settings.lyricsOffsetSeconds
        if abs(off) < 0.05 { return "0s" }
        return String(format: "%+.1fs", off)
    }

    private var audioOutputOverlay: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "hifispeaker.2.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(DaozaiColors.blue)
                Text(vm.t("切换音频输出设备", "Audio Output Device"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.primaryText)
                Spacer()
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        showOutputPicker = false
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(palette.secondaryText)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(palette.buttonBackground))
                }
                .buttonStyle(.plain)
            }

            if vm.audioOutputDevices.isEmpty {
                Text("未检测到可用音频输出设备")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.secondaryText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 4) {
                        ForEach(vm.audioOutputDevices) { dev in
                            Button {
                                vm.selectAudioOutput(dev)
                                withAnimation(.easeInOut(duration: 0.15)) {
                                    showOutputPicker = false
                                }
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: dev.transportKind.symbolName)
                                        .font(.system(size: 12))
                                        .foregroundStyle(dev.isDefault ? DaozaiColors.blue : palette.secondaryText)
                                        .frame(width: 18)
                                    Text(dev.name)
                                        .font(.system(size: 11.5, weight: dev.isDefault ? .semibold : .regular))
                                        .foregroundStyle(palette.primaryText)
                                        .lineLimit(1)
                                    Spacer()
                                    if dev.isDefault {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.system(size: 12))
                                            .foregroundStyle(DaozaiColors.blue)
                                    }
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(dev.isDefault ? DaozaiColors.blue.opacity(0.18) : palette.cardBackground)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(palette.cardBackground.opacity(0.95))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(palette.strokeBorder, lineWidth: 1))
        )
    }

    @ViewBuilder
    private func artworkView(track: NowPlayingTrack) -> some View {
        ZStack {
            if track.hasTrack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(vm.cloudTint.opacity(0.32))
                    .frame(width: 56, height: 56)
                    .blur(radius: 10)
            }
            if let img = vm.nowPlayingArtworkImage {
                Image(nsImage: img)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 52, height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .shadow(color: vm.cloudTint.opacity(0.30), radius: 6, x: 0, y: 2)
                    .id(track.trackKey)
                    .transition(.opacity)
            } else {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 235/255, green: 64/255, blue: 158/255), Color(red: 132/255, green: 72/255, blue: 245/255)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 52, height: 52)
                    .overlay(
                        Image(systemName: "music.note")
                            .font(.system(size: 21, weight: .semibold))
                            .foregroundStyle(.white)
                    )
            }
        }
        .animation(.easeInOut(duration: 0.25), value: track.trackKey)
    }

    private var lyricsPanel: some View {
        VStack(alignment: .leading, spacing: 5) {
            if !vm.nowPlaying.hasTrack {
                let players = MediaService.availableQuickPlayers()
                VStack(alignment: .leading, spacing: 6) {
                    Text(vm.t("快速打开音乐播放器", "Quick Launch Player"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.secondaryText)

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 5), GridItem(.flexible(), spacing: 5)], spacing: 5) {
                        ForEach(players) { player in
                            Button {
                                MediaService.launchPlayer(bundleID: player.id)
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: player.symbol)
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .foregroundStyle(player.installed ? DaozaiColors.accent(for: .music) : palette.dimText)
                                    Text(player.name)
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(player.installed ? palette.primaryText : palette.dimText)
                                        .lineLimit(1)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 7)
                                .padding(.vertical, 5)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(player.installed ? palette.cardBackground : palette.buttonBackground.opacity(0.4))
                                )
                            }
                            .buttonStyle(.plain)
                            .disabled(!player.installed)
                            .help(player.installed ? vm.t("打开 \(player.name)", "Open \(player.name)") : vm.t("未安装 \(player.name)", "\(player.name) not installed"))
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            } else if vm.lyricsLoading {
                Text(vm.t("正在匹配歌词…", "Loading lyrics…"))
                    .font(.system(size: 11))
                    .foregroundStyle(palette.dimText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            } else if vm.lyrics.lines.isEmpty {
                Text(vm.t("未找到同步歌词", "No synced lyrics found"))
                    .font(.system(size: 11))
                    .foregroundStyle(palette.dimText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            } else {
                let idx = vm.currentLyricIndex ?? 0
                let prev2 = idx > 1 ? vm.lyrics.lines[idx - 2].text : ""
                let prev1 = idx > 0 ? vm.lyrics.lines[idx - 1].text : ""
                let currText = vm.lyrics.lines.indices.contains(idx) ? vm.lyrics.lines[idx].text : ""
                let next1 = vm.lyrics.lines.indices.contains(idx + 1) ? vm.lyrics.lines[idx + 1].text : ""
                let next2 = vm.lyrics.lines.indices.contains(idx + 2) ? vm.lyrics.lines[idx + 2].text : ""

                VStack(alignment: .leading, spacing: 4) {
                    if vm.settings.uniformExpandedSize && !prev2.isEmpty {
                        Text(prev2)
                            .font(.system(size: 10))
                            .foregroundStyle(palette.dimText.opacity(0.6))
                            .lineLimit(1)
                    }
                    Text(prev1.isEmpty ? " " : prev1)
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.dimText)
                        .lineLimit(1)

                    Text(currText)
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(palette.primaryText)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(next1.isEmpty ? " " : next1)
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.dimText)
                        .lineLimit(1)

                    if vm.settings.uniformExpandedSize && !next2.isEmpty {
                        Text(next2)
                            .font(.system(size: 10))
                            .foregroundStyle(palette.dimText.opacity(0.6))
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }
        .padding(.leading, 4)
    }

    private func formatMMSS(_ seconds: Double) -> String {
        let total = max(0, Int(seconds))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}
