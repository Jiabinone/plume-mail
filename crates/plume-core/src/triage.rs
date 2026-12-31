use crate::MailCategory;
use regex::Regex;
use serde::{Deserialize, Serialize};
use std::sync::LazyLock;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum TriageConfidence {
    High,
    Low,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub struct TriageResult {
    pub category: MailCategory,
    pub confidence: TriageConfidence,
}

#[derive(Debug, Clone)]
pub struct TriageInput<'a> {
    pub has_otp: bool,
    pub is_automated_header: bool,
    pub has_list_unsubscribe: bool,
    pub from_addr: &'a str,
    pub from_name: Option<&'a str>,
    pub own_account_addr: Option<&'a str>,
    pub subject: &'a str,
    pub text_body: &'a str,
    pub html_body: Option<&'a str>,
    pub in_reply_to: Option<&'a str>,
    pub to_count: usize,
}

const PROMO_LOCAL_TOKENS: &[&str] = &[
    "marketing",
    "promo",
    "promotions",
    "promotion",
    "deals",
    "deal",
    "offers",
    "offer",
    "edm",
    "campaign",
    "sales",
    "shop",
    "store",
    "activity",
    "events",
    "mkt",
];

const PROMO_LOCAL_SUBSTRINGS: &[&str] = &["store-news", "promo-", "mkt-", "campaign-"];

const PROMO_DOMAIN_HINTS: &[&str] = &[
    "marketing.",
    "promo.",
    "promotions.",
    "edm.",
    "mkt.",
    "deals.",
    "offers.",
    "campaign.",
];

const NEWSLETTER_LOCAL_TOKENS: &[&str] = &[
    "newsletter",
    "newsletters",
    "digest",
    "weekly",
    "editor",
    "editorial",
    "news",
    "bulletin",
    "dispatch",
    "substack",
];

const NEWSLETTER_DOMAIN_HINTS: &[&str] = &[
    "newsletter.",
    "newsletters.",
    "substack.com",
    "beehiiv.com",
    "convertkit.com",
    "buttondown.email",
    "revue.email",
    "ghost.io",
    "designweekly.",
];

const UPDATE_LOCAL_TOKENS: &[&str] = &[
    "notifications",
    "notification",
    "notify",
    "order",
    "orders",
    "shipping",
    "delivery",
    "billing",
    "invoice",
    "invoices",
    "receipt",
    "receipts",
    "payment",
    "payments",
    "updates",
    "update",
    "alert",
    "alerts",
    "ci",
    "builds",
    "build",
    "system",
    "daemon",
    "postmaster",
    "bounce",
    "bounces",
    "noreply",
    "donotreply",
    "automated",
    "robot",
    "bot",
    "service",
    "services",
    "support",
    "helpdesk",
    "notice",
    "kefu",
    "mailer",
    "security",
    "auth",
];

const UPDATE_LOCAL_SUBSTRINGS: &[&str] = &[
    "no-reply",
    "no_reply",
    "do-not-reply",
    "do_not_reply",
    "auto-confirm",
    "mailer-daemon",
    "github-actions",
];

const UPDATE_DOMAIN_HINTS: &[&str] = &[
    "notifications.github.com",
    "notify.",
    "alerts.",
    "billing.",
    "receipts.",
    "mailer.",
    "bounce.",
];

static SECURITY_OTP_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"(?i)(verification\s+code|security\s+code|one[- ]time\s+(?:code|passcode|password)|\b2fa\b|two[- ]factor|verify\s+your\s+(?:device|account|email|identity)|login\s+alert|sign[- ]?in\s+attempt|sign[- ]?in\s+link|magic\s+link|confirm\s+your\s+(?:email|login|sign[- ]?in)|app[- ]specific\s+password|password\s+reset|reset\s+your\s+password|验证码|安全代码|验证代码|登录代码|动态口令|动态密码|登录安全|安全提醒|安全验证码|账号安全|密码重置|新设备登录|登录确认|app\s*专用密码)",
    )
    .expect("valid security otp regex")
});

