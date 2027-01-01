import Foundation
import Testing
import PlumeModels
import PlumeAppCore
import PlumePrivacyKit

@Test func extractsEnglishStripeReceiptBillFromDemoFormat() {
    let entities = StructuredEntityExtractor.extract(
        subject: "Your Stripe receipt for December 2026",
        senderName: "Stripe Billing",
        senderAddress: "billing@stripe.com",
        textBody: """
        Stripe Receipt #2026-1208

        Amount paid: $49.00 USD
        Date paid: December 2026
        Payment method: Visa ending in 4242

        Your PDF receipt and Q4 release assets archive are attached for your records.
        """
    )

    #expect(entities.count == 1)
    guard case .bill(let bill) = entities.first else {
        Issue.record("Expected bill entity, got \(entities)")
        return
    }
    #expect(bill.merchant == "Stripe Billing")
    #expect(bill.formattedAmount == "$49.00 USD")
    #expect(bill.currency == "USD")
    #expect(bill.invoiceNumber == "2026-1208")
    #expect(bill.dateText == "December 2026")
    #expect(bill.status == .paid)
}

@Test func extractsChineseInvoiceBillWithDueStatusAndHtmlFallback() {
    let entities = StructuredEntityExtractor.extract(
        subject: "阿里云电子发票与待支付账单通知",
        senderName: "阿里云计费中心",
        senderAddress: "billing@aliyun.com",
        textBody: "   ",
        htmlBody: """
        <html><body>
        <p>尊敬的用户，您有一笔待支付账单：</p>
        <p>账单编号：INV-2026-8841</p>
        <p>应付金额：¥1,280.50</p>
        <p>到期日：2026-12-31</p>
        </body></html>
        """
    )

    #expect(entities.count == 1)
    guard case .bill(let bill) = entities.first else {
        Issue.record("Expected bill entity, got \(entities)")
        return
    }
    #expect(bill.merchant == "阿里云计费中心")
    #expect(bill.formattedAmount == "¥1,280.50")
    #expect(bill.currency == "CNY")
    #expect(bill.invoiceNumber == "INV-2026-8841")
    #expect(bill.dateText == "2026-12-31")
    #expect(bill.status == .due)
}

@Test func extractsChineseAndEnglishParcelNotifications() {
    let sf = StructuredEntityExtractor.extract(
        subject: "【顺丰速运】您的快件已派送",
        senderName: "顺丰速运",
        senderAddress: "notify@sf-express.com",
        textBody: """
        您好，您的顺丰快件正在派送中。
        运单号：SF1689234567890
        预计送达：今天 18:00 前
        如有疑问请致电客服 95338。
        """
    )

    #expect(sf.count == 1)
    guard case .parcel(let sfParcel) = sf.first else {
        Issue.record("Expected parcel entity for SF Express, got \(sf)")
        return
    }
    #expect(sfParcel.carrier == .sfExpress)
    #expect(sfParcel.trackingNumber == "SF1689234567890")
    #expect(sfParcel.status == .outForDelivery)
    #expect(sfParcel.etaText == "今天 18:00 前")

    let ups = StructuredEntityExtractor.extract(
        subject: "Your UPS Package is In Transit",
        senderName: "UPS My Choice",
        senderAddress: "mcinfo@ups.com",
        textBody: """
        Your shipment is on the way!
        Carrier: UPS
        Tracking Number: 1Z999AA10123456784
        Estimated Delivery: Dec 31, 2026
        """
    )

    #expect(ups.count == 1)
    guard case .parcel(let upsParcel) = ups.first else {
        Issue.record("Expected parcel entity for UPS, got \(ups)")
        return
    }
    #expect(upsParcel.carrier == .ups)
    #expect(upsParcel.trackingNumber == "1Z999AA10123456784")
    #expect(upsParcel.status == .inTransit)
    #expect(upsParcel.etaText == "Dec 31, 2026")

    let jd = StructuredEntityExtractor.extract(
        subject: "京东物流：您的包裹已发货",
        senderName: "京东商城",
        senderAddress: "order@jd.com",
        textBody: "订单已由京东物流发出，快递单号 JDVA12345678901，预计明日送达。"
    )
    #expect(jd.count == 1)
    guard case .parcel(let jdParcel) = jd.first else {
        Issue.record("Expected parcel entity for JD, got \(jd)")
        return
    }
    #expect(jdParcel.carrier == .jd)
    #expect(jdParcel.trackingNumber == "JDVA12345678901")
    #expect(jdParcel.status == .shipped)
}

