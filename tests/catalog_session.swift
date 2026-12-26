import Foundation

// Exercise the same session loader the native workbench uses, without opening a photo.
@main struct CatalogSessionTest {
    static func main() throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1])
        let work = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: work) }
        let manifest = ["init\t/out\tjpeg\tNONE\tmatched", "photo\tfixture\t1\t1\t1\t/out",
                        "star\tNONE", "star\tHP5P"]
        try manifest.joined(separator: "\n").write(to: work.appendingPathComponent("manifest"),
                                                   atomically: true, encoding: .utf8)
        let initial = try Link(work: work, root: root)
        precondition(initial.stocks.count == 48)
        precondition(initial.stars == ["HP5P"])
        var kept = initial.lookup["V050"]!.defaults()
        kept.push = 2
        let other = initial.lookup["HP5P"]!.defaults()
        let validGroup = ["P160", "P400", "P800"].map { initial.lookup[$0]!.defaults() }
        for id in ["NONE", "TEST"] {
            precondition(initial.lookup[id] == nil && initial.library[id] == nil)
            var removed = kept
            removed.id = id
            let prior = Saved(slots: [kept, removed, other], active: 2,
                              groups: ["keep": validGroup, "obsolete": [removed, kept, other]])
            try JSONEncoder().encode(prior).write(to: work.appendingPathComponent("session.json"))
            let restored = try Link(work: work, root: root).initial
            precondition(restored.slots == [kept, initial.lookup["G200"]!.defaults(), other])
            precondition(restored.active == 2 && restored.groups == ["keep": validGroup])
        }
        print("PASS: native catalog, favorites and mixed-version A/B/C sessions")
    }
}
