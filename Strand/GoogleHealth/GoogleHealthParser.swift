import Foundation
import WhoopStore
import WhoopProtocol

/// Mutable per-day accumulator built from Google Health API v4 responses before persisting
/// into `WhoopStore`'s `DailyMetric` and `MetricPoint` tables.
struct GoogleHealthDayAccumulator {
    let day: String
    var totalSleepMin: Double?
    var efficiency: Double?
    var deepMin: Double?
    var remMin: Double?
    var lightMin: Double?
    var disturbances: Int?
    var restingHr: Int?
    var avgHrv: Double?
    var spo2Pct: Double?
    var skinTempC: Double?
    var skinTempDevC: Double?
    var respRateBpm: Double?
    var steps: Int?
    var activeKcalEst: Double?
    var totalCaloriesKcal: Double?
    var distanceM: Double?
    var activeZoneMin: Double?
    var vo2Max: Double?
}

/// Pure JSON parsers mapping Google Health API v4 `ReconciledDataPoint` and `DailyRollupDataPoint`
/// payloads into Strand / Meridian `WhoopStore` models.
/// Reference: https://developers.google.com/health/reference/rest/v4/users.dataTypes.dataPoints
enum GoogleHealthParser {

    // MARK: - Date & Timestamp helpers

    static func parseGoogleDate(_ obj: Any?) -> String? {
        guard let d = obj as? [String: Any],
              let y = intVal(d["year"]),
              let m = intVal(d["month"]),
              let day = intVal(d["day"]),
              y > 1900, (1...12).contains(m), (1...31).contains(day) else {
            return nil
        }
        return String(format: "%04d-%02d-%02d", y, m, day)
    }

    static func parseCivilDay(_ obj: Any?) -> String? {
        guard let civil = obj as? [String: Any] else { return nil }
        return parseGoogleDate(civil["date"])
    }

    static func parseRFC3339(_ raw: Any?) -> Date? {
        guard let s = raw as? String, !s.isEmpty else { return nil }
        if let d = isoFractional.date(from: s) { return d }
        return isoPlain.date(from: s)
    }

    static func intVal(_ raw: Any?) -> Int? {
        if let n = raw as? Int { return n }
        if let d = raw as? Double { return Int(d.rounded()) }
        if let s = raw as? String { return Int(s) ?? Double(s).map { Int($0.rounded()) } }
        return nil
    }

    static func doubleVal(_ raw: Any?) -> Double? {
        if let d = raw as? Double { return d }
        if let n = raw as? Int { return Double(n) }
        if let s = raw as? String { return Double(s) }
        return nil
    }

    /// Parses protobuf Duration string like `"3600s"` or `"1845.5s"` into seconds.
    static func parseProtoDurationSeconds(_ raw: Any?) -> Double? {
        guard let s = raw as? String, s.hasSuffix("s") else { return nil }
        return Double(s.dropLast())
    }

    // MARK: - Daily Vitals

    static func applyDailyRestingHeartRate(_ points: [[String: Any]], into byDay: inout [String: GoogleHealthDayAccumulator]) {
        for pt in points {
            guard let body = pt["dailyRestingHeartRate"] as? [String: Any],
                  let day = parseGoogleDate(body["date"]),
                  let bpm = intVal(body["beatsPerMinute"]), bpm > 20, bpm < 220 else { continue }
            var acc = byDay[day] ?? GoogleHealthDayAccumulator(day: day)
            acc.restingHr = bpm
            byDay[day] = acc
        }
    }

    static func applyDailyHRV(_ points: [[String: Any]], into byDay: inout [String: GoogleHealthDayAccumulator]) {
        for pt in points {
            guard let body = pt["dailyHeartRateVariability"] as? [String: Any],
                  let day = parseGoogleDate(body["date"]) else { continue }
            let rmssd = doubleVal(body["averageHeartRateVariabilityMilliseconds"])
                ?? doubleVal(body["deepSleepRootMeanSquareOfSuccessiveDifferencesMilliseconds"])
            guard let rmssd, rmssd > 0 else { continue }
            var acc = byDay[day] ?? GoogleHealthDayAccumulator(day: day)
            acc.avgHrv = rmssd
            byDay[day] = acc
        }
    }

