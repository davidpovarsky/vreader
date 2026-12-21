import Foundation
import Testing
@testable import vreader

@Suite("Yuedu's statistics page over the app's sessions")
@MainActor
struct ReadingStatsViewTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 1
        return calendar
    }

    private func day(_ year: Int, _ month: Int, _ day: Int, hour: Int = 9) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func session(_ key: String, _ date: Date, minutes: Double) -> ReadingStatsSession {
        ReadingStatsSession(id: UUID(), bookKey: key, bookTitle: "Title", startDate: date, duration: minutes * 60)
    }

    @Test func theChartHasABarForEachHourAndDay() {
        let now = day(2026, 2, 10, hour: 20)
        let sessions = [session("a", day(2026, 2, 10), minutes: 5), session("a", day(2026, 2, 10), minutes: 7)]
        let today = ReadingStatsChart.entries(for: .today, sessions: sessions, now: now, calendar: calendar)
        #expect(today.count == 24)
        #expect(today[9].minutes == 12)
        #expect(today.reduce(0) { $0 + $1.minutes } == 12)
        #expect(ReadingStatsChart.entries(for: .week, sessions: sessions, now: now, calendar: calendar)[2].minutes == 12)
        #expect(ReadingStatsChart.entries(for: .month, sessions: sessions, now: now, calendar: calendar).count == 28)
    }

    /// Upstream sorts months by their text, "01/27" before "12/26".
    @Test func monthsFollowTime() {
        let entries = ReadingStatsChart.entries(for: .all, sessions: [
            session("a", day(2027, 1, 3), minutes: 1), session("a", day(2026, 12, 3), minutes: 2),
        ], calendar: calendar)
        #expect(entries.map(\.minutes) == [2, 1])
    }

    @Test func booksThatShareATitleStayApart() async {
        let date = day(2026, 1, 1)
        let sessions = [session("a", date, minutes: 3), session("b", date, minutes: 9), session("c", date, minutes: 0)]
        let store = ReadingStatsStore { sessions }
        await store.load()
        let books = store.topBooks(limit: 5, sessions: store.sessions)
        #expect(books.map(\.id) == ["b", "a"])
        #expect(store.totalDuration(in: store.sessions) == 720)
    }
}
