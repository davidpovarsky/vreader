#if os(iOS)
import UIKit

extension AppOpeningArt {
    /// Scattered pages gather into one pile, and the pile opens into a book.
    static var asufot: Self {
        .init(name: text(hebrew: "אסופות", other: "Asufot"), launch: .init(opening: 0x109e98),
              paper: [.init(opening: 0x1fc3ab), .init(opening: 0x007a86)], seconds: 1) { canvas in
            let spine = CGPoint(x: 259, y: 255)
            @MainActor func opened(_ t: Double) -> Double { openingEase(openingPart(t, 0.5, 0.92)) }
            canvas.group(around: spine, { t in
                .init(width: opened(t), opacity: opened(t) > 0 ? 1 : 0)
            }) { book in
                book.fill(.svg("M42 150Q42 137 56 137H462Q476 137 476 150V392Q476 404 462 404C400 395 330 395 300 420Q259 455 218 420C188 395 118 395 56 404Q42 404 42 392Z"),
                          .colour(.init(opening: 0x3fd0d6)))
                let page = AppOpeningCanvas.Fill.gradient([.white, .init(opening: 0xcfeef4)], from: .init(x: 0, y: 95), to: .init(x: 0, y: 405))
                book.fill(.svg("M259 153C225 110 150 95 84 104Q72 106 72 120V365C130 350 215 350 259 405Z"), page)
                book.fill(.svg("M259 153C293 110 368 95 434 104Q446 106 446 120V365C388 350 303 350 259 405Z"), page)
                book.line(.svg("M259 153V405"), .colour(.init(opening: 0x8fd3de)), width: 3)
            }
            let from: [(x: Double, y: Double, turn: Double)] = [
                (-330, -200, -50), (340, -240, 40), (-300, 260, 30), (330, 230, -35), (0, -420, 12),
            ]
            for (index, start) in from.enumerated() {
                let late = Double(index) * 0.05
                canvas.group(around: spine, { t in
                    let left = 1 - openingEase(openingPart(t, late, 0.36 + late))
                    return .at(x: left * start.x, y: left * start.y, turn: left * start.turn + Double(index - 2) * 3,
                               opacity: 1 - openingPart(t, 0.52, 0.66))
                }) { sheet in
                    sheet.fill(.box(174, 135, 170, 240, 12), .gradient([.white, .init(opening: 0xcfeef4)], from: .init(x: 0, y: 135), to: .init(x: 0, y: 375)))
                    sheet.line(.box(174, 135, 170, 240, 12), .colour(.init(opening: 0x9fd9e0)), width: 2)
                    for y in [185.0, 215, 245] { sheet.fill(.box(202, y, 114, 8, 4), .colour(.init(opening: 0xb5e0e6))) }
                }
            }
        }
    }
}

extension VReaderAppDelegate {
    @objc(application:configurationForConnectingSceneSession:options:)
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        AppOpening.shared.connect(session, options)
    }
}
#endif
