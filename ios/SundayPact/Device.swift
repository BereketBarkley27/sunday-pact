import SwiftUI

/// What differs between the iPhone and the Mac, so the screens can stay the same.
enum Device {
    #if os(macOS)
    static let isMac = true
    static let name = "Mac", tap = "Click", tapped = "click"
    static let notifications = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")
    #else
    static let isMac = false
    static let name = "phone", tap = "Tap", tapped = "tap"
    static let notifications = URL(string: UIApplication.openNotificationSettingsURLString)
    #endif
}

extension View {
    #if os(macOS)
    /// The Mac draws its own frames around buttons and fields. These keep the app's look.
    func ours() -> some View { buttonStyle(.plain).textFieldStyle(.plain).toggleStyle(WideSwitch()) }

    /// A sheet with a size of its own, since the Mac's don't fill anything.
    func sheetSize(_ width: CGFloat, _ height: CGFloat) -> some View { ours().frame(width: width, height: height) }

    /// A page that covers the screen on iPhone, and is a sheet here.
    func cover<Page: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder page: @escaping () -> Page) -> some View {
        sheet(isPresented: isPresented, onDismiss: onDismiss) { page().sheetSize(540, 660) }
    }

    func smallTitle() -> some View { self }
    func hourWheel() -> some View { datePickerStyle(.stepperField) }
    func linkField() -> some View { autocorrectionDisabled() }

    /// Keeps a page of words and fields narrow enough to read in a wide window.
    func column() -> some View { frame(maxWidth: 560).frame(maxWidth: .infinity) }
    #else
    func ours() -> some View { self }
    func sheetSize(_ width: CGFloat, _ height: CGFloat) -> some View { self }
    func cover<Page: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder page: @escaping () -> Page) -> some View {
        fullScreenCover(isPresented: isPresented, onDismiss: onDismiss, content: page)
    }
    func smallTitle() -> some View { navigationBarTitleDisplayMode(.inline) }
    func hourWheel() -> some View { datePickerStyle(.wheel) }
    func linkField() -> some View { textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL) }
    func column() -> some View { self }
    #endif
}

#if os(macOS)
/// Words on the left, switch on the right, as on iPhone.
private struct WideSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label
            Spacer(minLength: 12)
            Toggle("", isOn: configuration.$isOn).labelsHidden().toggleStyle(.switch).tint(.leaf)
        }
        .frame(minHeight: 32)
    }
}
#endif

/// A screen and the pages it opens. On iPhone they slide over it; on the Mac they take its place, with a way back on top.
struct Pages<Root: View, Item: Hashable, Page: View>: View {
    @Binding var path: [Item]
    @ViewBuilder let root: Root
    @ViewBuilder let page: (Item) -> Page

    var body: some View {
        #if os(macOS)
        if let last = path.last {
            VStack(alignment: .leading, spacing: 0) {
                Button { path.removeLast() } label: {
                    Label("Back", systemImage: "chevron.left").font(.strong(13)).foregroundStyle(Color.leaf).frame(minHeight: 32).contentShape(.rect)
                }
                .keyboardShortcut("[").padding(.horizontal, 28).padding(.top, 16)
                page(last)
            }
            .background(Color.page)
            .environment(\.leavePage) { if !path.isEmpty { path.removeLast() } }
        } else {
            root
        }
        #else
        NavigationStack(path: $path) {
            root.toolbar(.hidden, for: .navigationBar).navigationDestination(for: Item.self, destination: page)
        }
        #endif
    }
}

/// Goes back from a page in `Pages`. On the Mac, SwiftUI's own dismiss would close the window.
private struct LeavePageKey: EnvironmentKey { static let defaultValue: (() -> Void)? = nil }

extension EnvironmentValues {
    var leavePage: (() -> Void)? {
        get { self[LeavePageKey.self] }
        set { self[LeavePageKey.self] = newValue }
    }
}

/// Two columns side by side on the Mac, one under the other on iPhone.
struct Columns<Main: View, Side: View>: View {
    var spacing: CGFloat = 28
    var side: CGFloat?  // how wide the second one is; half without it
    @ViewBuilder let main: Main
    @ViewBuilder let aside: Side

    var body: some View {
        if Device.isMac {
            HStack(alignment: .top, spacing: 24) {
                VStack(alignment: .leading, spacing: spacing) { main }.frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: spacing) { aside }.frame(minWidth: side, maxWidth: side ?? .infinity, alignment: .leading)
            }
        } else {
            VStack(alignment: .leading, spacing: spacing) {
                main
                aside
            }
        }
    }
}
