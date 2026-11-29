import Foundation

public enum AttentionOrder {
    public static func mostUrgent(_ sessions: [SessionSnapshot]) -> SessionSnapshot? {
        sessions.filter { $0.status.needsAttention }.min { left, right in
            let leftPermission = left.status == .needsPermission
            let rightPermission = right.status == .needsPermission
            if leftPermission != rightPermission { return leftPermission }
            if left.modified != right.modified { return left.modified > right.modified }
            return left.id < right.id
        }
    }
}
