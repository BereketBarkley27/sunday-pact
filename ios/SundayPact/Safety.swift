import SwiftUI

/// The public pages, from docs/ on GitHub.
enum Site {
    static func page(_ name: String) -> URL { URL(string: "https://bereketbarkley27.github.io/sunday-pact/\(name)")! }
}

/// The three dots next to a friend: report them, or block them.
struct PersonMenu: View {
    let member: Member
    var canRemove = false
    @Environment(Store.self) private var store
    @State private var reporting = false
    @State private var blocking = false
    @State private var removing = false
    @State private var reported = false

    var body: some View {
        Menu {
            Button("Report \(member.name)", systemImage: "flag") { reporting = true }
            if member.blocked {
                Button("Unblock \(member.name)", systemImage: "hand.raised.slash") { block(false) }
            } else {
                Button("Block \(member.name)", systemImage: "hand.raised") { blocking = true }
            }
            if canRemove { Button("Remove from group", systemImage: "person.badge.minus", role: .destructive) { removing = true } }
        } label: {
            Image(systemName: "ellipsis").font(.system(size: 16, weight: .medium)).foregroundStyle(Color.muted)
                .frame(width: 44, height: 44).contentShape(.rect)
        }
        .accessibilityLabel("More about \(member.name)")
        .confirmationDialog("What’s wrong?", isPresented: $reporting, titleVisibility: .visible) {
            Button("Mean or hateful") { report("hateful") }
            Button("Sexual or violent") { report("sexual") }
            Button("Something else") { report("other") }
        } message: {
            Text("We’ll get a copy of what \(member.name) wrote that you can see. The group won’t know.")
        }
        .confirmationDialog("Block \(member.name)?", isPresented: $blocking, titleVisibility: .visible) {
            Button("Block", role: .destructive) { block(true) }
        } message: {
            Text("You won’t see each other’s words or be buddies. Their leaves still count on the tree. They won’t be told.")
        }
        .confirmationDialog("Remove \(member.name)?", isPresented: $removing, titleVisibility: .visible) {
            Button("Remove and delete their data", role: .destructive) {
                Task { await store.change(.remove(member.id)) }
            }
        }
        .alert("Thanks for telling us", isPresented: $reported) {
            if !member.blocked { Button("Block \(member.name)") { block(true) } }
            Button("Done", role: .cancel) {}
        } message: {
            Text("We’ll take a look.")
        }
    }

    private func report(_ reason: String) {
        Task { reported = await store.report(member.id, reason) }
    }

    private func block(_ on: Bool) {
        Task { await store.change(.block(member.id, on: on)) }
    }
}
