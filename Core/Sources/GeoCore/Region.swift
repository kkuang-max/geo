import Foundation

/// An area rounds are drawn from. Each round lands somewhere random within `radius` km of the centre.
struct Region: Equatable, Identifiable {
    var id: Int
    var name: String
    var country: String
    var center: Coordinate
    var radius: Double

    /// Areas where Apple Look Around has street-level imagery. A region's id is its line number and travels in
    /// messages, so only ever add to the end.
    static let all: [Region] = table.split(separator: "\n").enumerated().compactMap { i, line in
        let f = line.split(separator: "|").map(String.init)
        guard f.count == 5, let lat = Double(f[2]), let lng = Double(f[3]), let r = Double(f[4]) else { return nil }
        return Region(id: i, name: f[0], country: f[1], center: Coordinate(lat: lat, lng: lng), radius: r)
    }

    static func find(_ id: Int) -> Region? { all.indices.contains(id) ? all[id] : nil }

    /// A random point in the region, evenly spread over its area.
    func randomPoint() -> Coordinate {
        let r = radius * Double.random(in: 0...1).squareRoot(), a = Double.random(in: 0..<(2 * .pi))
        let lat = center.lat + r * cos(a) / 111.2
        let lng = center.lng + r * sin(a) / (111.2 * cos(center.lat * .pi / 180))
        return GameCodec.roundedSpot(Coordinate(lat: lat, lng: lng))
    }

    /// Regions in the order to try them: not played recently first, and no country twice until all have had a turn.
    static func order(avoiding recent: [Int], from regions: [Region] = all) -> [Region] {
        var first: [Region] = [], repeats: [Region] = [], seen = Set<String>()
        let shuffled = regions.shuffled()
        for r in shuffled.filter({ !recent.contains($0.id) }) {
            if seen.insert(r.country).inserted { first.append(r) } else { repeats.append(r) }
        }
        return first + repeats + shuffled.filter { recent.contains($0.id) }
    }

