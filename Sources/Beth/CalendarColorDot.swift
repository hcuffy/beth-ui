import BethCore
import SwiftUI

struct CalendarColorDot: View {
    let color: CalendarColor

    var body: some View {
        Circle()
            .fill(Color(red: color.red, green: color.green, blue: color.blue))
            .frame(width: 9, height: 9)
            .accessibilityHidden(true)
    }
}
