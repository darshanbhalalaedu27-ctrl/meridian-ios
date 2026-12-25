#if os(iOS)
import Foundation
import SwiftUI
import UIKit
import StrandDesign
import WhoopStore
import StrandAnalytics

// MARK: - Meridian Navigation Destinations

enum MeridianRoute: Hashable {
    case body
    case touch
    case googleHealth
    case devices
    case settings
    case dataSources
    case sleepDetail
    case workouts
    case liftLog
    case intervals
    case live
    case breathe
    case stress
    case journal
    case coach
    case trends
    case health
    case labBook
    case hydration
    case explore
    case compare
    case smartAlarm
    case automations
    case classicToday
    case mindCourse(String)
    case mindSession(String)
}

extension View {
    func meridianRouteDestinations(onOpenZen: @escaping () -> Void) -> some View {
        self.navigationDestination(for: MeridianRoute.self) { route in
            Group {
                switch route {
                case .body:         MeridianBodyView()
                case .touch:        MeridianTouchView()
                case .googleHealth: GoogleHealthView()
                case .devices:      DevicesView()
                case .settings:     SettingsView()
                case .dataSources:  DataSourcesView()
                case .sleepDetail:  SleepView()
                case .workouts:     WorkoutsView()
                case .liftLog:      LiftLogView()
                case .intervals:    IntervalTimerView()
                case .live:         LiveView()
                case .breathe:      BreathingView()
                case .stress:       StressView()
                case .journal:      InsightsView()
                case .coach:        CoachView()
                case .trends:       TrendsView()
                case .health:       HealthView()
                case .labBook:      LabBookView()
                case .hydration:    HydrationView()
                case .explore:      MetricExplorerView()
                case .compare:      CompareView()
                case .smartAlarm:   SmartAlarmView()
                case .automations:  AutomationsView()
                case .classicToday: LiquidTodayView()
                case .mindCourse(let id): MeridianMindCourseView(courseId: id)
                case .mindSession(let id): MeridianMindSessionDetailView(sessionId: id)
                }
            }
            .background(StrandPalette.surfaceBase.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .tabRouteDestinations()
        }
    }
}

// MARK: - Shared Helpers

private enum MeridianFmt {
    static let shortDayFmt: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "EEE"
        return f
    }()

    static let isoDayFmt: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static let clockFmt: DateFormatter = {
        let f = DateFormatter()
        f.timeStyle = .short
        return f
    }()

    static func durationHM(_ minutes: Double) -> String {
        let total = max(0, Int(minutes.rounded()))
        let h = total / 60
        let m = total % 60
        return h > 0 ? "\(h)h \(m)m" : "\(m)m"
    }

    static func last7DayBars(from days: [DailyMetric], extract: (DailyMetric) -> Double?) -> [(label: String, value: Double?)] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let map = Dictionary(days.map { ($0.day, $0) }, uniquingKeysWith: { _, last in last })
        return (0..<7).reversed().map { offset in
            let dt = cal.date(byAdding: .day, value: -offset, to: today) ?? today
            let key = isoDayFmt.string(from: dt)
            let lbl = String(shortDayFmt.string(from: dt).prefix(2))
            return (lbl, map[key].flatMap(extract))
        }
    }

    static func greeting(now: Date = Date()) -> String {
        let hour = Calendar.current.component(.hour, from: now)
        switch hour {
        case 4..<12: return "Good morning"
        case 12..<17: return "Good afternoon"
        case 17..<22: return "Good evening"
        default: return "Quiet night"
        }
    }
}

// MARK: - 1. NOW ROOM

struct MeridianNowView: View {
    @EnvironmentObject var repo: Repository
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var live: LiveState
    @EnvironmentObject var intelligence: IntelligenceEngine
    @EnvironmentObject var profile: ProfileStore
    @ObservedObject private var gh = GoogleHealthConnectModel.shared
    @ObservedObject private var mind = MeridianMindPlayer.shared

    @State private var heroPage: Int = 0
    @State private var restScore: Double?
    @State private var lifetimeBeats: Int64 = 0

    private var todayRow: DailyMetric? {
        repo.today ?? repo.days.last
    }

