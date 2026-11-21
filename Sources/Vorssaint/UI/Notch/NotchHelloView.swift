// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// A handwritten "hello", drawn in a 300 × 100 box (y down, baseline at 86).
struct HelloShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 300, sy = rect.height / 100
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy) }
        var path = Path()
        // h: lead-in, tall loop, stem, hump
        path.move(to: p(2, 84))
        path.addCurve(to: p(40, 30), control1: p(16, 76), control2: p(30, 52))
        path.addCurve(to: p(52, 6), control1: p(46, 18), control2: p(54, 10))
        path.addCurve(to: p(40, 12), control1: p(50, 1), control2: p(42, 4))
        path.addCurve(to: p(30, 88), control1: p(36, 30), control2: p(32, 64))
        path.addCurve(to: p(52, 54), control1: p(34, 72), control2: p(42, 56))
        path.addCurve(to: p(66, 66), control1: p(62, 52), control2: p(67, 58))
        path.addCurve(to: p(66, 82), control1: p(66, 72), control2: p(65, 77))
        // e
        path.addCurve(to: p(84, 86), control1: p(68, 88), control2: p(77, 89))
        path.addCurve(to: p(110, 62), control1: p(94, 82), control2: p(106, 72))
        path.addCurve(to: p(100, 50), control1: p(114, 54), control2: p(108, 48))
        path.addCurve(to: p(84, 72), control1: p(91, 52), control2: p(84, 62))
        path.addCurve(to: p(102, 88), control1: p(84, 84), control2: p(92, 89))
        path.addCurve(to: p(130, 70), control1: p(114, 87), control2: p(124, 79))
        // first l
        path.addCurve(to: p(150, 18), control1: p(140, 56), control2: p(150, 34))
        path.addCurve(to: p(142, 4), control1: p(151, 8), control2: p(147, 3))
        path.addCurve(to: p(134, 22), control1: p(136, 5), control2: p(134, 13))
        path.addCurve(to: p(140, 84), control1: p(133, 44), control2: p(134, 72))
        path.addCurve(to: p(164, 76), control1: p(145, 92), control2: p(156, 88))
        // second l
        path.addCurve(to: p(184, 18), control1: p(174, 62), control2: p(184, 34))
        path.addCurve(to: p(176, 4), control1: p(185, 8), control2: p(181, 3))
        path.addCurve(to: p(168, 22), control1: p(170, 5), control2: p(168, 13))
        path.addCurve(to: p(174, 84), control1: p(167, 44), control2: p(168, 72))
        path.addCurve(to: p(200, 78), control1: p(180, 92), control2: p(192, 88))
        // o
        path.addCurve(to: p(226, 52), control1: p(208, 68), control2: p(214, 54))
        path.addCurve(to: p(246, 70), control1: p(238, 50), control2: p(246, 58))
        path.addCurve(to: p(226, 89), control1: p(246, 82), control2: p(237, 89))
        path.addCurve(to: p(208, 72), control1: p(215, 89), control2: p(208, 82))
        path.addCurve(to: p(232, 54), control1: p(208, 62), control2: p(218, 54))
        path.addCurve(to: p(262, 60), control1: p(244, 54), control2: p(252, 60))
        path.addCurve(to: p(296, 46), control1: p(274, 60), control2: p(286, 55))
        return path
    }
}

/// The word written out in one stroke, in a gradient of the system's blues to pinks.
struct HelloLettering: View {
    var width: CGFloat = 300
    @State private var progress: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HelloShape()
            .trim(from: 0, to: progress)
            .stroke(LinearGradient(colors: [Color(red: 0.42, green: 0.72, blue: 1), Color(red: 0.61, green: 0.55, blue: 1),
                                            Color(red: 0.78, green: 0.49, blue: 0.94), Color(red: 0.95, green: 0.49, blue: 0.67)],
                                   startPoint: .leading, endPoint: .trailing),
                    style: StrokeStyle(lineWidth: width / 34, lineCap: .round, lineJoin: .round))
            .frame(width: width, height: width / 3)
            .onAppear {
                guard !reduceMotion else { progress = 1; return }
                progress = 0
                withAnimation(.timingCurve(0.45, 0.05, 0.35, 1, duration: 2.6).delay(0.35)) { progress = 1 }
            }
            .accessibilityHidden(true)
    }
}

