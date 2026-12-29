public enum CountPhrase {
    public static func make(_ count: Int, singular: String, plural: String) -> String {
        "\(count) \(count == 1 ? singular : plural)"
    }

    public static func changedFiles(_ count: Int) -> String {
        make(count, singular: "changed file", plural: "changed files")
    }

    public static func commitsAhead(_ count: Int) -> String {
        make(count, singular: "commit ahead", plural: "commits ahead")
    }

    public static func commitsBehind(_ count: Int) -> String {
        make(count, singular: "commit behind", plural: "commits behind")
    }
}