    static func applyDailySpO2(_ points: [[String: Any]], into byDay: inout [String: GoogleHealthDayAccumulator]) {
        for pt in points {
            guard let body = pt["dailyOxygenSaturation"] as? [String: Any],
                  let day = parseGoogleDate(body["date"]),
                  let pct = doubleVal(body["averagePercentage"]), pct > 50, pct <= 100 else { continue }
            var acc = byDay[day] ?? GoogleHealthDayAccumulator(day: day)
            acc.spo2Pct = pct
            byDay[day] = acc
        }
    }

    static func applyDailyRespiratoryRate(_ points: [[String: Any]], into byDay: inout [String: GoogleHealthDayAccumulator]) {
        for pt in points {
            guard let body = pt["dailyRespiratoryRate"] as? [String: Any],
                  let day = parseGoogleDate(body["date"]),
                  let bpm = doubleVal(body["breathsPerMinute"]), bpm > 4, bpm < 60 else { continue }
            var acc = byDay[day] ?? GoogleHealthDayAccumulator(day: day)
            acc.respRateBpm = bpm
            byDay[day] = acc
        }
    }

    static func applyDailySkinTemp(_ points: [[String: Any]], into byDay: inout [String: GoogleHealthDayAccumulator]) {
        for pt in points {
            guard let body = pt["dailySleepTemperatureDerivations"] as? [String: Any],
                  let day = parseGoogleDate(body["date"]),
                  let nightly = doubleVal(body["nightlyTemperatureCelsius"]) else { continue }
            var acc = byDay[day] ?? GoogleHealthDayAccumulator(day: day)
            acc.skinTempC = nightly
            if let baseline = doubleVal(body["baselineTemperatureCelsius"]) {
                acc.skinTempDevC = nightly - baseline
            }
            byDay[day] = acc
        }
    }

    static func applyDailyVO2Max(_ points: [[String: Any]], into byDay: inout [String: GoogleHealthDayAccumulator]) {
        for pt in points {
            guard let body = pt["dailyVo2Max"] as? [String: Any],
                  let day = parseGoogleDate(body["date"]),
                  let v = doubleVal(body["vo2Max"]), v > 5, v < 100 else { continue }
            var acc = byDay[day] ?? GoogleHealthDayAccumulator(day: day)
            acc.vo2Max = v
            byDay[day] = acc
        }
    }

    // MARK: - Daily Rollups (steps, distance, total-calories, active-zone-minutes)

    static func applyStepsRollUp(_ points: [[String: Any]], into byDay: inout [String: GoogleHealthDayAccumulator]) {
        for pt in points {
            guard let day = parseCivilDay(pt["civilStartTime"]),
                  let body = pt["steps"] as? [String: Any],
                  let count = intVal(body["countSum"]), count >= 0 else { continue }
            var acc = byDay[day] ?? GoogleHealthDayAccumulator(day: day)
            acc.steps = count
            byDay[day] = acc
        }
    }

    static func applyDistanceRollUp(_ points: [[String: Any]], into byDay: inout [String: GoogleHealthDayAccumulator]) {
        for pt in points {
            guard let day = parseCivilDay(pt["civilStartTime"]),
                  let body = pt["distance"] as? [String: Any],
                  let mm = doubleVal(body["millimetersSum"]), mm >= 0 else { continue }
            var acc = byDay[day] ?? GoogleHealthDayAccumulator(day: day)
            acc.distanceM = mm / 1000.0
            byDay[day] = acc
        }
    }

    static func applyTotalCaloriesRollUp(_ points: [[String: Any]], into byDay: inout [String: GoogleHealthDayAccumulator]) {
        for pt in points {
            guard let day = parseCivilDay(pt["civilStartTime"]),
                  let body = pt["totalCalories"] as? [String: Any],
                  let kcal = doubleVal(body["kcalSum"]), kcal > 0 else { continue }
            var acc = byDay[day] ?? GoogleHealthDayAccumulator(day: day)
            acc.totalCaloriesKcal = kcal
            if acc.activeKcalEst == nil {
                acc.activeKcalEst = kcal
            }
            byDay[day] = acc
        }
    }