@Test func rejectsBareDatesPhoneNumbersAndZipCodesAsTrackingNumbers() {
    let decoy = StructuredEntityExtractor.extract(
        subject: "Amazon Order Update & Support Contact",
        senderName: "Amazon Support",
        senderAddress: "support@amazon.com",
        textBody: """
        Your order dated 2026-12-30 was reviewed.
        Shipping zip code: 94107.
        Call support at 400-859-9576 or +1-800-555-0199 or 13800138000.
        """
    )
    #expect(decoy.isEmpty)
}

@Test func extractsEnglishFlightAndChineseHighSpeedTrainItineraries() {
    let flight = StructuredEntityExtractor.extract(
        subject: "Flight Confirmation: UA857 SFO to PVG",
        senderName: "United Airlines",
        senderAddress: "receipts@united.com",
        textBody: """
        Your itinerary is confirmed.
        Flight: UA857
        Route: SFO -> PVG
        Departure: 2026-05-20 13:45
        Confirmation Code (PNR): K9M4TX
        Boarding begins 45 minutes prior to departure.
        """
    )

    #expect(flight.count == 1)
    guard case .travel(let flightEntity) = flight.first else {
        Issue.record("Expected travel entity for flight, got \(flight)")
        return
    }
    #expect(flightEntity.mode == .flight)
    #expect(flightEntity.code == "UA857")
    #expect(flightEntity.route == "SFO → PVG")
    #expect(flightEntity.departureText == "2026-05-20 13:45")
    #expect(flightEntity.pnr == "K9M4TX")

    let train = StructuredEntityExtractor.extract(
        subject: "铁路12306电子客票行程单",
        senderName: "12306铁路客服",
        senderAddress: "service@12306.cn",
        textBody: """
        尊敬的旅客，您的高铁车次已出票：
        车次：G123
        区间：上海虹桥 - 北京南
        出发时间：2026年06月12日 09:00
        订单号：E829401234
        检票口：A12
        """
    )

    #expect(train.count == 1)
    guard case .travel(let trainEntity) = train.first else {
        Issue.record("Expected travel entity for train, got \(train)")
        return
    }
    #expect(trainEntity.mode == .train)
    #expect(trainEntity.code == "G123")
    #expect(trainEntity.route == "上海虹桥 → 北京南")
    #expect(trainEntity.departureText == "2026年06月12日 09:00")
    #expect(trainEntity.pnr == "E829401234")
}

