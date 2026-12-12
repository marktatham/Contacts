import SwiftUI
import UIKit

struct ContextColor {
    let name: String
    let foreground: Color
    let background: Color
}

/// Context colours, tuned for contrast in light and dark mode.
enum Palette {
    static let all: [ContextColor] = [
        ContextColor(name: "Teal", foreground: Color(light: 0x0F5C57, dark: 0x7FD8CF), background: Color(light: 0xE3F2F0, dark: 0x12413D)),
        ContextColor(name: "Blue", foreground: Color(light: 0x1D4F9A, dark: 0x9EC1F7), background: Color(light: 0xE2ECFB, dark: 0x16294A)),
        ContextColor(name: "Violet", foreground: Color(light: 0x4B3A9E, dark: 0xC3B8F5), background: Color(light: 0xECE8FB, dark: 0x2A2350)),
        ContextColor(name: "Amber", foreground: Color(light: 0x8A4B00, dark: 0xF2C46D), background: Color(light: 0xFCEFD9, dark: 0x3A2E10)),
        ContextColor(name: "Rose", foreground: Color(light: 0x9B2340, dark: 0xF4A3B5), background: Color(light: 0xFBE6EA, dark: 0x45172A)),
        ContextColor(name: "Green", foreground: Color(light: 0x2E6B1F, dark: 0xA6DB8F), background: Color(light: 0xE6F3DF, dark: 0x1F3A16)),
    ]

    static let neutral = ContextColor(
        name: "Grey",
        foreground: Color(light: 0x3F4650, dark: 0xC9CED6),
        background: Color(light: 0xE4E6EA, dark: 0x2E333B))

    static func color(_ index: Int?) -> ContextColor {
        guard let index else { return neutral }
        let n = all.count
        return all[((index % n) + n) % n]
    }

    static let danger = Color(light: 0xC8261B, dark: 0xF4A39C)
}

extension Color {
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: 1)
    }
}

struct Avatar: View {
    let contact: Contact
    var size: CGFloat = 40

    var body: some View {
        let color = Palette.color(contact.colorIndex)
        Text(contact.initials)
            .font(.system(size: size * 0.38, weight: .semibold))
            .foregroundStyle(color.foreground)
            .frame(width: size, height: size)
            .background(color.background, in: Circle())
            .accessibilityHidden(true)
    }
}

struct ContextChip: View {
    let title: String
    let colorIndex: Int?
    var selected: Bool = false

    var body: some View {
        let color = Palette.color(colorIndex)
        Text(title)
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .foregroundStyle(selected ? Color(uiColor: .systemBackground) : color.foreground)
            .background(selected ? color.foreground : color.background, in: Capsule())
    }
}

/// Horizontal row of group chips with a "+ New" chip at the end.
struct GroupPicker: View {
    let groups: [ContextGroup]
    @Binding var selection: ContextGroup?
    var onNew: () -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(groups) { group in
                    Button {
                        selection = (selection == group) ? nil : group
                    } label: {
                        ContextChip(title: group.name, colorIndex: group.colorIndex, selected: selection == group)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selection == group ? .isSelected : [])
                }
                Button(action: onNew) {
                    ContextChip(title: "+ New", colorIndex: nil)
                }
                .buttonStyle(.plain)
            }
            .padding(.vertical, 2)
        }
    }
}
