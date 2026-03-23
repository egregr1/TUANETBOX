import SwiftUI

struct BrandMarkView: View {
    var body: some View {
        GeometryReader { geometry in
            let size = min(geometry.size.width, geometry.size.height)

            ZStack {
                Circle()
                    .fill(BrandTheme.ivory)
                    .frame(width: size * 0.22, height: size * 0.22)
                    .offset(x: -size * 0.16, y: -size * 0.3)

                Path { path in
                    path.move(to: CGPoint(x: size * 0.28, y: size * 0.78))
                    path.addCurve(
                        to: CGPoint(x: size * 0.48, y: size * 0.28),
                        control1: CGPoint(x: size * 0.26, y: size * 0.58),
                        control2: CGPoint(x: size * 0.31, y: size * 0.38)
                    )
                }
                .stroke(
                    BrandTheme.ivory,
                    style: StrokeStyle(lineWidth: size * 0.16, lineCap: .round, lineJoin: .round)
                )

                Path { path in
                    path.move(to: CGPoint(x: size * 0.24, y: size * 0.74))
                    path.addLine(to: CGPoint(x: size * 0.76, y: size * 0.74))
                    path.addLine(to: CGPoint(x: size * 0.82, y: size * 0.56))
                }
                .stroke(
                    BrandTheme.ivory,
                    style: StrokeStyle(lineWidth: size * 0.12, lineCap: .square, lineJoin: .miter)
                )

                Path { path in
                    path.move(to: CGPoint(x: size * 0.7, y: size * 0.42))
                    path.addLine(to: CGPoint(x: size * 0.62, y: size * 0.64))
                    path.addCurve(
                        to: CGPoint(x: size * 0.54, y: size * 0.92),
                        control1: CGPoint(x: size * 0.67, y: size * 0.84),
                        control2: CGPoint(x: size * 0.55, y: size * 0.84)
                    )
                    path.addLine(to: CGPoint(x: size * 0.84, y: size * 0.92))
                }
                .stroke(
                    BrandTheme.ivory,
                    style: StrokeStyle(lineWidth: size * 0.12, lineCap: .square, lineJoin: .round)
                )
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}
