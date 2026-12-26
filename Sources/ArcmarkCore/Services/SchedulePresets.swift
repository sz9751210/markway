import Foundation

enum SchedulePresets {
    struct Preset {
        let label: String
        let component: Calendar.Component
        let value: Int
    }

    static let all: [Preset] = [
        Preset(label: "1 小時後", component: .hour, value: 1),
        Preset(label: "1 天後", component: .day, value: 1),
        Preset(label: "2 天後", component: .day, value: 2),
        Preset(label: "3 天後", component: .day, value: 3),
        Preset(label: "1 週後", component: .day, value: 7),
        Preset(label: "2 週後", component: .day, value: 14)
    ]

    static func date(component: Calendar.Component, value: Int, from base: Date = Date()) -> Date? {
        Calendar.current.date(byAdding: component, value: value, to: base)
    }
}

final class ScheduleMenuPayload {
    let linkId: UUID
    let component: Calendar.Component
    let value: Int
    init(linkId: UUID, component: Calendar.Component, value: Int) {
        self.linkId = linkId
        self.component = component
        self.value = value
    }
}
