use regex::Regex;
use std::sync::LazyLock;

#[derive(Debug, Clone)]
pub struct NeedsReplyInput<'a> {
    pub is_inbox: bool,
    pub is_read: bool,
    pub has_otp: bool,
    pub is_automated_header: bool,
    pub from_addr: &'a str,
    pub from_name: Option<&'a str>,
    pub own_account_addr: Option<&'a str>,
    pub subject: &'a str,
    pub text_body: &'a str,
    pub html_body: Option<&'a str>,
    pub in_reply_to: Option<&'a str>,
    pub to_count: usize,
}

const AUTOMATED_LOCAL_TOKENS: &[&str] = &[
    "noreply",
    "donotreply",
    "notifications",
    "notification",
    "notify",
    "newsletter",
    "newsletters",
    "news",
    "marketing",
    "promo",
    "promotions",
    "promotion",
    "deals",
    "deal",
    "offers",
    "offer",
    "store",
    "shop",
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
    "digest",
    "alert",
    "alerts",
    "security",
    "mailer",
    "postmaster",
    "daemon",
    "bounce",
    "bounces",
    "automated",
    "auto",
    "robot",
    "bot",
    "ci",
    "builds",
    "build",
    "system",
    "service",
    "services",
    "support",
    "helpdesk",
    "feedback",
    "survey",
    "announcements",
    "announcement",
    "member",
    "membership",
    "account",
    "accounts",
    "verify",
    "verification",
    "auth",
    "login",
    "signin",
    "edm",
    "campaign",
    "kefu",
    "notice",
    "activity",
    "events",
    "sales",
    "editor",
    "editorial",
];

const AUTOMATED_LOCAL_SUBSTRINGS: &[&str] = &[
    "no-reply",
    "no_reply",
    "do-not-reply",
    "do_not_reply",
    "store-news",
    "auto-confirm",
    "mailer-daemon",
    "github-actions",
    "account-security",
];

const AUTOMATED_DOMAIN_HINTS: &[&str] = &[
    "notifications.github.com",
    "announcements.",
    "communication.",
    "communications.",
    "newsletter.",
    "marketing.",
    "promo.",
    "edm.",
    "mkt.",
    "bounce.",
    "mailer.",
    "notify.",
    "alerts.",
    "mailchimp.com",
    "sendgrid.net",
    "amazonses.com",
];

static AUTOMATED_SUBJECT_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"(?i)(run\s+failed:|workflow\s+run|build\s+failed|pipeline\s+failed|dependabot|security\s+alert|action\s+required:|order\s+confirm|your\s+order|shipment|your\s+receipt|invoice\s*#|verification\s+code|security\s+code|app[- ]specific\s+password|app\s*专用密码|登录安全|安全提醒|登录信息警报|登录警报|异常登录|新登录|新设备登录|sign[- ]?in\s+alert|login\s+alert|new\s+sign[- ]?in|new\s+login|unrecognized\s+device|suspicious\s+sign[- ]?in|使用条款|服务条款|服务协议|隐私政策|隐私声明|terms\s+of\s+(?:service|use)|privacy\s+(?:policy|statement)|user\s+agreement|legal\s+update|policy\s+update|账单|电子发票|验证码|动态密码|优惠|促销|折扣|大促|感恩活动|年终|限时|立即抢购|每周精选|每日信用管家|your\s+go-to\s+brands|\bnewsletter\b|\bdigest\b|\bweekly\b|\bissue\s*#\d+)",
    )
    .expect("valid automated subject regex")
});

static AUTOMATED_BODY_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"(?i)(\bunsubscribe\b|manage\s+(?:your\s+)?(?:email\s+)?preferences|manage\s+notifications|email\s+preferences|view\s+(?:this\s+email\s+)?in\s+(?:your\s+)?browser|opt[- ]out|you\s+are\s+receiving\s+this\s+email\s+because|you\s+received\s+this\s+email\s+because|please\s+do\s+not\s+reply|do\s+not\s+reply\s+to\s+this\s+email|this\s+is\s+an\s+automated|automatically\s+generated|unmonitored|mailbox\s+is\s+not\s+monitored|replies\s+to\s+this\s+email\s+are\s+not|view\s+workflow\s+run|ci\s+workflow\s+run|退订|取消订阅|不想再收到|系统自动发送|请勿直接回复|此邮件由系统自动发出|退订此邮件|此电子邮件由未受监控的邮箱发送|未受监控的邮箱|您之所以会收到此邮件|你之所以会收到此邮件|您收到此邮件是因为|可忽视此电子邮件|可以忽略此邮件|不认识此设备|如非本人操作|如果你并未操作|if\s+you\s+(?:did\s+not|didn['’]t)\s+(?:make|initiate|recognize|request|sign\s+in)|if\s+this\s+(?:was\s+not|wasn['’]t)\s+you)",
    )
    .expect("valid automated body regex")
});