    private static let table = """
    San Francisco|United States|37.77|-122.43|8
    Los Angeles|United States|34.05|-118.30|18
    San Diego|United States|32.76|-117.13|12
    Las Vegas|United States|36.15|-115.18|12
    Phoenix|United States|33.48|-112.05|18
    Santa Fe|United States|35.67|-105.95|6
    Denver|United States|39.74|-104.97|12
    Salt Lake City|United States|40.75|-111.88|9
    Boise|United States|43.61|-116.22|8
    Seattle|United States|47.62|-122.33|9
    Portland, Oregon|United States|45.52|-122.64|10
    Honolulu|United States|21.30|-157.84|5
    Anchorage|United States|61.19|-149.87|7
    Minneapolis|United States|44.96|-93.27|10
    Chicago|United States|41.88|-87.70|14
    Kansas City|United States|39.07|-94.57|10
    Austin|United States|30.28|-97.74|10
    Houston|United States|29.75|-95.40|16
    New Orleans|United States|29.96|-90.08|7
    Nashville|United States|36.15|-86.78|10
    Atlanta|United States|33.76|-84.39|12
    Miami|United States|25.79|-80.22|8
    Savannah|United States|32.05|-81.10|6
    Washington, D.C.|United States|38.91|-77.03|9
    New York|United States|40.73|-73.95|12
    Boston|United States|42.35|-71.08|8
    Burlington, Vermont|United States|44.47|-73.20|4
    Detroit|United States|42.37|-83.08|11
    Albuquerque|United States|35.10|-106.62|10
    Billings|United States|45.78|-108.53|6
    Vancouver|Canada|49.25|-123.10|8
    Calgary|Canada|51.04|-114.07|10
    Toronto|Canada|43.70|-79.40|12
    Ottawa|Canada|45.41|-75.70|8
    Montréal|Canada|45.52|-73.60|9
    Québec City|Canada|46.81|-71.24|6
    Halifax|Canada|44.65|-63.60|5
    Winnipeg|Canada|49.89|-97.14|9
    London|United Kingdom|51.51|-0.12|14
    Brighton|United Kingdom|50.83|-0.14|4
    Bristol|United Kingdom|51.46|-2.60|6
    Manchester|United Kingdom|53.48|-2.24|9
    Newcastle|United Kingdom|54.98|-1.61|6
    Edinburgh|United Kingdom|55.94|-3.20|6
    Glasgow|United Kingdom|55.86|-4.26|7
    Cardiff|United Kingdom|51.49|-3.18|5
    Belfast|United Kingdom|54.59|-5.93|5
    Dublin|Ireland|53.34|-6.27|8
    Cork|Ireland|51.89|-8.48|4
    Galway|Ireland|53.28|-9.05|3
    Paris|France|48.86|2.34|9
    Lyon|France|45.76|4.85|6
    Marseille|France|43.30|5.40|6
    Bordeaux|France|44.84|-0.58|6
    Lille|France|50.63|3.06|5
    Strasbourg|France|48.58|7.75|5
    Nice|France|43.71|7.25|4
    Madrid|Spain|40.42|-3.70|9
    Barcelona|Spain|41.39|2.16|6
    Seville|Spain|37.39|-5.98|5
    Valencia|Spain|39.47|-0.38|5
    Bilbao|Spain|43.26|-2.93|4
    Palma|Spain|39.58|2.66|4
    Lisbon|Portugal|38.73|-9.15|6
    Porto|Portugal|41.16|-8.62|5
    Faro|Portugal|37.02|-7.93|3
    Rome|Italy|41.89|12.50|8
    Milan|Italy|45.47|9.19|7
    Naples|Italy|40.85|14.25|5
    Florence|Italy|43.78|11.25|4
    Palermo|Italy|38.12|13.35|5
    Turin|Italy|45.07|7.67|6
    Bari|Italy|41.11|16.87|4
    Berlin|Germany|52.52|13.40|12
    Hamburg|Germany|53.56|10.00|10
    Munich|Germany|48.14|11.57|8
    Cologne|Germany|50.94|6.95|7
    Leipzig|Germany|51.34|12.37|6
    Freiburg|Germany|47.99|7.85|4
    Vienna|Austria|48.21|16.36|8
    Graz|Austria|47.07|15.44|4
    Innsbruck|Austria|47.27|11.39|3
    Zürich|Switzerland|47.38|8.53|5
    Geneva|Switzerland|46.20|6.14|4
    Bern|Switzerland|46.95|7.44|4
    Amsterdam|Netherlands|52.36|4.88|7
    Rotterdam|Netherlands|51.92|4.48|6
    Groningen|Netherlands|53.22|6.57|3
    Brussels|Belgium|50.84|4.36|6
    Ghent|Belgium|51.05|3.73|4
    Luxembourg City|Luxembourg|49.61|6.13|3
    Copenhagen|Denmark|55.69|12.55|6
    Aarhus|Denmark|56.16|10.19|4
    Oslo|Norway|59.92|10.76|6
    Bergen|Norway|60.38|5.33|3
    Tromsø|Norway|69.65|18.95|3
    Stockholm|Sweden|59.33|18.05|7
    Gothenburg|Sweden|57.70|11.97|6
    Malmö|Sweden|55.60|13.00|5
    Helsinki|Finland|60.19|24.94|6
    Tampere|Finland|61.50|23.77|4
    Prague|Czechia|50.08|14.43|7
    Brno|Czechia|49.20|16.61|4
    Warsaw|Poland|52.23|21.01|9
    Kraków|Poland|50.06|19.94|6
    Gdańsk|Poland|54.36|18.62|5
    Budapest|Hungary|47.50|19.06|8
    Bratislava|Slovakia|48.15|17.11|4
    Ljubljana|Slovenia|46.05|14.51|4
    Zagreb|Croatia|45.81|15.97|6
    Split|Croatia|43.51|16.45|3
    Athens|Greece|37.98|23.73|7
    Thessaloniki|Greece|40.63|22.95|4
    Tallinn|Estonia|59.43|24.74|5
    Riga|Latvia|56.95|24.12|6
    Vilnius|Lithuania|54.69|25.27|6
    Tel Aviv|Israel|32.08|34.79|5
    Jerusalem|Israel|31.78|35.21|4
    Tokyo|Japan|35.69|139.72|13
    Yokohama|Japan|35.45|139.62|7
    Osaka|Japan|34.68|135.51|8
    Kyoto|Japan|35.01|135.76|5
    Nagoya|Japan|35.17|136.91|8
    Hiroshima|Japan|34.40|132.46|5
    Fukuoka|Japan|33.58|130.40|6
    Sapporo|Japan|43.06|141.35|7
    Sendai|Japan|38.26|140.88|6
    Naha|Japan|26.21|127.69|4
    Taipei|Taiwan|25.05|121.54|6
    Kaohsiung|Taiwan|22.64|120.31|5
    Hong Kong|Hong Kong|22.32|114.17|5
    Singapore|Singapore|1.33|103.84|10
    Sydney|Australia|-33.88|151.18|12
    Melbourne|Australia|-37.82|144.97|13
    Brisbane|Australia|-27.47|153.02|10
    Perth|Australia|-31.95|115.86|11
    Adelaide|Australia|-34.93|138.60|9
    Hobart|Australia|-42.88|147.32|4
    Darwin|Australia|-12.42|130.87|4
    Cairns|Australia|-16.92|145.76|4
    Alice Springs|Australia|-23.70|133.88|3
    Auckland|New Zealand|-36.88|174.76|8
    Wellington|New Zealand|-41.29|174.78|4
    Christchurch|New Zealand|-43.53|172.63|6
    Queenstown|New Zealand|-45.03|168.68|2
    """
}