    static func applyActiveZoneMinutesRollUp(_ points: [[String: Any]], into byDay: inout [String: GoogleHealthDayAccumulator]) {
        for pt in points {
            guard let day = parseCivilDay(pt["civilStartTime"]),
                  let body = pt["activeZoneMinutes"] as? [String: Any] else { continue }
            let fat = doubleVal(body["sumInFatBurnHeartZone"]) ?? 0
            let cardio = doubleVal(body["sumInCardioHeartZone"]) ?? 0
            let peak = doubleVal(body["sumInPeakHeartZone"]) ?? 0
            let total = fat + cardio + peak
            guard total >= 0 else { continue }
            var acc = byDay[day] ?? GoogleHealthDayAccumulator(day: day)
            acc.activeZoneMin = total
            byDay[day] = acc
        }
    }

    // MARK: - Sleep sessions & stages

    static func parseSleep(
        _ points: [[String: Any]],
        into byDay: inout [String: GoogleHealthDayAccumulator]
    ) -> [CachedSleepSession] {
        var sessions: [CachedSleepSession] = []

        for pt in points {
            guard let sleep = pt["sleep"] as? [String: Any],
                  let interval = sleep["interval"] as? [String: Any],
                  let start = parseRFC3339(interval["startTime"]),
                  let end = parseRFC3339(interval["endTime"]),
                  end > start else { continue }

            let startTs = Int(start.timeIntervalSince1970)
            let endTs = Int(end.timeIntervalSince1970)
            let wakeDay = parseCivilDay(interval["civilEndTime"]) ?? localDayKey(end)

            // Decode stage segments for hypnogram
            var stageSegs: [[String: Any]] = []
            var deepSec = 0.0, remSec = 0.0, lightSec = 0.0, awakeSec = 0.0
            var awakeCount = 0

            if let stages = sleep["stages"] as? [[String: Any]] {
                for seg in stages {
                    guard let s = parseRFC3339(seg["startTime"]),
                          let e = parseRFC3339(seg["endTime"]),
                          e > s,
                          let rawType = seg["type"] as? String else { continue }
                    let mapped = mapSleepStage(rawType)
                    let dur = e.timeIntervalSince(s)
                    stageSegs.append([
                        "start": Int(s.timeIntervalSince1970),
                        "end": Int(e.timeIntervalSince1970),
                        "stage": mapped,
                    ])
                    switch mapped {
                    case "deep": deepSec += dur
                    case "rem": remSec += dur
                    case "light": lightSec += dur
                    case "awake":
                        awakeSec += dur
                        awakeCount += 1
                    default: break
                    }
                }
            }

            // Prefer official SleepSummary values when present; fall back to stage sums
            let summary = sleep["summary"] as? [String: Any]
            var summaryDeep: Double? = nil
            var summaryRem: Double? = nil
            var summaryLight: Double? = nil
            var summaryAwakeCount: Int? = nil
            if let stageSummaries = summary?["stagesSummary"] as? [[String: Any]] {
                for item in stageSummaries {
                    guard let t = item["type"] as? String, let mins = doubleVal(item["minutes"]) else { continue }
                    switch t {
                    case "DEEP": summaryDeep = mins
                    case "REM": summaryRem = mins
                    case "LIGHT", "ASLEEP": summaryLight = (summaryLight ?? 0) + mins
                    case "AWAKE", "RESTLESS":
                        if let c = intVal(item["count"]) { summaryAwakeCount = (summaryAwakeCount ?? 0) + c }
                    default: break
                    }
                }
            }

            let minutesAsleep = doubleVal(summary?["minutesAsleep"])
                ?? ((deepSec + remSec + lightSec) > 0 ? (deepSec + remSec + lightSec) / 60.0 : nil)
                ?? (end.timeIntervalSince(start) / 60.0)
            let minutesInPeriod = doubleVal(summary?["minutesInSleepPeriod"])
                ?? (end.timeIntervalSince(start) / 60.0)
            let efficiency: Double? = minutesInPeriod > 0
                ? min(100.0, max(0.0, (minutesAsleep / minutesInPeriod) * 100.0))
                : nil

            let stagesJSON: String? = stageSegs.isEmpty
                ? nil
                : (try? JSONSerialization.data(withJSONObject: stageSegs)).flatMap { String(data: $0, encoding: .utf8) }

            let meta = sleep["metadata"] as? [String: Any]
            let isMainSleep = (meta?["mainSleep"] as? Bool) ?? !((meta?["nap"] as? Bool) ?? false)

            sessions.append(CachedSleepSession(
                startTs: startTs,
                endTs: endTs,
                efficiency: efficiency,
                restingHr: byDay[wakeDay]?.restingHr,
                avgHrv: byDay[wakeDay]?.avgHrv,
                stagesJSON: stagesJSON
            ))

            // Populate daily sleep totals from main sleep (or fill if no main sleep recorded yet)
            var acc = byDay[wakeDay] ?? GoogleHealthDayAccumulator(day: wakeDay)
            if isMainSleep || acc.totalSleepMin == nil {
                acc.totalSleepMin = minutesAsleep
                acc.efficiency = efficiency
                acc.deepMin = summaryDeep ?? (deepSec > 0 ? deepSec / 60.0 : nil)
                acc.remMin = summaryRem ?? (remSec > 0 ? remSec / 60.0 : nil)
                acc.lightMin = summaryLight ?? (lightSec > 0 ? lightSec / 60.0 : nil)
                let shortAwakenings = (sleep["shortAwakenings"] as? [[String: Any]])?.count ?? 0
                let totalDisturbances = (summaryAwakeCount ?? awakeCount) + shortAwakenings
                if totalDisturbances > 0 { acc.disturbances = totalDisturbances }
                byDay[wakeDay] = acc
            }
        }

        return sessions
    }

