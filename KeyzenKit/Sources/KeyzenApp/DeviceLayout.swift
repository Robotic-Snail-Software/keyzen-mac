/// Grid positions of the Keyzen's inputs, 9 columns by 6 rows. The stick covers two by two cells.
struct DeviceLayout: Equatable {
    struct Placement: Identifiable, Equatable { let id: UInt8; let row, column, span: Double }
    static let columns = 9, rows = 6
    static let stickID: UInt8 = 24
    /// Pressing the stick down. Drawn at the center of the stick.
    static let stickClickID: UInt8 = 23

    let placements: [Placement]

    static let stickOnRight = DeviceLayout("""
        21 . . . . . . 28 .
        . . 8 12 17 . 29 22 31
        . 3 7 11 16 19 . 30 .
        4 2 6 10 15 42 24 24 20
        36 1 5 9 14 43 24 24 41
        . 37 38 13 18 . . . .
        """)
    static let stickOnLeft = DeviceLayout("""
        21 28 . . . . . . .
        29 22 31 . 17 12 8 . .
        . 30 . 19 16 11 7 3 .
        20 24 24 42 15 10 6 2 4
        41 24 24 43 14 9 5 1 36
        . . . . 18 13 38 37 .
        """)

    private init(_ text: String) {
        var found: [Placement] = []
        for (row, line) in text.split(separator: "\n").enumerated() {
            for (column, cell) in line.split(separator: " ").enumerated() {
                guard let id = UInt8(cell), !found.contains(where: { $0.id == id }) else { continue }
                found.append(Placement(id: id, row: Double(row), column: Double(column), span: id == Self.stickID ? 2 : 1))
            }
        }
        if let stick = found.first(where: { $0.id == Self.stickID }) {
            found.append(Placement(id: Self.stickClickID, row: stick.row + 0.5, column: stick.column + 0.5, span: 1))
        }
        placements = found
    }
}
