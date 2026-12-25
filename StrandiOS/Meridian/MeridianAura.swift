#if os(iOS)
import SwiftUI
import StrandDesign

/// Exact Meridian 1.0 Aura surface presets ported from Android `Aura.kt`.
struct MeridianAuraPreset: Equatable, Sendable {
    let core: UInt32
    let deep: UInt32
    let mid: UInt32
    let rim: UInt32
    let rim2: UInt32
    let left: Float
    let top: Float
    let right: Float
    let bottom: Float
    let blur: Float
    let halo: Float
    let flow: Float
    let blob: UInt32
    let blobX: Float
    let blobY: Float
    let blobR: Float
    let blobA: Float

    init(
        _ core: UInt32, _ deep: UInt32, _ mid: UInt32, _ rim: UInt32, _ rim2: UInt32,
        _ left: Float, _ top: Float, _ right: Float, _ bottom: Float, _ blur: Float,
        halo: Float = 0.25, flow: Float = 0.11,
        blob: UInt32 = 0, blobX: Float = 0.5, blobY: Float = 0.5, blobR: Float = 0.1, blobA: Float = 0
    ) {
        self.core = core; self.deep = deep; self.mid = mid; self.rim = rim; self.rim2 = rim2
        self.left = left; self.top = top; self.right = right; self.bottom = bottom; self.blur = blur
        self.halo = halo; self.flow = flow
        self.blob = blob; self.blobX = blobX; self.blobY = blobY; self.blobR = blobR; self.blobA = blobA
    }

    var coreColor: Color { Self.hex(core) }
    var deepColor: Color { Self.hex(deep) }
    var midColor: Color { Self.hex(mid) }
    var rimColor: Color { Self.hex(rim) }
    var rim2Color: Color { Self.hex(rim2) }
    var blobColor: Color { Self.hex(blob) }

    static func hex(_ v: UInt32) -> Color {
        Color(
            red: Double((v >> 16) & 0xFF) / 255.0,
            green: Double((v >> 8) & 0xFF) / 255.0,
            blue: Double(v & 0xFF) / 255.0
        )
    }

    static let lime = Color(red: 0xD8 / 255.0, green: 0xF0 / 255.0, blue: 0x4A / 255.0)

