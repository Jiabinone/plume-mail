use crate::types::{AccountColor, AccountProtocol, ProviderPreset};

pub fn provider_presets() -> Vec<ProviderPreset> {
    vec![
        ProviderPreset {
            id: "gmail".to_owned(),
            name: "Gmail / Google Workspace".to_owned(),
            domains: vec!["gmail.com".to_owned(), "googlemail.com".to_owned()],
            protocol: AccountProtocol::ImapSmtp,
            imap_host: Some("imap.gmail.com".to_owned()),
            imap_port: Some(993),
            imap_tls: true,
            smtp_host: Some("smtp.gmail.com".to_owned()),
            smtp_port: Some(465),
            smtp_tls: true,
            smtp_starttls: false,
            supports_oauth2: true,
            oauth_provider: Some("google".to_owned()),
            auth_hint: "推荐使用 Google OAuth2 或应用专用密码（App Password）".to_owned(),
            suggested_color: AccountColor::Blue,
        },
        ProviderPreset {
            id: "outlook".to_owned(),
            name: "Outlook / Microsoft 365".to_owned(),
            domains: vec![
                "outlook.com".to_owned(),
                "hotmail.com".to_owned(),
                "live.com".to_owned(),
            ],
            protocol: AccountProtocol::MicrosoftGraph,
            imap_host: Some("outlook.office365.com".to_owned()),
            imap_port: Some(993),
            imap_tls: true,
            smtp_host: Some("smtp.office365.com".to_owned()),
            smtp_port: Some(587),
            smtp_tls: false,
            smtp_starttls: true,
            supports_oauth2: true,
            oauth_provider: Some("microsoft".to_owned()),
            auth_hint: "推荐使用 Microsoft OAuth2 (Graph API 或 XOAUTH2)".to_owned(),
            suggested_color: AccountColor::Indigo,
        },
        ProviderPreset {
            id: "icloud".to_owned(),
            name: "苹果邮箱 (iCloud)".to_owned(),
            domains: vec![
                "icloud.com".to_owned(),
                "me.com".to_owned(),
                "mac.com".to_owned(),
            ],
            protocol: AccountProtocol::ImapSmtp,
            imap_host: Some("imap.mail.me.com".to_owned()),
            imap_port: Some(993),
            imap_tls: true,
            smtp_host: Some("smtp.mail.me.com".to_owned()),
            smtp_port: Some(587),
            smtp_tls: false,
            smtp_starttls: true,
            supports_oauth2: false,
            oauth_provider: None,
            auth_hint: "在 appleid.apple.com 生成 App 专用密码".to_owned(),
            suggested_color: AccountColor::Teal,
        },
        ProviderPreset {
            id: "qq".to_owned(),
            name: "QQ 邮箱".to_owned(),
            domains: vec!["qq.com".to_owned(), "foxmail.com".to_owned()],
            protocol: AccountProtocol::ImapSmtp,
            imap_host: Some("imap.qq.com".to_owned()),
            imap_port: Some(993),
            imap_tls: true,
            smtp_host: Some("smtp.qq.com".to_owned()),
            smtp_port: Some(465),
            smtp_tls: true,
            smtp_starttls: false,
            supports_oauth2: false,
            oauth_provider: None,
            auth_hint: "在 QQ 邮箱设置 -> 账户 -> 开启 IMAP/SMTP 并生成授权码".to_owned(),
            suggested_color: AccountColor::Green,
        },
        ProviderPreset {
            id: "exmail".to_owned(),
            name: "腾讯企业邮箱".to_owned(),
            domains: vec!["exmail.qq.com".to_owned()],
            protocol: AccountProtocol::ImapSmtp,
            imap_host: Some("imap.exmail.qq.com".to_owned()),
            imap_port: Some(993),
            imap_tls: true,
            smtp_host: Some("smtp.exmail.qq.com".to_owned()),
            smtp_port: Some(465),
            smtp_tls: true,
            smtp_starttls: false,
            supports_oauth2: false,
            oauth_provider: None,
            auth_hint: "在腾讯企业邮箱设置 -> 收发信设置中开启 IMAP/SMTP；若开启安全登录需使用客户端专用密码".to_owned(),
            suggested_color: AccountColor::Blue,
        },
        ProviderPreset {
            id: "linuxdo".to_owned(),
            name: "LINUX DO 邮箱".to_owned(),
            domains: vec!["linux.do".to_owned()],
            protocol: AccountProtocol::ImapSmtp,
            imap_host: Some("mail.linux.do".to_owned()),
            imap_port: Some(993),
            imap_tls: true,
            smtp_host: Some("mail.linux.do".to_owned()),
            smtp_port: Some(465),
            smtp_tls: true,
            smtp_starttls: false,
            supports_oauth2: false,
            oauth_provider: None,
            auth_hint: "使用完整的 @linux.do 邮箱地址与邮箱密码（mail.linux.do，IMAP 993 / SMTP 465 SSL）".to_owned(),
            suggested_color: AccountColor::Amber,
        },
        ProviderPreset {
            id: "netease163".to_owned(),
            name: "网易 163 邮箱".to_owned(),
            domains: vec!["163.com".to_owned()],
            protocol: AccountProtocol::ImapSmtp,
            imap_host: Some("imap.163.com".to_owned()),
            imap_port: Some(993),
            imap_tls: true,
            smtp_host: Some("smtp.163.com".to_owned()),
            smtp_port: Some(465),
            smtp_tls: true,
            smtp_starttls: false,
            supports_oauth2: false,
            oauth_provider: None,
            auth_hint: "在 163 邮箱设置 -> POP3/SMTP/IMAP 中开启并获取客户端授权密码".to_owned(),
            suggested_color: AccountColor::Orange,
        },
        ProviderPreset {
            id: "netease126".to_owned(),
            name: "网易 126 邮箱".to_owned(),
            domains: vec!["126.com".to_owned()],
            protocol: AccountProtocol::ImapSmtp,
            imap_host: Some("imap.126.com".to_owned()),
            imap_port: Some(993),
            imap_tls: true,
            smtp_host: Some("smtp.126.com".to_owned()),
            smtp_port: Some(465),
            smtp_tls: true,
            smtp_starttls: false,
            supports_oauth2: false,
            oauth_provider: None,
            auth_hint: "在 126 邮箱设置 -> POP3/SMTP/IMAP 中获取客户端授权密码".to_owned(),
            suggested_color: AccountColor::Amber,
        },
        ProviderPreset {
            id: "alimail".to_owned(),
            name: "阿里企业邮箱".to_owned(),
            domains: vec!["aliyun.com".to_owned()],
            protocol: AccountProtocol::ImapSmtp,
            imap_host: Some("imap.qiye.aliyun.com".to_owned()),
            imap_port: Some(993),
            imap_tls: true,
            smtp_host: Some("smtp.qiye.aliyun.com".to_owned()),
            smtp_port: Some(465),
            smtp_tls: true,
            smtp_starttls: false,
            supports_oauth2: false,
            oauth_provider: None,
            auth_hint: "使用企业邮箱账号与安全密码（支持直连，无需代理）".to_owned(),
            suggested_color: AccountColor::Purple,
        },
        ProviderPreset {
            id: "fastmail".to_owned(),
            name: "Fastmail (JMAP / IMAP)".to_owned(),
            domains: vec!["fastmail.com".to_owned(), "fastmail.fm".to_owned()],
            protocol: AccountProtocol::Jmap,
            imap_host: Some("imap.fastmail.com".to_owned()),
            imap_port: Some(993),
            imap_tls: true,
            smtp_host: Some("smtp.fastmail.com".to_owned()),
            smtp_port: Some(465),
            smtp_tls: true,
            smtp_starttls: false,
            supports_oauth2: false,
            oauth_provider: None,
            auth_hint: "支持 JMAP API Token 或 IMAP 应用密码".to_owned(),
            suggested_color: AccountColor::Pink,
        },
        ProviderPreset {
            id: "custom".to_owned(),
            name: "自定义 IMAP / SMTP / JMAP".to_owned(),
            domains: vec![],
            protocol: AccountProtocol::ImapSmtp,
            imap_host: None,
            imap_port: Some(993),
            imap_tls: true,
            smtp_host: None,
            smtp_port: Some(465),
            smtp_tls: true,
            smtp_starttls: false,
            supports_oauth2: false,
            oauth_provider: None,
            auth_hint: "填写自定义邮件服务器主机与端口".to_owned(),
            suggested_color: AccountColor::Blue,
        },
    ]
}

