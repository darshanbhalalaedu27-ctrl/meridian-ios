#if os(iOS)
import Foundation
import SwiftUI
import UIKit
import StrandDesign

/// Full-screen interactive Zen Space: stir glowing fluid colour plumes with your fingers.
/// Native iOS Metal port of Meridian's Zen Space (`ZenSpace.kt`).
struct MeridianZenSpaceView: View {
    let onClose: () -> Void

    private struct TouchTrail {
        var x: Float = 0.5
        var y: Float = 0.5
        var born: TimeInterval = 0
        var energy: Float = 0
    }

    @State private var trails: [TouchTrail] = Array(repeating: TouchTrail(), count: 6)
    @State private var nextSlot: Int = 0
    @State private var lastEmit: TimeInterval = 0
    @State private var showHint = true
    private let startDate = Date()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { context in
            let now = context.date.timeIntervalSince(startDate)
            GeometryReader { geo in
                let sz = geo.size
                let tVec = trails.map { tr -> SIMD4<Float> in
                    let age = Float(max(0, now - tr.born))
                    let decayed = max(0, tr.energy * exp(-age * 0.55))
                    return SIMD4<Float>(tr.x, tr.y, age, decayed)
                }

                Rectangle()
                    .fill(Color.black)
                    .colorEffect(
                        ShaderLibrary.zenFluidSurface(
                            .float2(Float(max(sz.width, 1)), Float(max(sz.height, 1))),
                            .float(Float(now)),
                            .float4(tVec[0].x, tVec[0].y, tVec[0].z, tVec[0].w),
                            .float4(tVec[1].x, tVec[1].y, tVec[1].z, tVec[1].w),
                            .float4(tVec[2].x, tVec[2].y, tVec[2].z, tVec[2].w),
                            .float4(tVec[3].x, tVec[3].y, tVec[3].z, tVec[3].w),
                            .float4(tVec[4].x, tVec[4].y, tVec[4].z, tVec[4].w),
                            .float4(tVec[5].x, tVec[5].y, tVec[5].z, tVec[5].w)
                        )
                    )
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                let currentNow = Date().timeIntervalSince(startDate)
                                guard currentNow - lastEmit >= 0.045 else { return }
                                lastEmit = currentNow
                                let nx = Float(max(0, min(1, value.location.x / max(sz.width, 1))))
                                let ny = Float(max(0, min(1, value.location.y / max(sz.height, 1))))
                                trails[nextSlot] = TouchTrail(x: nx, y: ny, born: currentNow, energy: 1.1)
                                nextSlot = (nextSlot + 1) % trails.count
                                if showHint {
                                    withAnimation(.easeOut(duration: 0.8)) { showHint = false }
                                }
                            }
                    )
            }
            .ignoresSafeArea()
        }
        .overlay(alignment: .topTrailing) {
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .padding(.top, 16)
            .padding(.trailing, 20)
            .accessibilityLabel("Close Zen Space")
        }
        .overlay(alignment: .bottom) {
            if showHint {
                Text("Move your finger to stir the colour")
                    .font(StrandFont.headline)
                    .foregroundStyle(.white.opacity(0.9))
                    .padding(.bottom, 42)
                    .transition(.opacity)
            }
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            let now = Date().timeIntervalSince(startDate)
            trails[0] = TouchTrail(x: 0.35, y: 0.42, born: now, energy: 0.85)
            trails[1] = TouchTrail(x: 0.65, y: 0.58, born: now, energy: 0.80)
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) {
                withAnimation(.easeOut(duration: 1.0)) { showHint = false }
            }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }
}
#endif
