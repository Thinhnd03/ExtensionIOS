import SwiftUI

/// An HLS stream with several qualities: which one to download (height, bit rate, about how big).
struct StreamQualityScreen: View {
    let choice: StreamChoice
    @Environment(BrowserStore.self) private var store

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(choice.qualities) { quality in
                        Button { store.startStream(choice, quality: quality) } label: {
                            HStack(spacing: Space.m) {
                                VStack(alignment: .leading, spacing: Space.xxs) {
                                    if quality.height > 0 {
                                        Text(verbatim: "\(quality.height)p").font(.body.weight(.semibold))
                                    } else {
                                        Text("Chất lượng gốc").font(.body.weight(.semibold))
                                    }
                                    if quality.bitRate > 0 {
                                        Text(verbatim: (quality.bitRate / 1_000_000).formatted(.number.precision(.fractionLength(1))) + " Mb/s")
                                            .font(.footnote)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Spacer(minLength: 0)
                                if quality.size > 0 {
                                    Text(verbatim: "≈ " + quality.size.formatted(.byteCount(style: .file)))
                                        .font(.subheadline.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .tint(.primary)
                    }
                } header: {
                    Text(verbatim: choice.video.title)
                } footer: {
                    Text("Dài \(length). Video tải về chỉ xem được trong app.")
                }
            }
            .navigationTitle("Chọn chất lượng")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Huỷ", systemImage: "xmark") { store.choosing = nil }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var length: String {
        Duration.seconds(choice.duration)
            .formatted(.time(pattern: choice.duration >= 3600 ? .hourMinuteSecond : .minuteSecond))
    }
}