pub fn preset_by_id(id: &str) -> Option<ProviderPreset> {
    provider_presets().into_iter().find(|p| p.id == id)
}

pub fn detect_preset_for_email(address: &str) -> Option<ProviderPreset> {
    let domain = address.rsplit('@').next()?.trim().to_ascii_lowercase();
    provider_presets()
        .into_iter()
        .find(|p| p.domains.iter().any(|d| d == &domain))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn includes_exmail_linuxdo_and_apple_mail_presets() {
        let exmail = preset_by_id("exmail").expect("exmail preset");
        assert_eq!(exmail.imap_host.as_deref(), Some("imap.exmail.qq.com"));
        assert_eq!(exmail.smtp_host.as_deref(), Some("smtp.exmail.qq.com"));

        let linuxdo = preset_by_id("linuxdo").expect("linuxdo preset");
        assert_eq!(linuxdo.imap_host.as_deref(), Some("mail.linux.do"));
        assert_eq!(linuxdo.smtp_host.as_deref(), Some("mail.linux.do"));
        assert_eq!(
            detect_preset_for_email("user@linux.do").map(|p| p.id),
            Some("linuxdo".to_owned())
        );

        let apple = preset_by_id("icloud").expect("icloud preset");
        assert_eq!(apple.name, "苹果邮箱 (iCloud)");
        assert_eq!(
            detect_preset_for_email("user@icloud.com").map(|p| p.id),
            Some("icloud".to_owned())
        );
    }
}
