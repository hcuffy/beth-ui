enum TestSecrets {
    static let opaqueCredential = "k3" + "9fz" + "Q81" + "xd7" + "Lm20"
    static let basicPayload = "YWJj" + "OmRl" + "Zg=="
    static let githubToken = "ghp" + "_" + String(repeating: "a", count: 36)
    static let slashCredentials = [
        "wJalr" + "XUtnF" + "/K7MD" + "ENG/" + "bPxRf" + "iCYzz" + "EXAMP" + "LEKEY",
        "Zx8qW" + "2mN7v" + "B4kL9" + "/6uH1" + "jD5sA" + "0cE+f" + "GhJq",
        "Qm7xT" + "2vK9p" + "Lr4Wn" + "+Hd3F" + "j6Sg1" + "Ma5Ue" + "0/Rt=",
    ]
    static let shortestSlashCredential = "Zx8qW" + "2mN7v" + "B4kL9" + "/6uH1" + "jD5sA" + "0cE+f" + "Gh"
    static let tooShortSlashValue = String(shortestSlashCredential.dropLast())
    static let slashValuesMissingACharacterClass = [
        "qZrXtVwSyUmPnKjH" + "/bGdFcAeLoIaQzRx" + "TvWsYuMp",
        "q7z2r9x4t1v8w3s6" + "/y5u0m7p2n9k4j1h" + "8b3g6d5f",
        "Q7Z2R9X4T1V8W3S6" + "/Y5U0M7P2N9K4J1H" + "8B3G6D5F",
    ]
    static let backtrackingBait = String(repeating: "a", count: 60) + "+/B1" + String(repeating: "C", count: 32)
}