@Test func suppressesFalsePositivesOnChatNewslettersPromosOtpsAndPhishing() {
    let personalChat = StructuredEntityExtractor.extract(
        subject: "周末徒步 + 咖啡路线确认",
        senderName: "Alex Chen",
        senderAddress: "alex.chen@gmail.com",
        textBody: "Hi Jiabin,\n\n周六上午 9 点出发来得及吗？我们可以在山脚那家手冲馆集合，顺便聊聊你的新 Rust 邮件客户端项目。"
    )
    #expect(personalChat.isEmpty)

    let newsletter = StructuredEntityExtractor.extract(
        subject: "Cloud Weekly #214 — Zero-Downtime SQLite WAL Sharding",
        senderName: "Cloud Weekly",
        senderAddress: "digest@cloudweekly.example",
        textBody: "Top stories this week: 1. Zero-downtime SQLite WAL replication patterns. 2. ARM64 benchmarks for $12/mo nodes. Unsubscribe anytime."
    )
    #expect(newsletter.isEmpty)

    let promoZh = StructuredEntityExtractor.extract(
        subject: "Navicat 年末感恩大促｜永久授权新购限时 7 折",
        senderName: "Navicat 市场活动",
        senderAddress: "offers@marketing.navicat.com.cn",
        textBody: "限时优惠火热开启，永久授权新购立享 7 折特惠，立减 500 元，立即抢购！如不想再收到此类促销邮件，可点击退订。"
    )
    #expect(promoZh.isEmpty)

    let otpEmail = StructuredEntityExtractor.extract(
        subject: "[GitHub] Please verify your device",
        senderName: "GitHub",
        senderAddress: "noreply@github.com",
        textBody: "A sign in attempt requires further verification. Verification code: 482910. Expires in 15 minutes."
    )
    #expect(otpEmail.isEmpty)

    let phishingAlert = StructuredEntityExtractor.extract(
        subject: "Action Required: Unusual PayPal Sign-In Detected",
        senderName: "PayPal Security",
        senderAddress: "alert@xn--pypal-4ve.example",
        textBody: "We noticed an unusual sign-in attempt on your PayPal account. Please verify your identity immediately."
    )
    #expect(phishingAlert.isEmpty)

    let termsNotice = StructuredEntityExtractor.extract(
        subject: "光子易协议更新通知",
        senderName: "PhotonPay",
        senderAddress: "noreply@service.photonpay.com",
        textBody: "本次协议更新将于 2027年1月5日 正式生效。如有疑问，请联系官方客服 400-859-9576。"
    )
    #expect(termsNotice.isEmpty)
}

@Test func structuredEntityPreferencesPersistAcrossLaunches() {
    let suiteName = "plume.tests.structuredEntities.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defer { defaults.removePersistentDomain(forName: suiteName) }

    #expect(StructuredEntityPreferences.isEnabled(defaults: defaults) == true)
    #expect(StructuredEntityPreferences.isCollapsed(defaults: defaults) == false)

    StructuredEntityPreferences.setEnabled(false, defaults: defaults)
    StructuredEntityPreferences.setCollapsed(true, defaults: defaults)

    #expect(StructuredEntityPreferences.isEnabled(defaults: defaults) == false)
    #expect(StructuredEntityPreferences.isCollapsed(defaults: defaults) == true)

    StructuredEntityPreferences.setEnabled(true, defaults: defaults)
    StructuredEntityPreferences.setCollapsed(false, defaults: defaults)

    #expect(StructuredEntityPreferences.isEnabled(defaults: defaults) == true)
    #expect(StructuredEntityPreferences.isCollapsed(defaults: defaults) == false)
}

@Test func structuredEntityLocalizationHasFullEnAndZhParity() throws {
    let placeholderRegex = try NSRegularExpression(pattern: "%(?:\\d+\\$)?(?:lld|ld|d|@|f)")

    for key in StructuredEntityL10nKey.allCases {
        let en = StructuredEntityL10n.string(key, localeCode: "en")
        let zh = StructuredEntityL10n.string(key, localeCode: "zh-Hans")

        #expect(!en.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty en for \(key.rawValue)")
        #expect(!zh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty zh-Hans for \(key.rawValue)")
        #expect(en != key.rawValue, "Untranslated en for \(key.rawValue)")
        #expect(zh != key.rawValue, "Untranslated zh-Hans for \(key.rawValue)")

        let enPlaceholders = placeholderRegex.numberOfMatches(in: en, range: NSRange(en.startIndex..., in: en))
        let zhPlaceholders = placeholderRegex.numberOfMatches(in: zh, range: NSRange(zh.startIndex..., in: zh))
        #expect(enPlaceholders == zhPlaceholders, "Placeholder mismatch for \(key.rawValue)")
    }

    for carrier in ParcelCarrier.allCases {
        #expect(!StructuredEntityL10n.carrierName(carrier, localeCode: "en").isEmpty)
        #expect(!StructuredEntityL10n.carrierName(carrier, localeCode: "zh-Hans").isEmpty)
    }

    for status in ParcelStatus.allCases {
        #expect(!StructuredEntityL10n.parcelStatusLabel(status, localeCode: "en").isEmpty)
        #expect(!StructuredEntityL10n.parcelStatusLabel(status, localeCode: "zh-Hans").isEmpty)
    }

    for mode in TravelMode.allCases {
        #expect(!StructuredEntityL10n.travelModeLabel(mode, localeCode: "en").isEmpty)
        #expect(!StructuredEntityL10n.travelModeLabel(mode, localeCode: "zh-Hans").isEmpty)
    }
}