    private var sourcePillTitle: String {
        if live.connected {
            if let pct = live.batteryPct { return "WHOOP · \(Int(pct.rounded()))%" }
            return "WHOOP · Live"
        }
        if gh.isConnected {
            return gh.busy ? "Fitbit Air · Syncing…" : "Fitbit Air · Google Health"
        }
        return "Connect Fitbit Air / Strap"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                headerBar
                heroPagerCard
                quickDoorsRow
                if !gh.isConnected && !live.connected && repo.days.isEmpty {
                    connectFitbitAirBanner
                }
                planAndBedtimeCard
                vitalsBarGrid
                heartbeatsCard
                Spacer(minLength: 90)
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
        }
        .background(Color.black.ignoresSafeArea())
        .refreshable {
            if gh.isConnected {
                gh.syncNow(daysBack: 14, repo: repo, intelligence: intelligence)
            }
            await repo.refresh()
            await loadExtras()
        }
        .task(id: repo.refreshSeq) {
            await loadExtras()
        }
    }

    private var headerBar: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(MeridianFmt.greeting())
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textSecondary)
                Text("Now")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }
            Spacer()
            NavigationLink(value: MeridianRoute.googleHealth) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(gh.isConnected || live.connected ? MeridianAuraPreset.lime : Color.white.opacity(0.4))
                        .frame(width: 7, height: 7)
                    Text(sourcePillTitle)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.white.opacity(0.10), in: Capsule())
            }
            .buttonStyle(.plain)

            NavigationLink(value: MeridianRoute.settings) {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.10), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Settings")
        }
    }

    private var heroPagerCard: some View {
        let chargeVal = todayRow?.recovery
        let effortVal = todayRow?.strain
        let restVal = restScore ?? todayRow?.efficiency

        return VStack(spacing: 10) {
            TabView(selection: $heroPage) {
                // Page 0: Charge
                MeridianAuraCard(preset: .charge, radius: 30, padding: 22) {
                    HStack {
                        Text("Charge")
                            .font(StrandFont.headline)
                            .foregroundStyle(.white)
                        Spacer()
                        Text(gh.isConnected && !live.connected ? "Fitbit Air" : (live.connected ? "WHOOP" : "Local"))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.8))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.14), in: Capsule())
                    }
                    MeridianDotDial(
                        fraction: (chargeVal ?? 0) / 100.0,
                        centerTitle: "Charge",
                        centerValue: chargeVal.map { "\(Int($0.rounded()))%" } ?? "—",
                        subtitle: chargeHint(chargeVal)
                    )
                    Text(chargeExplanation(chargeVal))
                        .font(StrandFont.footnote)
                        .foregroundStyle(.white.opacity(0.85))
                }
                .tag(0)

                // Page 1: Rest
                MeridianAuraCard(preset: .rest, radius: 30, padding: 22) {
                    HStack {
                        Text("Rest")
                            .font(StrandFont.headline)
                            .foregroundStyle(.white)
                        Spacer()
                        if let mins = todayRow?.totalSleepMin {
                            Text(MeridianFmt.durationHM(mins))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.85))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Color.white.opacity(0.14), in: Capsule())
                        }
                    }
                    MeridianDotDial(
                        fraction: (restVal ?? 0) / 100.0,
                        centerTitle: "Rest",
                        centerValue: restVal.map { "\(Int($0.rounded()))%" } ?? "—",
                        subtitle: todayRow?.totalSleepMin.map { "Slept \(MeridianFmt.durationHM($0))" } ?? "Waiting for sleep"
                    )
                    Text("Sleep score built from duration, efficiency, and consistency against your sleep need.")
                        .font(StrandFont.footnote)
                        .foregroundStyle(.white.opacity(0.85))
                }
                .tag(1)

                // Page 2: Effort
                MeridianAuraCard(preset: .effort, radius: 30, padding: 22) {
                    HStack {
                        Text("Effort")
                            .font(StrandFont.headline)
                            .foregroundStyle(.white)
                        Spacer()
                        if let steps = todayRow?.steps {
                            Text("\(steps.formatted()) steps")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.85))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Color.white.opacity(0.14), in: Capsule())
                        }
                    }
                    MeridianDotDial(
                        fraction: min(1.0, (effortVal ?? 0) / 21.0),
                        centerTitle: "Effort",
                        centerValue: effortVal.map { String(format: "%.1f", $0) } ?? "—",
                        subtitle: effortVal == nil ? "Sync HR or record a workout" : "Out of 21 daily load"
                    )
                    Text("Daily cardiovascular load from your heart rate zones and active sessions.")
                        .font(StrandFont.footnote)
                        .foregroundStyle(.white.opacity(0.85))
                }
                .tag(2)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: 368)
            .onChange(of: heroPage) { _, _ in
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }

            // Custom subtle dot indicator
            HStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { idx in
                    Capsule()
                        .fill(heroPage == idx ? MeridianAuraPreset.lime : Color.white.opacity(0.28))
                        .frame(width: heroPage == idx ? 20 : 6, height: 6)
                        .animation(.easeOut(duration: 0.2), value: heroPage)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var quickDoorsRow: some View {
        HStack(spacing: 12) {
            NavigationLink(value: MeridianRoute.body) {
                doorChip("Body", "heart.text.square.fill", .azure)
            }
            .buttonStyle(.plain)

            NavigationLink(value: MeridianRoute.touch) {
                doorChip("Touch", "iphone.radiowaves.left.and.right", .moss)
            }
            .buttonStyle(.plain)

            NavigationLink(value: MeridianRoute.googleHealth) {
                doorChip("Fitbit Air", "waveform.path.ecg", .forest)
            }
            .buttonStyle(.plain)

            NavigationLink(value: MeridianRoute.devices) {
                doorChip("Devices", "applewatch.radiowaves.left.and.right", .indigo)
            }
            .buttonStyle(.plain)
        }
    }

    private func doorChip(_ title: String, _ icon: String, _ preset: MeridianAuraPreset) -> some View {
        VStack(spacing: 8) {
            ZStack {
                MeridianAuraSurface(preset: preset, radius: 32)
                    .frame(width: 60, height: 60)
                Image(systemName: icon)
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(.white)
            }
            Text(title)
                .font(StrandFont.footnote)
                .foregroundStyle(.white.opacity(0.9))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    private var connectFitbitAirBanner: some View {
        MeridianAuraCard(preset: .forest, radius: 24, padding: 18) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "waveform.path.ecg")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(MeridianAuraPreset.lime)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Connect your Fitbit Air")
                        .font(StrandFont.headline)
                        .foregroundStyle(.white)
                    Text("Link Google Health API v4 to bring in heart rate, HRV, sleep stages, SpO₂, steps, and workouts.")
                        .font(StrandFont.footnote)
                        .foregroundStyle(.white.opacity(0.84))
                }
            }
            NavigationLink(value: MeridianRoute.googleHealth) {
                Text("Set up Google Health")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(MeridianAuraPreset.lime, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    private var planAndBedtimeCard: some View {
        let sleepDone = (todayRow?.totalSleepMin ?? 0) >= 420
        let stepsDone = (todayRow?.steps ?? 0) >= 8_000
        let mindDone = !mind.completed.isEmpty
        let bedtimeText = suggestedBedtimeString()

        return MeridianAuraCard(preset: .navy, radius: 24, padding: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Best bedtime tonight")
                        .font(StrandFont.footnote)
                        .foregroundStyle(.white.opacity(0.74))
                    Text(bedtimeText)
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }
                Spacer()
                Image(systemName: "moon.stars.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(MeridianAuraPreset.lime)
            }

            Divider().overlay(Color.white.opacity(0.14))

            VStack(alignment: .leading, spacing: 10) {
                Text("Today's plan")
                    .font(StrandFont.subhead)
                    .foregroundStyle(.white.opacity(0.8))
                planRow(done: sleepDone, title: "7h+ restorative sleep", detail: todayRow?.totalSleepMin.map { MeridianFmt.durationHM($0) } ?? "No sleep synced yet")
                planRow(done: stepsDone, title: "8,000 daily steps", detail: todayRow?.steps.map { "\($0.formatted()) steps" } ?? "Syncing steps")
                planRow(done: mindDone, title: "5-minute Mind reset", detail: mindDone ? "\(mind.completed.count) sessions completed" : "Try a guided session in Mind")
            }
        }
    }

    private func planRow(done: Bool, title: String, detail: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 18))
                .foregroundStyle(done ? MeridianAuraPreset.lime : .white.opacity(0.45))
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(StrandFont.subhead)
                    .foregroundStyle(.white)
                Text(detail)
                    .font(StrandFont.footnote)
                    .foregroundStyle(.white.opacity(0.68))
            }
            Spacer()
        }
    }

    private var vitalsBarGrid: some View {
        VStack(spacing: 14) {
            MeridianMetricBarCard(
                title: "Heart Rate Variability",
                valueText: todayRow?.avgHrv.map { "\(Int($0.rounded()))" } ?? "—",
                unit: "ms",
                explanation: "Higher HRV than your baseline generally reflects stronger autonomic recovery.",
                preset: .hrv,
                bars: MeridianFmt.last7DayBars(from: repo.days) { $0.avgHrv }
            )

            MeridianMetricBarCard(
                title: "Resting Heart Rate",
                valueText: todayRow?.restingHr.map { "\($0)" } ?? "—",
                unit: "bpm",
                explanation: "Lower overnight resting heart rate signals calm cardiovascular recovery.",
                preset: .heart,
                bars: MeridianFmt.last7DayBars(from: repo.days) { $0.restingHr.map(Double.init) }
            )

            MeridianMetricBarCard(
                title: "Steps",
                valueText: todayRow?.steps.map { $0.formatted() } ?? "—",
                unit: "today",
                explanation: "Daily steps from your connected wearable or Google Health activity rollup.",
                preset: .ocean,
                bars: MeridianFmt.last7DayBars(from: repo.days) { $0.steps.map(Double.init) }
            )
        }
    }

    private var heartbeatsCard: some View {
        MeridianAuraCard(preset: .glass, radius: 24, padding: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Heartbeats since Day 1")
                        .font(StrandFont.subhead)
                        .foregroundStyle(.white.opacity(0.74))
                    Text(lifetimeBeats > 0 ? lifetimeBeats.formatted() : "Calibrating")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                    Text("Estimated from \(repo.days.count) recorded days of resting heart rate on your device.")
                        .font(StrandFont.footnote)
                        .foregroundStyle(.white.opacity(0.68))
                }
                Spacer()
                Image(systemName: "heart.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(Color(red: 0.85, green: 0.28, blue: 0.45))
            }
        }
    }

    private func loadExtras() async {
        let perf = await repo.exploreSeries(key: "sleep_performance", source: "my-whoop", days: 30)
        restScore = perf.last?.value
        // Estimate cumulative heartbeats across recorded days (restingHr * 1.15 * 1440 min/day)
        let rhrs = repo.days.compactMap(\.restingHr)
        if !rhrs.isEmpty {
            let sum = rhrs.reduce(Int64(0)) { $0 + Int64(Double($1) * 1.12 * 1440.0) }
            lifetimeBeats = sum
        }
    }

    private func suggestedBedtimeString() -> String {
        let recentSleeps = repo.sleeps.suffix(7)
        let cal = Calendar.current
        if !recentSleeps.isEmpty {
            let wakeMinutes = recentSleeps.map { s -> Int in
                let d = Date(timeIntervalSince1970: TimeInterval(s.endTs))
                let comps = cal.dateComponents([.hour, .minute], from: d)
                return (comps.hour ?? 7) * 60 + (comps.minute ?? 0)
            }
            let avgWake = wakeMinutes.reduce(0, +) / wakeMinutes.count
            let targetBedMin = (avgWake - 480 + 1440) % 1440
            var comps = DateComponents()
            comps.hour = targetBedMin / 60
            comps.minute = (targetBedMin % 60 / 15) * 15
            if let d = cal.date(from: comps) {
                return MeridianFmt.clockFmt.string(from: d)
            }
        }
        return "10:30 PM"
    }

    private func chargeHint(_ v: Double?) -> String {
        guard let v else { return "Sync data to score" }
        if v >= 67 { return "Ready for big effort" }
        if v >= 34 { return "Steady day ahead" }
        return "Prioritise recovery"
    }

    private func chargeExplanation(_ v: Double?) -> String {
        guard let v else {
            return "Once a few nights of HRV and resting heart rate sync from your Fitbit Air or strap, Charge calibrates automatically."
        }
        if v >= 67 { return "Your HRV and resting heart rate are above baseline — your body is primed to absorb training load." }
        if v >= 34 { return "Your recovery sits near your normal baseline. Moderate movement and steady sleep fit today well." }
        return "Recovery is below baseline today. Keep intensity gentle, hydrate, and aim for an earlier bedtime."
    }
}

