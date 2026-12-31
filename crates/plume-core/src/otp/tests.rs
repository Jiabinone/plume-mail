use super::*;

#[test]
fn extracts_diverse_cn_and_en_verification_codes() {
    let cases = vec![
        (
            "GitHub",
            "[GitHub] Please verify your device",
            "Verification code: 482910\nExpires in 15 minutes.",
            "482910",
            Some("GitHub"),
        ),
        (
            "Apple",
            "Verify your Apple Account",
            "Enter this verification code to continue:\n\n839201\n",
            "839201",
            Some("Apple"),
        ),
        (
            "Google",
            "Google Verification Code",
            "Your one-time passcode is 519-284. Valid for 10 minutes.",
            "519284",
            Some("Google"),
        ),
        (
            "阿里云",
            "【阿里云】登录验证码",
            "您的登录验证码为：739204，5分钟内有效，请勿泄露。",
            "739204",
            Some("阿里云"),
        ),
        (
            "微信团队",
            "安全验证",
            "620194 是您的验证码，请在10分钟内完成验证。",
            "620194",
            Some("微信团队"),
        ),
        (
            "AWS",
            "AWS Security Code",
            "Your security code is: 904812",
            "904812",
            Some("AWS"),
        ),
        (
            "Stripe",
            "Your Stripe verification code",
            "Use 741852 as your sign-in code.",
            "741852",
            Some("Stripe"),
        ),
        (
            "Linear",
            "Log in to Linear",
            "Your login code is AB4920.",
            "AB4920",
            Some("Linear"),
        ),
        (
            "Cloudflare",
            "Cloudflare 2FA",
            "Your 2FA OTP: 338190",
            "338190",
            Some("Cloudflare"),
        ),
        (
            "招商银行",
            "【招商银行】动态码通知",
            "您正在进行身份校验，动态码：552109，3分钟内有效。",
            "552109",
            Some("招商银行"),
        ),
        (
            "noreply@openai.com",
            "Your OpenAI code",
            "Enter this temporary verification code:\n\n194827\n\nValid for 20 minutes.",
            "194827",
            Some("Openai"),
        ),
        (
            "Notion",
            "Notion login code",
            "Your passcode: 602918",
            "602918",
            Some("Notion"),
        ),
    ];

    for (sender, subject, body, expected_code, expected_service) in cases {
        let res = extract_verification_code(sender, subject, body)
            .unwrap_or_else(|| panic!("expected OTP for {subject}"));
        assert_eq!(res.code, expected_code, "mismatch for {subject}");
        if let Some(svc) = expected_service {
            assert_eq!(
                res.service.as_deref(),
                Some(svc),
                "service mismatch for {subject}"
            );
        }
    }
}

#[test]
fn extracts_microsoft_chinese_security_code_and_ignores_zip() {
    let input = OtpExtractionInput {
        from_addr: "account-security-noreply@accountprotection.microsoft.com",
        from_name: Some("Microsoft 帐户团队"),
        subject: "个人 Microsoft 帐户安全代码",
        text_body: "Microsoft 帐户\n安全代码\n\n请对个人 Microsoft 帐户 fj**c@hotmail.com 使用以下安全代码。\n\n安全代码: 527695\n\n如果你无法识别个人 Microsoft 帐户 fj**c@hotmail.com，可单击 here，从该帐户删除你的电子邮件地址。\n\n谢谢!\nMicrosoft 帐户团队\n\n隐私声明\nMicrosoft Corporation, One Microsoft Way, Redmond, WA 98052",
        html_body: None,
    };
    let outcome = extract_verification_code_rich(&input);
    let otp = outcome.extracted.expect("expected Microsoft OTP");
    assert_eq!(otp.code, "527695");
    assert_eq!(otp.service.as_deref(), Some("Microsoft 帐户团队"));
    assert!(!outcome.needs_ai_fallback);
}

