import Foundation

public struct KnownApp: Sendable, Equatable, Hashable {
    public let name: String
    public let bundleIdentifier: String

    public init(name: String, bundleIdentifier: String) {
        self.name = name
        self.bundleIdentifier = bundleIdentifier
    }
}

public enum KnownApps {
    public static let terminals: [KnownApp] = [
        KnownApp(name: "Ghostty", bundleIdentifier: "com.mitchellh.ghostty"),
        KnownApp(name: "iTerm", bundleIdentifier: "com.googlecode.iterm2"),
        KnownApp(name: "Terminal", bundleIdentifier: "com.apple.Terminal"),
        KnownApp(name: "Warp", bundleIdentifier: "dev.warp.Warp-Stable"),
        KnownApp(name: "WezTerm", bundleIdentifier: "com.github.wez.wezterm"),
        KnownApp(name: "kitty", bundleIdentifier: "net.kovidgoyal.kitty"),
        KnownApp(name: "Alacritty", bundleIdentifier: "org.alacritty"),
    ]

    public static let editors: [KnownApp] = [
        KnownApp(name: "Visual Studio Code", bundleIdentifier: "com.microsoft.VSCode"),
        KnownApp(name: "Cursor", bundleIdentifier: "com.todesktop.230313mzl4w4u92"),
        KnownApp(name: "Zed", bundleIdentifier: "dev.zed.Zed"),
        KnownApp(name: "Xcode", bundleIdentifier: "com.apple.dt.Xcode"),
        KnownApp(name: "Sublime Text", bundleIdentifier: "com.sublimetext.4"),
        KnownApp(name: "Windsurf", bundleIdentifier: "com.exafunction.windsurf"),
        KnownApp(name: "IntelliJ IDEA", bundleIdentifier: "com.jetbrains.intellij"),
        KnownApp(name: "IntelliJ IDEA Community", bundleIdentifier: "com.jetbrains.intellij.ce"),
        KnownApp(name: "WebStorm", bundleIdentifier: "com.jetbrains.WebStorm"),
        KnownApp(name: "PyCharm", bundleIdentifier: "com.jetbrains.pycharm"),
        KnownApp(name: "PyCharm Community", bundleIdentifier: "com.jetbrains.pycharm.ce"),
        KnownApp(name: "GoLand", bundleIdentifier: "com.jetbrains.goland"),
        KnownApp(name: "RubyMine", bundleIdentifier: "com.jetbrains.rubymine"),
        KnownApp(name: "PhpStorm", bundleIdentifier: "com.jetbrains.PhpStorm"),
        KnownApp(name: "CLion", bundleIdentifier: "com.jetbrains.CLion"),
        KnownApp(name: "Rider", bundleIdentifier: "com.jetbrains.rider"),
        KnownApp(name: "RustRover", bundleIdentifier: "com.jetbrains.rustrover"),
        KnownApp(name: "Android Studio", bundleIdentifier: "com.google.android.studio"),
    ]
}