// MARK: - 2. NIGHT ROOM

struct MeridianNightView: View {
    @EnvironmentObject var repo: Repository
    @EnvironmentObject var intelligence: IntelligenceEngine
    @ObservedObject private var gh = GoogleHealthConnectModel.shared

    private var latestSleep: CachedSleepSession? { repo.sleeps.last }
    private var latestDay: DailyMetric? { repo.today ?? repo.days.last }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("What happened while you slept")
                            .font(StrandFont.footnote)
                            .foregroundStyle(StrandPalette.textSecondary)
                        Text("Night")
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    Spacer()
                    NavigationLink(value: MeridianRoute.sleepDetail) {
                        Text("Full Sleep")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Color.white.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }

                sleepClockHeroCard
                stagesCard
                sleepDebtCard

                HStack(spacing: 14) {
                    NavigationLink(value: MeridianRoute.smartAlarm) {
                        MeridianAuraCard(preset: .indigo, radius: 22, padding: 16) {
                            Image(systemName: "alarm.fill")
                                .font(.system(size: 20))
                                .foregroundStyle(.white)
                            Text("Smart Alarm")
                                .font(StrandFont.headline)
                                .foregroundStyle(.white)
                            Text("Wake window & reminders")
                                .font(StrandFont.footnote)
                                .foregroundStyle(.white.opacity(0.75))
                        }
                    }
                    .buttonStyle(.plain)

                    NavigationLink(value: MeridianRoute.sleepDetail) {
                        MeridianAuraCard(preset: .navy, radius: 22, padding: 16) {
                            Image(systemName: "slider.horizontal.3")
                                .font(.system(size: 20))
                                .foregroundStyle(.white)
                            Text("Edit & Naps")
                                .font(StrandFont.headline)
                                .foregroundStyle(.white)
                            Text("Hypnogram & history")
                                .font(StrandFont.footnote)
                                .foregroundStyle(.white.opacity(0.75))
                        }
                    }
                    .buttonStyle(.plain)
                }