static PROMO_SUBJECT_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"(?i)(\b\d+%\s*off\b|\bsave\s+\$?\d+|\bflash\s+sale\b|\blimited[- ]time\b|\bpromo\s*code\b|\bcoupon\b|\bdiscount\b|\bblack\s+friday\b|\bcyber\s+monday\b|\bshop\s+now\b|\bbuy\s+now\b|\bexclusive\s+offer\b|\bspecial\s+offer\b|\byour\s+go-to\s+brands\b|\bstock\s+up\b|\bfree\s+shipping\b|\bupgrade\s+now\b|\bsale\s+ends\b|优惠|促销|折扣|打折|大促|立减|满减|限时|秒杀|立即抢购|特惠|感恩活动|年终盛典|双11|双十一|618|领券|优惠券|\d+(?:\.\d+)?\s*折|会员专享|火热开启|专属福利)",
    )
    .expect("valid promo subject regex")
});

static PROMO_BODY_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"(?i)(\b\d+%\s*off\b|\bpromo\s*code\b|\bcoupon\b|\bflash\s+sale\b|\bshop\s+now\b|\bbuy\s+now\b|\bclaim\s+(?:your\s+)?(?:discount|offer)\b|\bsale\s+ends\b|立即抢购|限时优惠|优惠大促|立减\s*\d+|满\s*\d+\s*减\s*\d+|领券下单|专属折扣|立即升级享)",
    )
    .expect("valid promo body regex")
});

static NEWSLETTER_SUBJECT_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"(?i)(\bnewsletter\b|\bdigest\b|\bweekly\b|\bissue\s*#?\d+|#\d+\s*[—–:]|每周精选|周刊|早报|晚报|技术周报|月度精选|订阅专栏|第\s*\d+\s*期)",
    )
    .expect("valid newsletter subject regex")
});

static NEWSLETTER_SENDER_NAME_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"(?i)(\bweekly\b|\bnewsletter\b|\bdigest\b|周刊|日报|月刊|精选|订阅)")
        .expect("valid newsletter sender name regex")
});

static UNSUBSCRIBE_BODY_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"(?i)(\bunsubscribe\b|manage\s+(?:your\s+)?(?:email\s+)?preferences|view\s+(?:this\s+email\s+)?in\s+(?:your\s+)?browser|read\s+in\s+browser|opt[- ]out|退订|取消订阅|不想再收到)",
    )
    .expect("valid unsubscribe body regex")
});

static UPDATE_SUBJECT_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"(?i)(run\s+failed:|workflow\s+run|build\s+failed|pipeline\s+failed|dependabot|pull\s+request|deployment\s+(?:succeeded|failed)|order\s+confirm|your\s+order|shipment|shipped|out\s+for\s+delivery|tracking\s+number|your\s+receipt|payment\s+receipt|invoice\s*#?|\bbilling\s+statement\b|payment\s+(?:received|confirmed)|subscription\s+renewed|renewal\s+quote|账单|电子发票|发票|订单确认|已发货|物流通知|扣款成功|付款成功|续费通知|信用管家)",
    )
    .expect("valid update subject regex")
});

static UPDATE_BODY_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"(?i)(view\s+workflow\s+run|ci\s+workflow\s+run|this\s+is\s+an\s+automated|automatically\s+generated|do\s+not\s+reply\s+to\s+this\s+email|please\s+do\s+not\s+reply|系统自动发送|请勿直接回复|此邮件由系统自动发出|物流通知|电子发票)",
    )
    .expect("valid update body regex")
});

static REPLY_SUBJECT_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"(?i)^\s*(?:re|回复|答复)\s*[:：]").expect("valid reply subject regex")
});

fn split_addr(from_lower: &str) -> Option<(&str, &str)> {
    from_lower.split_once('@')
}

