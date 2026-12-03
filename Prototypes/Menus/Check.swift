// Native UIKit regression checks using the production menu components.
// Run with run.sh and a booted iOS simulator. Does not operate VoiceOver.
import UIKit

private struct Failure: Error, CustomStringConvertible {
    let description: String
}
private func require(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    if !condition() { throw Failure(description: message) }
}

@MainActor private final class Dismissal: NSObject, UIContextMenuInteractionAnimating {
    var previewViewController: UIViewController? { nil }
    var completions: [() -> Void] = []
    func addAnimations(_ block: @escaping () -> Void) { block() }
    func addCompletion(_ block: @escaping () -> Void) { completions.append(block) }
    func finish() { completions.forEach { $0() }; completions = [] }
}

@main @MainActor final class MenuCheck: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: "Checks", sessionRole: session.role)
        configuration.delegateClass = MenuCheckScene.self
        return configuration
    }
}

@MainActor final class MenuCheckScene: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene)
        let controller = UIViewController()
        window.rootViewController = controller
        self.window = window
        window.makeKeyAndVisible()
        Task { @MainActor in
            let result: String
            do {
                try checks(in: controller.view)
                result = "PASS: stable IDs, disabled commands, updated callbacks, dismissal ordering, cancellation, detached controls, selection labels and checkmarks"
            } catch { result = "FAIL: \(error)" }
            let url = URL.documentsDirectory.appendingPathComponent("result.txt")
            let runID = ProcessInfo.processInfo.environment["MENU_CHECK_RUN_ID"] ?? "manual"
            try? (runID + "\n" + result + "\n").write(to: url, atomically: true, encoding: .utf8)
            print(result)
        }
    }

    private func checks(in view: UIView) throws {
        let button = EditorMenuButton.MenuButton(type: .system)
        view.addSubview(button)
        button.frame = CGRect(x: 20, y: 100, width: 300, height: 60)
        var chosen: [String] = []
        func configure(_ actions: [EditorMenuAction], primary: (() -> Void)? = nil) {
            button.configure(title: "Actions", actions: actions, subtitle: "Context", symbol: "film",
                prominent: false, filled: false, primaryAction: primary, enabled: true, tint: .blue, fill: .blue)
        }
        configure([
            EditorMenuAction("Same title", id: "first") { chosen.append("first") },
            EditorMenuAction("Same title", id: "second") { chosen.append("second") },
            EditorMenuAction("Unavailable", enabled: false) { chosen.append("disabled") },
            EditorMenuAction("Delete", destructive: true) { chosen.append("delete") }
        ])
        let commands = button.menu!.children.compactMap { $0 as? UIAction }
        try require(commands.count == 4, "all commands retained")
        button.sendAction(commands[1])
        try require(chosen == ["second"], "duplicate titles must dispatch by ID")
        button.sendAction(commands[2])
        try require(chosen == ["second"], "disabled commands must not run")
        try require(commands[2].attributes.contains(.disabled), "native disabled state")
        try require(commands[3].attributes.contains(.destructive), "native destructive state")
        try require(button.accessibilityCustomActions?.count == 3, "only enabled rotor actions")

        configure([EditorMenuAction("Same title", id: "second") { chosen.append("updated") }])
        let retained = button.menu!.children[0] as! UIAction
        configure([EditorMenuAction("Same title", id: "second") { chosen.append("latest") }])
        button.sendAction(retained)
        try require(chosen.last == "latest", "retained menus must call current callbacks")

        let interaction = button.contextMenuInteraction!
        let configuration = UIContextMenuConfiguration(identifier: nil, previewProvider: nil, actionProvider: nil)
        button.contextMenuInteraction(interaction, willDisplayMenuFor: configuration, animator: nil)
        let menu = button.menu
        button.sendAction(retained)
        let count = chosen.count
        configure([EditorMenuAction("Replacement", id: "new") { chosen.append("new") }])
        try require(button.menu === menu, "open menus must remain intact during updates")
        let dismissal = Dismissal()
        button.contextMenuInteraction(interaction, willEndFor: configuration, animator: dismissal)
        try require(chosen.count == count, "commands must wait until dismissal completes")
        dismissal.finish()
        try require(chosen.count == count + 1 && chosen.last == "latest", "chosen command runs once after dismissal")
        try require((button.menu!.children[0] as! UIAction).title == "Replacement", "menu refreshes after closing")

        button.contextMenuInteraction(interaction, willDisplayMenuFor: configuration, animator: nil)
        button.contextMenuInteraction(interaction, willEndFor: configuration, animator: nil)
        try require(chosen.count == count + 1, "canceling must not repeat the last command")

        configure([EditorMenuAction("Open") { chosen.append("menu") }], primary: { chosen.append("primary") })
        try require(!button.showsMenuAsPrimaryAction, "primary buttons reserve menus for long press")
        button.sendActions(for: .primaryActionTriggered)
        try require(chosen.last == "primary", "tap must retain the primary action")

        let selection = EditorSelectionButton(type: .system)
        view.addSubview(selection)
        selection.frame = button.frame.offsetBy(dx: 0, dy: 80)
        var value: AnyHashable = 1
        let options = [EditorSelectionMenuOption(id: 1, title: "Duplicate"), EditorSelectionMenuOption(id: 2, title: "Duplicate")]
        selection.configure(title: "Choice", options: options, selection: value, tint: .blue, enabled: true) { value = $0 }
        let choices = selection.menu!.children.compactMap { $0 as? UIAction }
        try require(choices[0].state == .on && choices[1].state == .off, "current selection checkmark")
        selection.sendAction(choices[1])
        try require(value == AnyHashable(2), "selection uses IDs rather than duplicate titles")
        selection.configure(title: "Choice", options: [EditorSelectionMenuOption(id: 2, title: "Renamed")], selection: value, tint: .red, enabled: true) { value = $0 }
        try require(selection.accessibilityLabel == "Choice" && selection.accessibilityValue == "Renamed", "label and current value track changes")
        try require((selection.menu!.children[0] as! UIAction).state == .on, "updated selection checkmark")

        button.contextMenuInteraction(interaction, willDisplayMenuFor: configuration, animator: nil)
        button.sendAction(button.menu!.children[0] as! UIAction)
        button.cancelFocusReturn()
        button.removeFromSuperview()
        let beforeDetach = chosen.count
        button.contextMenuInteraction(interaction, willEndFor: configuration, animator: nil)
        try require(chosen.count == beforeDetach, "dismantled buttons must discard pending actions")
    }
}
