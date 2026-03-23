import AppKit
import SwiftUI

struct BrandLogoView: View {
    var cornerRadius: CGFloat = 18

    var body: some View {
        Group {
            if let image = loadLogoImage() {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
            } else {
                BrandMarkView()
                    .padding(10)
            }
        }
        .background(BrandTheme.inkElevated)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    private func loadLogoImage() -> NSImage? {
        if let moduleURL = Bundle.module.url(forResource: "logo", withExtension: "jpg", subdirectory: "Resources/Brand"),
           let image = NSImage(contentsOf: moduleURL) {
            return image
        }

        if let mainURL = Bundle.main.url(forResource: "logo", withExtension: "jpg", subdirectory: "Resources/Brand"),
           let image = NSImage(contentsOf: mainURL) {
            return image
        }

        if let moduleURL = Bundle.module.url(forResource: "logo", withExtension: "jpg", subdirectory: "Brand"),
           let image = NSImage(contentsOf: moduleURL) {
            return image
        }

        return nil
    }
}