#[test]
fn extracts_html_only_styled_card_and_split_cells() {
    // 1. HTML-only styled code card with hidden preheader & CSS hex colors
    let html_card = r#"
    <html><head><style>.code { color: #527695; }</style></head>
    <body>
        <div style="display:none">Preheader 111222</div>
        <p>Use this security code to sign in:</p>
        <div style="font-size: 32px; font-weight: 700; letter-spacing: 6px; text-align: center;">849201</div>
        <p>Microsoft Corporation, One Microsoft Way, Redmond, WA 98052</p>
    </body></html>
    "#;
    let out1 = extract_verification_code_rich(&OtpExtractionInput {
        from_addr: "auth@example.com",
        from_name: Some("Example"),
        subject: "Sign-in code",
        text_body: "",
        html_body: Some(html_card),
    });
    assert_eq!(out1.extracted.expect("html card otp").code, "849201");

    // 2. 6-cell HTML table OTP
    let split_cells = r#"
    <html><body>
        <p>您的登录验证代码将在 10 分钟内有效：</p>
        <table><tr>
            <td>5</td><td>2</td><td>7</td><td>6</td><td>9</td><td>5</td>
        </tr></table>
    </body></html>
    "#;
    let out2 = extract_verification_code_rich(&OtpExtractionInput {
        from_addr: "verify@service.cn",
        from_name: Some("Service"),
        subject: "登录验证代码",
        text_body: "",
        html_body: Some(split_cells),
    });
    assert_eq!(out2.extracted.expect("split cell otp").code, "527695");
}

#[test]
fn extracts_google_prefixed_zero_width_and_truncated_preview() {
    // Google G-prefix
    let out_g = extract_verification_code_rich(&OtpExtractionInput {
        from_addr: "no-reply@accounts.google.com",
        from_name: Some("Google"),
        subject: "Google verification",
        text_body: "G-527695 is your Google verification code.",
        html_body: None,
    });
    assert_eq!(out_g.extracted.expect("G-prefix otp").code, "527695");

    // Zero-width space obfuscation + fullwidth colon
    let out_zw = extract_verification_code_rich(&OtpExtractionInput {
        from_addr: "security@corp.com",
        from_name: Some("Corp"),
        subject: "安全代码通知",
        text_body: "安全代码：5\u{200B}2\u{200B}7\u{200B}6\u{200B}9\u{200B}5，5分钟内有效。",
        html_body: None,
    });
    assert_eq!(out_zw.extracted.expect("zero-width otp").code, "527695");

    // Graph truncated body_preview where code only lives in html_body
    let out_graph = extract_verification_code_rich(&OtpExtractionInput {
        from_addr: "account-security-noreply@accountprotection.microsoft.com",
        from_name: Some("Microsoft"),
        subject: "个人 Microsoft 帐户安全代码",
        text_body: "请对个人 Microsoft 帐户 fj**c@hotmail.com 使用以下安全代码...",
        html_body: Some("<p>请使用以下安全代码</p><p><strong>安全代码: 618429</strong></p>"),
    });
    assert_eq!(out_graph.extracted.expect("graph html otp").code, "618429");
}

#[test]
fn extracts_multilingual_verification_codes() {
    let cases = vec![
        (
            "auth@example.jp",
            "認証コードのお知らせ",
            "認証コード: 492817\n10分間有効です。",
            "492817",
        ),
        (
            "security@example.kr",
            "보안 코드 안내",
            "인증번호: 738291",
            "738291",
        ),
        (
            "security@example.de",
            "Ihr Sicherheitscode",
            "Ihr Sicherheitscode lautet: 384920",
            "384920",
        ),
        (
            "security@example.fr",
            "Votre code de vérification",
            "Code de vérification : 918273",
            "918273",
        ),
        (
            "security@example.es",
            "Tu código de seguridad",
            "Tu código de verificación es 647382",
            "647382",
        ),
    ];

    for (from_addr, subject, body, expected) in cases {
        let out = extract_verification_code_rich(&OtpExtractionInput {
            from_addr,
            from_name: None,
            subject,
            text_body: body,
            html_body: None,
        });
        assert_eq!(
            out.extracted
                .unwrap_or_else(|| panic!("expected OTP for {subject}"))
                .code,
            expected
        );
    }
}

#[test]
fn gray_zone_triggers_ai_fallback_without_false_positive() {
    let input = OtpExtractionInput {
        from_addr: "security@unusual-service.io",
        from_name: Some("Unusual"),
        subject: "Account verification required",
        text_body: "We noticed a sign-in attempt. Please enter the secret sequence shown in the image or contact support. Expires in 10 minutes. Ref 99a8b7c6d5",
        html_body: Some("<p>Please verify your login within 10 minutes.</p>"),
    };
    let out = extract_verification_code_rich(&input);
    assert!(out.extracted.is_none());
    assert!(
        out.needs_ai_fallback,
        "expected gray-zone email to request AI fallback (intent={}, best={})",
        out.intent_score, out.best_candidate_score
    );
}

#[test]
fn validate_ai_extracted_otp_prevents_hallucinations() {
    let input = OtpExtractionInput {
        from_addr: "security@example.com",
        from_name: Some("Example"),
        subject: "Login check",
        text_body: "Use 527-695 to continue. Order 987654321.",
        html_body: None,
    };
    // Valid separated token in body
    assert_eq!(
        validate_ai_extracted_otp("527695", &input).as_deref(),
        Some("527695")
    );
    // Hallucinated code not present in email
    assert!(validate_ai_extracted_otp("123456", &input).is_none());
    // Substring of a longer number (987654321) must be rejected by boundary check
    assert!(validate_ai_extracted_otp("987654", &input).is_none());
    // Year must be rejected
    let year_input = OtpExtractionInput {
        from_addr: "a@b.com",
        from_name: None,
        subject: "2026 report",
        text_body: "Year 2026",
        html_body: None,
    };
    assert!(validate_ai_extracted_otp("2026", &year_input).is_none());
}

#[test]
fn rejects_false_positives_and_non_otp_emails() {
    let negatives = vec![
        (
            "billing@stripe.com",
            "Stripe",
            "Your invoice #202612 is ready",
            "Total due: $49.00 on 2026-12-27.",
            None,
        ),
        (
            "noreply@github.com",
            "GitHub",
            "Weekly digest",
            "In 2026 you made 1420 commits across 12 repositories.",
            None,
        ),
        (
            "order@jd.com",
            "JD.com",
            "订单确认通知",
            "您的订单号 98273192 已发货，实付金额 ¥299.00。",
            None,
        ),
        (
            "hello@design.io",
            "Design Newsletter",
            "Color palette tips",
            "Try using #345678 and #123456 for dark mode.",
            None,
        ),
        (
            "billing@acme.com",
            "Acme Billing",
            "Receipt for payment",
            "Invoice 884210 paid. Confirmation of your 2026 subscription.",
            None,
        ),
        (
            "hr@company.com",
            "HR",
            "Meeting tomorrow",
            "Let's meet in room 4021 at 14:30.",
            None,
        ),
        (
            "notify@worldfirst.com",
            "WorldFirst",
            "万里付卡 World Card 授权成功通知",
            "400 976 6666 尊敬的万里付卡 (WorldFirst) 用户：您尾号 2205 的万里付卡 World Card 授权成功。",
            None,
        ),
        (
            "account-security-noreply@accountprotection.microsoft.com",
            "Microsoft 帐户团队",
            "连接到 Microsoft 帐户的新应用",
            "Thunderbird 已连接到 Microsoft 帐户 fj**c@hotmail.com。如果未授予此访问权限，请访问 https://account.live.com/consent/928374 。\n\n隐私声明\nMicrosoft Corporation, One Microsoft Way, Redmond, WA 98052",
            None,
        ),
    ];

    for (from_addr, from_name, subject, body, html) in negatives {
        let res = extract_verification_code_rich(&OtpExtractionInput {
            from_addr,
            from_name: Some(from_name),
            subject,
            text_body: body,
            html_body: html,
        });
        assert!(
            res.extracted.is_none(),
            "unexpected OTP {:?} for {subject}",
            res.extracted
        );
    }
}