/// The island's welcome: hello, then the weather and the lock screen, then done.
struct NotchHelloView: View {
    @ObservedObject var service: NotchService
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.notchLockScreen) private var lockScreen = false
    @State private var step = 0
    private var text: NotchExtrasStrings { FeatureStrings.notchExtras(l10n.language) }

    var body: some View {
        ZStack {
            switch step {
            case 0:
                VStack(spacing: 0) {
                    HelloLettering(width: 300).padding(.top, 34)
                    Text(text.welcome)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(NotchStyle.secondary)
                        .padding(.top, 16)
                    HelloPill(title: text.getStarted, primary: true) { advance() }
                        .padding(.top, 16)
                    Spacer(minLength: 0)
                }
                .transition(.blurReplace)
            case 1:
                page(symbol: "cloud.sun.fill", tint: .orange, title: text.weatherStepTitle,
                     subtitle: text.weatherStepSubtitle,
                     primary: (text.allow, {
                         UserDefaults.standard.set(true, forKey: DefaultsKey.notchWeatherEnabled)
                         NotchWeatherService.shared.syncWithPreferences(askPermission: true)
                         NotchFocusService.shared.requestAccess()
                         advance()
                     }), secondary: (text.notNow, { advance() })) { EmptyView() }
            case 2:
                page(symbol: "lock.fill", tint: .green, title: text.lockStepTitle, subtitle: text.lockStepSubtitle,
                     primary: (text.continueAction, { advance() })) {
                    Toggle(FeatureStrings.notchLockScreen(l10n.language).show, isOn: $lockScreen)
                        .toggleStyle(.switch)
                        .font(.system(size: 13, weight: .medium))
                }
            default:
                VStack(spacing: 0) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 46, weight: .semibold))
                        .foregroundStyle(.white, .green)
                        .padding(.top, 44)
                    Text(text.allSet)
                        .font(.system(size: 20, weight: .bold))
                        .padding(.top, 14)
                    Text(text.allSetSubtitle)
                        .font(.system(size: 13))
                        .foregroundStyle(NotchStyle.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.top, 6)
                        .padding(.horizontal, 30)
                    HStack(spacing: 10) {
                        HelloPill(title: text.openSettings, primary: false) {
                            service.collapse()
                            SettingsRouter.shared.request(FeatureSettingsDestination(.notch))
                        }
                        HelloPill(title: text.done, primary: true) { service.collapse() }
                    }
                    .padding(.top, 18)
                    Spacer(minLength: 0)
                }
                .transition(.blurReplace)
            }
        }
        .foregroundStyle(NotchStyle.primary)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(.spring(response: 0.5, dampingFraction: 0.85), value: step)
    }

    private func advance() { step += 1 }

    private func page<Extra: View>(symbol: String, tint: Color, title: String, subtitle: String,
                                   primary: (String, () -> Void), secondary: (String, () -> Void)? = nil,
                                   @ViewBuilder extra: () -> Extra) -> some View {
        VStack(spacing: 0) {
            ZStack {
                Circle().fill(tint.gradient).frame(width: 50, height: 50)
                Image(systemName: symbol).font(.system(size: 22, weight: .semibold)).foregroundStyle(.white)
            }
            .padding(.top, 30)
            Text(title)
                .font(.system(size: 18, weight: .bold))
                .padding(.top, 12)
            Text(subtitle)
                .font(.system(size: 13))
                .foregroundStyle(NotchStyle.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 340)
                .padding(.top, 5)
            extra().padding(.top, 10)
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                if let secondary { HelloPill(title: secondary.0, primary: false, action: secondary.1) }
                HelloPill(title: primary.0, primary: true, action: primary.1)
            }
            HStack(spacing: 6) {
                ForEach(1..<3, id: \.self) { index in
                    Circle().fill(.white.opacity(index == step ? 0.9 : 0.25)).frame(width: 6, height: 6)
                }
            }
            .padding(.top, 12)
            .padding(.bottom, 14)
            .accessibilityHidden(true)
        }
        .transition(.blurReplace)
    }
}

/// The welcome's buttons: white for the way on, grey for the way past.
private struct HelloPill: View {
    let title: String
    let primary: Bool
    let action: () -> Void

    var body: some View {
        Button(title, action: action)
            .buttonStyle(NotchCapsuleButtonStyle(prominent: primary, height: 34))
    }
}