static AUTOMATED_SENDER_NAME_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"(?i)(安全管家|安全中心|账单|客服|通知|团队|官方|weekly|newsletter|digest|no[- ]?reply|notifications?|amazon\.com|github\s+actions)",
    )
    .expect("valid automated sender name regex")
});

static REPLY_SUBJECT_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"(?i)^\s*(?:re|回复|答复)\s*[:：]").expect("valid reply subject regex")
});

static HUMAN_QUESTION_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
        r"(?i)([?？]|请问|请回复|请确认|麻烦|能否|方便|可以吗|如何|怎么|什么时候|收到请|来得及吗|行不行|怎么样|let\s+me\s+know|please\s+reply|please\s+confirm|could\s+you|can\s+you|would\s+you|what\s+do\s+you\s+think|are\s+you\s+available|when\s+can|thoughts\?|rsvp|follow\s*up|following\s+up)",
    )
    .expect("valid human question regex")
});

static URL_RE: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r"https?://").expect("valid url regex"));

static URL_TOKEN_RE: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r"(?i)(?:https?://|mailto:)\S+").expect("valid url token regex"));

pub fn should_mark_needs_reply(input: &NeedsReplyInput<'_>) -> bool {
    if !input.is_inbox || input.is_read || input.has_otp || input.is_automated_header {
        return false;
    }

    let from_lower = input.from_addr.trim().to_ascii_lowercase();
    if from_lower.is_empty() {
        return false;
    }

    // Never mark emails sent by our own account address as needing a reply.
    if let Some(own) = input.own_account_addr {
        let own_lower = own.trim().to_ascii_lowercase();
        if !own_lower.is_empty() && from_lower == own_lower {
            return false;
        }
    }

    if is_automated_sender(&from_lower, input.from_name) {
        return false;
    }

    let subject = input.subject.trim();
    if AUTOMATED_SUBJECT_RE.is_match(subject) {
        return false;
    }

    if AUTOMATED_BODY_RE.is_match(input.text_body) {
        return false;
    }
    if let Some(html) = input.html_body
        && AUTOMATED_BODY_RE.is_match(html)
    {
        return false;
    }

    // Large broadcasts (many recipients) without an explicit direct question or thread reply.
    let is_reply_thread = input
        .in_reply_to
        .map(str::trim)
        .is_some_and(|s| !s.is_empty())
        || REPLY_SUBJECT_RE.is_match(subject);
    let body_without_urls = URL_TOKEN_RE.replace_all(input.text_body, " ");
    let has_question_or_request =
        HUMAN_QUESTION_RE.is_match(subject) || HUMAN_QUESTION_RE.is_match(&body_without_urls);

    if input.to_count > 5 && !is_reply_thread && !has_question_or_request {
        return false;
    }

    // Require a positive human conversation / reply signal (strict precision).
    if is_reply_thread || has_question_or_request {
        return true;
    }

    // Short direct personal email (few recipients, concise text, minimal links).
    let body_trimmed = input.text_body.trim();
    let body_chars = body_trimmed.chars().count();
    let url_count = URL_RE.find_iter(body_trimmed).count();
    input.to_count <= 3 && body_chars > 0 && body_chars <= 800 && url_count <= 1
}