@Test func extractsFromMessageDetailWithSanitizedHtmlFallback() {
    let summary = MessageSummary(
        id: "msg-detail-bill",
        accountId: "acc-1",
        folderPath: "INBOX",
        uid: 42,
        threadId: "t-42",
        subject: "Invoice INV-9001 from Linear",
        from: EmailAddress(name: "Linear Billing", address: "billing@linear.app"),
        to: [EmailAddress(name: "Jiabin", address: "jiabin@example.com")],
        dateTs: 1_798_624_800,
        snippet: "Receipt for €120.00",
        isRead: true,
        isStarred: false,
        isDraft: false,
        hasAttachments: false,
        needsReply: false
    )
    let detail = MessageDetail(
        summary: summary,
        cc: [],
        textBody: "",
        sanitizedHtml: "<div>Receipt #INV-9001</div><div>Amount paid: &euro;120.00</div><div>Date paid: Dec 30, 2026</div>"
    )

    let entities = StructuredEntityExtractor.extract(from: detail)
    #expect(entities.count == 1)
    guard case .bill(let bill) = entities.first else {
        Issue.record("Expected bill entity from MessageDetail, got \(entities)")
        return
    }
    #expect(bill.merchant == "Linear Billing")
    #expect(bill.formattedAmount == "€120.00")
    #expect(bill.currency == "EUR")
    #expect(bill.invoiceNumber == "INV-9001")
    #expect(bill.status == .paid)
}

@Test func proseDoesNotFalselyCaptureInvoiceNumberOrPnr() {
    let invoiceProse = StructuredEntityExtractor.extract(
        subject: "Your invoice from Stripe is ready",
        senderName: "Stripe",
        senderAddress: "billing@stripe.com",
        textBody: """
        Your invoice from Stripe is ready.
        Your receipt details are attached below.
        Amount paid: $29.00
        """
    )
    #expect(invoiceProse.count == 1)
    guard case .bill(let bill) = invoiceProse.first else {
        Issue.record("Expected bill entity, got \(invoiceProse)")
        return
    }
    #expect(bill.invoiceNumber == nil)

    let pnrProse = StructuredEntityExtractor.extract(
        subject: "Flight UA857 Itinerary",
        senderName: "United Airlines",
        senderAddress: "receipts@united.com",
        textBody: """
        Flight: UA857
        Route: SFO -> PVG
        Your confirmation number is attached.
        Confirmation number attached.
        Booking reference details are in the PDF.
        """
    )
    #expect(pnrProse.count == 1)
    guard case .travel(let travel) = pnrProse.first else {
        Issue.record("Expected travel entity, got \(pnrProse)")
        return
    }
    #expect(travel.code == "UA857")
    #expect(travel.pnr == nil)

    // Strict 6-char uppercase IATA PNR after explicit delimiter still extracts cleanly
    let validIataPnr = StructuredEntityExtractor.extract(
        subject: "Flight NH848 Itinerary",
        senderName: "ANA",
        senderAddress: "info@ana.co.jp",
        textBody: """
        Flight: NH848
        Route: HND -> SIN
        Record Locator: ABCDEF
        """
    )
    guard case .travel(let validTravel) = validIataPnr.first else {
        Issue.record("Expected travel entity, got \(validIataPnr)")
        return
    }
    #expect(validTravel.pnr == "ABCDEF")
}

