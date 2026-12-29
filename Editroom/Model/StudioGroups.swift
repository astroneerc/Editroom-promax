import Foundation

extension Project {
    /// User groups and original picture/sound links are independent. Expand both
    /// for selection and movement, but keep linked(_:) audio/video-only for edits.
    func studioExpandedGroups(_ ids: Set<UUID>) -> Set<UUID> {
        guard !ids.isEmpty else { return [] }
        var result = linked(ids)
        var visited = Set<UUID>()
        while true {
            let groups = Set(clips.compactMap { result.contains($0.id) ? $0.studioGroup : nil })
                .subtracting(visited)
            if groups.isEmpty { return result }
            visited.formUnion(groups)
            var additions = Set<UUID>()
            for c in clips where !result.contains(c.id) {
                if let key = c.studioGroup, groups.contains(key) { additions.insert(c.id) }
            }
            if additions.isEmpty { return result }
            result.formUnion(linked(additions))
        }
    }
}

extension EditorModel {
    /// A group plus a new selection becomes one group. A single existing
    /// group (including a lone survivor after a deletion) can be dissolved.
    /// Reject partial membership changes if any member is on a locked track.
    private var studioGroupEdit: (members: Set<UUID>, dissolve: Bool)? {
        guard !selection.isEmpty else { return nil }
        let ids = project.studioExpandedGroups(selection)
        guard project.unlocked(ids) == ids else { return nil }
        let members = project.clips.filter { ids.contains($0.id) }
        guard let first = members.first, members.count == ids.count else { return nil }
        let dissolve = first.studioGroup != nil && members.allSatisfy { $0.studioGroup == first.studioGroup }
        guard dissolve || members.count > 1 else { return nil }
        return (ids, dissolve)
    }

    var studioCanGroup: Bool { studioGroupEdit != nil }
    var studioGroupedSelection: Bool { studioGroupEdit?.dissolve == true }

    func studioToggleGroup() {
        guard let edit = studioGroupEdit else { return }
        let group: UUID? = edit.dissolve ? nil : UUID()
        mutate { p in
            for i in p.clips.indices where edit.members.contains(p.clips[i].id) {
                p.clips[i].studioGroup = group
            }
        }
        selection = edit.members
    }
}