fn is_automated_sender(from_lower: &str, from_name: Option<&str>) -> bool {
    let Some((local, domain)) = from_lower.split_once('@') else {
        return true;
    };

    if AUTOMATED_LOCAL_SUBSTRINGS
        .iter()
        .any(|pat| local.contains(pat))
    {
        return true;
    }

    for token in local.split(['.', '_', '-', '+']) {
        if !token.is_empty() && AUTOMATED_LOCAL_TOKENS.contains(&token) {
            return true;
        }
    }

    if AUTOMATED_DOMAIN_HINTS
        .iter()
        .any(|hint| domain == *hint || domain.starts_with(hint) || domain.ends_with(hint))
    {
        return true;
    }

    if let Some(name) = from_name {
        let trimmed = name.trim();
        if !trimmed.is_empty() && AUTOMATED_SENDER_NAME_RE.is_match(trimmed) {
            return true;
        }
    }

    false
}

#[cfg(test)]
mod tests {
    use super::*;

    fn base_input<'a>() -> NeedsReplyInput<'a> {
        NeedsReplyInput {
            is_inbox: true,
            is_read: false,
            has_otp: false,
            is_automated_header: false,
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
    fn excludes_promotional_ci_and_automated_emails() {
        // 1. Amazon promotional ad
        let amazon = NeedsReplyInput {
            from_addr: "store-news@amazon.com",
            from_name: Some("Amazon.com"),
            subject: "Your go-to brands are on Amazon",
            text_body: "Find everything you're looking for on Amazon https://www.amazon.com/ Stock up today!",
            ..base_input()
        };
        assert!(!should_mark_needs_reply(&amazon));

        // 2. GitHub Actions CI failure (human display name, notifications@github.com)
        let github_ci = NeedsReplyInput {
            from_addr: "notifications@github.com",
            from_name: Some("Liz Nelly"),
            subject: "[Jiabinone/AppCycle] Run failed: CI - main (3a8b21c)",
            text_body: "[Jiabinone/AppCycle] CI workflow run\nRepository: Jiabinone/AppCycle\nView workflow run: https://github.com/...",
            ..base_input()
        };
        assert!(!should_mark_needs_reply(&github_ci));

        // 3. Automated header (List-Unsubscribe / Auto-Submitted / Precedence: bulk)
        let list_header = NeedsReplyInput {
            is_automated_header: true,
            ..base_input()
        };
        assert!(!should_mark_needs_reply(&list_header));

        // 4. Marketing email from personal-looking address with unsubscribe footer
        let newsletter = NeedsReplyInput {
            from_addr: "editor@craftweekly.io",
            from_name: Some("Interface Craft Weekly"),
            subject: "Issue #148: Designing Fluid Motion",
            text_body: "Why springs matter? Read more. Click here to unsubscribe from future emails.",
            ..base_input()
        };
        assert!(!should_mark_needs_reply(&newsletter));

        // 5. Chinese security notice & promotional email
        let netease_sec = NeedsReplyInput {
            from_addr: "service@mail.163.com",
            from_name: Some("网易邮箱安全管家"),
            subject: "登录安全，也能按你的习惯来",
            text_body: "登录安全 也能按你的习惯来 您的邮箱于 2026.12.28 15:45 登录。",
            ..base_input()
        };
        assert!(!should_mark_needs_reply(&netease_sec));

        let navicat_promo = NeedsReplyInput {
            from_addr: "sales@navicat.com.cn",
            from_name: Some("Navicat"),
            subject: "Navicat 年末感恩活动预告｜永久授权新购 7 折火热开启",
            text_body: "限时优惠大促，立即抢购！如不想再收到此类邮件请退订。",
            ..base_input()
        };
        assert!(!should_mark_needs_reply(&navicat_promo));

        // 6. Self-sent, read, OTP, non-inbox
        assert!(!should_mark_needs_reply(&NeedsReplyInput {
            from_addr: "ME@gmail.com",
            ..base_input()
        }));
        assert!(!should_mark_needs_reply(&NeedsReplyInput {
            is_read: true,
            ..base_input()
        }));
        assert!(!should_mark_needs_reply(&NeedsReplyInput {
            has_otp: true,
            ..base_input()
        }));
        assert!(!should_mark_needs_reply(&NeedsReplyInput {
            is_inbox: false,
            ..base_input()
        }));
    }

    #[test]
    fn detects_genuine_human_conversations_and_questions() {
        // 1. Direct Chinese question from a human
        let hike = NeedsReplyInput {
            from_addr: "alex.chen@gmail.com",
            from_name: Some("Alex Chen"),
            subject: "周末徒步 + 咖啡路线确认",
            text_body: "周六上午 9 点出发来得及吗？我们可以在山脚那家手冲馆集合。",
            ..base_input()
        };
        assert!(should_mark_needs_reply(&hike));

        // 2. Ongoing human reply thread (Re: + in_reply_to)
        let thread = NeedsReplyInput {
            from_addr: "lin@studio.design",
            from_name: Some("林知遥"),
            subject: "Re: Plume macOS 原生客户端视觉与交互方案",
            text_body: "三栏毛玻璃和验证码胶囊的质感很克制，附件是更新后的图标规范。",
            in_reply_to: Some("<orig-123@gmail.com>"),
            ..base_input()
        };
        assert!(should_mark_needs_reply(&thread));

        // 3. Direct English request
        let review = NeedsReplyInput {
            from_addr: "sarah@acme.io",
            from_name: Some("Sarah"),
            subject: "Q1 Roadmap Draft",
            text_body: "Hi Jiabin, please let me know if Tuesday afternoon works to walk through the draft.",
            ..base_input()
        };
        assert!(should_mark_needs_reply(&review));

        // 4. Short direct personal message without explicit question mark
        let personal = NeedsReplyInput {
            from_addr: "fjiabinc@qq.com",
            from_name: Some("fjiabinc"),
            subject: "Re: 今天你还好吗",
            text_body: "你好，谢谢关心！今天确实降温了，我这边还好，你也注意保暖。",
            ..base_input()
        };
        assert!(should_mark_needs_reply(&personal));
    }

    #[test]
    fn excludes_large_broadcast_without_direct_question() {
        let broadcast = NeedsReplyInput {
            from_addr: "ceo@company.com",
            from_name: Some("Jane Doe"),
            subject: "Company All-Hands Recap",
            text_body: "Thank you everyone for a great quarter. Here are our Q4 highlights and metrics.",
            to_count: 24,
            ..base_input()
        };
        assert!(!should_mark_needs_reply(&broadcast));
    }

    #[test]
    fn excludes_terms_updates_login_alerts_and_url_query_question_marks() {
        // 1. Microsoft Terms of Service update with ?LinkID= query parameter and unmonitored footer
        let ms_terms = NeedsReplyInput {
            from_addr: "msa@communication.microsoft.com",
            from_name: Some("Microsoft"),
            subject: "使用条款更新",
            text_body: "您好，您之所以会收到此邮件，是因为我们正在更新 Microsoft 服务协议。\n\
                        https://go.microsoft.com/fwlink/?LinkID=2091994&clcid=0x804\n\
                        此电子邮件由未受监控的邮箱发送。",
            ..base_input()
        };
        assert!(!should_mark_needs_reply(&ms_terms));

        // 2. 1Password new device login alert with rhetorical question mark
        let onepass_alert = NeedsReplyInput {
            from_addr: "hello@1password.com",
            from_name: Some("1Password"),
            subject: "新 1Password 登录信息警报",
            text_body: "我们注意到您的 1Password 帐户在新设备上有新登录。如果你并未操作，可忽视此电子邮件。\n\
                        不认识此设备？请按照这些步骤立即保护您的帐户：https://support.1password.com/unrecognized-device/",
            ..base_input()
        };
        assert!(!should_mark_needs_reply(&onepass_alert));

        // 3. Generic email whose only '?' is inside a URL query string (with >1 URL so it doesn't hit short-personal fallback)
        let url_only_q = NeedsReplyInput {
            from_addr: "alex@vendor.io",
            from_name: Some("Alex Vendor"),
            subject: "Monthly Product Release Notes",
            text_body: "Read the release notes at https://example.com/page?id=123&ref=email \
                        and docs at https://example.com/docs?v=2.",
            ..base_input()
        };
        assert!(!should_mark_needs_reply(&url_only_q));

        // 4. Genuine human question containing both a URL with '?' and a real question mark
        let human_with_url = NeedsReplyInput {
            from_addr: "alex@example.com",
            from_name: Some("Alex Chen"),
            subject: "Doc link",
            text_body: "Check https://example.com/doc?id=42 and https://example.com/spec?v=1 — does this look right?",
            ..base_input()
        };
        assert!(should_mark_needs_reply(&human_with_url));
    }
}
