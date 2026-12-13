import Combine
import Foundation
import SwiftUI
import WidgetKit

final class TB710FUControlsModel: ObservableObject {
    private let rotPath = "/Users/Shared/tb710fu_controls/autorotate"
    private let alsPath = "/Users/Shared/tb710fu_controls/autobrightness"
    private let alsReqPath = "/Users/Shared/tb710fu_controls/autobrightness.req"
    private let notifyName = "com.tb710fu.controls.changed" as CFString

    @Published var autoBrightness: Bool = true
    @Published var autoRotate: Bool = false

    private var timer: Timer?

    init() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.refresh()
        }
    }

    private func readFlag(_ path: String, defaultValue: Bool) -> Bool {
        guard let s = try? String(contentsOfFile: path, encoding: .utf8) else { return defaultValue }
        return s.trimmingCharacters(in: .whitespacesAndNewlines) == "1"
    }

    private func writeFlag(_ path: String, _ value: Bool) {
        let content = value ? "1\n" : "0\n"
        try? content.write(toFile: path, atomically: true, encoding: .utf8)
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName(notifyName),
            nil, nil, true
        )
    }

    func refresh() {
        let als = readFlag(alsPath, defaultValue: true)
        let rot = readFlag(rotPath, defaultValue: false)
        if als != autoBrightness { autoBrightness = als }
        if rot != autoRotate { autoRotate = rot }
    }

    func setAutoBrightness(_ value: Bool) {
        autoBrightness = value
        writeFlag(alsPath, value)
        writeFlag(alsReqPath, value)
        ControlCenter.shared.reloadControls(ofKind: "com.tb710fu.controls.autobrightness")
    }

    func setAutoRotate(_ value: Bool) {
        autoRotate = value
        writeFlag(rotPath, value)
        ControlCenter.shared.reloadControls(ofKind: "com.tb710fu.controls.autorotate")
    }
}

@main
struct TB710FUControlsApp: App {
    @StateObject private var model = TB710FUControlsModel()

    var body: some Scene {
        MenuBarExtra("TB710FU 控制", systemImage: model.autoRotate ? "ipad.landscape" : "sun.max.fill") {
            Toggle("自动亮度", isOn: Binding(
                get: { model.autoBrightness },
                set: { model.setAutoBrightness($0) }
            ))
            Toggle("自动旋转", isOn: Binding(
                get: { model.autoRotate },
                set: { model.setAutoRotate($0) }
            ))
            Divider()
            Button("刷新状态") {
                model.refresh()
                ControlCenter.shared.reloadAllControls()
            }
            Button("退出") {
                NSApplication.shared.terminate(nil)
            }
        }
    }
}
