import SwiftUI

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
            Image(systemName: "ellipsis").font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.muted)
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
                Task { await store.change("DELETE", "/api/members/\(member.id)") }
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
        Task { reported = await store.change("POST", "/api/report", ["who": member.id, "reason": reason]) }
    }

    private func block(_ on: Bool) {
        Task { await store.change("POST", "/api/block", ["who": member.id, "on": on]) }
    }
}

/// The rules, the privacy policy and a way to reach us all live on the web, so there is one copy to keep right.
struct PolicyLinks: View {
    var body: some View {
        HStack(spacing: 20) {
            link("Group rules", "/rules")
            link("Privacy", "/privacy")
            link("Contact", "/rules#contact")
        }
        .buttonStyle(TextLink(color: .muted))
    }

    @ViewBuilder private func link(_ title: String, _ path: String) -> some View {
        if let url = URL(string: path, relativeTo: API.base)?.absoluteURL { Link(title, destination: url) }
    }
}
