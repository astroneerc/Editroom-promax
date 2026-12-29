import Foundation

extension EditorModel {
    // A seam selection has its own focus. Its stable key is the right clip's id;
    // editing or deleting it must never delete either neighbouring clip.
    func studioSelectSeam(into id: UUID) {
        guard let right = project.clip(id), let track = project.track(right.trackID),
              !track.locked, !track.hidden, right.kind != .audio,
              project.previous(touching: right) != nil else { return }
        selection = []
        clearMediaPicks()
        releaseCaptions()
        studioSeamID = id
        NotificationCenter.default.post(name: .init("StudioShowTransitions"), object: nil)
    }

    func studioApplyTransition(into id: UUID, kind: TransitionKind?, duration: Double? = nil) {
        guard let b = project.clip(id), let a = project.previous(touching: b),
              let track = project.track(b.trackID), !track.locked, !track.hidden else { return }
        let limit = project.studioSeamLimit(from: a, into: b)
        guard kind == nil || limit > 0 else { return }
        let seconds = min(limit, max(1 / project.fps, duration ?? b.transitionIn?.duration ?? kind?.preferredSeconds ?? 0.5))
        setTransition(into: id, kind.map { Transition(kind: $0, duration: seconds) })
    }

    func studioDeleteSeam() {
        guard let id = studioSeamID else { return }
        studioSeamID = nil
        studioApplyTransition(into: id, kind: nil)
    }

    func studioValidateSeam() {
        guard let id = studioSeamID else { return }
        guard let b = project.clip(id), let track = project.track(b.trackID),
              !track.locked, !track.hidden, project.previous(touching: b) != nil else {
            studioSeamID = nil
            return
        }
    }
}
