import XCTest

/// Opens Geodrop from the + menu in the simulator's Messages app, the way a person would.
final class MessagesTest: XCTestCase {
    func testOpensInMessages() {
        let messages = XCUIApplication(bundleIdentifier: "com.apple.MobileSMS")
        messages.launch()
        for label in ["Continue", "Not Now", "OK"] {
            let button = messages.buttons[label]
            if button.waitForExistence(timeout: 6) { button.tap() }
        }
        shot("1-messages")
        let chat = messages.cells.firstMatch
        if chat.waitForExistence(timeout: 20) { chat.tap() }
        sleep(3)
        shot("2-chat")

        let plus = messages.buttons.matching(NSPredicate(format: "identifier CONTAINS[c] 'plus' OR label ==[c] 'add' OR label CONTAINS[c] 'apps'")).firstMatch
        guard plus.waitForExistence(timeout: 10) else { return stuck(messages, "no + button") }
        plus.tap()
        sleep(3)
        let geodrop = messages.descendants(matching: .any).matching(NSPredicate(format: "label ==[c] 'Geodrop'")).firstMatch
        for _ in 0..<4 where !(geodrop.exists && geodrop.isHittable) { messages.swipeUp(); sleep(2) }
        shot("3-apps")
        guard geodrop.exists else { return stuck(messages, "Geodrop not in the list") }
        geodrop.tap()
        sleep(12)
        shot("4-geodrop")
        let title = messages.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Live Together'")).firstMatch
        if !title.waitForExistence(timeout: 20) { stuck(messages, "Geodrop opened blank") }
    }

    private func stuck(_ app: XCUIApplication, _ why: String) {
        shot("stuck")
        print(app.debugDescription)
        XCTFail(why)
    }

    private func shot(_ name: String) {
        let image = XCUIScreen.main.screenshot().image
        let size = CGSize(width: 300, height: 300 * image.size.height / image.size.width)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let small = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        print("SHOT \(name) \(small.jpegData(compressionQuality: 0.5)?.base64EncodedString() ?? "")")
    }
}
