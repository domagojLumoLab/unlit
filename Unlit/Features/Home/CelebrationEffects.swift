import SwiftUI

/// Slowly turning rays of light behind the celebration medal.
struct CelebrationRays: View {
    var color: Color
    var count = 14

    var body: some View {
        TimelineView(.animation) { context in
            let angle = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 40) / 40 * 360
            Canvas { canvas, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let radius = min(size.width, size.height) / 2
                let half = Double.pi / Double(count) / 2
                for index in 0..<count {
                    let base = Double(index) / Double(count) * 2 * .pi + angle * .pi / 180
                    var path = Path()
                    path.move(to: center)
                    path.addLine(to: CGPoint(x: center.x + cos(base - half) * radius, y: center.y + sin(base - half) * radius))
                    path.addLine(to: CGPoint(x: center.x + cos(base + half) * radius, y: center.y + sin(base + half) * radius))
                    path.closeSubpath()
                    canvas.fill(path, with: .color(color))
                }
            }
        }
        .mask(RadialGradient(colors: [.white, .clear], center: .center, startRadius: 10, endRadius: 150))
        .accessibilityHidden(true)
    }
}

/// A single burst of confetti that falls and fades out, started when the view appears.
struct ConfettiBurst: View {
    var colors: [Color]
    var pieces = 70
    var duration: Double = 2.8

    @State private var start = Date()
    private let seeds: [Piece]

    init(colors: [Color], pieces: Int = 70, duration: Double = 2.8) {
        self.colors = colors
        self.pieces = pieces
        self.duration = duration
        var generator = SystemRandomNumberGenerator()
        seeds = (0..<pieces).map { _ in Piece(using: &generator) }
    }

    struct Piece {
        let angle: Double, speed: Double, spin: Double, size: Double, colorIndex: Int, wobble: Double

        init(using generator: inout some RandomNumberGenerator) {
            angle = Double.random(in: -Double.pi * 0.95 ... -Double.pi * 0.05, using: &generator)
            speed = Double.random(in: 260...560, using: &generator)
            spin = Double.random(in: -8...8, using: &generator)
            size = Double.random(in: 6...11, using: &generator)
            colorIndex = Int.random(in: 0..<100, using: &generator)
            wobble = Double.random(in: 0...(2 * .pi), using: &generator)
        }
    }

    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSince(start)
            Canvas { canvas, size in
                guard t < duration else { return }
                let origin = CGPoint(x: size.width / 2, y: size.height * 0.32)
                let gravity = 620.0
                let fade = max(0, 1 - max(0, t - duration * 0.55) / (duration * 0.45))
                for piece in seeds {
                    let x = origin.x + cos(piece.angle) * piece.speed * t + sin(t * 5 + piece.wobble) * 12
                    let y = origin.y + sin(piece.angle) * piece.speed * t + 0.5 * gravity * t * t
                    var shape = canvas
                    shape.opacity = fade
                    shape.translateBy(x: x, y: y)
                    shape.rotate(by: .radians(piece.spin * t))
                    let rect = CGRect(x: -piece.size / 2, y: -piece.size / 4, width: piece.size, height: piece.size / 2)
                    shape.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: .color(colors[piece.colorIndex % colors.count]))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
