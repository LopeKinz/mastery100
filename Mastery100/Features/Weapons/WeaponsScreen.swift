import SwiftUI

/// Every weapon by class, with how far its ladder is.
struct WeaponsScreen: View {
    let data: GameData
    @Environment(ProgressStore.self) private var progress
    @Environment(Router.self) private var router

    var body: some View {
        let career = Career(data: data, profile: progress.active)
        RootPage(tab: .weapons) {
            PageTitle(title: "Weapons")
            LinkRow(title: "Camos all weapons share", detail: "From Military 1 to Orion Reforged") { router.open(.camos) }.padding(.top, 12)
            ForEach(data.classes) { group in
                PageSection(group.name, detail: career.goldText(group)) {
                    VStack(spacing: 0) { ForEach(data.weapons(in: group)) { WeaponRow(weapon: $0, career: career) } }
                }
            }
        }
    }
}

private struct WeaponRow: View {
    let weapon: Weapon
    let career: Career
    @Environment(Router.self) private var router

    private var detail: String {
        switch career.access(weapon) {
        case .locked(let level): return level > 0 && career.state(weapon).access == nil ? "Locked until level \(level)" : "Locked"
        case .open, .unknown: return career.isEntered(weapon) ? "\(career.stepsDone(weapon)) of 14 camos" : "Not entered yet"
        }
    }

    var body: some View {
        let level = career.state(weapon).level
        LinkRow(title: weapon.name, detail: detail, value: level.map { "Level \($0)" }, isDone: career.isDone(Career.harmonic, on: weapon), hasConflict: weapon.exceptions.contains { $0.evidence.standing == .conflict } || weapon.special.contains { $0.standing == .conflict }) {
            router.open(.weapon(weapon.id))
        } leading: {
            PictureView(picture: weapon.picture, width: 72).frame(width: 72, height: 40).clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
    }
}