fn has_local_token(local: &str, tokens: &[&str], substrings: &[&str]) -> bool {
    if substrings.iter().any(|s| local.contains(s)) {
        return true;
    }
    local
        .split(['.', '_', '-', '+'])
        .any(|tok| !tok.is_empty() && tokens.contains(&tok))
}

fn has_domain_hint(domain: &str, hints: &[&str]) -> bool {
    hints
        .iter()
        .any(|h| domain == *h || domain.starts_with(h) || domain.ends_with(h))
}

pub fn classify_message(input: &TriageInput<'_>) -> TriageResult {
    // 1. Security / OTP messages MUST remain Primary so verification codes are never hidden.
    if input.has_otp
        || SECURITY_OTP_RE.is_match(input.subject)
        || SECURITY_OTP_RE.is_match(input.text_body)
        || crate::otp::has_security_otp_intent(
            input.subject,
            input.text_body,
            input.html_body,
            input.from_addr,
        )
    {
        return TriageResult {
            category: MailCategory::Primary,
            confidence: TriageConfidence::High,
        };
    }

    let from_lower = input.from_addr.trim().to_ascii_lowercase();
    if let Some(own) = input.own_account_addr {
        let own_lower = own.trim().to_ascii_lowercase();
        if !own_lower.is_empty() && from_lower == own_lower {
            return TriageResult {
                category: MailCategory::Primary,
                confidence: TriageConfidence::High,
            };
        }
    }

    let (local, domain) = split_addr(&from_lower).unwrap_or(("", ""));
    let from_name = input.from_name.map(str::trim).unwrap_or("");
    let subject = input.subject.trim();
    let body = input.text_body;
    let html = input.html_body.unwrap_or("");

    let is_promo_sender = has_local_token(local, PROMO_LOCAL_TOKENS, PROMO_LOCAL_SUBSTRINGS)
        || has_domain_hint(domain, PROMO_DOMAIN_HINTS);
    let is_newsletter_sender = has_local_token(local, NEWSLETTER_LOCAL_TOKENS, &[])
        || has_domain_hint(domain, NEWSLETTER_DOMAIN_HINTS)
        || (!from_name.is_empty() && NEWSLETTER_SENDER_NAME_RE.is_match(from_name));
    let is_update_sender = has_local_token(local, UPDATE_LOCAL_TOKENS, UPDATE_LOCAL_SUBSTRINGS)
        || has_domain_hint(domain, UPDATE_DOMAIN_HINTS);

    let has_promo_subject = PROMO_SUBJECT_RE.is_match(subject);
    let has_promo_body = PROMO_BODY_RE.is_match(body) || PROMO_BODY_RE.is_match(html);
    let has_newsletter_subject = NEWSLETTER_SUBJECT_RE.is_match(subject);
    let has_update_subject = UPDATE_SUBJECT_RE.is_match(subject);
    let has_update_body = UPDATE_BODY_RE.is_match(body);
    let has_unsubscribe = input.has_list_unsubscribe
        || UNSUBSCRIBE_BODY_RE.is_match(body)
        || UNSUBSCRIBE_BODY_RE.is_match(html);

    // 2. Direct human reply thread without automated/promo/newsletter signals -> Primary
    let is_reply_thread = input
        .in_reply_to
        .map(str::trim)
        .is_some_and(|s| !s.is_empty())
        || REPLY_SUBJECT_RE.is_match(subject);
    if is_reply_thread
        && !is_promo_sender
        && !is_newsletter_sender
        && !is_update_sender
        && !has_promo_subject
        && !has_unsubscribe
    {
        return TriageResult {
            category: MailCategory::Primary,
            confidence: TriageConfidence::High,
        };
    }

    // 3. Promotions (strong marketing/discount/coupon signals)
    if (is_promo_sender && (has_promo_subject || has_promo_body))
        || (has_promo_subject
            && !has_update_subject
            && (has_promo_body || has_unsubscribe || !has_newsletter_subject))
    {
        return TriageResult {
            category: MailCategory::Promotions,
            confidence: TriageConfidence::High,
        };
    }

    // 4. Newsletters (digests, weekly issues, editorial mailing lists)
    if !has_update_subject
        && ((is_newsletter_sender
            && (has_newsletter_subject || has_unsubscribe || !is_update_sender))
            || (has_newsletter_subject && (has_unsubscribe || input.is_automated_header))
            || has_newsletter_subject)
    {
        return TriageResult {
            category: MailCategory::Newsletters,
            confidence: if is_newsletter_sender || has_unsubscribe {
                TriageConfidence::High
            } else {
                TriageConfidence::Low
            },
        };
    }

    // 5. Transactional & CI Updates (receipts, invoices, shipping, CI/system notifications)
    if has_update_subject
        || (is_update_sender && has_update_body)
        || (is_update_sender && !has_promo_body)
    {
        return TriageResult {
            category: MailCategory::Updates,
            confidence: if has_update_subject || is_update_sender {
                TriageConfidence::High
            } else {
                TriageConfidence::Low
            },
        };
    }

    // 6. Lower-confidence marketing / bulk fallbacks
    if is_promo_sender || (has_promo_body && has_unsubscribe) {
        return TriageResult {
            category: MailCategory::Promotions,
            confidence: TriageConfidence::Low,
        };
    }

    if has_unsubscribe || input.is_automated_header {
        return TriageResult {
            category: MailCategory::Newsletters,
            confidence: TriageConfidence::Low,
        };
    }

    if input.to_count > 5 && has_update_body {
        return TriageResult {
            category: MailCategory::Updates,
            confidence: TriageConfidence::Low,
        };
    }

    // 7. Default to Primary (human conversations)
    TriageResult {
        category: MailCategory::Primary,
        confidence: TriageConfidence::High,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn base_input<'a>() -> TriageInput<'a> {
        TriageInput {
            has_otp: false,
            is_automated_header: false,
            has_list_unsubscribe: false,
            from_addr: "alex@example.com",
            from_name: Some("Alex Chen"),
            own_account_addr: Some("me@gmail.com"),
            subject: "Quick question",
            text_body: "Hey, can you confirm tomorrow's time?",
            html_body: None,
            in_reply_to: None,
            to_count: 1,
        }
    }

    #[test]
    fn classifies_en_and_zh_promotions() {
        let amazon = TriageInput {
            from_addr: "store-news@amazon.com",
            from_name: Some("Amazon.com"),
            subject: "Your go-to brands are on Amazon — Save 30% off today",
            text_body: "Limited-time flash sale! Shop now and stock up on deals. Unsubscribe anytime.",
            has_list_unsubscribe: true,
            ..base_input()
        };
        assert_eq!(classify_message(&amazon).category, MailCategory::Promotions);

        let navicat = TriageInput {
            from_addr: "sales@navicat.com.cn",
            from_name: Some("Navicat"),
            subject: "Navicat 年末感恩活动预告｜永久授权新购 7 折火热开启",
            text_body: "限时优惠大促，立减 300 元，立即抢购！如不想再收到此类邮件请退订。",
            ..base_input()
        };
        assert_eq!(
            classify_message(&navicat).category,
            MailCategory::Promotions
        );

        let coupon = TriageInput {
            from_addr: "offers@marketing.brand.io",
            from_name: Some("Brand Store"),
            subject: "Exclusive Offer: 40% OFF your next order with promo code SAVE40",
            text_body: "Use coupon SAVE40 at checkout before the sale ends tonight.",
            ..base_input()
        };
        assert_eq!(classify_message(&coupon).category, MailCategory::Promotions);
    }

    #[test]
    fn classifies_en_and_zh_newsletters() {
        let craft = TriageInput {
            from_addr: "digest@designweekly.io",
            from_name: Some("Interface Craft Weekly"),
            subject: "Interface Craft #148 — Designing Fluid Native macOS Apps",
            text_body: "This week we explore why critically damped springs matter.",
            ..base_input()
        };
        assert_eq!(classify_message(&craft).category, MailCategory::Newsletters);

        let substack = TriageInput {
            from_addr: "author@substack.com",
            from_name: Some("Systems Weekly"),
            subject: "Issue #42: Lock-free queues in Rust",
            text_body: "Read in browser. Click here to unsubscribe from this newsletter.",
            has_list_unsubscribe: true,
            ..base_input()
        };
        assert_eq!(
            classify_message(&substack).category,
            MailCategory::Newsletters
        );

        let zh_weekly = TriageInput {
            from_addr: "newsletter@ruanyf.com",
            from_name: Some("科技爱好者周刊"),
            subject: "科技爱好者周刊（第 320 期）：每周精选",
            text_body: "本期每周精选内容已更新，不想再收到请取消订阅。",
            ..base_input()
        };
        assert_eq!(
            classify_message(&zh_weekly).category,
            MailCategory::Newsletters
        );
    }

    #[test]
    fn classifies_transactional_and_ci_updates() {
        let github_ci = TriageInput {
            from_addr: "notifications@github.com",
            from_name: Some("GitHub Actions"),
            subject: "[Jiabinone/plume-mail] Run failed: CI - main (3a8b21c)",
            text_body: "CI workflow run failed. View workflow run: https://github.com/...",
            ..base_input()
        };
        assert_eq!(classify_message(&github_ci).category, MailCategory::Updates);

        let receipt = TriageInput {
            from_addr: "billing@cloudops.io",
            from_name: Some("CloudOps Billing"),
            subject: "Invoice #2026-0412 — Payment Receipt",
            text_body: "Thank you for your payment. Your invoice is attached.",
            ..base_input()
        };
        assert_eq!(classify_message(&receipt).category, MailCategory::Updates);

        let zh_shipping = TriageInput {
            from_addr: "noreply@jd.com",
            from_name: Some("京东物流通知"),
            subject: "您的订单已发货，电子发票已开具",
            text_body: "尊敬的用户，您的包裹已发出，可点击查看物流通知与电子发票。",
            ..base_input()
        };
        assert_eq!(
            classify_message(&zh_shipping).category,
            MailCategory::Updates
        );
    }

    #[test]
    fn keeps_human_and_otp_security_emails_in_primary() {
        // OTP email even from noreply@ or promo-like sender MUST stay Primary
        let gh_otp = TriageInput {
            has_otp: true,
            from_addr: "noreply@github.com",
            from_name: Some("GitHub"),
            subject: "[GitHub] Please verify your device",
            text_body: "Verification code: 482910. Expires in 15 minutes.",
            ..base_input()
        };
        let res = classify_message(&gh_otp);
        assert_eq!(res.category, MailCategory::Primary);
        assert_eq!(res.confidence, TriageConfidence::High);

        // Chinese security / verification email without explicit has_otp flag
        let aliyun_sec = TriageInput {
            from_addr: "security@notice.aliyun.com",
            from_name: Some("阿里云安全中心"),
            subject: "【阿里云】登录验证码通知",
            text_body: "您的登录验证码为：739204，5分钟内有效。",
            ..base_input()
        };
        assert_eq!(
            classify_message(&aliyun_sec).category,
            MailCategory::Primary
        );

        // Genuine human thread
        let human = TriageInput {
            from_addr: "zhiyao.lin@studio.example.com",
            from_name: Some("林知遥"),
            subject: "Re: Plume macOS 原生客户端视觉与交互定稿评审",
            text_body: "方便的话今天下午 4 点前回复确认一下？",
            in_reply_to: Some("<design-review-2@studio.example.com>"),
            ..base_input()
        };
        assert_eq!(classify_message(&human).category, MailCategory::Primary);

        // Direct personal question
        let alex = TriageInput {
            from_addr: "alex.chen@gmail.com",
            from_name: Some("Alex Chen"),
            subject: "周末徒步 + 咖啡路线确认",
            text_body: "周六上午 9 点出发来得及吗？",
            ..base_input()
        };
        assert_eq!(classify_message(&alex).category, MailCategory::Primary);
    }

    #[test]
    fn protects_magic_link_and_security_body_with_unsubscribe_footer() {
        let magic_link = TriageInput {
            from_addr: "auth@acme.com",
            from_name: Some("Acme"),
            subject: "Your Acme sign-in request",
            text_body: "Click this magic link to access your workspace. Unsubscribe from notifications.",
            has_list_unsubscribe: true,
            ..base_input()
        };
        assert_eq!(
            classify_message(&magic_link).category,
            MailCategory::Primary
        );

        let zh_login = TriageInput {
            from_addr: "security@acme.cn",
            from_name: Some("Acme 账号中心"),
            subject: "账号通知",
            text_body: "检测到新设备登录，请点击链接进行登录确认。如不想再收到请退订。",
            ..base_input()
        };
        assert_eq!(classify_message(&zh_login).category, MailCategory::Primary);

        // Non-OTP operational notice from security@/auth@ must stay Updates, never Newsletters
        let sec_notice = TriageInput {
            from_addr: "security@acme.com",
            from_name: Some("Acme Security"),
            subject: "API token created in your workspace",
            text_body: "A new personal access token was generated. Manage your email preferences.",
            has_list_unsubscribe: true,
            ..base_input()
        };
        assert_eq!(
            classify_message(&sec_notice).category,
            MailCategory::Updates
        );
    }

    #[test]
    fn keeps_receipt_mentioning_discount_in_updates() {
        let en_receipt = TriageInput {
            from_addr: "orders@shop.example.com",
            from_name: Some("Example Store"),
            subject: "Order Confirmation #4821 — 10% off discount applied",
            text_body: "Thank you for your purchase. Your receipt is attached. Unsubscribe anytime.",
            has_list_unsubscribe: true,
            ..base_input()
        };
        assert_eq!(
            classify_message(&en_receipt).category,
            MailCategory::Updates
        );

        let zh_receipt = TriageInput {
            from_addr: "noreply@store.example.cn",
            from_name: Some("示例商城"),
            subject: "订单确认：已享会员优惠立减",
            text_body: "您的订单已支付成功，电子发票将稍后发送。取消订阅请点击此处。",
            has_list_unsubscribe: true,
            ..base_input()
        };
        assert_eq!(
            classify_message(&zh_receipt).category,
            MailCategory::Updates
        );
    }

    #[test]
    fn keeps_microsoft_chinese_security_code_in_primary_and_card_auth_in_updates() {
        let ms_code = TriageInput {
            from_addr: "account-security-noreply@accountprotection.microsoft.com",
            from_name: Some("Microsoft 帐户团队"),
            subject: "个人 Microsoft 帐户安全代码",
            text_body: "请对个人 Microsoft 帐户 fj**c@hotmail.com 使用以下安全代码。\n\n安全代码: 527695",
            has_otp: false,
            is_automated_header: true,
            ..base_input()
        };
        assert_eq!(classify_message(&ms_code).category, MailCategory::Primary);

        let card_auth = TriageInput {
            from_addr: "notify@worldfirst.com",
            from_name: Some("WorldFirst"),
            subject: "万里付卡 World Card 授权成功通知",
            text_body: "400 976 6666 尊敬的万里付卡 (WorldFirst) 用户：您尾号 2205 的万里付卡 World Card 授权成功。",
            has_otp: false,
            is_automated_header: true,
            ..base_input()
        };
        assert_eq!(classify_message(&card_auth).category, MailCategory::Updates);
    }
}
