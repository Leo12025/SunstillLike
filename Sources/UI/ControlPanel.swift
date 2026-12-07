import AppKit
import SwiftUI

struct ControlPanel: View {
    @ObservedObject private var controller = WallpaperController.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("SunstillLike", systemImage: "sun.max.fill")
                    .font(.headline)
                Spacer()
                if controller.followsSun {
                    Image(systemName: "clock.arrow.circlepath")
                        .foregroundStyle(.orange)
                        .help("跟随真实太阳")
                }
            }

            Image(nsImage: previewImage)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(height: 132)
                .clipShape(RoundedRectangle(cornerRadius: 8))

            HStack(alignment: .firstTextBaseline) {
                Text(timeText)
                    .font(.title3)
                    .monospaced()
                Spacer()
                Text(controller.city.name)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Slider(value: minutesBinding, in: 0...1439, step: 1)

            HStack {
                Label("日出 " + format(controller.position.sunrise), systemImage: "sunrise")
                Spacer()
                Label("日落 " + format(controller.position.sunset), systemImage: "sunset")
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            HStack(spacing: 16) {
                Text("高度 " + String(format: "%.1f", controller.position.altitude) + "°")
                Text("方位 " + String(format: "%.0f", controller.position.azimuth) + "°")
            }
            .font(.caption2)
            .foregroundStyle(.tertiary)

            Divider()

            Button(controller.followsSun ? "正在跟随太阳" : "恢复跟随太阳") {
                controller.followSun()
            }
            .disabled(controller.followsSun)
            .buttonStyle(.bordered)

            if let error = controller.lastError {
                Text(error)
                    .font(.caption2)
                    .foregroundStyle(.red)
            }
        }
        .padding(14)
        .frame(width: 320)
    }

    private var minutesBinding: Binding<Double> {
        Binding(
            get: {
                let calendar = Calendar(identifier: .gregorian)
                return Double(
                    calendar.component(.hour, from: controller.time) * 60
                        + calendar.component(.minute, from: controller.time)
                )
            },
            set: { controller.setTime(minutes: $0) }
        )
    }

    private var timeText: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: controller.time)
    }

    private func format(_ date: Date?) -> String {
        guard let date else { return "--:--" }
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    private var previewImage: NSImage {
        let cgImage = RenderEngine().image(
            for: controller.position,
            size: CGSize(width: 640, height: 400)
        )
        return NSImage(cgImage: cgImage, size: NSSize(width: 640, height: 400))
    }
}
