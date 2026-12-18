import StoreKit
import StoreKitTest
import XCTest
@testable import Echo

/// Buys Echo Pro inside the real app from Apple's local test store: no card, no Apple ID, nothing charged.
/// It runs in the app because a UI test's store never reaches the app, which then shows Apple's own copy of the plans.
/// Keep Echo.storekit the same as App Store Connect.
@MainActor
final class BuyTests: XCTestCase {
    private let yearly = "com.nulljosh.echo.pro.yearly", monthly = "com.nulljosh.echo.pro.monthly"
    private let pro = EchoPro.shared
    private var store: SKTestSession!

    override func setUp() async throws {
        store = try SKTestSession(configurationFileNamed: "Echo")
        store.resetToDefaultState()
        store.clearTransactions()
        store.disableDialogs = true
    }

    override func tearDown() async throws { store.clearTransactions() }

    func testPlansHaveTheRightPriceAndThreeFreeDays() async throws {
        let plans = try await Product.products(for: EchoPro.ids)
        XCTAssertEqual(plans.map(\.price).sorted(), [Decimal(string: "1.99")!, Decimal(string: "14.99")!])
        for plan in plans {
            let trial = try XCTUnwrap(plan.subscription?.introductoryOffer, plan.id)
            XCTAssertEqual(trial.paymentMode, .freeTrial)
            XCTAssertEqual(trial.period.value, 3)
            XCTAssertEqual(trial.period.unit, .day)
        }
    }

    /// Locked, buy, unlocked, runs out, locked, buy again, refunded, locked.
    func testBuyingUnlocksAndEndingLocks() async throws {
        await expectPro(false, "before buying")
        let allowed = await pro.allows()
        XCTAssertFalse(allowed)
        XCTAssertTrue(pro.showingPlans, "a locked feature opens the plans")
        pro.showingPlans = false

        _ = try await store.buyProduct(identifier: yearly)
        await expectPro(true, "after buying yearly")
        try store.expireSubscription(productIdentifier: yearly)
        await expectPro(false, "after yearly ran out")

        let bought = try await store.buyProduct(identifier: monthly)
        await expectPro(true, "after buying monthly")
        try store.refundTransaction(identifier: UInt(bought.id))
        await expectPro(false, "after the refund")
    }

    /// The store needs a moment to pass a change on.
    private func expectPro(_ wanted: Bool, _ when: String, line: UInt = #line) async {
        for _ in 0..<20 {
            await pro.refresh()
            if pro.isPro == wanted { return }
            try? await Task.sleep(for: .milliseconds(500))
        }
        XCTFail("isPro is \(pro.isPro) \(when)", line: line)
    }
}
