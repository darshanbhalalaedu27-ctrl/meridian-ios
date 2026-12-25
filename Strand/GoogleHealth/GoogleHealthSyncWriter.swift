import Foundation
import WhoopStore
import WhoopProtocol

/// Summary returned after a Google Health API v4 sync pass.
struct GoogleHealthSyncSummary: Equatable, Sendable {
    var days: Int = 0
    var sleeps: Int = 0
    var workouts: Int = 0
    var hrSamples: Int = 0
    var metricPoints: Int = 0
    var skippedTypes: [String] = []
    var missingScopes: [GoogleHealthScope] = []
}

/// Persists parsed Google Health (Fitbit Air) data into `WhoopStore` under `deviceId = "google-health-api"`.
enum GoogleHealthSyncWriter {
    static let deviceId = Repository.googleHealthSource

    static func registerDevice(in store: WhoopStore) throws {
        let now = Int(Date().timeIntervalSince1970)
        let device = PairedDevice(
            id: deviceId,
            brand: "Google Health",
            model: "Fitbit Air",
            nickname: nil,
            peripheralId: nil,
            sourceKind: .cloudImport,
            capabilities: [.hr, .hrv, .spo2, .skinTemp, .steps, .sleep],
            status: .paired,
            addedAt: now,
            lastSeenAt: now
        )
        try DeviceRegistryStore(dbQueue: store.registryWriter).add(device)
    }

    static func persist(
        days: [GoogleHealthDayAccumulator],
        sleeps: [CachedSleepSession],
        workouts: [WorkoutRow],
        in store: WhoopStore
    ) async throws -> GoogleHealthSyncSummary {
        var summary = GoogleHealthSyncSummary()
        try registerDevice(in: store)

        let metrics = days.map { d in
            DailyMetric(
                day: d.day,
                totalSleepMin: d.totalSleepMin,
                efficiency: d.efficiency,
                deepMin: d.deepMin,
                remMin: d.remMin,
                lightMin: d.lightMin,
                disturbances: d.disturbances,
                restingHr: d.restingHr,
                avgHrv: d.avgHrv,
                recovery: nil,
                strain: nil,
                exerciseCount: nil,
                spo2Pct: d.spo2Pct,
                skinTempDevC: d.skinTempDevC,
                respRateBpm: d.respRateBpm,
                steps: d.steps,
                activeKcalEst: d.activeKcalEst,
                skinTempC: d.skinTempC
            )
        }
        if !metrics.isEmpty {
            summary.days = try await store.upsertDailyMetrics(metrics, deviceId: deviceId)
        }

        if !sleeps.isEmpty {
            summary.sleeps = try await store.upsertSleepSessions(sleeps, deviceId: deviceId)
        }

        if !workouts.isEmpty {
            summary.workouts = try await store.upsertWorkouts(workouts, deviceId: deviceId)
        }

        var points: [MetricPoint] = []
        func add(_ day: String, _ key: String, _ v: Double?) {
            if let v { points.append(MetricPoint(day: day, key: key, value: v)) }
        }
        for d in days {
            add(d.day, "rhr", d.restingHr.map(Double.init))
            add(d.day, "hrv", d.avgHrv)
            add(d.day, "spo2", d.spo2Pct)
            add(d.day, "resp_rate", d.respRateBpm)
            add(d.day, "skin_temp", d.skinTempDevC ?? d.skinTempC)
            add(d.day, "steps", d.steps.map(Double.init))
            add(d.day, "distance_m", d.distanceM)
            add(d.day, "total_kcal", d.totalCaloriesKcal)
            add(d.day, "active_zone_min", d.activeZoneMin)
            add(d.day, "vo2max", d.vo2Max)
            add(d.day, "sleep_total_min", d.totalSleepMin)
            add(d.day, "sleep_deep_min", d.deepMin)
            add(d.day, "sleep_rem_min", d.remMin)
            add(d.day, "sleep_light_min", d.lightMin)
        }
        if !points.isEmpty {
            summary.metricPoints = try await store.upsertMetricSeries(points, deviceId: deviceId)
        }

        return summary
    }

    static func persistHeartRate(_ samples: [HRSample], in store: WhoopStore) async throws -> Int {
        guard !samples.isEmpty else { return 0 }
        let streams = Streams(hr: samples)
        try await store.insert(streams, deviceId: deviceId)
        return samples.count
    }
}
