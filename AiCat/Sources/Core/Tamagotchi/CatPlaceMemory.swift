import Foundation

enum CatRestPlace: String, CaseIterable { case sofa, pouf, window }

struct CatPlaceMemory {
    private struct Visit: Codable {
        var score: Double
        var strokedAt: Date

        func strength(at date: Date) -> Double {
            score * pow(0.5, max(0, date.timeIntervalSince(strokedAt)) / (7 * 86_400))
        }
    }

    private let defaults: UserDefaults
    private let key = "aicat.restPlaceAffection.v1"

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    private func load() -> [String: Visit] {
        guard let data = defaults.data(forKey: key),
              let visits = try? JSONDecoder().decode([String: Visit].self, from: data) else { return [:] }
        return visits
    }

    func stroke(at place: CatRestPlace, now: Date = Date()) {
        var visits = load()
        let previous = visits[place.rawValue]
        if let previous, (0..<60).contains(now.timeIntervalSince(previous.strokedAt)) { return }
        visits[place.rawValue] = Visit(score: min(7, (previous?.strength(at: now) ?? 0) + 1), strokedAt: now)
        if let data = try? JSONEncoder().encode(visits) { defaults.set(data, forKey: key) }
    }

    func choose(now: Date = Date(), draw: Double = .random(in: 0..<1)) -> CatRestPlace {
        let visits = load()
        let places = CatRestPlace.allCases
        let weights = places.map { 1 + (visits[$0.rawValue]?.strength(at: now) ?? 0) }
        var ticket = draw * weights.reduce(0, +)
        for (place, weight) in zip(places, weights) {
            if ticket < weight { return place }
            ticket -= weight
        }
        return .window
    }
}