                Spacer(minLength: 90)
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
        }
        .background(Color.black.ignoresSafeArea())
        .refreshable {
            if gh.isConnected { gh.syncNow(daysBack: 14, repo: repo, intelligence: intelligence) }
            await repo.refresh()
        }
    }

    private var sleepClockHeroCard: some View {
        let asleepMin = latestDay?.totalSleepMin ?? latestSleep.map { Double($0.endTs - $0.effectiveStartTs) / 60.0 }
        let eff = latestDay?.efficiency ?? latestSleep?.efficiency
        let bedStr = latestSleep.map { MeridianFmt.clockFmt.string(from: Date(timeIntervalSince1970: TimeInterval($0.effectiveStartTs))) } ?? "—"
        let wakeStr = latestSleep.map { MeridianFmt.clockFmt.string(from: Date(timeIntervalSince1970: TimeInterval($0.endTs))) } ?? "—"
        let scoreFrac = min(1.0, (asleepMin ?? 0) / 480.0)

        return MeridianAuraCard(preset: .rest, radius: 30, padding: 22) {
            HStack {
                Text("Last night")
                    .font(StrandFont.headline)
                    .foregroundStyle(.white)
                Spacer()
                if let eff {
                    Text("\(Int(eff.rounded()))% efficient")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.white.opacity(0.14), in: Capsule())
                }
            }

            MeridianDotDial(
                fraction: scoreFrac,
                centerTitle: "Asleep",
                centerValue: asleepMin.map { MeridianFmt.durationHM($0) } ?? "—",
                subtitle: latestSleep != nil ? "\(bedStr) → \(wakeStr)" : "No sleep recorded yet"
            )

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Fell asleep")
                        .font(StrandFont.footnote)
                        .foregroundStyle(.white.opacity(0.68))
                    Text(bedStr)
                        .font(StrandFont.headline)
                        .foregroundStyle(.white)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("Woke up")
                        .font(StrandFont.footnote)
                        .foregroundStyle(.white.opacity(0.68))
                    Text(wakeStr)
                        .font(StrandFont.headline)
                        .foregroundStyle(.white)
                }
            }
        }
    }

    private var stagesCard: some View {
        let deep = latestDay?.deepMin ?? 0
        let rem = latestDay?.remMin ?? 0
        let light = latestDay?.lightMin ?? 0
        let total = max(deep + rem + light, 1)

        return MeridianAuraCard(preset: .indigo, radius: 24, padding: 18) {
            Text("Sleep stages")
                .font(StrandFont.headline)
                .foregroundStyle(.white)

            stageBar("Deep", minutes: deep, fraction: deep / total, color: Color(red: 0.36, green: 0.45, blue: 0.96))
            stageBar("REM", minutes: rem, fraction: rem / total, color: Color(red: 0.78, green: 0.40, blue: 0.86))
            stageBar("Light", minutes: light, fraction: light / total, color: Color(red: 0.42, green: 0.76, blue: 0.94))

            Text("Deep repairs muscle and tissue; REM consolidates memory. Sleep stages are wearable estimates.")
                .font(StrandFont.footnote)
                .foregroundStyle(.white.opacity(0.76))
        }
    }

    private func stageBar(_ label: String, minutes: Double, fraction: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(label)
                    .font(StrandFont.subhead)
                    .foregroundStyle(.white.opacity(0.9))
                Spacer()
                Text(minutes > 0 ? MeridianFmt.durationHM(minutes) : "—")
                    .font(StrandFont.subhead)
                    .monospacedDigit()
                    .foregroundStyle(.white)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.14))
                    Capsule().fill(color)
                        .frame(width: max(minutes > 0 ? 12 : 0, geo.size.width * CGFloat(min(1, fraction))))
                }
            }
            .frame(height: 10)
        }
    }

    private var sleepDebtCard: some View {
        MeridianMetricBarCard(
            title: "Hours Slept (7 Days)",
            valueText: latestDay?.totalSleepMin.map { String(format: "%.1f", $0 / 60.0) } ?? "—",
            unit: "hrs",
            explanation: "Comparing each night against an 8-hour restorative baseline helps you spot accumulating sleep debt.",
            preset: .navy,
            bars: MeridianFmt.last7DayBars(from: repo.days) { $0.totalSleepMin.map { $0 / 60.0 } }
        )
    }
}

// MARK: - 3. MOVE ROOM

struct MeridianMoveView: View {
    @EnvironmentObject var repo: Repository
    @EnvironmentObject var profile: ProfileStore
    @EnvironmentObject var intelligence: IntelligenceEngine
    @ObservedObject private var gh = GoogleHealthConnectModel.shared
    @State private var workouts: [WorkoutRow] = []

    private var todayRow: DailyMetric? { repo.today ?? repo.days.last }

    private var targetEffortRange: String {
        guard let rec = todayRow?.recovery else { return "10 – 14" }
        if rec >= 67 { return "14 – 18" }
        if rec >= 34 { return "10 – 14" }
        return "4 – 9"
    }

    private var paceCoachRange: String {
        let maxHr = Double(profile.hrMax)
        let rec = todayRow?.recovery ?? 55
        let loPct = rec >= 67 ? 0.65 : (rec >= 34 ? 0.60 : 0.50)
        let hiPct = rec >= 67 ? 0.85 : (rec >= 34 ? 0.78 : 0.68)
        return "\(Int((maxHr * loPct).rounded())) – \(Int((maxHr * hiPct).rounded())) bpm"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Training, planned and recorded")
                        .font(StrandFont.footnote)
                        .foregroundStyle(StrandPalette.textSecondary)
                    Text("Move")
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }

                // Effort Hero Card
                MeridianAuraCard(preset: .effort, radius: 28, padding: 22) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Today's Effort target")
                                .font(StrandFont.footnote)
                                .foregroundStyle(.white.opacity(0.78))
                            Text(targetEffortRange)
                                .font(.system(size: 36, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 4) {
                            Text("Pace coach zone")
                                .font(StrandFont.footnote)
                                .foregroundStyle(.white.opacity(0.78))
                            Text(paceCoachRange)
                                .font(StrandFont.headline)
                                .foregroundStyle(MeridianAuraPreset.lime)
                        }
                    }

                    HStack(spacing: 16) {
                        statPill("Steps", todayRow?.steps.map { $0.formatted() } ?? "—")
                        statPill("Calories", todayRow?.activeKcalEst.map { "\(Int($0.rounded())) kcal" } ?? "—")
                    }

