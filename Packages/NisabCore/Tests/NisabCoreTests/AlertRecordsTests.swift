import CloudKit
import Foundation
import Testing
@testable import NisabCore

@Test func defaultsMatchSpec() {
    let d = AlertSettings.defaults
    #expect(d.weeklyDeficitEnabled)
    #expect(d.weeklyDeficitPoints == 5)
    #expect(d.runsOutEnabled)
    #expect(d.runsOutLeadHours == 24)
    #expect(d.sessionThresholds == [80, 100])
    #expect(d.sessionResetEnabled)
    #expect(d.disabledProviders.isEmpty)
    #expect(d.lowestSessionThreshold == 80)
    var none = d
    none.sessionThresholds = []
    #expect(none.lowestSessionThreshold == 80)
    var low = d
    low.sessionThresholds = [60, 90]
    #expect(low.lowestSessionThreshold == 60)
    #expect(d.isEnabled(provider: "claude"))
    var off = d
    off.disabledProviders = ["cursor"]
    #expect(!off.isEnabled(provider: "cursor"))
    #expect(off.isEnabled(provider: "claude"))
}

@Test func settingsRoundTrip() {
    let s = AlertSettings(
        weeklyDeficitEnabled: false,
        weeklyDeficitPoints: 9,
        runsOutEnabled: true,
        runsOutLeadHours: 48,
        sessionThresholds: [50, 90],
        sessionResetEnabled: false,
        disabledProviders: ["cursor"],
        updatedAt: Date(timeIntervalSince1970: 5_000)
    )
    let r = CloudRecords.record(s)
    #expect(r.recordType == "AlertSettings")
    #expect(r.recordID.recordName == "alert-settings")
    #expect(r["weeklyDeficitEnabled"] as? Int64 == 0)
    #expect(r["runsOutEnabled"] as? Int64 == 1)
    #expect(r["sessionResetEnabled"] as? Int64 == 0)
    #expect(CloudRecords.alertSettings(from: r) == s)
}

@Test func emptyThresholdsSurviveCloudKitDroppingEmptyLists() {
    var s = AlertSettings.defaults
    s.sessionThresholds = []
    let r = CloudRecords.record(s)
    #expect(CloudRecords.alertSettings(from: r).sessionThresholds == [])
    r["sessionThresholds"] = nil
    #expect(CloudRecords.alertSettings(from: r).sessionThresholds == [])
}

@Test func missingFieldsFallBackToDefaults() {
    let decoded = CloudRecords.alertSettings(from: CKRecord(recordType: "AlertSettings"))
    var expected = AlertSettings.defaults
    expected.sessionThresholds = []
    #expect(decoded == expected)
}

@Test func outOfRangeValuesClamp() {
    func decode(deficit: Int64, lead: Int64, thresholds: [Int64]) -> AlertSettings {
        let r = CloudRecords.record(AlertSettings.defaults)
        r["weeklyDeficitPoints"] = deficit
        r["runsOutLeadHours"] = lead
        r["sessionThresholds"] = thresholds
        return CloudRecords.alertSettings(from: r)
    }
    #expect(decode(deficit: 0, lead: 24, thresholds: [80]).weeklyDeficitPoints == 1)
    #expect(decode(deficit: 80, lead: 24, thresholds: [80]).weeklyDeficitPoints == 50)
    #expect(decode(deficit: 5, lead: 2, thresholds: [80]).runsOutLeadHours == 6)
    #expect(decode(deficit: 5, lead: 500, thresholds: [80]).runsOutLeadHours == 96)
    #expect(decode(deficit: 5, lead: 24, thresholds: [100, 80, 80, 33]).sessionThresholds == [80, 100])
    var raw = AlertSettings.defaults
    raw.weeklyDeficitPoints = 0
    raw.sessionThresholds = [95, 50, 50, 7]
    #expect(raw.clamped().weeklyDeficitPoints == 1)
    #expect(raw.clamped().sessionThresholds == [50, 95])
}

private func sampleEvent() -> AlertEvent {
    AlertEvent(
        key: "claude.weekly.weekly.deficit.2026110310",
        firedAt: Date(timeIntervalSince1970: 7_000),
        provider: "claude",
        kind: .weeklyDeficit,
        threshold: 5,
        title: "Claude weekly",
        body: "13% ahead of pace",
        windowResetsAt: Date(timeIntervalSince1970: 9_000)
    )
}

@Test func alertRoundTrip() throws {
    let e = sampleEvent()
    let r = CloudRecords.record(e)
    #expect(r.recordType == "Alert")
    #expect(r.recordID.recordName == "alert-claude.weekly.weekly.deficit.2026110310")
    #expect(r["kind"] as? String == "weekly.deficit")
    #expect(try CloudRecords.alertEvent(from: r) == e)
    #expect(e.id == e.key)
}

@Test func alertWithoutWindowResetRoundTrips() throws {
    var e = sampleEvent()
    e.windowResetsAt = nil
    #expect(try CloudRecords.alertEvent(from: CloudRecords.record(e)) == e)
}

@Test func stateRecordNamedAfterKey() {
    let d = Date(timeIntervalSince1970: 1_234)
    let r = CloudRecords.stateRecord(key: "k", firedAt: d)
    #expect(r.recordType == "AlertState")
    #expect(r.recordID.recordName == "state-k")
    #expect(r["key"] as? String == "k")
    #expect(r["firedAt"] as? Date == d)
}

@Test func unknownKindThrows() {
    let r = CloudRecords.record(sampleEvent())
    r["kind"] = "weekly.mystery"
    #expect(throws: CloudRecordError.missingField("kind")) { try CloudRecords.alertEvent(from: r) }
}

@Test func missingAlertFieldIsReported() {
    let r = CloudRecords.record(sampleEvent())
    r["title"] = nil
    #expect(throws: CloudRecordError.missingField("title")) { try CloudRecords.alertEvent(from: r) }
}
