import AppKit
import SwiftUI

struct ControlPanel: View {
    @ObservedObject private var controller = WallpaperController.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            preview
            timeControls
            Divider()
            lookGrid
            Divider()
            locationAndSettings
            if let error = controller.lastError {
                Text(error)
                    .font(.caption2)
                    .foregroundStyle(.red)
            }
        }
        .padding(14)
        .frame(width: 340)
    }

    // MARK: - 顶部状态

    private var header: some View {
        HStack {
            Label("SunstillLike", systemImage: "sun.max.fill")
                .font(.headline)
            Spacer()
            Text(controller.statusText)
                .font(.caption2)
                .foregroundStyle(controller.isPausedForFullScreen ? .orange : .secondary)
        }
    }

    // MARK: - 预览

    private var preview: some View {
        Image(nsImage: previewImage)
            .resizable()
            .aspectRatio(contentMode: .fill)
            .frame(height: 120)
            .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    // MARK: - 时间

    private var timeControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(timeText)
                    .font(.title3)
                    .monospaced()
                Spacer()
                Button(controller.followsSun ? "定格" : "跟随太阳") {
                    if controller.followsSun { controller.setTime(minutes: currentMinutes) }
                    else { controller.followSun() }
                }
                .buttonStyle(.borderless)
                .font(.caption)
            }
            Slider(value: minutesBinding, in: 0...1439, step: 1)
            HStack {
                Label("日出 " + format(controller.position.sunrise), systemImage: "sunrise")
                Spacer()
                Label("日落 " + format(controller.position.sunset), systemImage: "sunset")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    // MARK: - Look 网格

    private var lookGrid: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("光影外观").font(.caption).foregroundStyle(.secondary)
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4),
                spacing: 6
            ) {
                ForEach(Look.allCases) { item in
                    Button {
                        controller.setLook(item)
                    } label: {
                        VStack(spacing: 2) {
                            Image(nsImage: thumbnail(for: item))
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(height: 34)
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                            Text(item.label)
                                .font(.system(size: 9))
                                .lineLimit(1)
                        }
                        .padding(3)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(controller.look == item ? Color.accentColor.opacity(0.18) : Color.clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(controller.look == item ? Color.accentColor : Color.clear, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - 位置与设置

    private var locationAndSettings: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("地点").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("当前位置") { controller.useCurrentLocation() }
                    .buttonStyle(.borderless)
                    .font(.caption)
            }
            TextField("搜索城市", text: $controller.cityQuery)
                .textFieldStyle(.roundedBorder)
                .font(.caption)

            let results = Array(CityStore.search(controller.cityQuery).prefix(5))
            if !results.isEmpty {
                VStack(spacing: 2) {
                    ForEach(results) { item in
                        Button {
                            controller.selectCity(item)
                            controller.cityQuery = ""
                        } label: {
                            HStack {
                                Text(item.displayName)
                                if controller.city.id == item.id {
                                    Spacer()
                                    Image(systemName: "checkmark")
                                }
                            }
                            .font(.caption)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Picker("天空", selection: Binding(
                get: { controller.skyMode },
                set: { controller.setSkyMode($0) }
            )) {
                ForEach(SkyMode.allCases) { mode in
                    Text(mode.label).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .font(.caption)

            if controller.skyMode == .live {
                HStack(spacing: 4) {
                    Text("云量 \(Int(controller.cloudCover * 100))%")
                    if let updated = controller.lastWeatherUpdate {
                        Text("· 更新于 \(timeText(for: updated))")
                    }
                    Spacer()
                    Button("刷新") { controller.refreshNow() }
                        .buttonStyle(.borderless)
                        .font(.caption2)
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }

            Toggle("开机自启", isOn: Binding(
                get: { controller.launchAtLogin },
                set: { newValue in
                    Task { await controller.setLaunchAtLogin(newValue) }
                }
            ))
            .font(.caption)

            Divider()
            VStack(alignment: .leading, spacing: 4) {
                Text("屏保").font(.caption).foregroundStyle(.secondary)
                HStack {
                    Button("打开屏保目录") {
                        ScreenSaverInstaller.openScreenSaversDirectory()
                    }
                    Button("屏保设置") {
                        ScreenSaverInstaller.openScreenSaverSettings()
                    }
                }
                .buttonStyle(.borderless)
                .font(.caption2)
                Text("用 Xcode 编译 SunstillSaver target，将 .saver 拖入打开的目录即可")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    // MARK: - 辅助

    private var minutesBinding: Binding<Double> {
        Binding(get: { currentMinutes }, set: { controller.setTime(minutes: $0) })
    }

    private var currentMinutes: Double {
        let calendar = Calendar(identifier: .gregorian)
        return Double(
            calendar.component(.hour, from: controller.time) * 60
                + calendar.component(.minute, from: controller.time)
        )
    }

    private var timeText: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: controller.time)
    }

    private func format(_ date: Date?) -> String {
        guard let date else { return "--:--" }
        return timeText(for: date)
    }

    private func timeText(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    private var previewImage: NSImage {
        let cgImage = RenderEngine().image(
            for: controller.position,
            look: controller.look,
            cloudCover: controller.skyMode == .overcast ? 0.9 : 0,
            size: CGSize(width: 680, height: 400)
        )
        return NSImage(cgImage: cgImage, size: NSSize(width: 680, height: 400))
    }

    private func thumbnail(for look: Look) -> NSImage {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 8 * 3_600)!
        let date = cal.date(from: DateComponents(year: 2026, month: 6, day: 21, hour: 16))!
        let position = SolarEngine.position(at: date, latitude: 39.9042, longitude: 116.4074)
        let cgImage = RenderEngine().image(for: position, look: look, size: CGSize(width: 200, height: 90))
        return NSImage(cgImage: cgImage, size: NSSize(width: 200, height: 90))
    }
}
