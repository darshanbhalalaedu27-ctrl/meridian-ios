import Foundation
import WhoopStore
import WhoopProtocol

/// Coordinates phased Google Health API v4 synchronization for Fitbit Air & Google wearables.
///
/// Honors Google Health API best practices:
///   - Phased sync: fast 14-day "hot" sync first; optional deeper 90-day backfill.
///   - Partial consent: fetches only data types whose OAuth scopes were granted.
///   - Query range caps: chunks `total-calories` into ≤14-day dailyRollUp windows and `heart-rate`
///     into 7-day reconcile windows, persisting each HR chunk immediately so interruptions keep progress.
///   - `sleep` uses `dataPoints:reconcile` with `pageSize=25` and `sleep.interval.civil_end_time`
///     (without unsupported `dataSourceFamily` filtering on `sleep`).
///
/// Reference: https://developers.google.com/health/data-types
final class GoogleHealthSyncCoordinator {
    private let client: GoogleHealthAPIClient
    private let store: WhoopStore

    init(client: GoogleHealthAPIClient, store: WhoopStore) {
        self.client = client
        self.store = store
    }

    func sync(
        daysBack: Int = 14,
        includeIntradayHR: Bool = true,
        sourceFamily: GoogleHealthSourceFamily = .googleWearables,
        grantedScopes: Set<GoogleHealthScope>,
        onProgress: @escaping @Sendable (String) -> Void = { _ in }
    ) async throws -> GoogleHealthSyncSummary {
        let cal = Calendar(identifier: .gregorian)
        let todayStart = cal.startOfDay(for: Date())
        let tomorrowStart = cal.date(byAdding: .day, value: 1, to: todayStart) ?? todayStart.addingTimeInterval(86_400)
        let startDate = cal.date(byAdding: .day, value: -max(1, daysBack - 1), to: todayStart) ?? todayStart

        let startStr = Self.dayString(startDate)
        let endExclStr = Self.dayString(tomorrowStart)

        var byDay: [String: GoogleHealthDayAccumulator] = [:]
        var sleepSessions: [CachedSleepSession] = []
        var workouts: [WorkoutRow] = []
        var skipped: [String] = []
        let client = self.client
        let store = self.store

        // 1. Health Metrics & Measurements scope (RHR, HRV, SpO2, Respiratory Rate, Skin Temp)
        if grantedScopes.contains(.healthMetricsRead) {
            onProgress("Syncing heart rate & HRV baselines…")
            await safeRun("daily-resting-heart-rate", skipped: &skipped) {
                let pts = try await client.reconcileAll(
                    dataType: "daily-resting-heart-rate",
                    filter: "daily_resting_heart_rate.date >= \"\(startStr)\" AND daily_resting_heart_rate.date < \"\(endExclStr)\"",
                    pageSize: 1000,
                    dataSourceFamily: sourceFamily
                )
                GoogleHealthParser.applyDailyRestingHeartRate(pts, into: &byDay)
            }
            await safeRun("daily-heart-rate-variability", skipped: &skipped) {
                let pts = try await client.reconcileAll(
                    dataType: "daily-heart-rate-variability",
                    filter: "daily_heart_rate_variability.date >= \"\(startStr)\" AND daily_heart_rate_variability.date < \"\(endExclStr)\"",
                    pageSize: 1000,
                    dataSourceFamily: sourceFamily
                )
                GoogleHealthParser.applyDailyHRV(pts, into: &byDay)
            }
            onProgress("Syncing SpO2, breathing & skin temp…")
            await safeRun("daily-oxygen-saturation", skipped: &skipped) {
                let pts = try await client.reconcileAll(
                    dataType: "daily-oxygen-saturation",
                    filter: "daily_oxygen_saturation.date >= \"\(startStr)\" AND daily_oxygen_saturation.date < \"\(endExclStr)\"",
                    pageSize: 1000,
                    dataSourceFamily: sourceFamily
                )
                GoogleHealthParser.applyDailySpO2(pts, into: &byDay)
            }
            await safeRun("daily-respiratory-rate", skipped: &skipped) {
                let pts = try await client.reconcileAll(
                    dataType: "daily-respiratory-rate",
                    filter: "daily_respiratory_rate.date >= \"\(startStr)\" AND daily_respiratory_rate.date < \"\(endExclStr)\"",
                    pageSize: 1000,
                    dataSourceFamily: sourceFamily
                )
                GoogleHealthParser.applyDailyRespiratoryRate(pts, into: &byDay)
            }
            await safeRun("daily-sleep-temperature-derivations", skipped: &skipped) {
                let pts = try await client.reconcileAll(
                    dataType: "daily-sleep-temperature-derivations",
                    filter: "daily_sleep_temperature_derivations.date >= \"\(startStr)\" AND daily_sleep_temperature_derivations.date < \"\(endExclStr)\"",
                    pageSize: 1000,
                    dataSourceFamily: sourceFamily
                )
                GoogleHealthParser.applyDailySkinTemp(pts, into: &byDay)
            }
        }

        // 2. Sleep scope (sessions + stages; pageSize capped at 25 by API)
        if grantedScopes.contains(.sleepRead) {
            onProgress("Syncing sleep sessions & stages…")
            await safeRun("sleep", skipped: &skipped) {
                let pts = try await client.reconcileAll(
                    dataType: "sleep",
                    filter: "sleep.interval.civil_end_time >= \"\(startStr)\" AND sleep.interval.civil_end_time < \"\(endExclStr)\"",
                    pageSize: 25,
                    dataSourceFamily: nil
                )
                sleepSessions = GoogleHealthParser.parseSleep(pts, into: &byDay)
            }
        }

        // 3. Activity & Fitness scope (steps, distance, total-calories, active-zone-minutes, vo2-max, exercise)
        if grantedScopes.contains(.activityAndFitnessRead) {
            onProgress("Syncing steps, calories & workouts…")
            await safeRun("steps", skipped: &skipped) {
                for (wStart, wEnd) in Self.dayWindows(from: startDate, toExclusive: tomorrowStart, maxDays: 90, cal: cal) {
                    let pts = try await client.dailyRollUpAll(
                        dataType: "steps",
                        startDay: Self.ymd(wStart, cal: cal),
                        endDayExclusive: Self.ymd(wEnd, cal: cal),
                        pageSize: 90,
                        dataSourceFamily: sourceFamily
                    )
                    GoogleHealthParser.applyStepsRollUp(pts, into: &byDay)
                }
            }
            await safeRun("distance", skipped: &skipped) {
                for (wStart, wEnd) in Self.dayWindows(from: startDate, toExclusive: tomorrowStart, maxDays: 90, cal: cal) {
                    let pts = try await client.dailyRollUpAll(
                        dataType: "distance",
                        startDay: Self.ymd(wStart, cal: cal),
                        endDayExclusive: Self.ymd(wEnd, cal: cal),
                        pageSize: 90,
                        dataSourceFamily: sourceFamily
                    )
                    GoogleHealthParser.applyDistanceRollUp(pts, into: &byDay)
                }
            }
            await safeRun("total-calories", skipped: &skipped) {
                // Google Health API enforces a 14-day max range for total-calories rollups.
                for (wStart, wEnd) in Self.dayWindows(from: startDate, toExclusive: tomorrowStart, maxDays: 14, cal: cal) {
                    let pts = try await client.dailyRollUpAll(
                        dataType: "total-calories",
                        startDay: Self.ymd(wStart, cal: cal),
                        endDayExclusive: Self.ymd(wEnd, cal: cal),
                        pageSize: 14,
                        dataSourceFamily: sourceFamily
                    )
                    GoogleHealthParser.applyTotalCaloriesRollUp(pts, into: &byDay)
                }
            }
            await safeRun("active-zone-minutes", skipped: &skipped) {
                for (wStart, wEnd) in Self.dayWindows(from: startDate, toExclusive: tomorrowStart, maxDays: 90, cal: cal) {
                    let pts = try await client.dailyRollUpAll(
                        dataType: "active-zone-minutes",
                        startDay: Self.ymd(wStart, cal: cal),
                        endDayExclusive: Self.ymd(wEnd, cal: cal),
                        pageSize: 90,
                        dataSourceFamily: sourceFamily
                    )
                    GoogleHealthParser.applyActiveZoneMinutesRollUp(pts, into: &byDay)
                }
            }
            await safeRun("daily-vo2-max", skipped: &skipped) {
                let pts = try await client.reconcileAll(
                    dataType: "daily-vo2-max",
                    filter: "daily_vo2_max.date >= \"\(startStr)\" AND daily_vo2_max.date < \"\(endExclStr)\"",
                    pageSize: 1000,
                    dataSourceFamily: sourceFamily
                )
                GoogleHealthParser.applyDailyVO2Max(pts, into: &byDay)
            }
            await safeRun("exercise", skipped: &skipped) {
                let pts = try await client.reconcileAll(
                    dataType: "exercise",
                    filter: "exercise.interval.civil_start_time >= \"\(startStr)\" AND exercise.interval.civil_start_time < \"\(endExclStr)\"",
                    pageSize: 25,
                    dataSourceFamily: sourceFamily
                )
                workouts = GoogleHealthParser.parseExercises(pts)
            }
        }

        // Persist daily summaries, sleep sessions, and workouts BEFORE the larger intraday HR pull.
        onProgress("Saving Fitbit Air history locally…")
        var summary = try await GoogleHealthSyncWriter.persist(
            days: Array(byDay.values).sorted { $0.day < $1.day },
            sleeps: sleepSessions,
            workouts: workouts,
            in: store
        )

        // 4. Intraday Heart Rate samples (chunked in 7-day windows, persisted per chunk)
        if includeIntradayHR && grantedScopes.contains(.healthMetricsRead) {
            let hrDays = min(daysBack, 30)
            let hrStart = cal.date(byAdding: .day, value: -max(1, hrDays - 1), to: todayStart) ?? startDate
            let windows = Self.dayWindows(from: hrStart, toExclusive: tomorrowStart, maxDays: 7, cal: cal)
            await safeRun("heart-rate", skipped: &skipped) {
                for (idx, window) in windows.enumerated() {
                    onProgress("Syncing intraday heart rate (\(idx + 1)/\(windows.count))…")
                    let lo = Self.rfc3339UTC(window.0)
                    let hi = Self.rfc3339UTC(window.1)
                    let pts = try await client.reconcileAll(
                        dataType: "heart-rate",
                        filter: "heart_rate.sample_time.physical_time >= \"\(lo)\" AND heart_rate.sample_time.physical_time < \"\(hi)\"",
                        pageSize: 10_000,
                        dataSourceFamily: sourceFamily
                    )
                    let samples = GoogleHealthParser.parseHeartRate(pts)
                    summary.hrSamples += try await GoogleHealthSyncWriter.persistHeartRate(samples, in: store)
                }
            }
        }

        summary.skippedTypes = skipped
        summary.missingScopes = GoogleHealthScope.allCases.filter { !grantedScopes.contains($0) }
        return summary
    }

    private func safeRun(_ name: String, skipped: inout [String], _ work: () async throws -> Void) async {
        do {
            try await work()
        } catch {
            skipped.append(name)
        }
    }

    private static func dayWindows(from start: Date, toExclusive end: Date, maxDays: Int, cal: Calendar) -> [(Date, Date)] {
        var out: [(Date, Date)] = []
        var cursor = start
        while cursor < end {
            let next = min(cal.date(byAdding: .day, value: maxDays, to: cursor) ?? end, end)
            out.append((cursor, next))
            cursor = next
        }
        return out
    }

    private static func ymd(_ date: Date, cal: Calendar) -> (Int, Int, Int) {
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return (c.year ?? 2026, c.month ?? 1, c.day ?? 1)
    }

    private static let dayFmt: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let utcFmt: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.timeZone = TimeZone(identifier: "UTC")
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private static func dayString(_ date: Date) -> String { dayFmt.string(from: date) }
    private static func rfc3339UTC(_ date: Date) -> String { utcFmt.string(from: date) }
}
