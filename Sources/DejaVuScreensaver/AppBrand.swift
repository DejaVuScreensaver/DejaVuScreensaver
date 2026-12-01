import AppKit

enum AppBrand {
    static let menuBarIcon: NSImage = {
        guard let url = Bundle.main.url(forResource: "MenuBarIconTemplate", withExtension: "png")
                ?? Bundle.module.url(forResource: "MenuBarIconTemplate", withExtension: "png"),
              let image = NSImage(contentsOf: url) else {
            preconditionFailure("MenuBarIconTemplate.png is missing from the app bundle")
        }
        image.size = NSSize(width: 18 * image.size.width / image.size.height, height: 18)
        image.isTemplate = true
        return image
    }()
}
