# Email Provider Setup Guide

| Provider | Protocol | IMAP | SMTP | Auth & Notes |
| --- | --- | --- | --- | --- |
| **Gmail / Workspace** | IMAP+SMTP / Gmail API | `imap.gmail.com:993` (TLS) | `smtp.gmail.com:465` (TLS) | OAuth2 (`plume auth --provider google`) or App Password. Supports per-account proxy (`socks5h://127.0.0.1:7890`). |
| **Outlook / M365** | Microsoft Graph / IMAP | `outlook.office365.com:993` | `smtp.office365.com:587` (STARTTLS) | OAuth2 (`plume auth --provider microsoft`). |
| **iCloud Mail** | IMAP+SMTP | `imap.mail.me.com:993` | `smtp.mail.me.com:587` (STARTTLS) | Generate App-Specific Password at `appleid.apple.com`. |
| **QQ / Foxmail** | IMAP+SMTP | `imap.qq.com:993` | `smtp.qq.com:465` | Enable IMAP/SMTP in QQ Mail settings and use the generated 16-char auth code. |
| **163 / 126** | IMAP+SMTP | `imap.163.com:993` / `imap.126.com:993` | `smtp.163.com:465` / `smtp.126.com:465` | Use client authorization password. |
| **阿里企业邮箱** | IMAP+SMTP | `imap.qiye.aliyun.com:993` | `smtp.qiye.aliyun.com:465` | Direct connection supported (leave proxy empty). |
| **Fastmail** | JMAP / IMAP | `imap.fastmail.com:993` | `smtp.fastmail.com:465` | JMAP API Token or IMAP App Password. |