    private static func mapSleepStage(_ googleType: String) -> String {
        switch googleType.uppercased() {
        case "DEEP": return "deep"
        case "REM": return "rem"
        case "LIGHT", "ASLEEP": return "light"
        case "AWAKE", "RESTLESS": return "awake"
        default: return "light"
        }
    }

    // MARK: - Exercises (Workouts)

    static func parseExercises(_ points: [[String: Any]]) -> [WorkoutRow] {
        var rows: [WorkoutRow] = []
        for pt in points {
            guard let ex = pt["exercise"] as? [String: Any],
                  let interval = ex["interval"] as? [String: Any],
                  let start = parseRFC3339(interval["startTime"]),
                  let end = parseRFC3339(interval["endTime"]),
                  end > start else { continue }

            let rawType = (ex["exerciseType"] as? String) ?? "WORKOUT"
            let display = (ex["displayName"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let sport = (display?.isEmpty == false) ? display! : humanizeExerciseType(rawType)
            let metrics = ex["metricsSummary"] as? [String: Any]
            let durationS = parseProtoDurationSeconds(ex["activeDuration"]) ?? end.timeIntervalSince(start)
            let kcal = doubleVal(metrics?["caloriesKcal"])
            let distM = doubleVal(metrics?["distanceMillimeters"]).map { $0 / 1000.0 }
            let avgHr = intVal(metrics?["averageHeartRateBeatsPerMinute"])
            let steps = intVal(metrics?["steps"])
            let notes = (ex["notes"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)

            rows.append(WorkoutRow(
                startTs: Int(start.timeIntervalSince1970),
                endTs: Int(end.timeIntervalSince1970),
                sport: sport,
                source: "google-health",
                durationS: durationS,
                energyKcal: kcal,
                avgHr: avgHr,
                maxHr: nil,
                strain: nil,
                distanceM: distM,
                zonesJSON: nil,
                notes: (notes?.isEmpty == false) ? notes : nil,
                steps: steps
            ))
        }
        return rows
    }

    private static func humanizeExerciseType(_ raw: String) -> String {
        let cleaned = raw
            .replacingOccurrences(of: "EXERCISE_TYPE_", with: "")
            .lowercased()
            .split(separator: "_")
            .map { $0.capitalized }
            .joined(separator: " ")
        return cleaned.isEmpty ? "Workout" : cleaned
    }

    // MARK: - Intraday Heart Rate

    static func parseHeartRate(_ points: [[String: Any]]) -> [HRSample] {
        var out: [HRSample] = []
        out.reserveCapacity(points.count)
        for pt in points {
            guard let hr = pt["heartRate"] as? [String: Any],
                  let sampleTime = hr["sampleTime"] as? [String: Any],
                  let tsDate = parseRFC3339(sampleTime["physicalTime"]),
                  let bpm = intVal(hr["beatsPerMinute"]),
                  (25...250).contains(bpm) else { continue }
            out.append(HRSample(ts: Int(tsDate.timeIntervalSince1970), bpm: bpm))
        }
        return out
    }

    // MARK: - Formatters

    private static let isoFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoPlain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private static let localDayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static func localDayKey(_ date: Date) -> String {
        localDayFormatter.string(from: date)
    }
}