                    Text("Effort range adapts to today's Charge so hard days match high recovery.")
                        .font(StrandFont.footnote)
                        .foregroundStyle(.white.opacity(0.84))
                }

                // 4 Ways to Start
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    NavigationLink(value: MeridianRoute.workouts) {
                        moveActionTile("Workout", "figure.run", "Track & view history", .orange)
                    }.buttonStyle(.plain)

                    NavigationLink(value: MeridianRoute.liftLog) {
                        moveActionTile("Strength", "dumbbell.fill", "Sets, weight & rest", .body)
                    }.buttonStyle(.plain)

                    NavigationLink(value: MeridianRoute.intervals) {
                        moveActionTile("Intervals", "timer", "Work, rest & rounds", .magenta)
                    }.buttonStyle(.plain)

                    NavigationLink(value: MeridianRoute.live) {
                        moveActionTile("Live HR", "waveform.path.ecg", "Live heart zones", .heart)
                    }.buttonStyle(.plain)
                }

                // Recent Workouts
                MeridianAuraCard(preset: .slate, radius: 24, padding: 18) {
                    HStack {
                        Text("Recent workouts")
                            .font(StrandFont.headline)
                            .foregroundStyle(.white)
                        Spacer()
                        NavigationLink(value: MeridianRoute.workouts) {
                            Text("See all")
                                .font(StrandFont.footnote)
                                .foregroundStyle(MeridianAuraPreset.lime)
                        }
                    }

                    if workouts.isEmpty {
                        Text("No workouts synced yet. Start one above or sync your Fitbit Air via Google Health.")
                            .font(StrandFont.footnote)
                            .foregroundStyle(.white.opacity(0.72))
                    } else {
                        ForEach(Array(workouts.prefix(6).enumerated()), id: \.offset) { idx, w in
                            if idx > 0 { Divider().overlay(Color.white.opacity(0.12)) }
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(w.sport)
                                        .font(StrandFont.subhead)
                                        .foregroundStyle(.white)
                                    Text(workoutSubtitle(w))
                                        .font(StrandFont.footnote)
                                        .foregroundStyle(.white.opacity(0.68))
                                }
                                Spacer()
                                if let kcal = w.energyKcal, kcal > 0 {
                                    Text("\(Int(kcal.rounded())) kcal")
                                        .font(StrandFont.footnote)
                                        .monospacedDigit()
                                        .foregroundStyle(.white.opacity(0.86))
                                }
                            }
                        }
                    }
                }

                Spacer(minLength: 90)
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
        }
        .background(Color.black.ignoresSafeArea())
        .refreshable {
            if gh.isConnected { gh.syncNow(daysBack: 14, repo: repo, intelligence: intelligence) }
            await repo.refresh()
            workouts = await repo.workoutRows(days: 30)
        }
        .task(id: repo.refreshSeq) {
            workouts = await repo.workoutRows(days: 30)
        }
    }

    private func statPill(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.72))
            Text(value)
                .font(StrandFont.headline)
                .monospacedDigit()
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.black.opacity(0.24), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func moveActionTile(_ title: String, _ icon: String, _ sub: String, _ preset: MeridianAuraPreset) -> some View {
        MeridianAuraCard(preset: preset, radius: 22, padding: 16) {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.white)
            Text(title)
                .font(StrandFont.headline)
                .foregroundStyle(.white)
            Text(sub)
                .font(StrandFont.footnote)
                .foregroundStyle(.white.opacity(0.78))
                .lineLimit(2)
        }
    }

    private func workoutSubtitle(_ w: WorkoutRow) -> String {
        let start = Date(timeIntervalSince1970: TimeInterval(w.startTs))
        let mins = Int(((w.durationS ?? Double(w.endTs - w.startTs)) / 60.0).rounded())
        var parts = [start.formatted(date: .abbreviated, time: .shortened), "\(max(1, mins)) min"]
        if let hr = w.avgHr { parts.append("\(hr) bpm avg") }
        if w.source == "google-health" { parts.append("Fitbit Air") }
        return parts.joined(separator: " · ")
    }
}

// MARK: - 4. MIND ROOM (45 Guided Meditations, 3 Sleep Stories, 12 Sound Beds, Zen Space)

struct MeridianMindView: View {
    let onOpenZen: () -> Void
    @ObservedObject private var player = MeridianMindPlayer.shared
    @AppStorage("noop.coachEnabled") private var coachEnabled = true
    @State private var showTimerSheet = false
    @State private var timerMinutes = 10
    @State private var timerBed: MeridianSoundBed = .rain

    private let library = MeridianMindLibrary.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(library.sessions.count) guided sessions, stories & soundscapes")
                            .font(StrandFont.footnote)
                            .foregroundStyle(StrandPalette.textSecondary)
                        Text("Mind")
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    Spacer()
                    Picker("Guide", selection: $player.voiceGuide) {
                        ForEach(MeridianVoiceGuide.pickable) { g in
                            Text(g.rawValue).tag(g)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 120)
                }

