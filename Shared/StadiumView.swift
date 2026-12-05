import SwiftUI

/// The ballpark with the time and date on the two hexagon scoreboards and a
/// simple pitch loop. Drawn in the demo's world units: the field art is
/// 208 x 308 (a 60-unit sky band above the 248-unit park).
struct StadiumView: View {
    var sky: SkyMode
    /// World-unit row that sits at the bottom edge of the view.
    var bottomRow: CGFloat = 300

    private let worldW: CGFloat = 208
    private let worldH: CGFloat = 308
    private let oy: CGFloat = 60

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { tl in
            let now = tl.date
            let night = sky.isNight(at: now)
            Canvas { g, size in
                let k = size.width / worldW
                let top = max(0, min(worldH - size.height / k, bottomRow - size.height / k))
                g.translateBy(x: 0, y: -top * k)
                g.scaleBy(x: k, y: k)

                g.draw(Image(night ? "FieldNight" : "FieldDay").resizable(),
                       in: CGRect(x: 0, y: 0, width: worldW, height: worldH))

                // Scoreboards: time on the left, date on the right.
                board(g, center: CGPoint(x: 56, y: 76 + oy), text: StadiumText.time(now), size: 15)
                board(g, center: CGPoint(x: 152, y: 76 + oy), text: StadiumText.date(now), size: 8)

                players(g, t: now.timeIntervalSinceReferenceDate)
            }
        }
        .ignoresSafeArea()
    }

    private func board(_ g: GraphicsContext, center: CGPoint, text: String, size: CGFloat) {
        let t = Text(text)
            .font(.system(size: size, weight: .heavy, design: .rounded))
            .foregroundStyle(Color(red: 1, green: 0.85, blue: 0.35))
        let r = g.resolve(t)
        let m = r.measure(in: CGSize(width: 1000, height: 100))
        let s = min(1, 56 / max(m.width, 1))
        var c = g
        c.translateBy(x: center.x, y: center.y)
        c.scaleBy(x: s, y: s)
        c.draw(r, at: .zero, anchor: .center)
    }

    private func players(_ g: GraphicsContext, t: TimeInterval) {
        let mound = CGPoint(x: 104, y: 190 + oy)
        let plate = CGPoint(x: 104, y: 229 + oy)
        let cycle = 3.2
        let p = t.truncatingRemainder(dividingBy: cycle)

        // Pitcher (visitors: grey road uniform)
        figure(g, at: CGPoint(x: mound.x, y: mound.y - 1), shirt: .init(white: 0.72), cap: .init(red: 0.95, green: 0.45, blue: 0.1), scale: 0.9)
        // Batter (home: white uniform, blue cap), stands left of the plate
        let swing = p > 0.95 && p < 1.25
        figure(g, at: CGPoint(x: plate.x - 7, y: plate.y), shirt: .white, cap: Color(red: 0.07, green: 0.24, blue: 0.48), scale: 1.1)
        var bat = Path()
        let pivot = CGPoint(x: plate.x - 5.5, y: plate.y - 8)
        let a = swing ? Double((p - 0.95) / 0.3) * .pi * 1.1 - 2.2 : -2.2
        bat.move(to: pivot)
        bat.addLine(to: CGPoint(x: pivot.x + cos(a) * 9, y: pivot.y + sin(a) * 9))
        g.stroke(bat, with: .color(Color(red: 0.75, green: 0.55, blue: 0.3)), style: .init(lineWidth: 1.3, lineCap: .round))

        // Ball: pitch from 0.6s to 1.1s
        if p > 0.6 && p < 1.1 {
            let f = (p - 0.6) / 0.5
            let x = mound.x + (plate.x - mound.x) * f
            let y = mound.y - 4 + (plate.y - 6 - (mound.y - 4)) * f
            let r = 0.9 + 0.6 * f
            g.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(.white))
        }
    }

    private func figure(_ g: GraphicsContext, at p: CGPoint, shirt: Color, cap: Color, scale s: CGFloat) {
        g.fill(Path(ellipseIn: CGRect(x: p.x - 3 * s, y: p.y - 1 * s, width: 6 * s, height: 2 * s)), with: .color(.black.opacity(0.25)))
        g.fill(Path(roundedRect: CGRect(x: p.x - 2 * s, y: p.y - 7 * s, width: 4 * s, height: 6.5 * s), cornerRadius: 1 * s), with: .color(shirt))
        g.fill(Path(ellipseIn: CGRect(x: p.x - 1.7 * s, y: p.y - 10.4 * s, width: 3.4 * s, height: 3.4 * s)), with: .color(Color(red: 0.94, green: 0.78, blue: 0.62)))
        g.fill(Path(roundedRect: CGRect(x: p.x - 1.9 * s, y: p.y - 10.8 * s, width: 3.8 * s, height: 1.6 * s), cornerRadius: 0.8 * s), with: .color(cap))
    }
}