@Test func paidInvoiceWithDueDateOrZeroAmountDueIsClassifiedAsPaid() {
    let paidWithDueDateAndZeroBalance = StructuredEntityExtractor.extract(
        subject: "Invoice #INV-2026-5501 Paid",
        senderName: "Vercel Billing",
        senderAddress: "billing@vercel.com",
        textBody: """
        Invoice #INV-2026-5501
        Status: Paid
        Amount paid: $20.00
        Date paid: Dec 30, 2026
        Due date: Jan 15, 2027
        Amount due: $0.00
        """
    )
    #expect(paidWithDueDateAndZeroBalance.count == 1)
    guard case .bill(let paidBill) = paidWithDueDateAndZeroBalance.first else {
        Issue.record("Expected paid bill entity, got \(paidWithDueDateAndZeroBalance)")
        return
    }
    #expect(paidBill.status == .paid)
    #expect(paidBill.invoiceNumber == "INV-2026-5501")

    let unpaidPastDue = StructuredEntityExtractor.extract(
        subject: "Past Due Invoice #INV-2026-5502",
        senderName: "Vercel Billing",
        senderAddress: "billing@vercel.com",
        textBody: """
        Invoice #INV-2026-5502
        Past due notice
        Amount due: $20.00
        Due date: Dec 15, 2026
        """
    )
    #expect(unpaidPastDue.count == 1)
    guard case .bill(let dueBill) = unpaidPastDue.first else {
        Issue.record("Expected due bill entity, got \(unpaidPastDue)")
        return
    }
    #expect(dueBill.status == .due)
}

@Test func hugeHtmlBodyIsBoundedBeforeStrippingAndExtractsCleanly() {
    let prefix = "<div>Invoice #INV-8888</div><div>Amount paid: $19.99</div>"
    let padding = String(repeating: "<p>padding content</p>", count: 15_000) // > 300KB
    let entities = StructuredEntityExtractor.extract(
        subject: "Invoice #INV-8888",
        senderName: "FastMail",
        senderAddress: "billing@fastmail.com",
        textBody: "",
        htmlBody: prefix + padding
    )
    #expect(entities.count == 1)
    guard case .bill(let bill) = entities.first else {
        Issue.record("Expected bill entity, got \(entities)")
        return
    }
    #expect(bill.invoiceNumber == "INV-8888")
    #expect(bill.formattedAmount == "$19.99")
    #expect(bill.status == .paid)
}

