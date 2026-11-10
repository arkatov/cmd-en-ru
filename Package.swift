// swift-tools-version: 5.10
import PackageDescription
let package = Package(
    name: "CMDEnRu",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/argmaxinc/argmax-oss-swift.git", exact: "1.1.1")
    ],
    targets: [
        .executableTarget(name: "CMDEnRu", dependencies: [
            .product(name: "WhisperKit", package: "argmax-oss-swift")
        ], path: ".", exclude: ["CMD En-Ru.app", "Assets", "Resources", "packaging", "docs", "AGENTS.md", "readme.md", "Info.plist", "build.sh", "build-native.sh", "build-dmg.sh", "install.sh", "set-icon.swift", "verify-copy.py"], sources: ["main.swift", "CommandSwitch.swift", "CaretIndicator.swift", "AppControls.swift", "SpeechModels.swift", "SpeechEngine.swift", "Dictation.swift", "DictationUI.swift", "DictationTests.swift", "TextInsertion.swift", "LayoutCorrection.swift", "SpellingCorrection.swift", "CorrectionLearning.swift", "LayoutCorrectionTests.swift", "LayoutShortcut.swift", "InputDevices.swift", "InputHook.swift", "InputHookTests.swift"])
    ]
)
