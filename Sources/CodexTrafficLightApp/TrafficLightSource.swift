enum TrafficLightSource: String, CaseIterable {
    case codex
    case claude
    case cursor

    var title: String {
        switch self {
        case .codex: return "Codex"
        case .claude: return "Claude"
        case .cursor: return "Cursor"
        }
    }
}