    static let charge  = MeridianAuraPreset(0x26071D, 0x26071D, 0x67266F, 0xC35399, 0xD968A8, -0.094, 0.130, -0.079, -0.350, 0.340, halo: 0.75)
    static let rest    = MeridianAuraPreset(0x000210, 0x040823, 0x141C62, 0x655D99, 0x4A49A0,  0.024, 0.069,  0.023, -0.020, 0.287, halo: 0.40)
    static let slate   = MeridianAuraPreset(0x020202, 0x010101, 0x0F0E11, 0x2F2E35, 0x26252B, -0.004,-0.010, -0.008, -0.005, 0.342)
    static let navy    = MeridianAuraPreset(0x020214, 0x040822, 0x0B1143, 0x121C5F, 0x18267C,  0.068,-0.600,  0.077, -0.038, 0.562)
    static let effort  = MeridianAuraPreset(0x000000, 0x431E19, 0x904235, 0xC94735, 0xE0532F, -0.083,-0.231, -0.088,  0.143, 0.250)
    static let wind    = MeridianAuraPreset(0x171A26, 0x08164A, 0x013EB5, 0x85A1E5, 0xA298D5,  0.032, 0.082,  0.016,  0.068, 0.316)
    static let heart   = MeridianAuraPreset(0x000000, 0x000000, 0x440A09, 0x721616, 0x8A1D14,  0.006, 0.019, -0.004,  0.010, 0.373)
    static let hrv     = MeridianAuraPreset(0x000000, 0x000000, 0x42051E, 0x6D0F34, 0x85133F,  0.043, 0.105,  0.043,  0.111, 0.317)
    static let spo2    = MeridianAuraPreset(0x000000, 0x000000, 0x1E0D4A, 0x361980, 0x4A22A6,  0.010, 0.006,  0.002,  0.003, 0.330)
    static let resp    = MeridianAuraPreset(0x090F0A, 0x000000, 0x042D1A, 0x09452C, 0x0B5B3A,  0.005, 0.029,  0.003,  0.010, 0.326)
    static let body    = MeridianAuraPreset(0x040405, 0x000000, 0x44180D, 0x6D2616, 0x8A2F1A,  0.154, 0.037,  0.146,  0.039, 0.392)
    static let indigo  = MeridianAuraPreset(0x050305, 0x151335, 0x201E52, 0x342D95, 0x4A40C0, -0.007,-0.006, -0.012, -0.011, 0.296)
    static let forest  = MeridianAuraPreset(0x050D18, 0x020B15, 0x0E2924, 0x2D7348, 0x3FAE6A,  0.024, 0.046,  0.033,  0.028, 0.114, blob: 0x2459B1, blobX: 0.492, blobY: 0.162, blobR: 0.430, blobA: 0.839)
    static let ocean   = MeridianAuraPreset(0x1F4585, 0x1F4685, 0x1E4E8A, 0x25818D, 0x2F8FA8,  0.029, 0.017,  0.032,  0.352, 0.160)
    static let orange  = MeridianAuraPreset(0xD3650C, 0xD1650E, 0xD46909, 0xE59650, 0xF0A050,  0.038, 0.037,  0.040,  0.035, 0.138, blob: 0xF4CFA4, blobX: 0.637, blobY: 0.578, blobR: 0.200, blobA: 0.557)
    static let moss    = MeridianAuraPreset(0x874300, 0x515A4E, 0x495B57, 0x3F709A, 0x5B6FAE, -0.024,-0.001, -0.039,  0.481, 0.307, blob: 0xAA5D31, blobX: 0.308, blobY: 0.134, blobR: 0.453, blobA: 0.723)
    static let magenta = MeridianAuraPreset(0x0D0A1D, 0x670E45, 0xB2135B, 0xAE3C7A, 0xD84F8C, -0.059,-0.422, -0.029,  0.217, 0.378)
    static let azure   = MeridianAuraPreset(0x0A0642, 0x0D41B2, 0x2A87DD, 0x6D8AD2, 0x8FB2EE, -0.033, 0.024, -0.051,  0.218, 0.303)
    static let sage    = MeridianAuraPreset(0x04040F, 0x0B1218, 0x3F5C50, 0x86AE9A, 0x789F8C,  0.050, 0.070,  0.050,  0.050, 0.360)
    static let dawn    = MeridianAuraPreset(0x140A2C, 0x26145A, 0x7A3F96, 0xF09A78, 0xF6C08A,  0.020, 0.060,  0.020,  0.100, 0.340, halo: 0.60)
    static let glass   = MeridianAuraPreset(0x111113, 0x131315, 0x17171A, 0x1C1C20, 0x1A1A1E,  0.000, 0.050,  0.000,  0.000, 0.400, flow: 0.0)
}

/// Live Metal-backed Aura card surface (respects Reduce Motion and Low Power Mode).
struct MeridianAuraSurface: View {
    let preset: MeridianAuraPreset
    var radius: CGFloat = 28
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var motion = NoopMotionState.shared
    private let startDate = Date()

    var body: some View {
        let still = motion.poseStill(reduceMotion) || preset.flow <= 0
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: still)) { context in
            let elapsed = still ? Float(6.0) : Float(context.date.timeIntervalSince(startDate) + 6.0)
            GeometryReader { geo in
                let sz = geo.size
                Rectangle()
                    .fill(preset.coreColor)
                    .colorEffect(
                        ShaderLibrary.auraSurface(
                            .float2(Float(max(sz.width, 1)), Float(max(sz.height, 1))),
                            .float(Float(radius)),
                            .float(elapsed),
                            .float2(0, 0),
                            .float4(preset.left, preset.top, preset.right, preset.bottom),
                            .float(preset.blur),
                            .float(still ? 0 : preset.flow),
                            .color(preset.coreColor),
                            .color(preset.deepColor),
                            .color(preset.midColor),
                            .color(preset.rimColor),
                            .color(preset.rim2Color),
                            .color(preset.blobColor),
                            .float4(preset.blobX, preset.blobY, preset.blobR, preset.blobA),
                            .float(preset.halo)
                        )
                    )
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// Meridian card container with Aura shader surface and clean padding.
struct MeridianAuraCard<Content: View>: View {
    let preset: MeridianAuraPreset
    var radius: CGFloat = 28
    var padding: CGFloat = 22
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            content()
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(MeridianAuraSurface(preset: preset, radius: radius))
    }
}

/// Round Aura-lit room door button matching Meridian Android's `Doors(...)`.
struct MeridianDoorButton: View {
    let title: String
    let systemImage: String
    let preset: MeridianAuraPreset
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                ZStack {
                    MeridianAuraSurface(preset: preset, radius: 32)
                        .frame(width: 64, height: 64)
                    Image(systemName: systemImage)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.white)
                }
                Text(title)
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }
}

