import Foundation
import KiroshiCore
import KiroshiSystem

/// The desk to show when the app opens, and what the user should know about it.
struct Opening {
    let desk: Desk
    let isFirst: Bool
    let notice: String?

    init(_ loaded: LoadedState, home: String) {
        switch loaded {
        case .empty:
            self.init(desk: Desk(lastFolder: home), isFirst: true, notice: nil)
        case .desk(let desk):
            self.init(desk: desk, isFirst: false, notice: nil)
        case .unreadable(let savedAs):
            let place = (savedAs.path as NSString).abbreviatingWithTildeInPath
            self.init(
                desk: Desk(lastFolder: home),
                isFirst: true,
                notice: "Não consegui ler a mesa salva. Guardei o arquivo antigo em \(place)."
            )
        }
    }

    private init(desk: Desk, isFirst: Bool, notice: String?) {
        self.desk = desk
        self.isFirst = isFirst
        self.notice = notice
    }
}
