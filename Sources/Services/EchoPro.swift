import StoreKit
import SwiftUI

/// Echo Pro: audio files, Mac meetings, Clean Up and Summarize, Hide Names, and the large model. Recording, history,
/// copy, share and every plain export stay free. No account and no server: the App Store on this device is the only thing asked.
@MainActor
final class EchoPro: ObservableObject {
    static let shared = EchoPro()
    nonisolated static let ids = ["com.nulljosh.echo.pro.yearly", "com.nulljosh.echo.pro.monthly"]
    private static let earlyKey = "echo.pro.early", lastKey = "echo.pro.last"

    @Published private(set) var isPro = false
    /// Had Echo before it had plans, so nothing is ever locked.
    @Published private(set) var isEarly = UserDefaults.standard.bool(forKey: earlyKey)
    @Published var showingPlans = false
    private var updates: Task<Void, Never>?

    private init() {
        isPro = isEarly || UserDefaults.standard.bool(forKey: Self.lastKey) // the last answer, until the App Store's is in
        updates = Task { [weak self] in
            await self?.refresh()
            for await update in StoreKit.Transaction.updates {
                if case .verified(let tx) = update { await tx.finish() }
                await self?.refresh()
            }
        }
    }

    func refresh() async {
        if !isEarly, case .verified(let app)? = try? await AppTransaction.shared, app.environment == .production,
           Self.hadEchoBefore(app.originalAppVersion) {
            UserDefaults.standard.set(true, forKey: Self.earlyKey) // kept, so being offline later can't lock it
            isEarly = true
        }
        var owned = isEarly
        for await result in StoreKit.Transaction.currentEntitlements {
            if case .verified(let tx) = result, Self.ids.contains(tx.productID), tx.revocationDate == nil { owned = true }
        }
        isPro = owned
        UserDefaults.standard.set(owned, forKey: Self.lastKey)
    }

    /// True when a Pro feature may run. Otherwise it opens the plans. Asks the App Store first, since a file opened
    /// from another app can get here before the first check is back.
    func allows() async -> Bool {
        if !isPro { await refresh() }
        if !isPro { showingPlans = true }
        return isPro
    }

    /// Apple gives the version someone first got: the version number on the Mac ("3.1.0"), the build number on iPhone
    /// ("202611151830"), and it can be the iPhone's on a Mac because one purchase covers both. So the form decides.
    nonisolated static func hadEchoBefore(_ original: String) -> Bool {
        let firstWithPlans = original.contains(".") ? "3.2.0" : "202612180000"
        return original.compare(firstWithPlans, options: .numeric) == .orderedAscending
    }
}

/// Apple draws the plans, the trial line, Restore and the terms.
struct EchoProView: View {
    @ObservedObject var pro: EchoPro
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SubscriptionStoreView(productIDs: EchoPro.ids) {
            VStack(spacing: 16) {
                Image(systemName: "waveform")
                    .font(.system(size: 52, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)
                Text("Echo Pro").font(.largeTitle.bold())
                VStack(alignment: .leading, spacing: 8) {
                    Label("Transcribe audio files", systemImage: "doc")
                    Label("Hear both sides of a call on the Mac", systemImage: "person.2.wave.2")
                    Label("Clean up and summarize, on device", systemImage: "wand.and.stars")
                    Label("Hide names before you share. Echo can miss some, so read the result", systemImage: "eye.slash")
                    Label("The large model, the most accurate", systemImage: "checkmark.seal")
                }
                Text("Recording, history and export are free.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(24)
        }
        .subscriptionStoreControlStyle(.picker)
        .subscriptionStoreButtonLabel(.multiline)
        .subscriptionStorePolicyDestination(url: URL(string: "https://echo.jaybulb.com/privacy.html")!, for: .privacyPolicy)
        .subscriptionStorePolicyDestination(url: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!, for: .termsOfService)
        .storeButton(.visible, for: .restorePurchases)
        .storeButton(.visible, for: .cancellation)
        .onInAppPurchaseCompletion { _, result in
            guard case .success(.success(let purchase)) = result, case .verified(let tx) = purchase else { return }
            await tx.finish()
            await pro.refresh()
            dismiss()
        }
        .onChange(of: pro.isPro) { _, now in if now { dismiss() } } // Restore
        #if os(macOS)
        .frame(width: 460, height: 660)
        #endif
    }
}

/// The Settings row: what Pro is, or that you have it.
struct EchoProSection: View {
    @ObservedObject var pro: EchoPro
    @State private var showingPlans = false

    var body: some View {
        Section {
            if pro.isPro {
                Label("You have Echo Pro", systemImage: "checkmark.seal.fill")
            } else {
                Button("Get Echo Pro") { showingPlans = true }
                    .accessibilityIdentifier("get-pro")
                    .sheet(isPresented: $showingPlans) { EchoProView(pro: pro) }   // on the button: on the Section it closes itself
            }
        } footer: {
            Text(pro.isEarly ? "You had Echo before it had plans, so you keep everything."
                 : "Audio files, Mac meetings, summaries, Hide Names and the large model. Recording, history and export are free.")
        }
    }
}
