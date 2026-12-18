import SwiftUI
import AppKit
import DaozaiCore

public struct MusicPageView: View {
    @ObservedObject var vm: DaozaiViewModel
    let palette: SkinPalette

    @State private var showVolumeSlider = false

    public var body: some View {
        let _ = vm.animationTime
        let track = vm.nowPlaying
        let pos = track.estimatedPosition(at: Date())
        let dur = max(1, track.duration)
        let ratio = track.duration > 0 ? max(0, min(1, pos / dur)) : 0

        VStack(spacing: 8) {
            HStack(alignment: .center, spacing: 12) {
                // Left: Artwork + Title/Artist + Progress bar
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 9) {
                        artworkView(track: track)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(track.hasTrack ? track.title : "暂未播放音乐")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(palette.primaryText)
                                .lineLimit(1)
                            Text(track.hasTrack ? (track.artist.isEmpty ? track.sourceApp : track.artist) : "打开 Apple Music 或 Spotify")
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
                                    .frame(height: 4)
                                Capsule()
                                    .fill(palette.primaryText)
                                    .frame(width: max(4, geo.size.width * CGFloat(ratio)), height: 4)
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
                        .frame(height: 8)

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
            .frame(height: 84)

            // Bottom transport bar
            HStack(spacing: 12) {
                Button {
                    vm.settings.showIslandLyrics.toggle()
                } label: {
                    Text("岛上歌词")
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

                Spacer()

                HStack(spacing: 18) {
                    Button { vm.mediaPrevious() } label: {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(palette.primaryText)
                    }
                    .buttonStyle(.plain)

                    Button { vm.mediaTogglePlayPause() } label: {
                        Image(systemName: track.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 16))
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

                Spacer()

                HStack(spacing: 5) {
                    if showVolumeSlider {
                        Slider(value: Binding(
                            get: { vm.systemMuted ? 0 : vm.systemVolume },
                            set: { vm.setVolume($0) }
                        ), in: 0...1)
                        .controlSize(.mini)
                        .frame(width: 58)
                    }
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            showVolumeSlider.toggle()
                        }
                    } label: {
                        Image(systemName: vm.systemMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.secondaryText)
                    }
                    .buttonStyle(.plain)
                    .help("调节音量")
                }
            }
        }
        .padding(.horizontal, 4)
    }

    @ViewBuilder
    private func artworkView(track: NowPlayingTrack) -> some View {
        if let data = track.artworkData, let img = NSImage(data: data) {
            Image(nsImage: img)
                .resizable()
                .scaledToFill()
                .frame(width: 46, height: 46)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        } else {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 235/255, green: 64/255, blue: 158/255), Color(red: 132/255, green: 72/255, blue: 245/255)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 46, height: 46)
                .overlay(
                    Image(systemName: "music.note")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(.white)
                )
        }
    }

    private var lyricsPanel: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !vm.nowPlaying.hasTrack {
                Text("暂无歌词")
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.dimText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            } else if vm.lyricsLoading {
                Text("正在匹配歌词…")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.dimText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            } else if vm.lyrics.lines.isEmpty {
                Text("未找到同步歌词")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.dimText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            } else {
                let idx = vm.currentLyricIndex ?? 0
                let prevText = idx > 0 ? vm.lyrics.lines[idx - 1].text : ""
                let currText = vm.lyrics.lines.indices.contains(idx) ? vm.lyrics.lines[idx].text : ""
                let nextText = vm.lyrics.lines.indices.contains(idx + 1) ? vm.lyrics.lines[idx + 1].text : ""

                VStack(alignment: .leading, spacing: 3.5) {
                    Text(prevText.isEmpty ? " " : prevText)
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.dimText)
                        .lineLimit(1)

                    Text(currText)
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(palette.primaryText)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(nextText.isEmpty ? " " : nextText)
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.dimText)
                        .lineLimit(1)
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
