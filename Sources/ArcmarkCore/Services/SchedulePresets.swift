import Foundation

enum SchedulePresets {
    struct Preset {
        let label: String
        let component: Calendar.Component
        let value: Int
    }

    static var all: [Preset] { [
        Preset(label: tr("1 小時後", "In 1 hour"), component: .hour, value: 1),
        Preset(label: tr("1 天後", "In 1 day"), component: .day, value: 1),
        Preset(label: tr("2 天後", "In 2 days"), component: .day, value: 2),
        Preset(label: tr("3 天後", "In 3 days"), component: .day, value: 3),
        Preset(label: tr("1 週後", "In 1 week"), component: .day, value: 7),
        Preset(label: tr("2 週後", "In 2 weeks"), component: .day, value: 14)
    ] }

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
