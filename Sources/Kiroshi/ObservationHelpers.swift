import Foundation
import Observation

/// Runs `update` now and again after any change in what it read. Changes made together cause a single run.
/// `update` should capture its owner weakly: once it reads nothing, it stops.
func keepUpdated(_ update: @escaping @MainActor () -> Void) {
    withObservationTracking {
        update()
    } onChange: {
        DispatchQueue.main.async { keepUpdated(update) }
    }
}