/// Meridian 48-dot circular dial with a glowing lime active dot.
struct MeridianDotDial: View {
    let fraction: Double
    let centerTitle: String
    let centerValue: String
    let subtitle: String
    var dotCount: Int = 48

    var body: some View {
        ZStack {
            Canvas { ctx, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let radius = min(size.width, size.height) * 0.44
                let clamped = min(max(fraction, 0), 1)
                let lit = Int((clamped * Double(dotCount)).rounded())

                for i in 0..<dotCount {
                    let angle = 2.0 * Double.pi * Double(i) / Double(dotCount) - Double.pi / 2.0
                    let pt = CGPoint(
                        x: center.x + CGFloat(cos(angle)) * radius,
                        y: center.y + CGFloat(sin(angle)) * radius
                    )
                    let isHead = clamped > 0 && i == (lit % dotCount)
                    let isFilled = i < lit
                    let r: CGFloat = isHead ? 4.8 : (isFilled ? 2.8 : 1.4)
                    let rect = CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2)
                    let color: Color = isHead ? MeridianAuraPreset.lime : .white
                    let alpha: Double = (isHead || isFilled) ? 1.0 : 0.38
                    ctx.fill(Path(ellipseIn: rect), with: .color(color.opacity(alpha)))
                }
            }
            .frame(width: 224, height: 224)

            VStack(spacing: 4) {
                Text(centerTitle.uppercased())
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(1.4)
                    .foregroundStyle(.white.opacity(0.75))
                Text(centerValue)
                    .font(.system(size: 56, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                Text(subtitle)
                    .font(StrandFont.footnote)
                    .foregroundStyle(.white.opacity(0.82))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .frame(maxWidth: 145)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// Meridian's signature clear bar card: a number, a name, a 7-day bar chart, and one plain-English line.
struct MeridianMetricBarCard: View {
    let title: String
    let valueText: String
    let unit: String
    let explanation: String
    let preset: MeridianAuraPreset
    let bars: [(label: String, value: Double?)]
    var barTint: Color = MeridianAuraPreset.lime

    var body: some View {
        MeridianAuraCard(preset: preset, radius: 24, padding: 18) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(StrandFont.subhead)
                        .foregroundStyle(.white.opacity(0.78))
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(valueText)
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                        if !unit.isEmpty {
                            Text(unit)
                                .font(StrandFont.footnote)
                                .foregroundStyle(.white.opacity(0.72))
                        }
                    }
                }
                Spacer()
            }

            if bars.contains(where: { $0.value != nil }) {
                let maxV = max(bars.compactMap(\.value).max() ?? 1, 0.001)
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(Array(bars.enumerated()), id: \.offset) { idx, item in
                        let isLatest = idx == bars.count - 1
                        let hFrac = item.value.map { max(0.12, min(1.0, $0 / maxV)) } ?? 0.08
                        VStack(spacing: 6) {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(item.value == nil
                                      ? Color.white.opacity(0.14)
                                      : (isLatest ? barTint : Color.white.opacity(0.42)))
                                .frame(height: max(8, CGFloat(hFrac) * 62))
                            Text(item.label)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.white.opacity(0.68))
                        }
                        .frame(maxWidth: .infinity, alignment: .bottom)
                    }
                }
                .frame(height: 82, alignment: .bottom)
            }

            Text(explanation)
                .font(StrandFont.footnote)
                .foregroundStyle(.white.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
#endif