                // Today's Pick
                if let pick = library.pickForNow(done: player.completed) {
                    MeridianAuraCard(preset: .dawn, radius: 28, padding: 22) {
                        Text("FOR RIGHT NOW")
                            .font(.system(size: 11, weight: .semibold))
                            .tracking(1.3)
                            .foregroundStyle(.white.opacity(0.75))
                        Text(pick.title)
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                        Text(pick.about)
                            .font(StrandFont.subhead)
                            .foregroundStyle(.white.opacity(0.85))
                        HStack(spacing: 12) {
                            Button {
                                player.startGuided(pick, minutes: pick.usual)
                            } label: {
                                Label("Play · \(pick.usual) min", systemImage: "play.fill")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(.black)
                                    .padding(.horizontal, 18)
                                    .padding(.vertical, 11)
                                    .background(MeridianAuraPreset.lime, in: Capsule())
                            }
                            .buttonStyle(.plain)

                            NavigationLink(value: MeridianRoute.mindSession(pick.id)) {
                                Text("Lengths & sound")
                                    .font(StrandFont.footnote)
                                    .foregroundStyle(.white.opacity(0.9))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 11)
                                    .background(Color.white.opacity(0.16), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // Zen Space Card
                Button(action: onOpenZen) {
                    MeridianAuraCard(preset: .magenta, radius: 26, padding: 22) {
                        HStack {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("Zen space")
                                    .font(.system(size: 24, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                                Text("Stir glowing colour with your fingers. Quiet for a busy mind.")
                                    .font(StrandFont.subhead)
                                    .foregroundStyle(.white.opacity(0.85))
                            }
                            Spacer()
                            Image(systemName: "hand.draw.fill")
                                .font(.system(size: 26))
                                .foregroundStyle(.white.opacity(0.9))
                        }
                    }
                }
                .buttonStyle(.plain)

                // Mind Room Doors (Breathe, Stress, Journal, Coach)
                HStack(spacing: 12) {
                    NavigationLink(value: MeridianRoute.breathe) {
                        mindDoor("Breathe", "wind", .sage)
                    }.buttonStyle(.plain)
                    NavigationLink(value: MeridianRoute.stress) {
                        mindDoor("Stress", "waveform.path.ecg", .ocean)
                    }.buttonStyle(.plain)
                    NavigationLink(value: MeridianRoute.journal) {
                        mindDoor("Journal", "book.closed.fill", .dawn)
                    }.buttonStyle(.plain)
                    if coachEnabled {
                        NavigationLink(value: MeridianRoute.coach) {
                            mindDoor("Coach", "sparkles", .indigo)
                        }.buttonStyle(.plain)
                    }
                }

                // Guided Courses
                if !library.courses.isEmpty {
                    Text("Courses")
                        .font(StrandFont.headline)
                        .foregroundStyle(.white)
                    VStack(spacing: 12) {
                        ForEach(library.courses) { course in
                            let parts = library.topic(course.id)
                            let doneCount = parts.filter { player.completed.contains($0.id) }.count
                            NavigationLink(value: MeridianRoute.mindCourse(course.id)) {
                                MeridianAuraCard(preset: .indigo, radius: 22, padding: 16) {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(course.title)
                                                .font(StrandFont.headline)
                                                .foregroundStyle(.white)
                                            Text(course.about)
                                                .font(StrandFont.footnote)
                                                .foregroundStyle(.white.opacity(0.8))
                                        }
                                        Spacer()
                                        Text("\(doneCount)/\(parts.count)")
                                            .font(.system(size: 13, weight: .semibold))
                                            .monospacedDigit()
                                            .foregroundStyle(MeridianAuraPreset.lime)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // Sleep Stories (Rowan)
                let stories = library.topic("story")
                if !stories.isEmpty {
                    Text("Sleep stories · narrated by Rowan")
                        .font(StrandFont.headline)
                        .foregroundStyle(.white)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(stories) { story in
                                NavigationLink(value: MeridianRoute.mindSession(story.id)) {
                                    MeridianAuraCard(preset: .rest, radius: 22, padding: 16) {
                                        Text(story.title)
                                            .font(StrandFont.headline)
                                            .foregroundStyle(.white)
                                        Text(story.about)
                                            .font(StrandFont.footnote)
                                            .foregroundStyle(.white.opacity(0.78))
                                            .lineLimit(2)
                                        Text("\(story.usual) min · \(story.sound.label)")
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundStyle(MeridianAuraPreset.lime)
                                    }
                                    .frame(width: 210)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                // Standalone Singles
                let singles = library.sessions.filter { s in
                    s.topic != "story" && !library.courses.contains(where: { $0.id == s.topic })
                }
                if !singles.isEmpty {
                    Text("Single sessions")
                        .font(StrandFont.headline)
                        .foregroundStyle(.white)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(singles) { s in
                                NavigationLink(value: MeridianRoute.mindSession(s.id)) {
                                    MeridianAuraCard(preset: .sage, radius: 20, padding: 14) {
                                        Text(s.title)
                                            .font(StrandFont.subhead)
                                            .foregroundStyle(.white)
                                        Text(s.about)
                                            .font(StrandFont.footnote)
                                            .foregroundStyle(.white.opacity(0.76))
                                            .lineLimit(2)
                                        Text("\(s.usual) min · \(s.technique.displayName)")
                                            .font(.system(size: 11, weight: .medium))
                                            .foregroundStyle(MeridianAuraPreset.lime)
                                    }
                                    .frame(width: 195)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                // Procedural Soundscapes + Silent Sit Timer
                HStack {
                    Text("Ambient soundscapes")
                        .font(StrandFont.headline)
                        .foregroundStyle(.white)
                    Spacer()
                    Button {
                        showTimerSheet = true
                    } label: {
                        Label("Silent timer", systemImage: "timer")
                            .font(StrandFont.footnote)
                            .foregroundStyle(MeridianAuraPreset.lime)
                    }
                }

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(MeridianSoundBed.allCases.filter { $0 != .none }) { bed in
                        Button {
                            player.startSound(bed, minutes: nil)
                        } label: {
                            VStack(spacing: 8) {
                                Image(systemName: bed.systemImage)
                                    .font(.system(size: 18))
                                    .foregroundStyle(.white)
                                Text(bed.label)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.9))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }

                Spacer(minLength: 100)
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
        }
        .background(Color.black.ignoresSafeArea())
        .sheet(isPresented: $showTimerSheet) {
            NavigationStack {
                Form {
                    Picker("Duration", selection: $timerMinutes) {
                        ForEach([5, 10, 15, 20, 30, 45], id: \.self) { m in
                            Text("\(m) minutes").tag(m)
                        }
                    }
                    Picker("Background sound", selection: $timerBed) {
                        ForEach(MeridianSoundBed.allCases) { b in
                            Text(b.label).tag(b)
                        }
                    }
                    Button("Start silent sit") {
                        showTimerSheet = false
                        player.startTimer(minutes: timerMinutes, bellEveryMinutes: nil, bed: timerBed)
                    }
                }
                .navigationTitle("Silent Sit Timer")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { showTimerSheet = false }
                    }
                }
            }
            .presentationDetents([.medium])
        }
    }

    private func mindDoor(_ title: String, _ icon: String, _ preset: MeridianAuraPreset) -> some View {
        VStack(spacing: 8) {
            ZStack {
                MeridianAuraSurface(preset: preset, radius: 30)
                    .frame(width: 56, height: 56)
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white)
            }
            Text(title)
                .font(StrandFont.footnote)
                .foregroundStyle(.white.opacity(0.9))
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Mind Course & Session Detail Views

struct MeridianMindCourseView: View {
    let courseId: String
    @ObservedObject private var player = MeridianMindPlayer.shared
    private let library = MeridianMindLibrary.shared

    var body: some View {
        let course = library.courses.first { $0.id == courseId }
        let parts = library.topic(courseId)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let course {
                    Text(course.title)
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(course.about)
                        .font(StrandFont.subhead)
                        .foregroundStyle(StrandPalette.textSecondary)
                }
                ForEach(Array(parts.enumerated()), id: \.element.id) { idx, session in
                    NavigationLink(value: MeridianRoute.mindSession(session.id)) {
                        MeridianAuraCard(preset: player.completed.contains(session.id) ? .sage : .glass, radius: 20, padding: 16) {
                            HStack {
                                Text("\(idx + 1)")
                                    .font(.system(size: 14, weight: .bold, design: .rounded))
                                    .foregroundStyle(MeridianAuraPreset.lime)
                                    .frame(width: 26)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(session.title)
                                        .font(StrandFont.headline)
                                        .foregroundStyle(.white)
                                    Text(session.about)
                                        .font(StrandFont.footnote)
                                        .foregroundStyle(.white.opacity(0.78))
                                }
                                Spacer()
                                if player.completed.contains(session.id) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(MeridianAuraPreset.lime)
                                } else {
                                    Text("\(session.usual)m")
                                        .font(StrandFont.footnote)
                                        .foregroundStyle(.white.opacity(0.75))
                                }
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(18)
        }
        .background(Color.black.ignoresSafeArea())
    }
}

struct MeridianMindSessionDetailView: View {
    let sessionId: String
    @ObservedObject private var player = MeridianMindPlayer.shared
    @State private var chosenMinutes: Int = 5
    @State private var chosenBed: MeridianSoundBed = .none
    @State private var initialized = false

    private var session: MeridianMindSession? { MeridianMindLibrary.shared.session(sessionId) }

    var body: some View {
        ScrollView {
            if let s = session {
                VStack(alignment: .leading, spacing: 18) {
                    MeridianAuraCard(preset: s.topic == "story" ? .rest : .dawn, radius: 28, padding: 22) {
                        HStack {
                            Text(s.technique.displayName.uppercased())
                                .font(.system(size: 11, weight: .semibold))
                                .tracking(1.3)
                                .foregroundStyle(.white.opacity(0.75))
                            Spacer()
                            Button {
                                player.toggleFavourite(s.id)
                            } label: {
                                Image(systemName: player.favourites.contains(s.id) ? "heart.fill" : "heart")
                                    .foregroundStyle(player.favourites.contains(s.id) ? MeridianAuraPreset.lime : .white)
                            }
                        }
                        Text(s.title)
                            .font(.system(size: 30, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                        Text(s.about)
                            .font(StrandFont.body)
                            .foregroundStyle(.white.opacity(0.86))
                        Text("Voice: \(s.topic == "story" ? "Rowan" : player.voiceGuide.rawValue)")
                            .font(StrandFont.footnote)
                            .foregroundStyle(.white.opacity(0.74))
                    }

                    // Length selector
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Length")
                            .font(StrandFont.headline)
                            .foregroundStyle(.white)
                        HStack(spacing: 10) {
                            ForEach(s.lengths, id: \.self) { m in
                                Button {
                                    chosenMinutes = m
                                } label: {
                                    Text("\(m) min")
                                        .font(StrandFont.subhead)
                                        .foregroundStyle(chosenMinutes == m ? .black : .white)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 10)
                                        .background(chosenMinutes == m ? MeridianAuraPreset.lime : Color.white.opacity(0.12), in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // Background sound selector
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Background sound")
                            .font(StrandFont.headline)
                            .foregroundStyle(.white)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(MeridianSoundBed.allCases) { b in
                                    Button {
                                        chosenBed = b
                                    } label: {
                                        Text(b.label)
                                            .font(StrandFont.footnote)
                                            .foregroundStyle(chosenBed == b ? .black : .white)
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 9)
                                            .background(chosenBed == b ? MeridianAuraPreset.lime : Color.white.opacity(0.12), in: Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    Button {
                        player.startGuided(s, minutes: chosenMinutes, bed: chosenBed)
                    } label: {
                        Label("Begin session", systemImage: "play.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(MeridianAuraPreset.lime, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                .padding(18)
                .onAppear {
                    if !initialized {
                        chosenMinutes = s.usual
                        chosenBed = s.sound
                        initialized = true
                    }
                }
            }
        }
        .background(Color.black.ignoresSafeArea())
    }
}

// MARK: - Mind Player Sheet & Mini Bar

struct MeridianMindPlayerSheet: View {
    @ObservedObject private var player = MeridianMindPlayer.shared

    var body: some View {
        ZStack {
            MeridianAuraSurface(preset: .dawn, radius: 0)
                .ignoresSafeArea()

            if let st = player.now {
                VStack(spacing: 22) {
                    HStack {
                        Button {
                            player.presentFullPlayer = false
                        } label: {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 40, height: 40)
                                .background(Color.white.opacity(0.14), in: Circle())
                        }
                        Spacer()
                        Text(st.title)
                            .font(StrandFont.headline)
                            .foregroundStyle(.white)
                        Spacer()
                        Button {
                            player.stop()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 40, height: 40)
                                .background(Color.white.opacity(0.14), in: Circle())
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 16)

                    Spacer()

                    let progress = st.totalMs.map { Double(st.posMs) / Double(max($0, 1)) } ?? 0.5
                    MeridianDotDial(
                        fraction: progress,
                        centerTitle: st.finished ? "Done" : (st.running ? "Playing" : "Paused"),
                        centerValue: formatTime(st.posMs),
                        subtitle: st.totalMs.map { "of \(formatTime($0))" } ?? st.bed.label
                    )

                    if let line = st.currentLine {
                        Text(line)
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(.white.opacity(0.92))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 28)
                            .frame(minHeight: 56)
                    }

                    // Playback controls
                    HStack(spacing: 32) {
                        Button { player.skip(deltaMs: -15_000) } label: {
                            Image(systemName: "gobackward.15")
                                .font(.system(size: 24))
                                .foregroundStyle(.white)
                        }
                        .disabled(st.totalMs == nil)

                        Button { player.togglePlayPause() } label: {
                            Image(systemName: st.running ? "pause.fill" : "play.fill")
                                .font(.system(size: 28))
                                .foregroundStyle(.black)
                                .frame(width: 68, height: 68)
                                .background(MeridianAuraPreset.lime, in: Circle())
                        }

                        Button { player.skip(deltaMs: 15_000) } label: {
                            Image(systemName: "goforward.15")
                                .font(.system(size: 24))
                                .foregroundStyle(.white)
                        }
                        .disabled(st.totalMs == nil)
                    }

                    // Sound bed & mixer
                    VStack(spacing: 12) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(MeridianSoundBed.allCases) { b in
                                    Button {
                                        player.setBed(b)
                                    } label: {
                                        Text(b.label)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(st.bed == b ? .black : .white)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 7)
                                            .background(st.bed == b ? MeridianAuraPreset.lime : Color.white.opacity(0.14), in: Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 20)
                        }

                        VStack(spacing: 6) {
                            HStack {
                                Image(systemName: "waveform.and.mic").foregroundStyle(.white.opacity(0.8))
                                Slider(value: $player.voiceLevel, in: 0...1).tint(MeridianAuraPreset.lime)
                            }
                            HStack {
                                Image(systemName: "cloud.rain").foregroundStyle(.white.opacity(0.8))
                                Slider(value: $player.bedLevel, in: 0...1).tint(.white)
                            }
                        }
                        .padding(.horizontal, 24)
                    }

                    Spacer()
                }
            }
        }
    }

    private func formatTime(_ ms: Int64) -> String {
        let s = max(0, Int(ms / 1000))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

struct MeridianMindMiniPlayerBar: View {
    @ObservedObject private var player = MeridianMindPlayer.shared

    var body: some View {
        if let st = player.now {
            HStack(spacing: 12) {
                Button {
                    player.presentFullPlayer = true
                } label: {
                    HStack(spacing: 10) {
                        Circle()
                            .fill(MeridianAuraPreset.lime)
                            .frame(width: 9, height: 9)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(st.title)
                                .font(StrandFont.subhead)
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text(st.bed == .none ? (st.running ? "Playing" : "Paused") : st.bed.label)
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.7))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)

                Button { player.togglePlayPause() } label: {
                    Image(systemName: st.running ? "pause.fill" : "play.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                }
                Button { player.stop() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.7))
                        .frame(width: 30, height: 30)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(0.14), lineWidth: 1))
        }
    }
}

// MARK: - 5. BODY ROOM

struct MeridianBodyView: View {
    @EnvironmentObject var repo: Repository

    private var latest: DailyMetric? { repo.today ?? repo.days.last }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Body")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)

                HStack(spacing: 12) {
                    NavigationLink(value: MeridianRoute.trends) { bodyDoor("Trends", "chart.bar.fill", .charge) }.buttonStyle(.plain)
                    NavigationLink(value: MeridianRoute.health) { bodyDoor("Health", "heart.fill", .heart) }.buttonStyle(.plain)
                    NavigationLink(value: MeridianRoute.hydration) { bodyDoor("Water", "drop.fill", .ocean) }.buttonStyle(.plain)
                    NavigationLink(value: MeridianRoute.labBook) { bodyDoor("Labs", "books.vertical.fill", .indigo) }.buttonStyle(.plain)
                }

                MeridianMetricBarCard(
                    title: "Blood Oxygen (SpO₂)",
                    valueText: latest?.spo2Pct.map { String(format: "%.1f", $0) } ?? "—",
                    unit: "%",
                    explanation: "Average overnight blood oxygen saturation measured while you sleep.",
                    preset: .spo2,
                    bars: MeridianFmt.last7DayBars(from: repo.days) { $0.spo2Pct }
                )

                MeridianMetricBarCard(
                    title: "Respiratory Rate",
                    valueText: latest?.respRateBpm.map { String(format: "%.1f", $0) } ?? "—",
                    unit: "br/min",
                    explanation: "Breaths per minute during main sleep. Steady numbers suggest stable recovery.",
                    preset: .resp,
                    bars: MeridianFmt.last7DayBars(from: repo.days) { $0.respRateBpm }
                )

                MeridianMetricBarCard(
                    title: "Skin Temperature Deviation",
                    valueText: latest?.skinTempDevC.map { String(format: "%+.2f", $0) } ?? "—",
                    unit: "°C",
                    explanation: "Nightly skin temperature shift relative to your personal 30-day baseline.",
                    preset: .body,
                    bars: MeridianFmt.last7DayBars(from: repo.days) { $0.skinTempDevC.map { $0 + 2.0 } }
                )

                HStack(spacing: 12) {
                    NavigationLink(value: MeridianRoute.explore) {
                        MeridianAuraCard(preset: .glass, radius: 18, padding: 14) {
                            Label("Explore metrics", systemImage: "square.grid.2x2")
                                .font(StrandFont.subhead).foregroundStyle(.white)
                        }
                    }.buttonStyle(.plain)

                    NavigationLink(value: MeridianRoute.compare) {
                        MeridianAuraCard(preset: .glass, radius: 18, padding: 14) {
                            Label("Compare", systemImage: "rectangle.split.2x1")
                                .font(StrandFont.subhead).foregroundStyle(.white)
                        }
                    }.buttonStyle(.plain)
                }
            }
            .padding(18)
        }
        .background(Color.black.ignoresSafeArea())
    }

    private func bodyDoor(_ title: String, _ icon: String, _ preset: MeridianAuraPreset) -> some View {
        VStack(spacing: 8) {
            ZStack {
                MeridianAuraSurface(preset: preset, radius: 30)
                    .frame(width: 56, height: 56)
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white)
            }
            Text(title)
                .font(StrandFont.footnote)
                .foregroundStyle(.white.opacity(0.9))
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - 6. TOUCH ROOM

struct MeridianTouchView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var live: LiveState
    @ObservedObject private var gh = GoogleHealthConnectModel.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Touch")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)

                MeridianAuraCard(preset: .moss, radius: 26, padding: 20) {
                    Text(live.connected ? "Strap connected" : (gh.isConnected ? "Fitbit Air via Google Health" : "No live BLE strap"))
                        .font(StrandFont.headline)
                        .foregroundStyle(.white)
                    Text(live.connected
                         ? "Double-tap your strap for haptic feedback or send a test buzz below."
                         : "Fitbit Air syncs its biometrics through Google Health API v4. Direct BLE haptic triggers apply when a WHOOP strap is paired.")
                        .font(StrandFont.subhead)
                        .foregroundStyle(.white.opacity(0.84))

                    if live.connected {
                        Button {
                            model.buzz(loops: 2)
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        } label: {
                            Label("Test strap buzz", systemImage: "iphone.radiowaves.left.and.right")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 10)
                                .background(MeridianAuraPreset.lime, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }

                VStack(spacing: 12) {
                    NavigationLink(value: MeridianRoute.automations) {
                        touchRow("Automations & Wrist Alerts", "wand.and.stars", .orange)
                    }.buttonStyle(.plain)

                    NavigationLink(value: MeridianRoute.smartAlarm) {
                        touchRow("Smart Alarm & Wind-Down", "alarm.fill", .indigo)
                    }.buttonStyle(.plain)

                    NavigationLink(value: MeridianRoute.googleHealth) {
                        touchRow("Google Health (Fitbit Air)", "waveform.path.ecg", .forest)
                    }.buttonStyle(.plain)

                    NavigationLink(value: MeridianRoute.dataSources) {
                        touchRow("All Data Sources & Imports", "externaldrive.fill", .azure)
                    }.buttonStyle(.plain)

                    NavigationLink(value: MeridianRoute.classicToday) {
                        touchRow("Classic Today Dashboard", "square.grid.2x2", .slate)
                    }.buttonStyle(.plain)
                }
            }
            .padding(18)
        }
        .background(Color.black.ignoresSafeArea())
    }

    private func touchRow(_ title: String, _ icon: String, _ preset: MeridianAuraPreset) -> some View {
        MeridianAuraCard(preset: preset, radius: 20, padding: 16) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                Text(title)
                    .font(StrandFont.headline)
                    .foregroundStyle(.white)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.65))
            }
        }
    }
}
#endif
