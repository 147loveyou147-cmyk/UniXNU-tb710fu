import AppIntents
import Foundation
import SwiftUI
import WidgetKit

private enum TB710FUControlBridge {
    static let rotPath = "/Users/Shared/tb710fu_controls/autorotate"
    static let alsPath = "/Users/Shared/tb710fu_controls/autobrightness"
    static let alsReqPath = "/Users/Shared/tb710fu_controls/autobrightness.req"
    static let notifyName = "com.tb710fu.controls.changed" as CFString

    private static func readFlag(_ path: String, defaultValue: Bool) -> Bool {
        guard let s = try? String(contentsOfFile: path, encoding: .utf8) else { return defaultValue }
        return s.trimmingCharacters(in: .whitespacesAndNewlines) == "1"
    }

    private static func writeFlag(_ path: String, _ value: Bool) {
        let content = value ? "1\n" : "0\n"
        try? content.write(toFile: path, atomically: true, encoding: .utf8)
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName(notifyName),
            nil, nil, true
        )
    }

    static func getAutoBrightness() -> Bool {
        readFlag(alsPath, defaultValue: true)
    }

    static func setAutoBrightness(_ value: Bool) {
        writeFlag(alsPath, value)
        writeFlag(alsReqPath, value)
    }

    static func getAutoRotate() -> Bool {
        readFlag(rotPath, defaultValue: false)
    }

    static func setAutoRotate(_ value: Bool) {
        writeFlag(rotPath, value)
    }
}

struct SetAutoBrightnessIntent: SetValueIntent {
    static var title: LocalizedStringResource = "自动亮度"
    @Parameter(title: "开启自动亮度")
    var value: Bool

    func perform() async throws -> some IntentResult {
        TB710FUControlBridge.setAutoBrightness(value)
        ControlCenter.shared.reloadControls(ofKind: "com.tb710fu.controls.autobrightness")
        return .result()
    }
}

struct AutoBrightnessValueProvider: ControlValueProvider {
    var previewValue: Bool { true }
    func currentValue() async throws -> Bool {
        TB710FUControlBridge.getAutoBrightness()
    }
}

struct AutoBrightnessControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(
            kind: "com.tb710fu.controls.autobrightness",
            provider: AutoBrightnessValueProvider()
        ) { isOn in
            ControlWidgetToggle("自动亮度", isOn: isOn, action: SetAutoBrightnessIntent()) { active in
                Label(active ? "开启" : "关闭", systemImage: active ? "sun.max.fill" : "sun.min")
            }
        }
        .displayName("自动亮度")
        .description("开关 TB710FU 自动调节亮度")
    }
}

struct SetAutoRotateIntent: SetValueIntent {
    static var title: LocalizedStringResource = "自动旋转"
    @Parameter(title: "开启自动旋转")
    var value: Bool

    func perform() async throws -> some IntentResult {
        TB710FUControlBridge.setAutoRotate(value)
        ControlCenter.shared.reloadControls(ofKind: "com.tb710fu.controls.autorotate")
        return .result()
    }
}

struct AutoRotateValueProvider: ControlValueProvider {
    var previewValue: Bool { false }
    func currentValue() async throws -> Bool {
        TB710FUControlBridge.getAutoRotate()
    }
}

struct AutoRotateControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(
            kind: "com.tb710fu.controls.autorotate",
            provider: AutoRotateValueProvider()
        ) { isOn in
            ControlWidgetToggle("自动旋转", isOn: isOn, action: SetAutoRotateIntent()) { active in
                Label(active ? "开启" : "已锁定", systemImage: active ? "rectangle.landscape.rotate" : "lock.rotation")
            }
        }
        .displayName("自动旋转")
        .description("根据重力传感器自动旋转屏幕")
    }
}

@main
struct TB710FUControlsBundle: WidgetBundle {
    var body: some Widget {
        AutoBrightnessControl()
        AutoRotateControl()
    }
}