@Test func extractsFullWidthYenBillsAndZeroBalanceDueInChinese() {
    let dueBillEntities = StructuredEntityExtractor.extract(
        subject: "腾讯云电子账单通知",
        senderName: "腾讯云计费中心",
        senderAddress: "billing@tencentcloud.com",
        textBody: """
        尊敬的用户，您有一笔待支付账单：
        账单编号：TC-2026-9901
        应付金额：￥1,280.50
        到期日：2026-12-31
        """
    )

    #expect(dueBillEntities.count == 1)
    guard case .bill(let dueBill) = dueBillEntities.first else {
        Issue.record("Expected bill entity for full-width Yen due bill, got \(dueBillEntities)")
        return
    }
    #expect(dueBill.formattedAmount == "¥1,280.50")
    #expect(dueBill.copyableAmount == "¥1,280.50")
    #expect(dueBill.currency == "CNY")
    #expect(dueBill.invoiceNumber == "TC-2026-9901")
    #expect(dueBill.status == .due)

    let zeroBalanceEntities = StructuredEntityExtractor.extract(
        subject: "阿里云账单已结清通知",
        senderName: "阿里云计费中心",
        senderAddress: "billing@aliyun.com",
        textBody: """
        账单编号：ALI-2026-9902
        实付金额：￥199.00
        应付金额：￥0.00
        """
    )

    #expect(zeroBalanceEntities.count == 1)
    guard case .bill(let zeroBill) = zeroBalanceEntities.first else {
        Issue.record("Expected bill entity for full-width Yen zero balance, got \(zeroBalanceEntities)")
        return
    }
    #expect(zeroBill.formattedAmount == "¥199.00")
    #expect(zeroBill.copyableAmount == "¥199.00")
    #expect(zeroBill.currency == "CNY")
    #expect(zeroBill.status == .paid)

    let standaloneZeroDue = StructuredEntityExtractor.extract(
        subject: "月度账单明细",
        senderName: "中国电信",
        senderAddress: "bill@189.cn",
        textBody: """
        账单编号：CT-2026-9903
        应付金额：￥0.00
        """
    )

    #expect(standaloneZeroDue.count == 1)
    guard case .bill(let standaloneZeroBill) = standaloneZeroDue.first else {
        Issue.record("Expected bill entity for standalone zero due, got \(standaloneZeroDue)")
        return
    }
    #expect(standaloneZeroBill.formattedAmount == "¥0.00")
    #expect(standaloneZeroBill.currency == "CNY")
    #expect(standaloneZeroBill.status == .paid)

    // Non-zero fractional amount must still be classified as .due (0.50 must not match zero-balance regex)
    let fractionalDue = StructuredEntityExtractor.extract(
        subject: "月度账单明细",
        senderName: "中国电信",
        senderAddress: "bill@189.cn",
        textBody: """
        账单编号：CT-2026-9904
        应付金额：￥0.50
        """
    )

    #expect(fractionalDue.count == 1)
    guard case .bill(let fractionalBill) = fractionalDue.first else {
        Issue.record("Expected bill entity for fractional due, got \(fractionalDue)")
        return
    }
    #expect(fractionalBill.formattedAmount == "¥0.50")
    #expect(fractionalBill.currency == "CNY")
    #expect(fractionalBill.status == .due)
}

@Test func structuredEntityExtractorPreservesUnformattedFourPlusDigitCurrencyAmounts() {
    let cases: [(subject: String, body: String, expectedAmount: String, expectedCurrency: String)] = [
        (
            "Invoice #INV-1000",
            "Invoice No: INV-1000\nAmount due: $1000.00\nPayment due by Jan 15.",
            "$1000.00",
            "USD"
        ),
        (
            "电子发票通知",
            "发票号码：FP-2026-2500\n实付金额：¥2500\n付款成功。",
            "¥2500",
            "CNY"
        ),
        (
            "Annual Cloud Receipt",
            "Receipt #RC-12345\nTotal paid: $12345.67 USD\nThank you for your payment.",
            "$12345.67 USD",
            "USD"
        ),
        (
            "Wire Invoice",
            "Invoice ID: WIRE-9900\nAmount due: USD 4500.50",
            "USD 4500.50",
            "USD"
        ),
        (
            "年度会员账单",
            "账单号：VIP-2026-88\n应付金额：1888.50元",
            "¥1888.50",
            "CNY"
        ),
    ]

    for c in cases {
        let cards = StructuredEntityExtractor.extract(
            subject: c.subject,
            senderName: "Billing",
            senderAddress: "billing@vendor.example",
            textBody: c.body
        )
        #expect(cards.count == 1, "Expected 1 bill card for \(c.subject), got \(cards)")
        guard case .bill(let bill) = cards.first else {
            Issue.record("Expected .bill for \(c.subject)")
            continue
        }
        #expect(bill.formattedAmount == c.expectedAmount, "Amount mismatch for \(c.subject): got \(bill.formattedAmount)")
        #expect(bill.currency == c.expectedCurrency)
    }
}
