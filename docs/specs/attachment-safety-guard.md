# Spec: 附件安全风险体检与高危打开防护（Attachment Safety Guard & Risk Badges）

## 背景与痛点
Plume Mail 已具备发件人 SPF/DKIM/DMARC 认证盾牌与钓鱼链接拦截，但攻击者最常通过恶意附件绕过文字审查（例如双扩展名 `Invoice.pdf.exe`、Unicode RTLO 字符反转伪装、可执行脚本 `.command`/`.sh`/`.dmg`/`.pkg`、含宏 Office 文档 `.xlsm`/`.docm`、以及 MIME 与真实扩展名不匹配）。当前阅读区附件条与附件中心均直接点击下载并打开，缺乏离线风险提示与高危拦截。

## 目标与范围
1. **纯本地确定性附件风险评估引擎**（`PlumeModels/AttachmentSafetyModels.swift`）：
   - 输入：`filename: String`、`contentType: String`、`sizeBytes: UInt64`；
   - 输出：`AttachmentSafetyReport`，包含 `level: AttachmentRiskLevel`（`.safe` / `.caution` / `.highRisk`）、`findings: [AttachmentRiskFinding]`、`effectiveExtension: String?`、`sanitizedDisplayName: String`（剥离不可见双向控制字符用于安全展示）。
   - 检测规则（100% 离线确定性，零外部依赖）：
     - **High Risk**：
       - Unicode 双向控制字符欺骗（`U+202E` RTLO、`U+202D`、`U+202A`–`U+202C`、`U+2066`–`U+2069`）；
       - 双扩展名伪装（例如文档/图片扩展名后紧跟可执行/脚本/安装包扩展名，如 `.pdf.exe`、`.docx.command`、`.png.scr`）；
       - 可执行程序、脚本与安装包扩展名（`exe`, `scr`, `bat`, `cmd`, `com`, `msi`, `ps1`, `vbs`, `js`, `jse`, `wsf`, `hta`, `lnk`, `jar`, `command`, `sh`, `zsh`, `bash`, `app`, `pkg`, `dmg`, `apk`）；
       - 高危 MIME 类型（`application/x-msdownload`, `application/x-executable`, `application/x-sh`, `application/x-apple-diskimage`, `application/vnd.microsoft.portable-executable`）或 MIME 与扩展名严重冲突（如声称 `application/pdf` 或 `image/*` 实际为 `.html`/`.svg`/可执行类型）。
     - **Caution**：
       - 含宏 Office 文档（`docm`, `xlsm`, `pptm`, `dotm`, `xltm`, `potm`）；
       - 压缩归档或磁盘镜像容器（`zip`, `rar`, `7z`, `tar`, `gz`, `iso`, `img`）；
       - 可包含脚本的独立网页/SVG 附件（`html`, `htm`, `svg`）。
     - **Safe**：常见安全文档、图片、音视频、纯文本等且无上述异常。
2. **阅读区与附件中心统一视觉呈现与高危二次拦截**：
   - **独立组件（`AttachmentSafetyView.swift`）**：
     - `AttachmentSafetyBadge`：紧凑盾牌图标徽章（`.highRisk` 红色警示、`.caution` 琥珀色提示、`.safe` 仅在详情卡片显示绿色小盾牌，阅读区附件条对安全附件保持零视觉噪音）；
     - `AttachmentSafetyBannerView`：用于附件中心详情页的安全体检卡片（展示等级、真实扩展名、MIME 与逐条风险说明）；
     - `AttachmentRiskConfirmationAlert`：点击 `.highRisk` 附件打开/预览时触发二次确认弹窗，明确列出风险原因与真实扩展名，提供「取消」与「仍要打开（destructive）」。
   - **阅读区附件条（`MessageDetailView+Controls.swift`）**：为中/高危附件芯片叠加风险徽章与 tooltip 说明；点击 `.highRisk` 附件时先弹确认弹窗，确认后才执行 `downloadAndPreviewAttachment`。
   - **附件中心详情页（`AttachmentsHubView+Detail.swift`）**：在 `attachmentStudioCard` 中展示 `AttachmentSafetyBannerView`，点击 Quick Look 或 Open 时对 `.highRisk` 附件触发同等二次确认拦截。

## 非目标
- 不上传附件至任何云端杀毒 API（坚守 Plume 本地隐私优先原则）；
- 不修改 Rust 后端或 SQLite schema。

## 验收标准
- 单元测试覆盖安全 PDF/PNG、双扩展名、RTLO 欺骗、可执行脚本、宏文档、归档容器、MIME 失配、大小写与尾部空格混淆，以及 EN/ZH L10n 键 100% 对齐；
- `swift test --package-path apple --disable-xctest` 全部通过；
- macOS `--demo` 模式下 Zero-Hijack 浅色英文与深色中文截图通过 `decision-gate ui-qa`。
