# Plume Mail 自动进化账本 (Evolution Ledger)

## 持续进化与清零成果总览

- **进化分支**：`auto-evolve/20270101`
- **停止原因**：收到人工优雅停机信号 (/tmp/plume-evolve.stop)
- **累计交付**：**83 项**端到端功能，已剥离/黑名单 **0 项**
- **最终 Release 门禁**：✅ 全部通过（cargo fmt + test-all.sh + clippy + build-macos-app.sh --install (Release) 全部通过）

### 1. 全部已交付功能与 Commit 列表
| # | Ticket ID | 功能标题 | Commit | 核心摘要 |
| --- | --- | --- | --- | --- |
| 1 | `inbox-row-hierarchy-01` | 压缩列表标记并突出邮件主题 | `f3ebaae6` | 用现有流式布局合并状态与标签，窄列自动换行，悬浮操作给发件人及主题留出空间。2 项标签边界测试通过。 |
| 2 | `sidebar-account-fit-01` | 让侧栏账号名在窄栏中可辨认 | `dac49660` | 侧栏按可用宽度显示账号，优先保留当前收件箱，溢出列表可滚动并显示完整邮箱。账号排序、空列表与溢出等 4 项定向测试通过。 |
| 3 | `reader-body-first-01` | 为正文保留首屏阅读空间 | `a14a9f67` | 按实际可用高度限制信头与辅助卡片，首屏保留正文并固定风险提示和快捷回复。行动清单默认收起，整行可展开。阅读区、详情工具栏和视图回归共 15 项通过。 |
| 4 | `inbox-filter-fit-01` | 让搜索范围和批量操作在窄列中完整可用 | `16a436a4` | 搜索范围与批量操作按实际宽度换行，常规计数靠右，分类栏空间不足时保留当前计数。新增窄列英文计数回归从 133 点异常高度修到单行，2 项布局测试通过。 |
| 5 | `palette-selection-context-01` | 让命令面板只显示一次所选邮件主题 | `1c630cb0` | 将所选邮件主题或多选数量移到分组标题，去除命令的重复副标题。保留搜索数据、撤销与宏说明，长标题可悬停查看。3 项定向测试通过。 |
| 6 | `outbox-error-disclosure-01` | 精简发件失败提示并按需展开技术详情 | `0284914b` | 失败诊断只在恢复区域按需展开。列表显示简洁的失败数量，切换邮件自动收起详情。3 项诊断文本、空值及双语测试通过。 |
| 7 | `composer-action-fit-01` | 为跟进与定时发送预留操作空间 | `a0f8473d` | 稳定浮层收纳低频工具与定时选择，常用操作和发送保持可见。中英双语实际底栏、密度和本地化测试通过。 |
| 8 | `composer-format-fit-01` | 让小窗写信的格式工具栏完整显示 | `59bb9845` | 写信格式栏按整体宽度收纳次要命令，保留加粗、斜体、链接和预览检查。4 项定向测试覆盖工具可达性、580 至 760 点布局和中英文。 |
| 9 | `related-thread-summary-01` | 给相关会话的主题留出可读空间 | `476976c7` | 折叠摘要只显示数量和第一条有意义的主题，展开后可查看推荐依据及完整会话。长主题与空主题 2 项测试通过。 |
| 10 | `tempmail-alias-toolbar-01` | 让临时邮箱在最窄栏也能生成地址 | `c0569829` | 临时邮箱创建栏在窄列重排有效期、自动复制与生成入口，补齐按钮开关的辅助说明。中英宽窄栏和创建中状态 4 项测试通过。 |
| 11 | `outgoing-row-recipients-01` | 在已发送与草稿列表里优先显示收件人 | `ea8683c4` | 已发送和草稿按收件人显示，多人标注其余人数。空草稿和没有公开收件人的邮件分开提示。6 项对象展示与 2 项标记测试通过。 |
| 12 | `attachment-detail-facts-01` | 让附件类型、大小和来源一眼可辨 | `60f47aa7` | 附件栏显示规范化文件类型，支持原值查询与长类型换行，保留安全判定与来源入口。类型、空值、扩展名及窄栏 5 项测试通过。 |
| 13 | `workspace-switcher-clarity-01` | 切换工作空间后始终显示当前名称 | `f112f61d` | 空间与账号切换分别显示名称，窄栏保留当前工作空间，账号按真实长度布局。隐藏计数时同步处理提示与辅助说明。9 项展示测试通过。 |
| 14 | `search-empty-context-01` | 让无结果的搜索给出可执行的下一步 | `ee7a16e7` | 空结果时提供明确的切换范围按钮，搜索时隐藏无关提醒，保留已启用的筛选入口。普通未选中状态仅展示三个可用快捷键。5 项定向测试通过。 |
| 15 | `palette-shortcut-parity-01` | 让命令面板的快捷键与用户配置一致 | `34cac4b5` | 面板中的快捷键按当前预设和自定义绑定显示，覆盖归档、已读、星标、打印等操作。缺失绑定与还原操作不显示归档键。7 项测试通过。 |
| 16 | `compose-recipient-disclosure-01` | 按需展开抄送和密送，留出写信空间 | `2191b76b` | 抄送和密送可分别展开，含地址时自动显示，切换草稿会刷新展开状态。4 项定向测试通过。 |
| 17 | `quick-reply-target-01` | 快捷回复始终显示真实的回复对象 | `13462b83` | 按实际回复计划显示目标和人数，辅助说明包含完整地址。折叠后转入写信保留回复全部选择。复测 6 项通过。 |
| 18 | `snoozed-queue-fit-01` | 稍后处理列表完整显示时间筛选和操作 | `4c75a099` | 时间筛选和选中邮件的操作在窄栏按需分行，宽栏保持单行。3 项定向布局测试通过，包含长倒计时和中英文大计数。 |
| 19 | `reader-tools-fit-01` | 避免翻译和智能助手遮挡窄窗阅读操作 | `6d877af4` | 按实际占用宽度安排回复、整理和阅读操作，展开工具在窄窗单独一排，摘要和待办可退为带提示图标。8 项测试通过，实测 360、434、620 和 1120 点及中英文。 |
| 20 | `follow-up-radar-fit-01` | 待跟进邮件同时看清期限和操作 | `58962ab4` | 期限、跟进操作按实测宽度分行，延期两天和一周保留直接操作，大计数筛选自动换行。3 项中英文布局与日期测试通过。 |
| 21 | `reader-external-badge-01` | 阅读区明确显示外部参与者提醒 | `1ee2bd2a` | 参与者条优先完整保留外域预警，宽度不足时减少头像和缩短总人数，读屏仍提供两种人数。2 项中英文定向测试通过。 |
| 22 | `workspace-settings-copy-01` | 账户设置直接展示空间与成员数 | `57846eaa` | 简化空间管理与设置卡，单个账户的英文计数在卡片、管理页和提示中保持一致，长名称提供完整提示。10 项定向测试通过。 |
| 23 | `compose-preview-width-01` | 窄窗写信默认留足正文宽度 | `efa512fb` | 编辑器在单栏、分栏间复用，按窗口宽度切换时保留显式选择。仅预览可见时渲染预览，8 项定向测试通过。 |
| 24 | `sync-error-details-01` | 连接设置先显示同步状态和重试时间 | `f0114dcf` | 同步健康与离线队列保留状态、重试次数和操作，服务器报错按条目单独展开。4 项状态和布局测试通过。 |
| 25 | `subscription-visible-selection-01` | 让订阅详情始终对应可见的发件人 | `2d4abd15` | 同步订阅列表高亮、自动定位与详情，排序变化时保留有效选择，普通刷新与多选时不抢回滚动位置。10 个定向状态测试通过。 |
| 26 | `attachment-extract-layout-01` | 窄窗完整展示附件提取结果和操作 | `d62df98c` | 提取结果标题、状态和字符数保留完整内容，窄区操作自动分行。3 项布局测试含中英文 5 个场景通过。 |
| 27 | `rules-settings-priority-01` | 规则设置首屏优先显示已保存规则 | `ae20711c` | 已保存规则优先显示，加载完成而没有规则时自动展开模板；保留手动选择和快捷入口。4 项定向测试与双语资源语法检查通过。 |
| 28 | `reader-result-reveal-01` | 在阅读区直接看到刚请求的摘要或待办 | `2de1de99` | 手动打开智能助手时定位结果开头，生成中更新和自动摘要不抢滚动位置。关闭返回信头，保留隐私提示。16 项阅读区测试通过。 |
| 29 | `ai-settings-hierarchy-01` | AI 设置优先展示助手开关和模型选择 | `2e55647e` | 助手开关和模式位于首组，翻译与 MCP 设置保留。配置 JSON 按需展开，授权提醒独立可见，8 项定向测试通过。 |
| 30 | `privacy-audit-groups-01` | 隐私体检把同一邮件的风险集中呈现 | `fefec277` | 同一邮件、发件人和处置目标的风险归在一起，保留每条证据和原有操作，区分邮件数与风险项数，6 项定向检查通过。 |
| 31 | `otp-row-freshness-01` | 验证码列表明确区分新旧邮件 | `97780069` | 沿用时间分类给验证码胶囊标注新到、近期和较早，旧邮件弱化显示并保留复制动作和辅助说明。4 项定向测试通过。 |
| 32 | `attachment-list-metadata-01` | 让附件列表中的来源和文件日期更易辨认 | `b5ba585c` | 附件搜索提示改为短文案，保留完整搜索范围说明。来源、大小、日期按宽度适配，跨年保留年份。8 项定向测试通过。 |
| 33 | `reader-web-loading-01` | 首封邮件加载时显示阅读进度 | `9b5063aa` | 首封 HTML 邮件加载 250 毫秒后显示原生进度，保留减少动态效果和读屏说明，结束后清理，9 项定向测试通过。 |
| 34 | `subscription-empty-recovery-01` | 订阅搜索无结果时提供恢复入口 | `f33a6b38` | 按搜索或筛选状态提供恢复操作，空列表收起无法使用的选择提示，保留摘要和现有选中项。14 项定向测试通过。 |
| 35 | `provider-privacy-caption-01` | AI 服务地址准确提示本机与局域网范围 | `206f7a19` | 按已配置的脱敏主机名展示请求目标，区分回环与局域网地址，不再承诺零外部流量。10 项定向测试通过。 |
| 36 | `briefing-row-hierarchy-01` | 每日简报让发件人和主题优先可读 | `a78da1a0` | 简报发件人与时间同列，主题独占最多两行。当天只显示时间，跨年补年份，悬停和辅助功能保留完整日期与主题。四项 Swift 测试通过，含中英文和跨年情形。 |
| 37 | `triage-banner-fit-01` | 窄窗分类提示显示分类名称和来源 | `65f2a935` | 复用原生自适应提示，在窄窗给分类来源单独一行，操作组按宽度换行。中英文深浅色四个实际尺寸测量用例通过，保留原有分类与退订条件。 |
| 38 | `reply-queue-selection-01` | 待回复列表打开时看得到正在阅读的邮件 | `8d880738` | 对待回复与按紧急程度排序的列表，仅在首次加载、主动选中或排序筛选改变后按需滚到当前行。普通刷新不重复定位，四项状态测试均通过。 |
| 39 | `thread-timeline-reveal-01` | 展开会话时直接看到邮件时间线 | `2133b033` | 手动和启动参数展开会话时，等待信头布局稳定后再滚到时间线；收起复原之前偏移，滚动或新邮件不重复定位，正文保持独立。信头、时间线和助手结果 3 套 17 项测试通过。 |
| 40 | `draft-reader-recipients-01` | 草稿阅读区明确收件人和缺失信息 | `7878f92f` | 草稿信头优先展示真实主送及抄送，缺主送时给出准确提示，点击可查完整地址，保留账号、空主题兜底和编辑入口。10 项定向测试通过，含原有设置及工具栏窄宽验收。 |
| 41 | `otp-filter-context-01` | 验证码筛选后只显示当前范围内的邮件 | `afa0eb48` | 切到较早分组立即隐藏近期码并核对选择，保留有效单选与多选，失效和多选缩为单封时清空详情，不加载新邮件；复制前还会再次核对分组和码，7 项测试通过。 |
| 42 | `shortcut-chord-guide-01` | 快捷键面板可查双键跳转的第二个键 | `46e2b133` | 面板显示 G 后按 I 的收件箱示例，通过全部按键入口查询 13 个目标。使用快捷键匹配器识别自定义冲突，保留原有键位，6 项定向测试全过。 |
| 43 | `general-settings-navigation-01` | 通用设置直接定位常用分区 | `9da2e1c1` | 通用设置底部新增跳转菜单，包含 12 个分区和回到顶部；窄窗复用紧凑保存提示，操作语义保留完整文案。340 和 559 点宽度测量与分区映射等 8 项通过。 |
| 44 | `list-filter-selection-01` | 本地筛选变化时清除隐藏邮件的操作 | `c2330ea9` | 在待回复、草稿、已发送、稍后、跟进切换分组时复用验证码选择清理，避免隐藏详情、误读和跟进自动回选。含空状态及多选在内的 16 项定向测试通过。 |
| 45 | `insights-report-context-01` | 收件箱洞察显示统计范围和更新时间 | `1c311c74` | 收件箱洞察优先显示真实报告的账号范围、天数和本地更新时间，去掉存储引擎说明和重复指标，切换时丢弃过期结果；15 项定向测试通过。 |
| 46 | `mailbox-filter-accessibility-01` | 让读屏能识别各分组数量和当前选项 | `594f14c0` | 为待回复、草稿和已发送各分组提供真实数值和原生选中标记，保留现有布局与筛选动作。3 项 6 组中英文紧凑布局测试均通过，包含零封与三位数计数。 |
| 47 | `sidebar-selected-folder-01` | 跳转邮箱后侧栏始终看得见当前位置 | `ae6ec16f` | 侧栏快速筛选置顶，跳转时按实测窗口和目标行坐标露出高亮位置，预留渐隐与底栏，手动滚动后不再追踪。含现有布局和账号呈现共 18 项测试通过。 |
| 48 | `search-chip-clarity-01` | 长搜索条件可辨认且能准确移除 | `eb77acd0` | 长地址保留开头与域名，每个条件有可区分的编辑与移除提示，保留原查询内容及账号标识。五项显示测试和双语格式、孤立键检查共 7 项通过。 |
| 49 | `settings-toggle-labels-01` | 让设置开关读出名称和开关状态 | `47e43ac1` | 通用开关和快捷粘贴使用已有双语标题，移除重复文本播报，保留原生状态。离屏测试核对控件、状态与布局，共 10 项通过；完整辅助功能名称待演示核验。 |
| 50 | `keyboard-visible-order-01` | 上一封和下一封按屏幕上的邮件顺序移动 | `fa341d45` | 导航和菜单共用画面实际显示的邮件顺序，保留普通置顶和边界行为，不进入被筛掉的邮件。三套定向测试共 13 项通过，含六类邮箱正反向移动、空分组和过期顺序。 |
| 51 | `empty-mailbox-context-01` | 空邮箱不再提示选择不存在的邮件 | `6620ef90` | 将真正空邮箱、加载、搜索无结果、已有邮件未选中与定时发件分别展示。草稿和收藏等可主动返回收件箱，保留搜索原行为。10 项定向测试通过，合入后将在主仓接入已发布的实际可见行数。 |
| 52 | `specialized-settings-labels-01` | 补全专注、滑动与系统搜索选项的读屏名称 | `db793278` | 专注、完整滑动和 Spotlight 开关沿用双语可见标题，保留提示、状态和禁用条件。离屏 NSSwitch 与通用控件共 5 项用例通过。 |
| 53 | `otp-stable-controls-01` | 切换验证码分组时操作栏保持原位 | `9df6a5c1` | 验证码分组和管理操作固定在快捷码上方，较早组收起快捷码并回收空间。固定窗口顶对齐验证两种栏宽位置相同，空提示和筛选上下文共 9 项通过。 |
| 54 | `subscription-action-priority-01` | 订阅详情将阅读邮件与管理操作区分开 | `a8314ab4` | 最近邮件及其阅读入口移到管理按钮上方。退订、规则和归档可换行，保留原交互。4 项 Swift 测试覆盖窄栏、缺失邮件、已退订和处理中状态。 |
| 55 | `unread-empty-recovery-01` | 未读筛选无结果时可以直接查看全部邮件 | `ca31fd85` | 空未读筛选显示恢复按钮，保留当前邮箱与搜索、局部分组语义。恢复时阻止自动选择首封，避免意外标读。15 项空状态回归通过。 |
| 56 | `lock-settings-controls-01` | 应用锁设置可辨认保护范围和等待时间 | `7d5777a6` | 用可见标题和提示标明应用锁的保护范围与等待时间，保留超时选项禁用逻辑。原生开关、布局、中英名称 5 项通过。 |
| 57 | `sender-profile-identity-01` | 发件人头像和姓名提供一个清晰的读屏入口 | `f167ee94` | 名片保留头像与姓名鼠标入口，辅助功能只暴露一个带姓名、地址和操作提示的按钮。文本悬停显示完整身份，地址去重。8 项中英测试通过，将由主仓复核名片与安全按钮。 |
| 58 | `otp-list-density-01` | 验证码列表优先展示发件人、主题和复制入口 | `15316988` | 只在验证码专用列表省去与复制徽标完全重复含码的预览行，保留原始主题、完整悬停与非重复内容。15 项测试通过，涵盖前导零、长编号、字母数字及中英文与非验证码场景。 |
| 59 | `subscription-feed-scope-01` | 订阅阅读流分清全局与当前来源的未读数 | `8897f435` | 全局未读按所有来源汇总，当前筛选单独显示进度和已读完说明。阅读流与管理有独立名称和选中状态。范围和引擎的 10 项测试通过。 |
| 60 | `general-picker-labels-01` | 通用设置的选项菜单同时报告名称和当前值 | `66b7d022` | 将七个原生选择器与现有标题关联，分段按钮保留独立名称和状态，菜单保留值。7 项中英、布局与设置测试通过。 |
| 61 | `attachment-empty-recovery-01` | 附件中心的空结果可以直接恢复 | `ca445428` | 附件中心根据加载、清空、有无匹配和当前选择展示详情，支持清除查询、账号与类型，保留全文搜索偏好和原筛选框。15 项测试通过。 |
| 62 | `temp-alias-selection-01` | 临时邮箱只显示筛选范围内的地址和验证码 | `26a52c6d` | 筛选或搜索隐藏地址时移除操作和旧验证码，抑制过时选择与异步结果；普通刷新不重新选中已清空的地址。中英文数量可读。补测后 22 项通过。 |
| 63 | `sync-action-context-01` | 重试和丢弃操作可核对具体账号与邮件 | `92f0915c` | 账号同步和单项重试、丢弃的读屏名称带有账号和操作目标。长主题和账号补全悬停信息，去掉无主题时的内部编号，保持按钮可用条件。8 项测试通过。 |
| 64 | `otp-live-groups-01` | 验证码跨过时间分界后列表和计数同步更新 | `a8063d4b` | 验证码列表统一 15 秒时间，分组、快捷码、行标记与可见导航同步。修复跨界时多选仅剩一封可能在空详情下保留可删除目标的问题，单选及仍然有效的多选均保留。31 项测试通过。 |
| 65 | `reader-security-context-01` | 窄窗能完整看清邮件风险和认证结果 | `02342e88` | 窄窗允许安全标题、策略和 SPF、DKIM、DMARC 分行，读屏名称、值和悬停带实际风险与策略。没有风险信息时仅说明入口。双语和布局共 12 项测试通过。 |
| 66 | `reader-compact-toolbar-01` | 窄窗默认给正文多留一行空间 | `e675363a` | 窄窗常规邮件保留核心动作和阅读工具，更多操作可内联展开。切换邮件收起，已展开工具、提醒弹窗与极窄回退保持原路径。三套 13 项用例通过。 |
| 67 | `temp-mail-address-fit-01` | 临时邮箱的完整地址在窄窗也能核对 | `a228f42b` | 按实际可用宽度把完整地址、备注与到期时间排到操作上方，复制及删除标签可区分目标，保留切换地址时清理反馈的行为。中英长地址、可见性和创建栏共 13 项用例通过。 |
| 68 | `attachment-filter-context-01` | 没有匹配附件时能看清搜索范围并逐项放宽 | `2815d9e2` | 无结果时显示完整的有效搜索条件。多个条件可逐个移除，保留其他条件与全文检索选项，单条件不重复显示操作。定向 13 项通过。 |
| 69 | `gesture-time-picker-labels-01` | 滑动动作和免打扰时间能读出方向与用途 | `27b41959` | 四个滑动动作按方向与主次关联菜单标题，专注设置和浮层的免打扰起止时间各有明确名称。原生值与设置逻辑不变，8 项测试通过。 |
| 70 | `risk-aware-reply-chips-01` | 可疑邮件不再主动建议确认或跟进 | `75663914` | 已有风险或可疑、拦截策略时停止显示建议回复，保留普通手动回复能力。测试覆盖 12 个风险和策略组合；正式两套 8 项通过。 |
| 71 | `inbox-reveal-selection-01` | 定位到收件箱深处的邮件时同步显示选中行 | `8edb7aaf` | 常规邮箱和收件箱在定位深处邮件后按真实渲染顺序滚至选中行，手动滚动和同一封刷新不重复定位。保留紧急队列原有定位。4 套 17 项测试通过。 |
| 72 | `subscription-row-identity-01` | 订阅来源同名时能核对地址和选中状态 | `23608040` | 补全订阅来源名称、独立邮箱、筛选数和原生复选框状态。工作树 3 套 11 项 Swift 测试及行数检查通过。 |
| 73 | `reader-detail-steps-01` | 更多详情按可见区域逐段查看信头信息 | `190d1169` | 按实测滚动区、行边界和实际位置逐步移动信头，到末尾才返回顶部。三套 18 项 Swift 测试通过，覆盖超高卡片、手动滚动与窗口变化。 |
| 74 | `temp-mail-empty-context-01` | 临时邮箱空结果区分还没有地址和没有匹配 | `4230331b` | 临时邮箱在同一窗口共享筛选范围，空地址、搜索无匹配、未选中和已选无邮件分别显示。重置入口不重新选择旧地址。三套 14 项 Swift 测试通过。 |
| 75 | `feed-action-targets-01` | 订阅阅读流的标读和退订能辨认操作范围 | `43338827` | 阅读流批量标读按当前列表显示未读篇数，工具提示与辅助功能包含来源名和实际地址。单篇阅读、标读、星标和退订可核对目标。定向 7 项通过，覆盖全局 8、单来源 3 和 0，未实际改动状态。 |
| 76 | `reader-toolbar-status-01` | 窄窗收起更多操作时保留当前邮件状态 | `04d8a58a` | 窄阅读栏的更多操作保留单行，以圆环、帮助和读屏显示隐藏的活动状态。展开收起名称明确，草稿按实际按钮汇总。三套 9 项测试通过。 |
| 77 | `message-row-reading-context-01` | 邮件列表能核对完整主题和收发时间 | `a7b2e874` | 普通行和验证码行均可在稳定的主题区域核对完整主题、日期和时分。沿用阅读器空主题规则，留出右侧操作空间。3 套 12 项测试通过，覆盖跨年、时区及中英文。 |
| 78 | `sync-retry-timing-01` | 连接设置中的重试时间过期后正确显示等待状态 | `a34da87a` | 连接页同步与离线队列仅更新可见文案，重试到点显示等待，无计划与处理中根据原状态显示。6 项定向测试通过，覆盖到期前后、失败、无计划与两套语言资源。 |
| 79 | `inbox-reveal-lifecycle-01` | 刷新与手动滚动交错时保留用户选择位置 | `80d0aebc` | 定位与补核按最新选择和加载状态分别跟踪。刷新后只补未完成的定位，用户滚动或旧行宿主消失不会误操作新行。4 套 21 项测试通过，覆盖取消、换信和失效回调。 |
| 80 | `subscription-bulk-review-01` | 批量整理订阅时预览实际作用的来源 | `fca134fd` | 订阅多选时右栏展示同一窗口已选来源、邮箱与邮件总数，区分可见和被筛选隐藏的项目。退出与过期任务不会影响新会话。4 套 18 项测试和行数检查通过。 |
| 81 | `reader-recipient-disclosure-01` | 在邮件信头展开核对收件人和抄送地址 | `a349dfe5` | 普通邮件及已发送信头用原生按钮展开主送和抄送，按完整邮箱分行。草稿保留独立展示，密送不参与。5 套 28 项定向测试通过。 |
| 82 | `draft-cleanup-review-01` | 清理旧草稿前核对将移入废纸篓的具体邮件 | `6c010801` | 草稿清理按钮先列出当前旧草稿并可取消，确认前重新校验预览范围、目标和会话状态，清楚显示被分组隐藏的数量。10 项定向测试通过，未执行删除或移动。 |
| 83 | `attachment-search-scope-01` | 附件搜索能辨明当前账号和是否包含正文 | `91eed021` | 附件搜索提示和状态标明是否包含已索引正文，账号菜单可核对邮箱，索引操作和进度独立表达。15 项定向测试通过，未执行建索引。 |

### 2. 收官集中清零与全量 Release 门禁 / 视觉 QA 实测结果
- 收官第 1 轮修复并验证通过（检出 2 项）
- 收官第 2 轮全仓审计零问题清零通过
- 文档与截图同步完成: 中英文 README 已同步阅读区、收件人、草稿预览、批量订阅、附件搜索与连接倒计时，注明键盘顺序和 CLI/MCP 范围。已更新四张中英深浅色主图及兼容副本，主图评分 3.425–3.544，正文区域 218 点。本轮 83 张交付工单已
- 最终 Release 门禁 (PASS): cargo fmt + test-all.sh + clippy + build-macos-app.sh --install (Release) 全部通过

### 3. 因熔断已剥离未合入的单票记录
无。

### 分支提交历史 (`main..HEAD`)
```text
a5b9a0f docs(readme): 同步更新中英文 README 新特性与截图
55b8d3e docs(tickets): 记录前 83 项界面改动的交付与验收范围
7ebcb1b fix(closing): 收官终审第 1 轮全仓清零修复与回归测试
351c55b docs(ledger): 补发收官前余量轮次汇报
92dfed6 docs(ledger): 记录交付 attachment-search-scope-01
91eed02 feat(attachment-search-scope): 附件搜索能辨明当前账号和是否包含正文
35e7951 docs(ledger): 记录交付 draft-cleanup-review-01
6c01080 feat(draft-cleanup-review): 清理旧草稿前核对将移入废纸篓的具体邮件
7b46bf4 docs(ledger): 更新第 27 轮进化汇报
66bf6c3 docs(ledger): 记录批量 UI 快检 #27 结果
fe7fe06 docs(tickets): 记录前 78 项界面改动的交付与验收范围
1ec92ae fix(reader): 展开主送抄送时保留完整邀请卡边界并对齐双语提示
dd659be docs(ledger): 记录交付 reader-recipient-disclosure-01
a349dfe feat(reader-recipient-disclosure): 在邮件信头展开核对收件人和抄送地址
6a2d5c6 docs(sdd): 后台预规划 draft-cleanup-review-01, reminder-list-clock-01, demo-connection-isolation-01
5c238cd docs(ledger): 记录交付 subscription-bulk-review-01
fca134f feat(subscription-bulk-review): 批量整理订阅时预览实际作用的来源
2eb22f8 docs(ledger): 记录交付 inbox-reveal-lifecycle-01
80d0aeb refactor(cleanup): 刷新与手动滚动交错时保留用户选择位置
72f17b2 docs(ledger): 更新第 26 轮进化汇报
297986f docs(ledger): 记录批量 UI 快检 #26 结果
27828a6 docs(tickets): 记录前 75 项界面改动的交付与验收范围
c5a7cb2 fix(ui): 按秒更新可见倒计时并独立本地化阅读栏状态
c555e80 docs(ledger): 记录交付 sync-retry-timing-01
a34da87 feat(sync-retry-timing): 连接设置中的重试时间过期后正确显示等待状态
5deedbc fix(list): 让系统保留主题提示与完整收发时间
b30ce93 docs(sdd): 后台预规划 subscription-bulk-review-01, reader-recipient-disclosure-01, attachment-search-scope-01
c9c8110 docs(ledger): 记录交付 message-row-reading-context-01
a7b2e87 feat(message-row-reading-context): 邮件列表能核对完整主题和收发时间
8784c24 docs(ledger): 记录交付 reader-toolbar-status-01
04d8a58 feat(reader-toolbar-status): 窄窗收起更多操作时保留当前邮件状态
ec06027 docs(ledger): 更新第 25 轮进化汇报
e22a4f6 docs(ledger): 记录批量 UI 快检 #25 结果
1e86468 docs(tickets): 记录前 72 项界面改动的交付与验收范围
6d6d2b8 fix(feed): 精简阅读流操作并区分未读为空和处理中状态
733bf53 fix(tempmail): 用有来信的可见地址数替换重复提示并移除旧文案
01da30b docs(ledger): 记录交付 feed-action-targets-01
4333882 feat(feed-action-targets): 订阅阅读流的标读和退订能辨认操作范围
2323856 docs(sdd): 后台预规划 inbox-reveal-lifecycle-01
f204611 docs(ledger): 记录交付 temp-mail-empty-context-01
4230331 feat(temp-mail-empty-context): 临时邮箱空结果区分还没有地址和没有匹配
6bf0311 docs(ledger): 记录交付 reader-detail-steps-01
190d116 feat(reader-detail-steps): 更多详情按可见区域逐段查看信头信息
9cfcf15 docs(ledger): 更新第 24 轮进化汇报
16c16f1 docs(ledger): 记录批量 UI 快检 #24 结果
48192c8 fix(ui): 批量视觉快检 #24 顺手修复
63b1abb fix(reply): 单一回复方式时为真实地址留出空间
632c732 fix(subscriptions): 准确读出发件人数与订阅行的活跃度和选择状态
2f3e17a docs(ledger): 记录交付 subscription-row-identity-01
2360804 feat(subscription-row-identity): 订阅来源同名时能核对地址和选中状态
cb549f5 fix(reader): 核对风险邮件的实际回复地址并为正文保留整段空间
15e31d9 docs(sdd): 后台预规划 reader-toolbar-status-01, message-row-reading-context-01, sync-retry-timing-01
438b13b docs(tickets): 记录前 69 项界面改动的交付与验收范围
4fb3f2d docs(ledger): 记录交付 inbox-reveal-selection-01
8edb7aa feat(inbox-reveal-selection): 定位到收件箱深处的邮件时同步显示选中行
63b71fd docs(ledger): 记录交付 risk-aware-reply-chips-01
7566391 feat(risk-aware-reply-chips): 可疑邮件不再主动建议确认或跟进
3c3d967 docs(ledger): 更新第 23 轮进化汇报
4f4925d docs(ledger): 记录批量 UI 快检 #23 结果
8d45aec fix(attachments): 居中显示完整筛选条件并统一清除按钮
1087ded fix(settings): 共享已命名控件行并验证非整点的时间选项
1a0ddfa docs(ledger): 记录交付 gesture-time-picker-labels-01
27b4195 feat(gesture-time-picker-labels): 滑动动作和免打扰时间能读出方向与用途
581ebfd docs(sdd): 后台预规划 reader-detail-steps-01, temp-mail-empty-context-01, feed-action-targets-01
cbe982b docs(tickets): 记录前 66 项界面改动的交付与验收范围
58133e0 docs(ledger): 记录交付 attachment-filter-context-01
2815d9e feat(attachment-filter-context): 没有匹配附件时能看清搜索范围并逐项放宽
64918ea docs(ledger): 记录交付 temp-mail-address-fit-01
a228f42 feat(temp-mail-address-fit): 临时邮箱的完整地址在窄窗也能核对
74fd186 docs(ledger): 更新第 22 轮进化汇报
dac86dc docs(ledger): 记录批量 UI 快检 #22 结果
3d8a28c fix(reader): 安全警示与技术详情为发件人和正文保留空间
0b1e4e8 docs(ledger): 记录交付 reader-compact-toolbar-01
e675363 feat(reader-compact-toolbar): 窄窗默认给正文多留一行空间
8db4947 docs(sdd): 后台预规划 risk-aware-reply-chips-01, inbox-reveal-selection-01, subscription-row-identity-01
916a56f docs(tickets): 记录前 63 项界面改动的交付与验收范围
a986c59 docs(ledger): 记录交付 reader-security-context-01
02342e8 feat(reader-security-context): 窄窗能完整看清邮件风险和认证结果
8b02f07 docs(ledger): 记录交付 otp-live-groups-01
a8063d4 feat(otp-live-groups): 验证码跨过时间分界后列表和计数同步更新
b2d0311 docs(ledger): 更新第 21 轮进化汇报
b01b008 docs(ledger): 记录批量 UI 快检 #21 结果
5d48bf1 fix(tempmail): 按生命周期分组独立列表，避免行增删时重入选择代理
e6bc239 docs(ledger): 记录交付 sync-action-context-01
92f0915 feat(sync-action-context): 重试和丢弃操作可核对具体账号与邮件
3a95bf7 docs(sdd): 后台预规划 temp-mail-address-fit-01, attachment-filter-context-01, gesture-time-picker-labels-01
3961df5 docs(tickets): 记录前 60 项界面改动的交付与验收范围
c063748 docs(ledger): 记录交付 temp-alias-selection-01
26a52c6 feat(temp-alias-selection): 临时邮箱只显示筛选范围内的地址和验证码
eb3d35f docs(ledger): 记录交付 attachment-empty-recovery-01
ca44542 feat(attachment-empty-recovery): 附件中心的空结果可以直接恢复
243f829 docs(ledger): 更新第 20 轮进化汇报
53b7ddf docs(ledger): 记录批量 UI 快检 #20 结果
d2121ff fix(settings): 用原生标题命名分段组和菜单并消除重复播报
2989f84 docs(ledger): 记录交付 general-picker-labels-01
66b7d02 feat(general-picker-labels): 通用设置的选项菜单同时报告名称和当前值
9126e7d fix(feed): 统一单篇与多篇订阅的英文读屏计数
f7c0d6e fix(demo): 仅创建菜单栏时补开一次演示主窗
66b7ca8 docs(sdd): 后台预规划 otp-live-groups-01, reader-security-context-01, reader-compact-toolbar-01
9f31a23 docs(tickets): 记录前 57 项界面改动的交付与验收范围
151841e docs(ledger): 记录交付 subscription-feed-scope-01
8897f43 feat(subscription-feed-scope): 订阅阅读流分清全局与当前来源的未读数
8527e2b docs(ledger): 记录交付 otp-list-density-01
1531698 feat(otp-list-density): 验证码列表优先展示发件人、主题和复制入口
9176183 docs(ledger): 更新第 19 轮进化汇报
58ad0ca docs(ledger): 记录批量 UI 快检 #19 结果
fc99aef docs(ledger): 记录交付 sender-profile-identity-01
f167ee9 feat(sender-profile-identity): 发件人头像和姓名提供一个清晰的读屏入口
1ea787b docs(sdd): 后台预规划 temp-alias-selection-01, attachment-empty-recovery-01, sync-action-context-01
35d207a docs(tickets): 记录前 54 项界面改动的交付与验收范围
04ba6cd docs(ledger): 记录交付 lock-settings-controls-01
7d5777a feat(lock-settings-controls): 应用锁设置可辨认保护范围和等待时间
50a472c docs(ledger): 记录交付 unread-empty-recovery-01
ca31fd8 feat(unread-empty-recovery): 未读筛选无结果时可以直接查看全部邮件
60e1361 docs(ledger): 更新第 18 轮进化汇报
b9d5903 docs(ledger): 记录批量 UI 快检 #18 结果
3408a6a fix(sidebar): 自动定位邮箱时避免顶部切断账号和文件夹行
285b60a docs(ledger): 记录交付 subscription-action-priority-01
a8314ab feat(subscription-action-priority): 订阅详情将阅读邮件与管理操作区分开
d3c4329 fix(demo): 演示启动不自动恢复空白写信窗口
fde0f3f docs(tickets): 记录前 51 项界面改动的交付与验收范围
5ae759c docs(sdd): 后台预规划 subscription-feed-scope-01, otp-list-density-01, general-picker-labels-01
ab3fa5c docs(ledger): 记录交付 otp-stable-controls-01
9df6a5c feat(otp-stable-controls): 切换验证码分组时操作栏保持原位
3a7326c docs(ledger): 记录交付 specialized-settings-labels-01
db79327 feat(specialized-settings-labels): 补全专注、滑动与系统搜索选项的读屏名称
4fabe9c docs(ledger): 更新第 17 轮进化汇报
bb2ee68 docs(ledger): 记录批量 UI 快检 #17 结果
ff9cb52 docs(tickets): 记录前 48 项界面改动的交付与验收范围
ad8be10 fix(reader): 空分组按实际可见邮件数显示提示
f5a3ce7 docs(ledger): 记录交付 empty-mailbox-context-01
6620ef9 feat(empty-mailbox-context): 空邮箱不再提示选择不存在的邮件
9efebf4 docs(sdd): 后台预规划 unread-empty-recovery-01, lock-settings-controls-01, sender-profile-identity-01
270272a docs(ledger): 记录交付 keyboard-visible-order-01
fa341d4 feat(keyboard-visible-order): 上一封和下一封按屏幕上的邮件顺序移动
4925618 docs(ledger): 记录交付 settings-toggle-labels-01
47e43ac feat(settings-toggle-labels): 让设置开关读出名称和开关状态
206d494 docs(ledger): 更新第 16 轮进化汇报
d982846 docs(ledger): 记录批量 UI 快检 #16 结果
0783408 fix(search): 地址按实际宽度省略并简化筛选空状态
a836a45 docs(tickets): 记录前 45 项界面改动的交付与验收范围
485b16d docs(ledger): 记录交付 search-chip-clarity-01
eb77acd feat(search-chip-clarity): 长搜索条件可辨认且能准确移除
088f850 docs(sdd): 后台预规划 specialized-settings-labels-01, otp-stable-controls-01, subscription-action-priority-01
cdebcad docs(ledger): 记录交付 sidebar-selected-folder-01
ae6ec16 feat(sidebar-selected-folder): 跳转邮箱后侧栏始终看得见当前位置
5f18574 docs(ledger): 记录交付 mailbox-filter-accessibility-01
594f14c feat(mailbox-filter-accessibility): 让读屏能识别各分组数量和当前选项
94dd3c8 docs(ledger): 更新第 15 轮进化汇报
f5ac949 docs(ledger): 记录批量 UI 快检 #15 结果
1c9aeb4 fix(list): 未选择邮件时精简提示并正确显示单数
59e98e3 docs(ledger): 记录交付 insights-report-context-01
1c311c7 feat(insights-report-context): 收件箱洞察显示统计范围和更新时间
9d5ac4a docs(sdd): 后台预规划 keyboard-visible-order-01, settings-toggle-labels-01, empty-mailbox-context-01
1df9f21 docs(tickets): 记录前 42 项界面改动的交付与验收范围
e069bcf docs(ledger): 记录交付 list-filter-selection-01
c2330ea feat(list-filter-selection): 本地筛选变化时清除隐藏邮件的操作
c68ad42 docs(ledger): 记录交付 general-settings-navigation-01
9da2e1c feat(general-settings-navigation): 通用设置直接定位常用分区
af6067f docs(ledger): 更新第 14 轮进化汇报
4f1da54 docs(ledger): 记录批量 UI 快检 #14 结果
bf28fa1 fix(drafts): 信头直接显示单个收件人的完整邮箱
e7290a9 fix(shortcuts): 在面板内列出全部跳转组合并保持末行和键帽可读
0742836 docs(ledger): 记录交付 shortcut-chord-guide-01
46e2b13 feat(shortcut-chord-guide): 快捷键面板可查双键跳转的第二个键
33d5bbb docs(tickets): 记录前 39 项界面改动的交付与验收范围
cc0085d docs(sdd): 后台预规划 sidebar-selected-folder-01, mailbox-filter-accessibility-01, search-chip-clarity-01
ac24611 docs(ledger): 记录交付 otp-filter-context-01
afa0eb4 feat(otp-filter-context): 验证码筛选后只显示当前范围内的邮件
3accda2 docs(ledger): 记录交付 draft-reader-recipients-01
7878f92 feat(draft-reader-recipients): 草稿阅读区明确收件人和缺失信息
1bf7319 docs(ledger): 更新第 13 轮进化汇报
cfe9a0b docs(ledger): 记录批量 UI 快检 #13 结果
f787660 fix(ui): 批量视觉快检 #13 顺手修复
d8cc88f docs(ledger): 记录交付 thread-timeline-reveal-01
2133b03 feat(thread-timeline-reveal): 展开会话时直接看到邮件时间线
d0f1c7c fix(list): 收窄窗口时保留完整选中行并复用筛选结果
aa230dd docs(sdd): 后台预规划 list-filter-selection-01, general-settings-navigation-01, insights-report-context-01
05fafca docs(tickets): 记录前 36 项界面改动的交付与验收范围
eda149e docs(ledger): 记录交付 reply-queue-selection-01
8d88073 feat(reply-queue-selection): 待回复列表打开时看得到正在阅读的邮件
41c3fd7 docs(ledger): 记录交付 triage-banner-fit-01
65f2a93 feat(triage-banner-fit): 窄窗分类提示显示分类名称和来源
d38016c docs(ledger): 更新第 12 轮进化汇报
2a977fb docs(ledger): 记录批量 UI 快检 #12 结果
56ba379 docs(ledger): 记录交付 briefing-row-hierarchy-01
a78da1a feat(briefing-row-hierarchy): 每日简报让发件人和主题优先可读
11891b9 docs(tickets): 记录前 33 项界面改动的交付与验收范围
e628df3 docs(sdd): 后台预规划 otp-filter-context-01, draft-reader-recipients-01, shortcut-chord-guide-01
ed120e8 docs(ledger): 记录交付 provider-privacy-caption-01
206f7a1 feat(provider-privacy-caption): AI 服务地址准确提示本机与局域网范围
d1050b3 docs(ledger): 记录交付 subscription-empty-recovery-01
f33a6b3 feat(subscription-empty-recovery): 订阅搜索无结果时提供恢复入口
7cb92d5 docs(ledger): 更新第 11 轮进化汇报
0c1f3b6 docs(ledger): 记录批量 UI 快检 #11 结果
41bf5b9 docs(tickets): 记录前 30 项界面改动的交付与验收范围
3c01343 fix(ui): 用收信时间说明验证码新旧并统一窄栏附件日期
dd31dc6 docs(ledger): 记录交付 reader-web-loading-01
9b5063a feat(reader-web-loading): 首封邮件加载时显示阅读进度
567b72e docs(sdd): 后台预规划 triage-banner-fit-01, reply-queue-selection-01, thread-timeline-reveal-01
8fa69ac docs(ledger): 记录交付 attachment-list-metadata-01
b5ba585 feat(attachment-list-metadata): 让附件列表中的来源和文件日期更易辨认
648c075 docs(ledger): 记录交付 otp-row-freshness-01
9778006 feat(otp-row-freshness): 验证码列表明确区分新旧邮件
603a45c docs(ledger): 更新第 10 轮进化汇报
9873ad7 docs(ledger): 记录批量 UI 快检 #10 结果
6656e50 docs(tickets): 记录前 27 项界面改动的交付与验收范围
c3cda0b fix(ui): 按智能助手定位调整阅读区边界并区分邮件和风险项数量
04dc466 docs(ledger): 记录交付 privacy-audit-groups-01
fefec27 feat(privacy-audit-groups): 隐私体检把同一邮件的风险集中呈现
c99ac13 docs(sdd): 后台预规划 subscription-empty-recovery-01, provider-privacy-caption-01, briefing-row-hierarchy-01
10a8378 docs(ledger): 记录交付 ai-settings-hierarchy-01
2e55647 feat(ai-settings-hierarchy): AI 设置优先展示助手开关和模型选择
5a218cf docs(ledger): 记录交付 reader-result-reveal-01
2de1de9 feat(reader-result-reveal): 在阅读区直接看到刚请求的摘要或待办
6853f6a docs(ledger): 更新第 9 轮进化汇报
4a9e6d0 docs(ledger): 记录批量 UI 快检 #9 结果
165c44e docs(tickets): 记录前 24 项界面改动的交付与验收范围
9b2b791 fix(rules): 完整展示规则动作并收紧模板入口和审计说明
348acbd docs(ledger): 记录交付 rules-settings-priority-01
ae20711 feat(rules-settings-priority): 规则设置首屏优先显示已保存规则
033cb76 docs(sdd): 后台预规划 attachment-list-metadata-01, otp-row-freshness-01, reader-web-loading-01
20dce51 docs(ledger): 记录交付 attachment-extract-layout-01
d62df98 feat(attachment-extract-layout): 窄窗完整展示附件提取结果和操作
f553cc1 docs(ledger): 记录交付 subscription-visible-selection-01
2d4abd1 feat(subscription-visible-selection): 让订阅详情始终对应可见的发件人
adc3bb6 docs(ledger): 更新第 8 轮进化汇报
1a0de43 docs(ledger): 记录批量 UI 快检 #8 结果
be0ada4 docs(tickets): 记录前 21 项界面改动的交付与验收范围
3cb81ad fix(settings): 补齐空间成员信息并简化离线状态和重试说明
ed21a66 docs(ledger): 记录交付 sync-error-details-01
f0114dc feat(sync-error-details): 连接设置先显示同步状态和重试时间
a9babfb docs(sdd): 后台预规划 reader-result-reveal-01, ai-settings-hierarchy-01, privacy-audit-groups-01
b9bffd7 docs(ledger): 记录交付 compose-preview-width-01
efa512f feat(compose-preview-width): 窄窗写信默认留足正文宽度
d4123ec docs(ledger): 记录交付 workspace-settings-copy-01
57846ea feat(workspace-settings-copy): 账户设置直接展示空间与成员数
f1aa48c docs(ledger): 更新第 7 轮进化汇报
f6ba909 docs(ledger): 记录批量 UI 快检 #7 结果
6b64134 docs(tickets): 记录前 18 项界面改动的交付与验收范围
8d77aac fix(reader): 紧凑窗口保留完整的改期、取消和快捷回复按钮
eacd1c6 docs(ledger): 记录交付 reader-external-badge-01
1ee2bd2 feat(reader-external-badge): 阅读区明确显示外部参与者提醒
49c713a fix(reader): 避免窄窗信头裁切附件并提供上下浏览入口
990e1a9 docs(sdd): 后台预规划 attachment-extract-layout-01, subscription-visible-selection-01, rules-settings-priority-01
a1191e7 docs(ledger): 记录交付 follow-up-radar-fit-01
58962ab feat(follow-up-radar-fit): 待跟进邮件同时看清期限和操作
2f71229 docs(ledger): 记录交付 reader-tools-fit-01
6d877af feat(reader-tools-fit): 避免翻译和智能助手遮挡窄窗阅读操作
e0547bc docs(ledger): 更新第 6 轮进化汇报
ee86e69 docs(ledger): 记录批量 UI 快检 #6 结果
56e9c0c fix(compose): 标题并入窗口栏并为窄窗正文优先分配整行宽度
58e82b9 fix(ui): 让双排时间筛选贴合边框并验证回复草稿转移
0a337e9 docs(ledger): 记录交付 snoozed-queue-fit-01
4c75a09 feat(snoozed-queue-fit): 稍后处理列表完整显示时间筛选和操作
dd61dba docs(sdd): 后台预规划 compose-preview-width-01, workspace-settings-copy-01, sync-error-details-01
f71d7be docs(ledger): 记录交付 quick-reply-target-01
13462b8 feat(quick-reply-target): 快捷回复始终显示真实的回复对象
0753654 docs(sdd): 后台预规划 snoozed-queue-fit-01, follow-up-radar-fit-01, reader-external-badge-01
013b1d4 docs(ledger): 记录交付 compose-recipient-disclosure-01
2191b76 feat(compose-recipient-disclosure): 按需展开抄送和密送，留出写信空间
63c14ed docs(ledger): 更新第 5 轮进化汇报
bffc484 docs(ledger): 记录批量 UI 快检 #5 结果
26cd306 fix(sidebar): 留出账户名空间并纠正中文未读数和账户数
b11030a docs(tickets): 记录前 12 项界面改动的交付与验收范围
1ab8d75 docs(ledger): 记录交付 palette-shortcut-parity-01
34cac4b feat(palette-shortcut-parity): 让命令面板的快捷键与用户配置一致
44d98af docs(ledger): 记录交付 search-empty-context-01
ee7a16e feat(search-empty-context): 让无结果的搜索给出可执行的下一步
155bc9c docs(ledger): 记录交付 workspace-switcher-clarity-01
f112f61 feat(workspace-switcher-clarity): 切换工作空间后始终显示当前名称
b3714e1 docs(ledger): 更新第 4 轮进化汇报
4f249d3 docs(ledger): 记录批量 UI 快检 #4 结果
49a32ec fix(tempmail): 用信封计数代替含混的英文缩写
dd9f997 docs(ledger): 记录交付 attachment-detail-facts-01
60f47aa feat(attachment-detail-facts): 让附件类型、大小和来源一眼可辨
2e9354d docs(sdd): 后台预规划 compose-recipient-disclosure-01, quick-reply-target-01, reader-tools-fit-01
d274e0f docs(ledger): 记录交付 outgoing-row-recipients-01
ea8683c feat(outgoing-row-recipients): 在已发送与草稿列表里优先显示收件人
47f5fd4 docs(ledger): 记录交付 tempmail-alias-toolbar-01
c056982 feat(tempmail-alias-toolbar): 让临时邮箱在最窄栏也能生成地址
aa850ca docs(ledger): 更新第 3 轮进化汇报
ff8918e docs(ledger): 记录批量 UI 快检 #3 结果
7fd350a fix(compose): 按可用宽度分级保留排版工具并标识当前模式
9c24c95 docs(ledger): 记录交付 related-thread-summary-01
476976c feat(related-thread-summary): 给相关会话的主题留出可读空间
8d52292 fix(compose): 对齐格式菜单与工具按钮并避免重复显示提醒天数
0bde010 docs(sdd): 后台预规划 search-empty-context-01, workspace-switcher-clarity-01, palette-shortcut-parity-01
01d8dad docs(ledger): 记录交付 composer-format-fit-01
59bb984 feat(composer-format-fit): 让小窗写信的格式工具栏完整显示
f88c8c1 docs(ledger): 记录交付 composer-action-fit-01
a0f8473 feat(composer-action-fit): 为跟进与定时发送预留操作空间
5a42e71 docs(ledger): 更新第 2 轮进化汇报
da2b081 docs(ledger): 记录批量 UI 快检 #2 结果
145c08c fix(palette): 按完整结果行安排视口并精简操作图标
55a9f02 docs(ledger): 记录交付 outbox-error-disclosure-01
0284914 feat(outbox-error-disclosure): 精简发件失败提示并按需展开技术详情
3b3cd61 docs(sdd): 后台预规划 tempmail-alias-toolbar-01, outgoing-row-recipients-01, attachment-detail-facts-01
f91b77c docs(ledger): 记录交付 palette-selection-context-01
1c630cb feat(palette-selection-context): 让命令面板只显示一次所选邮件主题
88ad1e1 docs(ledger): 记录交付 inbox-filter-fit-01
16a436a feat(inbox-filter-fit): 让搜索范围和批量操作在窄列中完整可用
e9c38f3 docs(ledger): 更新第 1 轮进化汇报
f8f5152 docs(ledger): 记录批量 UI 快检 #1 结果
b93e005 fix(ui): 批量视觉快检 #1 顺手修复
93ac8ab docs(ledger): 记录交付 reader-body-first-01
a14a9f6 feat(reader-body-first): 为正文保留首屏阅读空间
d23141a docs(sdd): 后台预规划 composer-format-fit-01, composer-action-fit-01, related-thread-summary-01
81316ef docs(ledger): 记录交付 sidebar-account-fit-01
dac4966 feat(sidebar-account-fit): 让侧栏账号名在窄栏中可辨认
da199fe docs(ledger): 记录交付 inbox-row-hierarchy-01
f3ebaae feat(inbox-row-hierarchy): 压缩列表标记并突出邮件主题
e7a3b47 docs(sdd): 后台预规划 inbox-filter-fit-01, palette-selection-context-01, outbox-error-disclosure-01
996e06e docs(sdd): 后台预规划 reader-body-first-01, sidebar-account-fit-01, inbox-row-hierarchy-01
10b220a docs(ledger): 归档已合入的 71 项交付，启动原生界面改进
```

<!-- LEDGER_STATE_START
{
  "branch": "auto-evolve/20270101",
  "base_branch": "main",
  "started_at": "2027-01-01T14:15:14+08:00",
  "last_completed_round": 28,
  "delivered": [
    {
      "id": "inbox-row-hierarchy-01",
      "slug": "inbox-row-hierarchy",
      "title": "压缩列表标记并突出邮件主题",
      "commit_sha": "f3ebaae681d2942623671fd9155bcd5b89f13600",
      "gate": "swift-targeted(1)",
      "duration": "668.8s",
      "touches_ui": true,
      "summary": "用现有流式布局合并状态与标签，窄列自动换行，悬浮操作给发件人及主题留出空间。2 项标签边界测试通过。",
      "ui_qa_views": [
        "--view unified_inbox",
        "--view otp"
      ]
    },
    {
      "id": "sidebar-account-fit-01",
      "slug": "sidebar-account-fit",
      "title": "让侧栏账号名在窄栏中可辨认",
      "commit_sha": "dac496602c996e10d187a746dca0640f5fcd4115",
      "gate": "swift-targeted(1)",
      "duration": "806.7s",
      "touches_ui": true,
      "summary": "侧栏按可用宽度显示账号，优先保留当前收件箱，溢出列表可滚动并显示完整邮箱。账号排序、空列表与溢出等 4 项定向测试通过。",
      "ui_qa_views": [
        "--view unified_inbox",
        "--view starred"
      ]
    },
    {
      "id": "reader-body-first-01",
      "slug": "reader-body-first",
      "title": "为正文保留首屏阅读空间",
      "commit_sha": "a14a9f675033dbd6ae0171d74e11e7961fb9f7d8",
      "gate": "swift-targeted(1)",
      "duration": "1122.9s",
      "touches_ui": true,
      "summary": "按实际可用高度限制信头与辅助卡片，首屏保留正文并固定风险提示和快捷回复。行动清单默认收起，整行可展开。阅读区、详情工具栏和视图回归共 15 项通过。",
      "ui_qa_views": [
        "--view unified_inbox",
        "--view otp"
      ]
    },
    {
      "id": "inbox-filter-fit-01",
      "slug": "inbox-filter-fit",
      "title": "让搜索范围和批量操作在窄列中完整可用",
      "commit_sha": "16a436a41c5eff8ae971f0789cd57c62b095cb9a",
      "gate": "swift-targeted(1)",
      "duration": "898.5s",
      "touches_ui": true,
      "summary": "搜索范围与批量操作按实际宽度换行，常规计数靠右，分类栏空间不足时保留当前计数。新增窄列英文计数回归从 133 点异常高度修到单行，2 项布局测试通过。",
      "ui_qa_views": [
        "--search GitHub",
        "--inbox-tab promotions",
        "--view unified_inbox"
      ]
    },
    {
      "id": "palette-selection-context-01",
      "slug": "palette-selection-context",
      "title": "让命令面板只显示一次所选邮件主题",
      "commit_sha": "1c630cb0e518c0d610343ed22e928b2eacd679ac",
      "gate": "swift-targeted(1)",
      "duration": "694.0s",
      "touches_ui": true,
      "summary": "将所选邮件主题或多选数量移到分组标题，去除命令的重复副标题。保留搜索数据、撤销与宏说明，长标题可悬停查看。3 项定向测试通过。",
      "ui_qa_views": [
        "--open-palette"
      ]
    },
    {
      "id": "outbox-error-disclosure-01",
      "slug": "outbox-error-disclosure",
      "title": "精简发件失败提示并按需展开技术详情",
      "commit_sha": "0284914b2b9536360de8bd782d0a29dfa7d399f6",
      "gate": "swift-targeted(1)",
      "duration": "650.4s",
      "touches_ui": true,
      "summary": "失败诊断只在恢复区域按需展开。列表显示简洁的失败数量，切换邮件自动收起详情。3 项诊断文本、空值及双语测试通过。",
      "ui_qa_views": [
        "--view scheduled"
      ]
    },
    {
      "id": "composer-action-fit-01",
      "slug": "composer-action-fit",
      "title": "为跟进与定时发送预留操作空间",
      "commit_sha": "a0f8473d37f430363f568d6292db7a3f0bf613bb",
      "gate": "swift-targeted(7)",
      "duration": "1111.2s",
      "touches_ui": true,
      "summary": "稳定浮层收纳低频工具与定时选择，常用操作和发送保持可见。中英双语实际底栏、密度和本地化测试通过。",
      "ui_qa_views": [
        "--open-compose"
      ]
    },
    {
      "id": "composer-format-fit-01",
      "slug": "composer-format-fit",
      "title": "让小窗写信的格式工具栏完整显示",
      "commit_sha": "59bb9845ce9127facf84fa8270ea0ab81288f204",
      "gate": "swift-targeted(1)",
      "duration": "938.2s",
      "touches_ui": true,
      "summary": "写信格式栏按整体宽度收纳次要命令，保留加粗、斜体、链接和预览检查。4 项定向测试覆盖工具可达性、580 至 760 点布局和中英文。",
      "ui_qa_views": [
        "--open-compose"
      ]
    },
    {
      "id": "related-thread-summary-01",
      "slug": "related-thread-summary",
      "title": "给相关会话的主题留出可读空间",
      "commit_sha": "476976c7a911f09cafdf42154a9c4160829aea61",
      "gate": "swift-targeted(2)",
      "duration": "778.6s",
      "touches_ui": true,
      "summary": "折叠摘要只显示数量和第一条有意义的主题，展开后可查看推荐依据及完整会话。长主题与空主题 2 项测试通过。",
      "ui_qa_views": [
        "--view unified_inbox",
        "--view otp"
      ]
    },
    {
      "id": "tempmail-alias-toolbar-01",
      "slug": "tempmail-alias-toolbar",
      "title": "让临时邮箱在最窄栏也能生成地址",
      "commit_sha": "c056982924a4502e60d0a36af8fe9c8e31a046e9",
      "gate": "swift-targeted(1)",
      "duration": "732.7s",
      "touches_ui": true,
      "summary": "临时邮箱创建栏在窄列重排有效期、自动复制与生成入口，补齐按钮开关的辅助说明。中英宽窄栏和创建中状态 4 项测试通过。",
      "ui_qa_views": [
        "--view tempmail"
      ]
    },
    {
      "id": "outgoing-row-recipients-01",
      "slug": "outgoing-row-recipients",
      "title": "在已发送与草稿列表里优先显示收件人",
      "commit_sha": "ea8683c4d3c7a51966109a46ec5a80e47b477ff4",
      "gate": "swift-targeted(1)",
      "duration": "942.7s",
      "touches_ui": true,
      "summary": "已发送和草稿按收件人显示，多人标注其余人数。空草稿和没有公开收件人的邮件分开提示。6 项对象展示与 2 项标记测试通过。",
      "ui_qa_views": [
        "--view sent",
        "--view drafts",
        "--view unified_inbox"
      ]
    },
    {
      "id": "attachment-detail-facts-01",
      "slug": "attachment-detail-facts",
      "title": "让附件类型、大小和来源一眼可辨",
      "commit_sha": "60f47aa728b80412ca6d05c2584c1967cd282cac",
      "gate": "swift-targeted(1)",
      "duration": "725.7s",
      "touches_ui": true,
      "summary": "附件栏显示规范化文件类型，支持原值查询与长类型换行，保留安全判定与来源入口。类型、空值、扩展名及窄栏 5 项测试通过。",
      "ui_qa_views": [
        "--view attachments"
      ]
    },
    {
      "id": "workspace-switcher-clarity-01",
      "slug": "workspace-switcher-clarity",
      "title": "切换工作空间后始终显示当前名称",
      "commit_sha": "f112f61d6fc4dd5659b35610ddebc1fc0b3dd843",
      "gate": "swift-targeted(2)",
      "duration": "1074.7s",
      "touches_ui": true,
      "summary": "空间与账号切换分别显示名称，窄栏保留当前工作空间，账号按真实长度布局。隐藏计数时同步处理提示与辅助说明。9 项展示测试通过。",
      "ui_qa_views": [
        "--view unified_inbox",
        "--view sent"
      ]
    },
    {
      "id": "search-empty-context-01",
      "slug": "search-empty-context",
      "title": "让无结果的搜索给出可执行的下一步",
      "commit_sha": "ee7a16e7c07f3e8ac7e8954fc193905f858216fe",
      "gate": "swift-targeted(1)",
      "duration": "1418.4s",
      "touches_ui": true,
      "summary": "空结果时提供明确的切换范围按钮，搜索时隐藏无关提醒，保留已启用的筛选入口。普通未选中状态仅展示三个可用快捷键。5 项定向测试通过。",
      "ui_qa_views": [
        "--search plumetestnomatches49",
        "--search GitHub"
      ]
    },
    {
      "id": "palette-shortcut-parity-01",
      "slug": "palette-shortcut-parity",
      "title": "让命令面板的快捷键与用户配置一致",
      "commit_sha": "34cac4b531c91474f3b6b1f5095d133aefb4769a",
      "gate": "swift-targeted(1)",
      "duration": "771.2s",
      "touches_ui": true,
      "summary": "面板中的快捷键按当前预设和自定义绑定显示，覆盖归档、已读、星标、打印等操作。缺失绑定与还原操作不显示归档键。7 项测试通过。",
      "ui_qa_views": [
        "--open-palette"
      ]
    },
    {
      "id": "compose-recipient-disclosure-01",
      "slug": "compose-recipient-disclosure",
      "title": "按需展开抄送和密送，留出写信空间",
      "commit_sha": "2191b76b8bd45999171d1b3e9f17308d3f869fcb",
      "gate": "swift-targeted(1)",
      "duration": "772.2s",
      "touches_ui": true,
      "summary": "抄送和密送可分别展开，含地址时自动显示，切换草稿会刷新展开状态。4 项定向测试通过。",
      "ui_qa_views": [
        "--open-compose"
      ]
    },
    {
      "id": "quick-reply-target-01",
      "slug": "quick-reply-target",
      "title": "快捷回复始终显示真实的回复对象",
      "commit_sha": "13462b8391682f9c919b65aa3092e7710a631efd",
      "gate": "swift-targeted(1)",
      "duration": "734.0s",
      "touches_ui": true,
      "summary": "按实际回复计划显示目标和人数，辅助说明包含完整地址。折叠后转入写信保留回复全部选择。复测 6 项通过。",
      "ui_qa_views": [
        "--view sent",
        "--view sent --open-quick-reply",
        "--view unified_inbox"
      ]
    },
    {
      "id": "snoozed-queue-fit-01",
      "slug": "snoozed-queue-fit",
      "title": "稍后处理列表完整显示时间筛选和操作",
      "commit_sha": "4c75a099d2248c942b251897e678309ae9ad3f64",
      "gate": "swift-targeted(1)",
      "duration": "607.3s",
      "touches_ui": true,
      "summary": "时间筛选和选中邮件的操作在窄栏按需分行，宽栏保持单行。3 项定向布局测试通过，包含长倒计时和中英文大计数。",
      "ui_qa_views": [
        "--view snoozed"
      ]
    },
    {
      "id": "reader-tools-fit-01",
      "slug": "reader-tools-fit",
      "title": "避免翻译和智能助手遮挡窄窗阅读操作",
      "commit_sha": "6d877af4ec77acfc060ff3f912dc9b4a40eeafc2",
      "gate": "swift-targeted(1)",
      "duration": "853.5s",
      "touches_ui": true,
      "summary": "按实际占用宽度安排回复、整理和阅读操作，展开工具在窄窗单独一排，摘要和待办可退为带提示图标。8 项测试通过，实测 360、434、620 和 1120 点及中英文。",
      "ui_qa_views": [
        "--view otp --open-translation",
        "--open-ai",
        "--view unified_inbox"
      ]
    },
    {
      "id": "follow-up-radar-fit-01",
      "slug": "follow-up-radar-fit",
      "title": "待跟进邮件同时看清期限和操作",
      "commit_sha": "58962ab4c0565c3d364d73f095444401d41413ae",
      "gate": "swift-targeted(1)",
      "duration": "812.0s",
      "touches_ui": true,
      "summary": "期限、跟进操作按实测宽度分行，延期两天和一周保留直接操作，大计数筛选自动换行。3 项中英文布局与日期测试通过。",
      "ui_qa_views": [
        "--view follow_up"
      ]
    },
    {
      "id": "reader-external-badge-01",
      "slug": "reader-external-badge",
      "title": "阅读区明确显示外部参与者提醒",
      "commit_sha": "1ee2bd2acf0524bf8d1b55963442bd749214a99d",
      "gate": "swift-targeted(1)",
      "duration": "799.5s",
      "touches_ui": true,
      "summary": "参与者条优先完整保留外域预警，宽度不足时减少头像和缩短总人数，读屏仍提供两种人数。2 项中英文定向测试通过。",
      "ui_qa_views": [
        "--view follow_up",
        "--view unified_inbox"
      ]
    },
    {
      "id": "workspace-settings-copy-01",
      "slug": "workspace-settings-copy",
      "title": "账户设置直接展示空间与成员数",
      "commit_sha": "57846eaa787cb830ff564e7062cf4adae01e2413",
      "gate": "swift-targeted(1)",
      "duration": "1118.2s",
      "touches_ui": true,
      "summary": "简化空间管理与设置卡，单个账户的英文计数在卡片、管理页和提示中保持一致，长名称提供完整提示。10 项定向测试通过。",
      "ui_qa_views": [
        "--open-settings accounts"
      ]
    },
    {
      "id": "compose-preview-width-01",
      "slug": "compose-preview-width",
      "title": "窄窗写信默认留足正文宽度",
      "commit_sha": "efa512fb84fd879b9a4a7604fdbf538562b1c35f",
      "gate": "swift-targeted(1)",
      "duration": "1118.6s",
      "touches_ui": true,
      "summary": "编辑器在单栏、分栏间复用，按窗口宽度切换时保留显式选择。仅预览可见时渲染预览，8 项定向测试通过。",
      "ui_qa_views": [
        "--open-compose"
      ]
    },
    {
      "id": "sync-error-details-01",
      "slug": "sync-error-details",
      "title": "连接设置先显示同步状态和重试时间",
      "commit_sha": "f0114dcff6d781db0bf4d3d05de8f3b2f02e62a7",
      "gate": "swift-targeted(1)",
      "duration": "422.7s",
      "touches_ui": true,
      "summary": "同步健康与离线队列保留状态、重试次数和操作，服务器报错按条目单独展开。4 项状态和布局测试通过。",
      "ui_qa_views": [
        "--open-settings connection"
      ]
    },
    {
      "id": "subscription-visible-selection-01",
      "slug": "subscription-visible-selection",
      "title": "让订阅详情始终对应可见的发件人",
      "commit_sha": "2d4abd158c33cd77ca68cc5115f5e86112ab6614",
      "gate": "swift-targeted(1)",
      "duration": "651.2s",
      "touches_ui": true,
      "summary": "同步订阅列表高亮、自动定位与详情，排序变化时保留有效选择，普通刷新与多选时不抢回滚动位置。10 个定向状态测试通过。",
      "ui_qa_views": [
        "--view subscriptions"
      ]
    },
    {
      "id": "attachment-extract-layout-01",
      "slug": "attachment-extract-layout",
      "title": "窄窗完整展示附件提取结果和操作",
      "commit_sha": "d62df98c01387a927c621070ca8f68a5e034832c",
      "gate": "swift-targeted(1)",
      "duration": "503.4s",
      "touches_ui": true,
      "summary": "提取结果标题、状态和字符数保留完整内容，窄区操作自动分行。3 项布局测试含中英文 5 个场景通过。",
      "ui_qa_views": [
        "--view attachments"
      ]
    },
    {
      "id": "rules-settings-priority-01",
      "slug": "rules-settings-priority",
      "title": "规则设置首屏优先显示已保存规则",
      "commit_sha": "ae20711c1255078066ed02c786be75c7b2db9a32",
      "gate": "swift-targeted(1)",
      "duration": "488.0s",
      "touches_ui": true,
      "summary": "已保存规则优先显示，加载完成而没有规则时自动展开模板；保留手动选择和快捷入口。4 项定向测试与双语资源语法检查通过。",
      "ui_qa_views": [
        "--open-settings rules"
      ]
    },
    {
      "id": "reader-result-reveal-01",
      "slug": "reader-result-reveal",
      "title": "在阅读区直接看到刚请求的摘要或待办",
      "commit_sha": "2de1de99fb94c2acf953a5a3de2fe0e9be53a798",
      "gate": "swift-targeted(1)",
      "duration": "639.9s",
      "touches_ui": true,
      "summary": "手动打开智能助手时定位结果开头，生成中更新和自动摘要不抢滚动位置。关闭返回信头，保留隐私提示。16 项阅读区测试通过。",
      "ui_qa_views": [
        "--open-ai"
      ]
    },
    {
      "id": "ai-settings-hierarchy-01",
      "slug": "ai-settings-hierarchy",
      "title": "AI 设置优先展示助手开关和模型选择",
      "commit_sha": "2e55647ecd9291d58ad58aa3255b87d56da48cdc",
      "gate": "swift-targeted(1)",
      "duration": "485.0s",
      "touches_ui": true,
      "summary": "助手开关和模式位于首组，翻译与 MCP 设置保留。配置 JSON 按需展开，授权提醒独立可见，8 项定向测试通过。",
      "ui_qa_views": [
        "--open-settings ai"
      ]
    },
    {
      "id": "privacy-audit-groups-01",
      "slug": "privacy-audit-groups",
      "title": "隐私体检把同一邮件的风险集中呈现",
      "commit_sha": "fefec27714e89d12acc3f70e30f8f2e1da460a0b",
      "gate": "swift-targeted(1)",
      "duration": "469.0s",
      "touches_ui": true,
      "summary": "同一邮件、发件人和处置目标的风险归在一起，保留每条证据和原有操作，区分邮件数与风险项数，6 项定向检查通过。",
      "ui_qa_views": [
        "--open-settings privacy"
      ]
    },
    {
      "id": "otp-row-freshness-01",
      "slug": "otp-row-freshness",
      "title": "验证码列表明确区分新旧邮件",
      "commit_sha": "97780069b0309f7b06de6026aae4bdd87d8d3c8b",
      "gate": "swift-targeted(1)",
      "duration": "601.1s",
      "touches_ui": true,
      "summary": "沿用时间分类给验证码胶囊标注新到、近期和较早，旧邮件弱化显示并保留复制动作和辅助说明。4 项定向测试通过。",
      "ui_qa_views": [
        "--view otp",
        "--view otp --density compact"
      ]
    },
    {
      "id": "attachment-list-metadata-01",
      "slug": "attachment-list-metadata",
      "title": "让附件列表中的来源和文件日期更易辨认",
      "commit_sha": "b5ba585c5a02ac138ddcd148c4deffc53b59009b",
      "gate": "swift-targeted(1)",
      "duration": "642.1s",
      "touches_ui": true,
      "summary": "附件搜索提示改为短文案，保留完整搜索范围说明。来源、大小、日期按宽度适配，跨年保留年份。8 项定向测试通过。",
      "ui_qa_views": [
        "--view attachments"
      ]
    },
    {
      "id": "reader-web-loading-01",
      "slug": "reader-web-loading",
      "title": "首封邮件加载时显示阅读进度",
      "commit_sha": "9b5063aaa636a108fa41860d5282e1e5b20deaef",
      "gate": "swift-targeted(1)",
      "duration": "800.1s",
      "touches_ui": true,
      "summary": "首封 HTML 邮件加载 250 毫秒后显示原生进度，保留减少动态效果和读屏说明，结束后清理，9 项定向测试通过。",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "subscription-empty-recovery-01",
      "slug": "subscription-empty-recovery",
      "title": "订阅搜索无结果时提供恢复入口",
      "commit_sha": "f33a6b38ed7009474523dbb1fd075cdca421dd1f",
      "gate": "swift-targeted(1)",
      "duration": "729.5s",
      "touches_ui": true,
      "summary": "按搜索或筛选状态提供恢复操作，空列表收起无法使用的选择提示，保留摘要和现有选中项。14 项定向测试通过。",
      "ui_qa_views": [
        "--view subscriptions"
      ]
    },
    {
      "id": "provider-privacy-caption-01",
      "slug": "provider-privacy-caption",
      "title": "AI 服务地址准确提示本机与局域网范围",
      "commit_sha": "206f7a198f778d3d43bb1a8d7b39fa2928c5e5ef",
      "gate": "swift-targeted(1)",
      "duration": "729.4s",
      "touches_ui": true,
      "summary": "按已配置的脱敏主机名展示请求目标，区分回环与局域网地址，不再承诺零外部流量。10 项定向测试通过。",
      "ui_qa_views": [
        "--open-settings ai"
      ]
    },
    {
      "id": "briefing-row-hierarchy-01",
      "slug": "briefing-row-hierarchy",
      "title": "每日简报让发件人和主题优先可读",
      "commit_sha": "a78da1a0125566920bb44f82a73d443da8d45230",
      "gate": "swift-targeted(1)",
      "duration": "592.1s",
      "touches_ui": true,
      "summary": "简报发件人与时间同列，主题独占最多两行。当天只显示时间，跨年补年份，悬停和辅助功能保留完整日期与主题。四项 Swift 测试通过，含中英文和跨年情形。",
      "ui_qa_views": [
        "--open-briefing"
      ]
    },
    {
      "id": "triage-banner-fit-01",
      "slug": "triage-banner-fit",
      "title": "窄窗分类提示显示分类名称和来源",
      "commit_sha": "65f2a9352eb2ff1e62b645b19a0796e6134575b6",
      "gate": "swift-targeted(1)",
      "duration": "521.9s",
      "touches_ui": true,
      "summary": "复用原生自适应提示，在窄窗给分类来源单独一行，操作组按宽度换行。中英文深浅色四个实际尺寸测量用例通过，保留原有分类与退订条件。",
      "ui_qa_views": [
        "--inbox-tab promotions"
      ]
    },
    {
      "id": "reply-queue-selection-01",
      "slug": "reply-queue-selection",
      "title": "待回复列表打开时看得到正在阅读的邮件",
      "commit_sha": "8d88073819a4bb56c0f587c28c5c89e48686fcff",
      "gate": "swift-targeted(1)",
      "duration": "747.2s",
      "touches_ui": true,
      "summary": "对待回复与按紧急程度排序的列表，仅在首次加载、主动选中或排序筛选改变后按需滚到当前行。普通刷新不重复定位，四项状态测试均通过。",
      "ui_qa_views": [
        "--view needs_reply"
      ]
    },
    {
      "id": "thread-timeline-reveal-01",
      "slug": "thread-timeline-reveal",
      "title": "展开会话时直接看到邮件时间线",
      "commit_sha": "2133b0332b4dc571a3ead90c1226f6d5018b6a71",
      "gate": "swift-targeted(1)",
      "duration": "1083.4s",
      "touches_ui": true,
      "summary": "手动和启动参数展开会话时，等待信头布局稳定后再滚到时间线；收起复原之前偏移，滚动或新邮件不重复定位，正文保持独立。信头、时间线和助手结果 3 套 17 项测试通过。",
      "ui_qa_views": [
        "--expand-thread"
      ]
    },
    {
      "id": "draft-reader-recipients-01",
      "slug": "draft-reader-recipients",
      "title": "草稿阅读区明确收件人和缺失信息",
      "commit_sha": "7878f92f1ce68b7df6d272035e2e55e4284578c1",
      "gate": "swift-targeted(1)",
      "duration": "1057.5s",
      "touches_ui": true,
      "summary": "草稿信头优先展示真实主送及抄送，缺主送时给出准确提示，点击可查完整地址，保留账号、空主题兜底和编辑入口。10 项定向测试通过，含原有设置及工具栏窄宽验收。",
      "ui_qa_views": [
        "--view drafts"
      ]
    },
    {
      "id": "otp-filter-context-01",
      "slug": "otp-filter-context",
      "title": "验证码筛选后只显示当前范围内的邮件",
      "commit_sha": "afa0eb48be8c50cccd8b6f8f5b92e913d29e8adf",
      "gate": "swift-targeted(1)",
      "duration": "1046.6s",
      "touches_ui": true,
      "summary": "切到较早分组立即隐藏近期码并核对选择，保留有效单选与多选，失效和多选缩为单封时清空详情，不加载新邮件；复制前还会再次核对分组和码，7 项测试通过。",
      "ui_qa_views": [
        "--view otp"
      ]
    },
    {
      "id": "shortcut-chord-guide-01",
      "slug": "shortcut-chord-guide",
      "title": "快捷键面板可查双键跳转的第二个键",
      "commit_sha": "46e2b133495ec9a86c607800d36ed223b8f4958e",
      "gate": "swift-targeted(1)",
      "duration": "450.8s",
      "touches_ui": true,
      "summary": "面板显示 G 后按 I 的收件箱示例，通过全部按键入口查询 13 个目标。使用快捷键匹配器识别自定义冲突，保留原有键位，6 项定向测试全过。",
      "ui_qa_views": [
        "--open-shortcuts"
      ]
    },
    {
      "id": "general-settings-navigation-01",
      "slug": "general-settings-navigation",
      "title": "通用设置直接定位常用分区",
      "commit_sha": "9da2e1c1ba01193f3196a2ace446975512c3748d",
      "gate": "swift-targeted(1)",
      "duration": "828.0s",
      "touches_ui": true,
      "summary": "通用设置底部新增跳转菜单，包含 12 个分区和回到顶部；窄窗复用紧凑保存提示，操作语义保留完整文案。340 和 559 点宽度测量与分区映射等 8 项通过。",
      "ui_qa_views": [
        "--open-settings general"
      ]
    },
    {
      "id": "list-filter-selection-01",
      "slug": "list-filter-selection",
      "title": "本地筛选变化时清除隐藏邮件的操作",
      "commit_sha": "c2330ea92c52ced16ff80e5844efc5e88dcb3988",
      "gate": "swift-targeted(1)",
      "duration": "618.9s",
      "touches_ui": true,
      "summary": "在待回复、草稿、已发送、稍后、跟进切换分组时复用验证码选择清理，避免隐藏详情、误读和跟进自动回选。含空状态及多选在内的 16 项定向测试通过。",
      "ui_qa_views": [
        "--view needs_reply",
        "--view drafts"
      ]
    },
    {
      "id": "insights-report-context-01",
      "slug": "insights-report-context",
      "title": "收件箱洞察显示统计范围和更新时间",
      "commit_sha": "1c311c740c962a8545f310f03f138f51dfd0d9f5",
      "gate": "swift-targeted(1)",
      "duration": "506.0s",
      "touches_ui": true,
      "summary": "收件箱洞察优先显示真实报告的账号范围、天数和本地更新时间，去掉存储引擎说明和重复指标，切换时丢弃过期结果；15 项定向测试通过。",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "mailbox-filter-accessibility-01",
      "slug": "mailbox-filter-accessibility",
      "title": "让读屏能识别各分组数量和当前选项",
      "commit_sha": "594f14c02ab30ff467421825214282768c30e71a",
      "gate": "swift-targeted(1)",
      "duration": "524.8s",
      "touches_ui": true,
      "summary": "为待回复、草稿和已发送各分组提供真实数值和原生选中标记，保留现有布局与筛选动作。3 项 6 组中英文紧凑布局测试均通过，包含零封与三位数计数。",
      "ui_qa_views": [
        "--view needs_reply",
        "--view sent",
        "--view drafts"
      ]
    },
    {
      "id": "sidebar-selected-folder-01",
      "slug": "sidebar-selected-folder",
      "title": "跳转邮箱后侧栏始终看得见当前位置",
      "commit_sha": "ae6ec16f80a2222bf512eca85c74a6cb2ea78dca",
      "gate": "swift-targeted(1)",
      "duration": "644.6s",
      "touches_ui": true,
      "summary": "侧栏快速筛选置顶，跳转时按实测窗口和目标行坐标露出高亮位置，预留渐隐与底栏，手动滚动后不再追踪。含现有布局和账号呈现共 18 项测试通过。",
      "ui_qa_views": [
        "--view sent",
        "--view drafts",
        "--view attachments",
        "--view unified_inbox"
      ]
    },
    {
      "id": "search-chip-clarity-01",
      "slug": "search-chip-clarity",
      "title": "长搜索条件可辨认且能准确移除",
      "commit_sha": "eb77acd0c9c16a3914f1344ad85ae44c88128cb4",
      "gate": "swift-targeted(1)",
      "duration": "474.7s",
      "touches_ui": true,
      "summary": "长地址保留开头与域名，每个条件有可区分的编辑与移除提示，保留原查询内容及账号标识。五项显示测试和双语格式、孤立键检查共 7 项通过。",
      "ui_qa_views": [
        "--search \"from:release-coordination-team@example.test has:attachment\""
      ]
    },
    {
      "id": "settings-toggle-labels-01",
      "slug": "settings-toggle-labels",
      "title": "让设置开关读出名称和开关状态",
      "commit_sha": "47e43ac1743fc37316f04208a08cf8d7c53c3422",
      "gate": "swift-targeted(1)",
      "duration": "836.8s",
      "touches_ui": true,
      "summary": "通用开关和快捷粘贴使用已有双语标题，移除重复文本播报，保留原生状态。离屏测试核对控件、状态与布局，共 10 项通过；完整辅助功能名称待演示核验。",
      "ui_qa_views": [
        "--open-settings general",
        "--open-settings privacy"
      ]
    },
    {
      "id": "keyboard-visible-order-01",
      "slug": "keyboard-visible-order",
      "title": "上一封和下一封按屏幕上的邮件顺序移动",
      "commit_sha": "fa341d45208053a0290ccf049a0979ebfe494336",
      "gate": "swift-targeted(1)",
      "duration": "533.2s",
      "touches_ui": true,
      "summary": "导航和菜单共用画面实际显示的邮件顺序，保留普通置顶和边界行为，不进入被筛掉的邮件。三套定向测试共 13 项通过，含六类邮箱正反向移动、空分组和过期顺序。",
      "ui_qa_views": [
        "--view needs_reply",
        "--view sent",
        "--view otp"
      ]
    },
    {
      "id": "empty-mailbox-context-01",
      "slug": "empty-mailbox-context",
      "title": "空邮箱不再提示选择不存在的邮件",
      "commit_sha": "6620ef90f68ecbff27eff25933189b2969df2d86",
      "gate": "swift-targeted(1)",
      "duration": "550.0s",
      "touches_ui": true,
      "summary": "将真正空邮箱、加载、搜索无结果、已有邮件未选中与定时发件分别展示。草稿和收藏等可主动返回收件箱，保留搜索原行为。10 项定向测试通过，合入后将在主仓接入已发布的实际可见行数。",
      "ui_qa_views": [
        "--view trash",
        "--view scheduled",
        "--view unified_inbox"
      ]
    },
    {
      "id": "specialized-settings-labels-01",
      "slug": "specialized-settings-labels",
      "title": "补全专注、滑动与系统搜索选项的读屏名称",
      "commit_sha": "db793278916b0d060a20e56d8e071dfec410c8fc",
      "gate": "swift-targeted(1)",
      "duration": "707.9s",
      "touches_ui": true,
      "summary": "专注、完整滑动和 Spotlight 开关沿用双语可见标题，保留提示、状态和禁用条件。离屏 NSSwitch 与通用控件共 5 项用例通过。",
      "ui_qa_views": [
        "--open-settings general"
      ]
    },
    {
      "id": "otp-stable-controls-01",
      "slug": "otp-stable-controls",
      "title": "切换验证码分组时操作栏保持原位",
      "commit_sha": "9df6a5c1093889e997c3c4ffc37fd79a776df499",
      "gate": "swift-targeted(1)",
      "duration": "749.5s",
      "touches_ui": true,
      "summary": "验证码分组和管理操作固定在快捷码上方，较早组收起快捷码并回收空间。固定窗口顶对齐验证两种栏宽位置相同，空提示和筛选上下文共 9 项通过。",
      "ui_qa_views": [
        "--view otp"
      ]
    },
    {
      "id": "subscription-action-priority-01",
      "slug": "subscription-action-priority",
      "title": "订阅详情将阅读邮件与管理操作区分开",
      "commit_sha": "a8314ab45ef6ddd695548cb6f5003d49f8ec3daa",
      "gate": "swift-targeted(1)",
      "duration": "814.2s",
      "touches_ui": true,
      "summary": "最近邮件及其阅读入口移到管理按钮上方。退订、规则和归档可换行，保留原交互。4 项 Swift 测试覆盖窄栏、缺失邮件、已退订和处理中状态。",
      "ui_qa_views": [
        "--view subscriptions"
      ]
    },
    {
      "id": "unread-empty-recovery-01",
      "slug": "unread-empty-recovery",
      "title": "未读筛选无结果时可以直接查看全部邮件",
      "commit_sha": "ca31fd853661fada9cfb88fd053a24228f48a4cf",
      "gate": "swift-targeted(1)",
      "duration": "752.3s",
      "touches_ui": true,
      "summary": "空未读筛选显示恢复按钮，保留当前邮箱与搜索、局部分组语义。恢复时阻止自动选择首封，避免意外标读。15 项空状态回归通过。",
      "ui_qa_views": [
        "--view archive",
        "--view unified_inbox"
      ]
    },
    {
      "id": "lock-settings-controls-01",
      "slug": "lock-settings-controls",
      "title": "应用锁设置可辨认保护范围和等待时间",
      "commit_sha": "7d5777a625e73d63414dc1d2065d9d9f07394e3b",
      "gate": "swift-targeted(1)",
      "duration": "752.7s",
      "touches_ui": true,
      "summary": "用可见标题和提示标明应用锁的保护范围与等待时间，保留超时选项禁用逻辑。原生开关、布局、中英名称 5 项通过。",
      "ui_qa_views": [
        "--open-settings privacy"
      ]
    },
    {
      "id": "sender-profile-identity-01",
      "slug": "sender-profile-identity",
      "title": "发件人头像和姓名提供一个清晰的读屏入口",
      "commit_sha": "f167ee94e207596f8d57b41e8b8f79b7fe19caac",
      "gate": "swift-targeted(1)",
      "duration": "548.9s",
      "touches_ui": true,
      "summary": "名片保留头像与姓名鼠标入口，辅助功能只暴露一个带姓名、地址和操作提示的按钮。文本悬停显示完整身份，地址去重。8 项中英测试通过，将由主仓复核名片与安全按钮。",
      "ui_qa_views": [
        "--view unified_inbox",
        "--view sent"
      ]
    },
    {
      "id": "otp-list-density-01",
      "slug": "otp-list-density",
      "title": "验证码列表优先展示发件人、主题和复制入口",
      "commit_sha": "15316988c5b57ecea6ec222899eb59b8aa6b2061",
      "gate": "swift-targeted(1)",
      "duration": "599.6s",
      "touches_ui": true,
      "summary": "只在验证码专用列表省去与复制徽标完全重复含码的预览行，保留原始主题、完整悬停与非重复内容。15 项测试通过，涵盖前导零、长编号、字母数字及中英文与非验证码场景。",
      "ui_qa_views": [
        "--view otp",
        "--view unified_inbox"
      ]
    },
    {
      "id": "subscription-feed-scope-01",
      "slug": "subscription-feed-scope",
      "title": "订阅阅读流分清全局与当前来源的未读数",
      "commit_sha": "8897f435c6615d2cae1b9909060940a53b4b5175",
      "gate": "swift-targeted(1)",
      "duration": "474.0s",
      "touches_ui": true,
      "summary": "全局未读按所有来源汇总，当前筛选单独显示进度和已读完说明。阅读流与管理有独立名称和选中状态。范围和引擎的 10 项测试通过。",
      "ui_qa_views": [
        "--view subscriptions"
      ]
    },
    {
      "id": "general-picker-labels-01",
      "slug": "general-picker-labels",
      "title": "通用设置的选项菜单同时报告名称和当前值",
      "commit_sha": "66b7d022da061c29e4cf342b8c4f501eb17e1e9f",
      "gate": "swift-targeted(1)",
      "duration": "1152.3s",
      "touches_ui": true,
      "summary": "将七个原生选择器与现有标题关联，分段按钮保留独立名称和状态，菜单保留值。7 项中英、布局与设置测试通过。",
      "ui_qa_views": [
        "--open-settings general"
      ]
    },
    {
      "id": "attachment-empty-recovery-01",
      "slug": "attachment-empty-recovery",
      "title": "附件中心的空结果可以直接恢复",
      "commit_sha": "ca4454288ed0ab08029fdf69c2aa2e9c5757a57b",
      "gate": "swift-targeted(1)",
      "duration": "1083.4s",
      "touches_ui": true,
      "summary": "附件中心根据加载、清空、有无匹配和当前选择展示详情，支持清除查询、账号与类型，保留全文搜索偏好和原筛选框。15 项测试通过。",
      "ui_qa_views": [
        "--view attachments"
      ]
    },
    {
      "id": "temp-alias-selection-01",
      "slug": "temp-alias-selection",
      "title": "临时邮箱只显示筛选范围内的地址和验证码",
      "commit_sha": "26a52c6d1e9627473afb3ee1ccf43fa4d819bd88",
      "gate": "swift-targeted(1)",
      "duration": "1083.3s",
      "touches_ui": true,
      "summary": "筛选或搜索隐藏地址时移除操作和旧验证码，抑制过时选择与异步结果；普通刷新不重新选中已清空的地址。中英文数量可读。补测后 22 项通过。",
      "ui_qa_views": [
        "--view tempmail"
      ]
    },
    {
      "id": "sync-action-context-01",
      "slug": "sync-action-context",
      "title": "重试和丢弃操作可核对具体账号与邮件",
      "commit_sha": "92f0915c0cecd6b6fefdd93a5a2ee47b171e555f",
      "gate": "swift-targeted(1)",
      "duration": "547.1s",
      "touches_ui": true,
      "summary": "账号同步和单项重试、丢弃的读屏名称带有账号和操作目标。长主题和账号补全悬停信息，去掉无主题时的内部编号，保持按钮可用条件。8 项测试通过。",
      "ui_qa_views": [
        "--open-settings connection"
      ]
    },
    {
      "id": "otp-live-groups-01",
      "slug": "otp-live-groups",
      "title": "验证码跨过时间分界后列表和计数同步更新",
      "commit_sha": "a8063d4b4994185ee299583002cfd357c292de8b",
      "gate": "swift-targeted(1)",
      "duration": "791.6s",
      "touches_ui": true,
      "summary": "验证码列表统一 15 秒时间，分组、快捷码、行标记与可见导航同步。修复跨界时多选仅剩一封可能在空详情下保留可删除目标的问题，单选及仍然有效的多选均保留。31 项测试通过。",
      "ui_qa_views": [
        "--view otp"
      ]
    },
    {
      "id": "reader-security-context-01",
      "slug": "reader-security-context",
      "title": "窄窗能完整看清邮件风险和认证结果",
      "commit_sha": "02342e88990aedf69c58c157d90bfa0d7f114653",
      "gate": "swift-targeted(1)",
      "duration": "486.2s",
      "touches_ui": true,
      "summary": "窄窗允许安全标题、策略和 SPF、DKIM、DMARC 分行，读屏名称、值和悬停带实际风险与策略。没有风险信息时仅说明入口。双语和布局共 12 项测试通过。",
      "ui_qa_views": [
        "--view unified_inbox",
        "--select-subject-contains \"Unusual PayPal\""
      ]
    },
    {
      "id": "reader-compact-toolbar-01",
      "slug": "reader-compact-toolbar",
      "title": "窄窗默认给正文多留一行空间",
      "commit_sha": "e675363a9ce20dc7bb6f286f503505d6c6fbff44",
      "gate": "swift-targeted(1)",
      "duration": "531.7s",
      "touches_ui": true,
      "summary": "窄窗常规邮件保留核心动作和阅读工具，更多操作可内联展开。切换邮件收起，已展开工具、提醒弹窗与极窄回退保持原路径。三套 13 项用例通过。",
      "ui_qa_views": [
        "--view unified_inbox",
        "--view drafts",
        "--open-ai",
        "--open-translation"
      ]
    },
    {
      "id": "temp-mail-address-fit-01",
      "slug": "temp-mail-address-fit",
      "title": "临时邮箱的完整地址在窄窗也能核对",
      "commit_sha": "a228f42b2dfde70f04c39db24a2928ca6c9b358b",
      "gate": "swift-targeted(1)",
      "duration": "767.2s",
      "touches_ui": true,
      "summary": "按实际可用宽度把完整地址、备注与到期时间排到操作上方，复制及删除标签可区分目标，保留切换地址时清理反馈的行为。中英长地址、可见性和创建栏共 13 项用例通过。",
      "ui_qa_views": [
        "--view tempmail"
      ]
    },
    {
      "id": "attachment-filter-context-01",
      "slug": "attachment-filter-context",
      "title": "没有匹配附件时能看清搜索范围并逐项放宽",
      "commit_sha": "2815d9e28c0f94db41d5efdb418fc305ac992e80",
      "gate": "swift-targeted(1)",
      "duration": "767.1s",
      "touches_ui": true,
      "summary": "无结果时显示完整的有效搜索条件。多个条件可逐个移除，保留其他条件与全文检索选项，单条件不重复显示操作。定向 13 项通过。",
      "ui_qa_views": [
        "--view attachments"
      ]
    },
    {
      "id": "gesture-time-picker-labels-01",
      "slug": "gesture-time-picker-labels",
      "title": "滑动动作和免打扰时间能读出方向与用途",
      "commit_sha": "27b419592575fc5bc022f62c8615ef2bea447dce",
      "gate": "swift-targeted(1)",
      "duration": "702.7s",
      "touches_ui": true,
      "summary": "四个滑动动作按方向与主次关联菜单标题，专注设置和浮层的免打扰起止时间各有明确名称。原生值与设置逻辑不变，8 项测试通过。",
      "ui_qa_views": [
        "--open-settings general"
      ]
    },
    {
      "id": "risk-aware-reply-chips-01",
      "slug": "risk-aware-reply-chips",
      "title": "可疑邮件不再主动建议确认或跟进",
      "commit_sha": "75663914d4d310d5ad955ed581eb1ca6df96a31f",
      "gate": "swift-targeted(1)",
      "duration": "670.8s",
      "touches_ui": true,
      "summary": "已有风险或可疑、拦截策略时停止显示建议回复，保留普通手动回复能力。测试覆盖 12 个风险和策略组合；正式两套 8 项通过。",
      "ui_qa_views": [
        "--view unified_inbox",
        "--select-message gmail:INBOX:109"
      ]
    },
    {
      "id": "inbox-reveal-selection-01",
      "slug": "inbox-reveal-selection",
      "title": "定位到收件箱深处的邮件时同步显示选中行",
      "commit_sha": "8edb7aaff91a431f301e301fd98ee147da3921b2",
      "gate": "swift-targeted(1)",
      "duration": "593.3s",
      "touches_ui": true,
      "summary": "常规邮箱和收件箱在定位深处邮件后按真实渲染顺序滚至选中行，手动滚动和同一封刷新不重复定位。保留紧急队列原有定位。4 套 17 项测试通过。",
      "ui_qa_views": [
        "--view unified_inbox",
        "--inbox-tab all --select-message gmail:INBOX:109"
      ]
    },
    {
      "id": "subscription-row-identity-01",
      "slug": "subscription-row-identity",
      "title": "订阅来源同名时能核对地址和选中状态",
      "commit_sha": "2360804011a44185e5a222c4abc671fda0831202",
      "gate": "swift-targeted(1)",
      "duration": "1394.3s",
      "touches_ui": true,
      "summary": "补全订阅来源名称、独立邮箱、筛选数和原生复选框状态。工作树 3 套 11 项 Swift 测试及行数检查通过。",
      "ui_qa_views": [
        "--view subscriptions"
      ]
    },
    {
      "id": "reader-detail-steps-01",
      "slug": "reader-detail-steps",
      "title": "更多详情按可见区域逐段查看信头信息",
      "commit_sha": "190d1169d455dc330f7beae29d77878b3e8ae60b",
      "gate": "swift-targeted(1)",
      "duration": "1367.8s",
      "touches_ui": true,
      "summary": "按实测滚动区、行边界和实际位置逐步移动信头，到末尾才返回顶部。三套 18 项 Swift 测试通过，覆盖超高卡片、手动滚动与窗口变化。",
      "ui_qa_views": [
        "--view unified_inbox",
        "--inbox-tab all --select-message gmail:INBOX:109"
      ]
    },
    {
      "id": "temp-mail-empty-context-01",
      "slug": "temp-mail-empty-context",
      "title": "临时邮箱空结果区分还没有地址和没有匹配",
      "commit_sha": "4230331b3ed610f39be832a2ff7c4d2111e7ef30",
      "gate": "swift-targeted(1)",
      "duration": "1368.0s",
      "touches_ui": true,
      "summary": "临时邮箱在同一窗口共享筛选范围，空地址、搜索无匹配、未选中和已选无邮件分别显示。重置入口不重新选择旧地址。三套 14 项 Swift 测试通过。",
      "ui_qa_views": [
        "--view tempmail"
      ]
    },
    {
      "id": "feed-action-targets-01",
      "slug": "feed-action-targets",
      "title": "订阅阅读流的标读和退订能辨认操作范围",
      "commit_sha": "43338827d84982eb303a868f8272fb34b8b47e0a",
      "gate": "swift-targeted(1)",
      "duration": "495.0s",
      "touches_ui": true,
      "summary": "阅读流批量标读按当前列表显示未读篇数，工具提示与辅助功能包含来源名和实际地址。单篇阅读、标读、星标和退订可核对目标。定向 7 项通过，覆盖全局 8、单来源 3 和 0，未实际改动状态。",
      "ui_qa_views": [
        "--view subscriptions"
      ]
    },
    {
      "id": "reader-toolbar-status-01",
      "slug": "reader-toolbar-status",
      "title": "窄窗收起更多操作时保留当前邮件状态",
      "commit_sha": "04d8a58aef18a7272b6bc7a3ea9933d651a766f0",
      "gate": "swift-targeted(1)",
      "duration": "480.9s",
      "touches_ui": true,
      "summary": "窄阅读栏的更多操作保留单行，以圆环、帮助和读屏显示隐藏的活动状态。展开收起名称明确，草稿按实际按钮汇总。三套 9 项测试通过。",
      "ui_qa_views": [
        "--view unified_inbox",
        "--view drafts"
      ]
    },
    {
      "id": "message-row-reading-context-01",
      "slug": "message-row-reading-context",
      "title": "邮件列表能核对完整主题和收发时间",
      "commit_sha": "a7b2e8748d561a386d37aecaf84d3b63a5df16ea",
      "gate": "swift-targeted(1)",
      "duration": "607.6s",
      "touches_ui": true,
      "summary": "普通行和验证码行均可在稳定的主题区域核对完整主题、日期和时分。沿用阅读器空主题规则，留出右侧操作空间。3 套 12 项测试通过，覆盖跨年、时区及中英文。",
      "ui_qa_views": [
        "--view unified_inbox",
        "--view sent",
        "--view otp"
      ]
    },
    {
      "id": "sync-retry-timing-01",
      "slug": "sync-retry-timing",
      "title": "连接设置中的重试时间过期后正确显示等待状态",
      "commit_sha": "a34da87a8c0a503820dadd09c2ad921f8ebd8fc2",
      "gate": "swift-targeted(1)",
      "duration": "672.3s",
      "touches_ui": true,
      "summary": "连接页同步与离线队列仅更新可见文案，重试到点显示等待，无计划与处理中根据原状态显示。6 项定向测试通过，覆盖到期前后、失败、无计划与两套语言资源。",
      "ui_qa_views": [
        "--open-settings connection"
      ]
    },
    {
      "id": "inbox-reveal-lifecycle-01",
      "slug": "inbox-reveal-lifecycle",
      "title": "刷新与手动滚动交错时保留用户选择位置",
      "commit_sha": "80d0aebcb219a8390a9b676751ca4031e5f649d2",
      "gate": "swift-targeted(1)",
      "duration": "632.7s",
      "touches_ui": true,
      "summary": "定位与补核按最新选择和加载状态分别跟踪。刷新后只补未完成的定位，用户滚动或旧行宿主消失不会误操作新行。4 套 21 项测试通过，覆盖取消、换信和失效回调。",
      "ui_qa_views": [
        "--inbox-tab all --select-message gmail:INBOX:109 --open-quick-reply",
        "--view needs_reply"
      ]
    },
    {
      "id": "subscription-bulk-review-01",
      "slug": "subscription-bulk-review",
      "title": "批量整理订阅时预览实际作用的来源",
      "commit_sha": "fca134fda4980b3deb25a16a65484d30902d2ca2",
      "gate": "swift-targeted(1)",
      "duration": "596.6s",
      "touches_ui": true,
      "summary": "订阅多选时右栏展示同一窗口已选来源、邮箱与邮件总数，区分可见和被筛选隐藏的项目。退出与过期任务不会影响新会话。4 套 18 项测试和行数检查通过。",
      "ui_qa_views": [
        "--view subscriptions"
      ]
    },
    {
      "id": "reader-recipient-disclosure-01",
      "slug": "reader-recipient-disclosure",
      "title": "在邮件信头展开核对收件人和抄送地址",
      "commit_sha": "a349dfe5e30410f4386a36568c8932e0b02facf0",
      "gate": "swift-targeted(1)",
      "duration": "492.8s",
      "touches_ui": true,
      "summary": "普通邮件及已发送信头用原生按钮展开主送和抄送，按完整邮箱分行。草稿保留独立展示，密送不参与。5 套 28 项定向测试通过。",
      "ui_qa_views": [
        "--view unified_inbox",
        "--view sent",
        "--view drafts"
      ]
    },
    {
      "id": "draft-cleanup-review-01",
      "slug": "draft-cleanup-review",
      "title": "清理旧草稿前核对将移入废纸篓的具体邮件",
      "commit_sha": "6c0108011278dee09bef9c7f9057a2c01c15a491",
      "gate": "swift-targeted(2)",
      "duration": "521.0s",
      "touches_ui": true,
      "summary": "草稿清理按钮先列出当前旧草稿并可取消，确认前重新校验预览范围、目标和会话状态，清楚显示被分组隐藏的数量。10 项定向测试通过，未执行删除或移动。",
      "ui_qa_views": [
        "--view drafts"
      ]
    },
    {
      "id": "attachment-search-scope-01",
      "slug": "attachment-search-scope",
      "title": "附件搜索能辨明当前账号和是否包含正文",
      "commit_sha": "91eed02194cf3222d7300f4743355304168c0a4e",
      "gate": "swift-targeted(1)",
      "duration": "522.1s",
      "touches_ui": true,
      "summary": "附件搜索提示和状态标明是否包含已索引正文，账号菜单可核对邮箱，索引操作和进度独立表达。15 项定向测试通过，未执行建索引。",
      "ui_qa_views": [
        "--view attachments"
      ]
    }
  ],
  "blacklist": [],
  "ui_qa_deferred": [],
  "closing_cleanup_queue": [],
  "rounds": [
    {
      "round": 1,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: 顺手修后复检: PASS/0，中文浅色 3.408、英文深色 3.440、窄窗交互后 3.266、验证码 3.479，均无警告。首屏正文 211pt，窄窗展开和收起均保留 163pt。窄窗后台缩放首帧抓图曾空白，AX 已确认 Web 内容存在。",
      "delivered_total": 3,
      "at": "2027-01-01T14:48:18+08:00"
    },
    {
      "round": 2,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: PASS/0，搜索 3.429、推广 3.373、发件失败 3.425，命令面板复修后中英 3.353 / 3.425，无失败或警告。实测展开与收起技术信息、搜索和面板关闭。后台方向键未投递。",
      "delivered_total": 6,
      "at": "2027-01-01T15:07:39+08:00"
    },
    {
      "round": 3,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: ui-qa 全部 PASS/0。收件箱 3.504，相关会话 3.297。写信 580 点 3.202、920 点 3.456。660 中文 3.213→3.131→3.064，600 英文 3.228→3.306→3.188，两图低于 3.2 目标，未发现越界。已验跟进和更多操作。",
      "delivered_total": 9,
      "at": "2027-01-01T15:26:35+08:00"
    },
    {
      "round": 4,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: PASS/0，临时邮箱 3.373、已发送 3.208、草稿 3.403、附件 3.476。无失败或警告。实测日历类型完整、发件列表显示目标姓名、300 点临时邮箱生成按钮可见。",
      "delivered_total": 12,
      "at": "2027-01-01T15:41:45+08:00"
    },
    {
      "round": 5,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: PASS/0，空搜索中文 3.347、英文 3.408，快捷键 3.362，侧栏复检中文 3.522、英文 3.516，均无警告。辅助信息实测未读数和账户数正确，Personal Gmail 全名可见。后台验证搜索输入和清除，未强制获取前台焦点测试方向键。",
      "delivered_total": 15,
      "at": "2027-01-01T16:05:00+08:00"
    },
    {
      "round": 6,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: PASS/0。稍后处理 3.397/3.494，已发送与多人回复 3.396/3.542。首轮中文写信 2.833，合并标题栏并让窄窗默认单栏后 3.445，600 点英文 3.464，深色中文 3.423。抄送密送分别点开、回复全部收起再展开、转入独立写信窗口后收件人、抄送与正文实测保留。未发送。",
      "delivered_total": 18,
      "at": "2027-01-01T16:25:37+08:00"
    },
    {
      "round": 7,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: PASS/0，紧凑跟进 3.362、稍后处理 3.363、中文跟进 3.433，翻译 3.424，中英文智能助手 3.379/3.501，收件箱 3.493。960 点下附件浏览往返 3.513/3.500。实测智能助手关闭、外部人数与原文、改期按钮完整。WebKit 首轮截图抓到尚未绘制的正文，等 AXWebArea 和渲染稳定后复检。",
      "delivered_total": 21,
      "at": "2027-01-01T16:46:47+08:00"
    },
    {
      "round": 8,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: PASS/0，连接中英 3.341/3.406，空间设置 3.345/3.383，空间管理 3.231，写信 3.485/3.359。先后展开和收起两条不同诊断，仅显示选中项，未重试或丢弃。写信 600 至 820 点往返实测，三种手选模式和 290 字符草稿保持。空间管理弹窗可截图，后台不支持精确点击，切换逻辑由定向测试验证。",
      "delivered_total": 24,
      "at": "2027-01-01T17:05:36+08:00"
    },
    {
      "round": 9,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: 订阅 3.432/3.384，附件 3.425/3.469，规则英文 3.315、中文深色 3.160、展开 3.000。三轮内修复规则条件截断、按钮与对比度，最终单图均 PASS/0，无红线。中文深色和展开仍低于 3.2 加严目标。实测订阅筛选与搜索清空、规则模板展开收起，未修改规则、退订或打开附件。",
      "delivered_total": 27,
      "at": "2027-01-01T17:25:11+08:00"
    },
    {
      "round": 10,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: PASS/0。中英文隐私体检 3.315/3.448、助手设置 3.328/3.284、正文就绪后的窄窗摘要 3.405/3.361，关闭后 3.472/3.456。实测筛选高危2、中危3、低危0，5项风险只有一个邮件入口。配置展开收起、关闭助手返回信头通过，未发真实请求。",
      "delivered_total": 30,
      "at": "2027-01-01T17:45:14+08:00"
    },
    {
      "round": 11,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: PASS/0，统一收件箱常规 3.507、紧凑 3.391，附件 3.353/3.444，验证码 3.299/3.491，筛选较早 3.220/3.494。中英文切换计数 3/2/5 均正确。冷启动正文渲染后确认无残留进度，延迟指示器由状态及原生控件测试验证。未操作复制或归档。另记筛选后详情仍显示上封邮件，后续处理。",
      "delivered_total": 33,
      "at": "2027-01-01T18:08:14+08:00"
    },
    {
      "round": 12,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: PASS/0，简报中文浅色 3.276、英文深色 3.359，订阅窄窗 3.501，AI 设置 3.364。演示中搜索无结果和筛选空状态均成功恢复，选中发件人与右栏一致；本机与 .local 地址提示会随输入切换，额外 8 张截图 3.264–3.431。合入后定向复核 19 项通过。未保存配置、连接服务或退订。",
      "delivered_total": 36,
      "at": "2027-01-01T18:23:45+08:00"
    },
    {
      "round": 13,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: 顺手修后复检: 复检全部 PASS/0。待回复 3.336、促销 3.389，会话常规 3.486、窄窗 3.326、手动展开 3.358、收起 3.399。初验会话越界已修复。连续 12 次中英文冷启动正确定位。960×675 缩窗选中行完整，展开收起后信头回到 361.5 点，正文位置不变。定向复测 25 项通过。",
      "delivered_total": 39,
      "at": "2027-01-01T19:00:50+08:00"
    },
    {
      "round": 14,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: PASS/0。草稿 3.242/3.437、验证码较早分组 3.248/3.471、快捷键总览 3.398/3.385、双键详情 3.386/3.285。中英文 13 个目标与返回、3/2/5 封筛选及失效选择清空均实测。单人草稿直接显示地址，抄送及多人映射由测试覆盖。未发送或操作剪贴板。",
      "delivered_total": 42,
      "at": "2027-01-01T19:22:05+08:00"
    },
    {
      "round": 15,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: PASS/0。洞察双语 3.451/3.443，设置与跳转 3.377–3.401，筛选 3.303–3.476。实测 5 类邮箱保留可见选择、清除隐藏操作；修复筛选提示截断和英文单数。跳转至发信设置和回到顶部均有效。报表弹窗仅可截图，范围切换由测试覆盖。",
      "delivered_total": 45,
      "at": "2027-01-01T19:43:05+08:00"
    },
    {
      "round": 16,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: PASS/0。已发送、草稿、附件、订阅与主收件箱 3.339–3.489，分组选中和数量切换实测 9 次正确。长地址只省略一次，四条件搜索及移除发件条件后中英文 3.223–3.378。主仓 22 项测试通过，未进行远程搜索。",
      "delivered_total": 48,
      "at": "2027-01-01T20:03:44+08:00"
    },
    {
      "round": 17,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: PASS/0。6 张中英深浅色快照 3.324–3.440，核对标准设置 7 个开关，5 个专用开关另列。补充 ad8be10 后跟进列表实测 2→0→2，空废纸篓可返回收件箱。主仓 30 项回归通过，按键导航用例覆盖、未注入全局按键。",
      "delivered_total": 51,
      "at": "2027-01-01T20:20:24+08:00"
    },
    {
      "round": 18,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: PASS/0。中英通用设置 12 个开关名称与状态均正确。验证码切换 6 次，分组及管理行保持在 146.5、182 点。订阅详情 960/1200 点阅读按钮位于管理区上方。补充侧栏 3408a6a 后 6 张复验 3.327–3.465，正文绘制后 3.404。37 项主仓用例通过，未执行退订、归档、复制和设置修改。",
      "delivered_total": 54,
      "at": "2027-01-01T20:41:47+08:00"
    },
    {
      "round": 19,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: PASS/0。5 张安装版截图 3.335–3.508，未读两种路径中英文各 2→0→2，恢复后无选择。应用锁和 5 分钟等待值、禁用状态均可读。收件箱和已发送仅一个名片按钮，VIP 与安全入口保留。44 项主仓测试通过，后台未能独立捕获名片浮窗。",
      "delivered_total": 57,
      "at": "2027-01-01T20:56:30+08:00"
    },
    {
      "round": 20,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: PASS/0。两种语言均完成来源筛选和仅未读恢复，全局 8 篇不变，当前 8→3→0。验证码行高 118→82 点，首屏完整 3→4 封。3 个原生单选组和 4 个菜单名称与状态均独立。主仓 52 项测试通过，最终九张 3.322–3.490。额外英文旧码样本 3.124，门禁通过。演示启动补开主窗后 4 次连续重启通过。",
      "delivered_total": 60,
      "at": "2027-01-01T21:21:16+08:00"
    },
    {
      "round": 21,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: PASS/0。安装版 4 张 3.298–3.393，51 项测试通过。中英附件搜索和清除恢复成功。临时地址 3 组交叉选择正确，复验 8 次保留可见选择、清除隐藏操作且无列表重入警告。离线和账号 7 个操作目标可辨。额外临时邮箱与附件空态最低 3.095，已排地址及条件展示优化。",
      "delivered_total": 63,
      "at": "2027-01-01T21:42:05+08:00"
    },
    {
      "round": 22,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: PASS/0。53 项主仓用例通过。中英文更多操作可往返，正文 163→191 点。安全标题和 3 种认证均完整，修复中文窄窗警告与隐私提示裁切后四图 3.354–3.530。更多操作、草稿、AI 和时间刷新共 7 图 3.303–3.517。真实跨周期检查位置，临界时间由注入时钟测试。",
      "delivered_total": 66,
      "at": "2027-01-01T22:02:43+08:00"
    },
    {
      "round": 23,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: PASS/0。中英文实测图片分类搜索 invite.ics，单独移除分类保留关键词并恢复日历附件。窄窗临时邮箱完整地址可辨。通用页各 10 个菜单具备独立名称和值。31 项测试通过，8 张截图 3.249–3.430。直接启动曾取得焦点，已改用不激活的后台启动并在 10 次复测中确认无激活。",
      "delivered_total": 69,
      "at": "2027-01-01T22:23:08+08:00"
    },
    {
      "round": 24,
      "kind": "round",
      "count": 3,
      "visual_qa": "MINOR: 61 项定向测试通过。普通邮件 3 条建议、风险邮件 0 条。中英订阅筛选及复选 0→1→0，7 图 PASS/0，3.255–3.433。窄窗风险回复中英 3.411、3.335，默认窗口另有 2.912 的一次不确定评分。重复冷启发现一次选中行未进入视口，需修复复测。",
      "delivered_total": 72,
      "at": "2027-01-01T22:59:22+08:00"
    },
    {
      "round": 25,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: 中英窄窗普通与风险邮件逐段查看，正文保留 191/192 点。临时邮箱无匹配和重置无旧地址，阅读流 8→3→0→8 同步更新，零未读禁用。64 项测试、18 张图 PASS/0，3.197–3.460。中文重置图略低于 3.2 目标。无实际标读、退订或发信。",
      "delivered_total": 75,
      "at": "2027-01-01T23:18:41+08:00"
    },
    {
      "round": 26,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: 中英工具栏各两轮展开收起，29 行邮件系统文本含主题和日期。可见倒计时逐秒变化，观察 50 秒确认账号与离线队列分别到期。52 项测试、14 张图 PASS/0，3.233–3.528。核验发现演示库独立但复用默认套接字，已改为各次显式指定私有套接字重测，未执行实际重试。",
      "delivered_total": 78,
      "at": "2027-01-01T23:40:39+08:00"
    },
    {
      "round": 27,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: 70 项测试、16 张图均 PASS/0，3.047–3.522。1 张低于 3.2 目标。收件人中英展开、收起，会议卡标题不再被截。两条同名订阅多选后，筛选隐藏的一项仍可核对。定位冷启、缩窗和待回复复验正常。一度检测演示窗口激活，守护中止，改为隐藏启动后 6 次均无激活。",
      "delivered_total": 81,
      "at": "2027-01-01T23:59:06+08:00"
    },
    {
      "round": 28,
      "kind": "partial",
      "count": 2,
      "visual_qa": "收官前余量补发",
      "delivered_total": 83,
      "at": "2027-01-02T00:01:44+08:00"
    }
  ],
  "cleanup_batches_done": 1,
  "ui_since_last_qa": 2,
  "pending_round_items": [],
  "recent_ui_tickets": [
    {
      "id": "draft-cleanup-review-01",
      "slug": "draft-cleanup-review",
      "title": "清理旧草稿前核对将移入废纸篓的具体邮件",
      "commit_sha": "6c0108011278dee09bef9c7f9057a2c01c15a491",
      "gate": "swift-targeted(2)",
      "duration": "521.0s",
      "touches_ui": true,
      "summary": "草稿清理按钮先列出当前旧草稿并可取消，确认前重新校验预览范围、目标和会话状态，清楚显示被分组隐藏的数量。10 项定向测试通过，未执行删除或移动。",
      "ui_qa_views": [
        "--view drafts"
      ]
    },
    {
      "id": "attachment-search-scope-01",
      "slug": "attachment-search-scope",
      "title": "附件搜索能辨明当前账号和是否包含正文",
      "commit_sha": "91eed02194cf3222d7300f4743355304168c0a4e",
      "gate": "swift-targeted(1)",
      "duration": "522.1s",
      "touches_ui": true,
      "summary": "附件搜索提示和状态标明是否包含已索引正文，账号菜单可核对邮箱，索引操作和进度独立表达。15 项定向测试通过，未执行建索引。",
      "ui_qa_views": [
        "--view attachments"
      ]
    }
  ]
}
LEDGER_STATE_END -->

## 当前状态
- **演化分支**：`auto-evolve/20270101`
- **基准分支**：`main`
- **启动时间**：`2027-01-01T14:15:14+08:00`
- **最近完成轮次**：`28`
- **已交付项数**：`83`
- **已剥离黑名单项数**：`0`
- **延迟视觉验收队列数**：`0`
- **待收官清零挂账数**：`0`

## 已交付的功能
| # | ID | 标题 | Commit | 门禁 | 耗时 | 说明 |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `inbox-row-hierarchy-01` | 压缩列表标记并突出邮件主题 | `f3ebaae6` | swift-targeted(1) | 668.8s | 用现有流式布局合并状态与标签，窄列自动换行，悬浮操作给发件人及主题留出空间。2 项标签边界测试通过。 |
| 2 | `sidebar-account-fit-01` | 让侧栏账号名在窄栏中可辨认 | `dac49660` | swift-targeted(1) | 806.7s | 侧栏按可用宽度显示账号，优先保留当前收件箱，溢出列表可滚动并显示完整邮箱。账号排序、空列表与溢出等 4 项定向测试通过。 |
| 3 | `reader-body-first-01` | 为正文保留首屏阅读空间 | `a14a9f67` | swift-targeted(1) | 1122.9s | 按实际可用高度限制信头与辅助卡片，首屏保留正文并固定风险提示和快捷回复。行动清单默认收起，整行可展开。阅读区、详情工具栏和视图回归共 15 项通过。 |
| 4 | `inbox-filter-fit-01` | 让搜索范围和批量操作在窄列中完整可用 | `16a436a4` | swift-targeted(1) | 898.5s | 搜索范围与批量操作按实际宽度换行，常规计数靠右，分类栏空间不足时保留当前计数。新增窄列英文计数回归从 133 点异常高度修到单行，2 项布局测试通过。 |
| 5 | `palette-selection-context-01` | 让命令面板只显示一次所选邮件主题 | `1c630cb0` | swift-targeted(1) | 694.0s | 将所选邮件主题或多选数量移到分组标题，去除命令的重复副标题。保留搜索数据、撤销与宏说明，长标题可悬停查看。3 项定向测试通过。 |
| 6 | `outbox-error-disclosure-01` | 精简发件失败提示并按需展开技术详情 | `0284914b` | swift-targeted(1) | 650.4s | 失败诊断只在恢复区域按需展开。列表显示简洁的失败数量，切换邮件自动收起详情。3 项诊断文本、空值及双语测试通过。 |
| 7 | `composer-action-fit-01` | 为跟进与定时发送预留操作空间 | `a0f8473d` | swift-targeted(7) | 1111.2s | 稳定浮层收纳低频工具与定时选择，常用操作和发送保持可见。中英双语实际底栏、密度和本地化测试通过。 |
| 8 | `composer-format-fit-01` | 让小窗写信的格式工具栏完整显示 | `59bb9845` | swift-targeted(1) | 938.2s | 写信格式栏按整体宽度收纳次要命令，保留加粗、斜体、链接和预览检查。4 项定向测试覆盖工具可达性、580 至 760 点布局和中英文。 |
| 9 | `related-thread-summary-01` | 给相关会话的主题留出可读空间 | `476976c7` | swift-targeted(2) | 778.6s | 折叠摘要只显示数量和第一条有意义的主题，展开后可查看推荐依据及完整会话。长主题与空主题 2 项测试通过。 |
| 10 | `tempmail-alias-toolbar-01` | 让临时邮箱在最窄栏也能生成地址 | `c0569829` | swift-targeted(1) | 732.7s | 临时邮箱创建栏在窄列重排有效期、自动复制与生成入口，补齐按钮开关的辅助说明。中英宽窄栏和创建中状态 4 项测试通过。 |
| 11 | `outgoing-row-recipients-01` | 在已发送与草稿列表里优先显示收件人 | `ea8683c4` | swift-targeted(1) | 942.7s | 已发送和草稿按收件人显示，多人标注其余人数。空草稿和没有公开收件人的邮件分开提示。6 项对象展示与 2 项标记测试通过。 |
| 12 | `attachment-detail-facts-01` | 让附件类型、大小和来源一眼可辨 | `60f47aa7` | swift-targeted(1) | 725.7s | 附件栏显示规范化文件类型，支持原值查询与长类型换行，保留安全判定与来源入口。类型、空值、扩展名及窄栏 5 项测试通过。 |
| 13 | `workspace-switcher-clarity-01` | 切换工作空间后始终显示当前名称 | `f112f61d` | swift-targeted(2) | 1074.7s | 空间与账号切换分别显示名称，窄栏保留当前工作空间，账号按真实长度布局。隐藏计数时同步处理提示与辅助说明。9 项展示测试通过。 |
| 14 | `search-empty-context-01` | 让无结果的搜索给出可执行的下一步 | `ee7a16e7` | swift-targeted(1) | 1418.4s | 空结果时提供明确的切换范围按钮，搜索时隐藏无关提醒，保留已启用的筛选入口。普通未选中状态仅展示三个可用快捷键。5 项定向测试通过。 |
| 15 | `palette-shortcut-parity-01` | 让命令面板的快捷键与用户配置一致 | `34cac4b5` | swift-targeted(1) | 771.2s | 面板中的快捷键按当前预设和自定义绑定显示，覆盖归档、已读、星标、打印等操作。缺失绑定与还原操作不显示归档键。7 项测试通过。 |
| 16 | `compose-recipient-disclosure-01` | 按需展开抄送和密送，留出写信空间 | `2191b76b` | swift-targeted(1) | 772.2s | 抄送和密送可分别展开，含地址时自动显示，切换草稿会刷新展开状态。4 项定向测试通过。 |
| 17 | `quick-reply-target-01` | 快捷回复始终显示真实的回复对象 | `13462b83` | swift-targeted(1) | 734.0s | 按实际回复计划显示目标和人数，辅助说明包含完整地址。折叠后转入写信保留回复全部选择。复测 6 项通过。 |
| 18 | `snoozed-queue-fit-01` | 稍后处理列表完整显示时间筛选和操作 | `4c75a099` | swift-targeted(1) | 607.3s | 时间筛选和选中邮件的操作在窄栏按需分行，宽栏保持单行。3 项定向布局测试通过，包含长倒计时和中英文大计数。 |
| 19 | `reader-tools-fit-01` | 避免翻译和智能助手遮挡窄窗阅读操作 | `6d877af4` | swift-targeted(1) | 853.5s | 按实际占用宽度安排回复、整理和阅读操作，展开工具在窄窗单独一排，摘要和待办可退为带提示图标。8 项测试通过，实测 360、434、620 和 1120 点及中英文。 |
| 20 | `follow-up-radar-fit-01` | 待跟进邮件同时看清期限和操作 | `58962ab4` | swift-targeted(1) | 812.0s | 期限、跟进操作按实测宽度分行，延期两天和一周保留直接操作，大计数筛选自动换行。3 项中英文布局与日期测试通过。 |
| 21 | `reader-external-badge-01` | 阅读区明确显示外部参与者提醒 | `1ee2bd2a` | swift-targeted(1) | 799.5s | 参与者条优先完整保留外域预警，宽度不足时减少头像和缩短总人数，读屏仍提供两种人数。2 项中英文定向测试通过。 |
| 22 | `workspace-settings-copy-01` | 账户设置直接展示空间与成员数 | `57846eaa` | swift-targeted(1) | 1118.2s | 简化空间管理与设置卡，单个账户的英文计数在卡片、管理页和提示中保持一致，长名称提供完整提示。10 项定向测试通过。 |
| 23 | `compose-preview-width-01` | 窄窗写信默认留足正文宽度 | `efa512fb` | swift-targeted(1) | 1118.6s | 编辑器在单栏、分栏间复用，按窗口宽度切换时保留显式选择。仅预览可见时渲染预览，8 项定向测试通过。 |
| 24 | `sync-error-details-01` | 连接设置先显示同步状态和重试时间 | `f0114dcf` | swift-targeted(1) | 422.7s | 同步健康与离线队列保留状态、重试次数和操作，服务器报错按条目单独展开。4 项状态和布局测试通过。 |
| 25 | `subscription-visible-selection-01` | 让订阅详情始终对应可见的发件人 | `2d4abd15` | swift-targeted(1) | 651.2s | 同步订阅列表高亮、自动定位与详情，排序变化时保留有效选择，普通刷新与多选时不抢回滚动位置。10 个定向状态测试通过。 |
| 26 | `attachment-extract-layout-01` | 窄窗完整展示附件提取结果和操作 | `d62df98c` | swift-targeted(1) | 503.4s | 提取结果标题、状态和字符数保留完整内容，窄区操作自动分行。3 项布局测试含中英文 5 个场景通过。 |
| 27 | `rules-settings-priority-01` | 规则设置首屏优先显示已保存规则 | `ae20711c` | swift-targeted(1) | 488.0s | 已保存规则优先显示，加载完成而没有规则时自动展开模板；保留手动选择和快捷入口。4 项定向测试与双语资源语法检查通过。 |
| 28 | `reader-result-reveal-01` | 在阅读区直接看到刚请求的摘要或待办 | `2de1de99` | swift-targeted(1) | 639.9s | 手动打开智能助手时定位结果开头，生成中更新和自动摘要不抢滚动位置。关闭返回信头，保留隐私提示。16 项阅读区测试通过。 |
| 29 | `ai-settings-hierarchy-01` | AI 设置优先展示助手开关和模型选择 | `2e55647e` | swift-targeted(1) | 485.0s | 助手开关和模式位于首组，翻译与 MCP 设置保留。配置 JSON 按需展开，授权提醒独立可见，8 项定向测试通过。 |
| 30 | `privacy-audit-groups-01` | 隐私体检把同一邮件的风险集中呈现 | `fefec277` | swift-targeted(1) | 469.0s | 同一邮件、发件人和处置目标的风险归在一起，保留每条证据和原有操作，区分邮件数与风险项数，6 项定向检查通过。 |
| 31 | `otp-row-freshness-01` | 验证码列表明确区分新旧邮件 | `97780069` | swift-targeted(1) | 601.1s | 沿用时间分类给验证码胶囊标注新到、近期和较早，旧邮件弱化显示并保留复制动作和辅助说明。4 项定向测试通过。 |
| 32 | `attachment-list-metadata-01` | 让附件列表中的来源和文件日期更易辨认 | `b5ba585c` | swift-targeted(1) | 642.1s | 附件搜索提示改为短文案，保留完整搜索范围说明。来源、大小、日期按宽度适配，跨年保留年份。8 项定向测试通过。 |
| 33 | `reader-web-loading-01` | 首封邮件加载时显示阅读进度 | `9b5063aa` | swift-targeted(1) | 800.1s | 首封 HTML 邮件加载 250 毫秒后显示原生进度，保留减少动态效果和读屏说明，结束后清理，9 项定向测试通过。 |
| 34 | `subscription-empty-recovery-01` | 订阅搜索无结果时提供恢复入口 | `f33a6b38` | swift-targeted(1) | 729.5s | 按搜索或筛选状态提供恢复操作，空列表收起无法使用的选择提示，保留摘要和现有选中项。14 项定向测试通过。 |
| 35 | `provider-privacy-caption-01` | AI 服务地址准确提示本机与局域网范围 | `206f7a19` | swift-targeted(1) | 729.4s | 按已配置的脱敏主机名展示请求目标，区分回环与局域网地址，不再承诺零外部流量。10 项定向测试通过。 |
| 36 | `briefing-row-hierarchy-01` | 每日简报让发件人和主题优先可读 | `a78da1a0` | swift-targeted(1) | 592.1s | 简报发件人与时间同列，主题独占最多两行。当天只显示时间，跨年补年份，悬停和辅助功能保留完整日期与主题。四项 Swift 测试通过，含中英文和跨年情形。 |
| 37 | `triage-banner-fit-01` | 窄窗分类提示显示分类名称和来源 | `65f2a935` | swift-targeted(1) | 521.9s | 复用原生自适应提示，在窄窗给分类来源单独一行，操作组按宽度换行。中英文深浅色四个实际尺寸测量用例通过，保留原有分类与退订条件。 |
| 38 | `reply-queue-selection-01` | 待回复列表打开时看得到正在阅读的邮件 | `8d880738` | swift-targeted(1) | 747.2s | 对待回复与按紧急程度排序的列表，仅在首次加载、主动选中或排序筛选改变后按需滚到当前行。普通刷新不重复定位，四项状态测试均通过。 |
| 39 | `thread-timeline-reveal-01` | 展开会话时直接看到邮件时间线 | `2133b033` | swift-targeted(1) | 1083.4s | 手动和启动参数展开会话时，等待信头布局稳定后再滚到时间线；收起复原之前偏移，滚动或新邮件不重复定位，正文保持独立。信头、时间线和助手结果 3 套 17 项测试通过。 |
| 40 | `draft-reader-recipients-01` | 草稿阅读区明确收件人和缺失信息 | `7878f92f` | swift-targeted(1) | 1057.5s | 草稿信头优先展示真实主送及抄送，缺主送时给出准确提示，点击可查完整地址，保留账号、空主题兜底和编辑入口。10 项定向测试通过，含原有设置及工具栏窄宽验收。 |
| 41 | `otp-filter-context-01` | 验证码筛选后只显示当前范围内的邮件 | `afa0eb48` | swift-targeted(1) | 1046.6s | 切到较早分组立即隐藏近期码并核对选择，保留有效单选与多选，失效和多选缩为单封时清空详情，不加载新邮件；复制前还会再次核对分组和码，7 项测试通过。 |
| 42 | `shortcut-chord-guide-01` | 快捷键面板可查双键跳转的第二个键 | `46e2b133` | swift-targeted(1) | 450.8s | 面板显示 G 后按 I 的收件箱示例，通过全部按键入口查询 13 个目标。使用快捷键匹配器识别自定义冲突，保留原有键位，6 项定向测试全过。 |
| 43 | `general-settings-navigation-01` | 通用设置直接定位常用分区 | `9da2e1c1` | swift-targeted(1) | 828.0s | 通用设置底部新增跳转菜单，包含 12 个分区和回到顶部；窄窗复用紧凑保存提示，操作语义保留完整文案。340 和 559 点宽度测量与分区映射等 8 项通过。 |
| 44 | `list-filter-selection-01` | 本地筛选变化时清除隐藏邮件的操作 | `c2330ea9` | swift-targeted(1) | 618.9s | 在待回复、草稿、已发送、稍后、跟进切换分组时复用验证码选择清理，避免隐藏详情、误读和跟进自动回选。含空状态及多选在内的 16 项定向测试通过。 |
| 45 | `insights-report-context-01` | 收件箱洞察显示统计范围和更新时间 | `1c311c74` | swift-targeted(1) | 506.0s | 收件箱洞察优先显示真实报告的账号范围、天数和本地更新时间，去掉存储引擎说明和重复指标，切换时丢弃过期结果；15 项定向测试通过。 |
| 46 | `mailbox-filter-accessibility-01` | 让读屏能识别各分组数量和当前选项 | `594f14c0` | swift-targeted(1) | 524.8s | 为待回复、草稿和已发送各分组提供真实数值和原生选中标记，保留现有布局与筛选动作。3 项 6 组中英文紧凑布局测试均通过，包含零封与三位数计数。 |
| 47 | `sidebar-selected-folder-01` | 跳转邮箱后侧栏始终看得见当前位置 | `ae6ec16f` | swift-targeted(1) | 644.6s | 侧栏快速筛选置顶，跳转时按实测窗口和目标行坐标露出高亮位置，预留渐隐与底栏，手动滚动后不再追踪。含现有布局和账号呈现共 18 项测试通过。 |
| 48 | `search-chip-clarity-01` | 长搜索条件可辨认且能准确移除 | `eb77acd0` | swift-targeted(1) | 474.7s | 长地址保留开头与域名，每个条件有可区分的编辑与移除提示，保留原查询内容及账号标识。五项显示测试和双语格式、孤立键检查共 7 项通过。 |
| 49 | `settings-toggle-labels-01` | 让设置开关读出名称和开关状态 | `47e43ac1` | swift-targeted(1) | 836.8s | 通用开关和快捷粘贴使用已有双语标题，移除重复文本播报，保留原生状态。离屏测试核对控件、状态与布局，共 10 项通过；完整辅助功能名称待演示核验。 |
| 50 | `keyboard-visible-order-01` | 上一封和下一封按屏幕上的邮件顺序移动 | `fa341d45` | swift-targeted(1) | 533.2s | 导航和菜单共用画面实际显示的邮件顺序，保留普通置顶和边界行为，不进入被筛掉的邮件。三套定向测试共 13 项通过，含六类邮箱正反向移动、空分组和过期顺序。 |
| 51 | `empty-mailbox-context-01` | 空邮箱不再提示选择不存在的邮件 | `6620ef90` | swift-targeted(1) | 550.0s | 将真正空邮箱、加载、搜索无结果、已有邮件未选中与定时发件分别展示。草稿和收藏等可主动返回收件箱，保留搜索原行为。10 项定向测试通过，合入后将在主仓接入已发布的实际可见行数。 |
| 52 | `specialized-settings-labels-01` | 补全专注、滑动与系统搜索选项的读屏名称 | `db793278` | swift-targeted(1) | 707.9s | 专注、完整滑动和 Spotlight 开关沿用双语可见标题，保留提示、状态和禁用条件。离屏 NSSwitch 与通用控件共 5 项用例通过。 |
| 53 | `otp-stable-controls-01` | 切换验证码分组时操作栏保持原位 | `9df6a5c1` | swift-targeted(1) | 749.5s | 验证码分组和管理操作固定在快捷码上方，较早组收起快捷码并回收空间。固定窗口顶对齐验证两种栏宽位置相同，空提示和筛选上下文共 9 项通过。 |
| 54 | `subscription-action-priority-01` | 订阅详情将阅读邮件与管理操作区分开 | `a8314ab4` | swift-targeted(1) | 814.2s | 最近邮件及其阅读入口移到管理按钮上方。退订、规则和归档可换行，保留原交互。4 项 Swift 测试覆盖窄栏、缺失邮件、已退订和处理中状态。 |
| 55 | `unread-empty-recovery-01` | 未读筛选无结果时可以直接查看全部邮件 | `ca31fd85` | swift-targeted(1) | 752.3s | 空未读筛选显示恢复按钮，保留当前邮箱与搜索、局部分组语义。恢复时阻止自动选择首封，避免意外标读。15 项空状态回归通过。 |
| 56 | `lock-settings-controls-01` | 应用锁设置可辨认保护范围和等待时间 | `7d5777a6` | swift-targeted(1) | 752.7s | 用可见标题和提示标明应用锁的保护范围与等待时间，保留超时选项禁用逻辑。原生开关、布局、中英名称 5 项通过。 |
| 57 | `sender-profile-identity-01` | 发件人头像和姓名提供一个清晰的读屏入口 | `f167ee94` | swift-targeted(1) | 548.9s | 名片保留头像与姓名鼠标入口，辅助功能只暴露一个带姓名、地址和操作提示的按钮。文本悬停显示完整身份，地址去重。8 项中英测试通过，将由主仓复核名片与安全按钮。 |
| 58 | `otp-list-density-01` | 验证码列表优先展示发件人、主题和复制入口 | `15316988` | swift-targeted(1) | 599.6s | 只在验证码专用列表省去与复制徽标完全重复含码的预览行，保留原始主题、完整悬停与非重复内容。15 项测试通过，涵盖前导零、长编号、字母数字及中英文与非验证码场景。 |
| 59 | `subscription-feed-scope-01` | 订阅阅读流分清全局与当前来源的未读数 | `8897f435` | swift-targeted(1) | 474.0s | 全局未读按所有来源汇总，当前筛选单独显示进度和已读完说明。阅读流与管理有独立名称和选中状态。范围和引擎的 10 项测试通过。 |
| 60 | `general-picker-labels-01` | 通用设置的选项菜单同时报告名称和当前值 | `66b7d022` | swift-targeted(1) | 1152.3s | 将七个原生选择器与现有标题关联，分段按钮保留独立名称和状态，菜单保留值。7 项中英、布局与设置测试通过。 |
| 61 | `attachment-empty-recovery-01` | 附件中心的空结果可以直接恢复 | `ca445428` | swift-targeted(1) | 1083.4s | 附件中心根据加载、清空、有无匹配和当前选择展示详情，支持清除查询、账号与类型，保留全文搜索偏好和原筛选框。15 项测试通过。 |
| 62 | `temp-alias-selection-01` | 临时邮箱只显示筛选范围内的地址和验证码 | `26a52c6d` | swift-targeted(1) | 1083.3s | 筛选或搜索隐藏地址时移除操作和旧验证码，抑制过时选择与异步结果；普通刷新不重新选中已清空的地址。中英文数量可读。补测后 22 项通过。 |
| 63 | `sync-action-context-01` | 重试和丢弃操作可核对具体账号与邮件 | `92f0915c` | swift-targeted(1) | 547.1s | 账号同步和单项重试、丢弃的读屏名称带有账号和操作目标。长主题和账号补全悬停信息，去掉无主题时的内部编号，保持按钮可用条件。8 项测试通过。 |
| 64 | `otp-live-groups-01` | 验证码跨过时间分界后列表和计数同步更新 | `a8063d4b` | swift-targeted(1) | 791.6s | 验证码列表统一 15 秒时间，分组、快捷码、行标记与可见导航同步。修复跨界时多选仅剩一封可能在空详情下保留可删除目标的问题，单选及仍然有效的多选均保留。31 项测试通过。 |
| 65 | `reader-security-context-01` | 窄窗能完整看清邮件风险和认证结果 | `02342e88` | swift-targeted(1) | 486.2s | 窄窗允许安全标题、策略和 SPF、DKIM、DMARC 分行，读屏名称、值和悬停带实际风险与策略。没有风险信息时仅说明入口。双语和布局共 12 项测试通过。 |
| 66 | `reader-compact-toolbar-01` | 窄窗默认给正文多留一行空间 | `e675363a` | swift-targeted(1) | 531.7s | 窄窗常规邮件保留核心动作和阅读工具，更多操作可内联展开。切换邮件收起，已展开工具、提醒弹窗与极窄回退保持原路径。三套 13 项用例通过。 |
| 67 | `temp-mail-address-fit-01` | 临时邮箱的完整地址在窄窗也能核对 | `a228f42b` | swift-targeted(1) | 767.2s | 按实际可用宽度把完整地址、备注与到期时间排到操作上方，复制及删除标签可区分目标，保留切换地址时清理反馈的行为。中英长地址、可见性和创建栏共 13 项用例通过。 |
| 68 | `attachment-filter-context-01` | 没有匹配附件时能看清搜索范围并逐项放宽 | `2815d9e2` | swift-targeted(1) | 767.1s | 无结果时显示完整的有效搜索条件。多个条件可逐个移除，保留其他条件与全文检索选项，单条件不重复显示操作。定向 13 项通过。 |
| 69 | `gesture-time-picker-labels-01` | 滑动动作和免打扰时间能读出方向与用途 | `27b41959` | swift-targeted(1) | 702.7s | 四个滑动动作按方向与主次关联菜单标题，专注设置和浮层的免打扰起止时间各有明确名称。原生值与设置逻辑不变，8 项测试通过。 |
| 70 | `risk-aware-reply-chips-01` | 可疑邮件不再主动建议确认或跟进 | `75663914` | swift-targeted(1) | 670.8s | 已有风险或可疑、拦截策略时停止显示建议回复，保留普通手动回复能力。测试覆盖 12 个风险和策略组合；正式两套 8 项通过。 |
| 71 | `inbox-reveal-selection-01` | 定位到收件箱深处的邮件时同步显示选中行 | `8edb7aaf` | swift-targeted(1) | 593.3s | 常规邮箱和收件箱在定位深处邮件后按真实渲染顺序滚至选中行，手动滚动和同一封刷新不重复定位。保留紧急队列原有定位。4 套 17 项测试通过。 |
| 72 | `subscription-row-identity-01` | 订阅来源同名时能核对地址和选中状态 | `23608040` | swift-targeted(1) | 1394.3s | 补全订阅来源名称、独立邮箱、筛选数和原生复选框状态。工作树 3 套 11 项 Swift 测试及行数检查通过。 |
| 73 | `reader-detail-steps-01` | 更多详情按可见区域逐段查看信头信息 | `190d1169` | swift-targeted(1) | 1367.8s | 按实测滚动区、行边界和实际位置逐步移动信头，到末尾才返回顶部。三套 18 项 Swift 测试通过，覆盖超高卡片、手动滚动与窗口变化。 |
| 74 | `temp-mail-empty-context-01` | 临时邮箱空结果区分还没有地址和没有匹配 | `4230331b` | swift-targeted(1) | 1368.0s | 临时邮箱在同一窗口共享筛选范围，空地址、搜索无匹配、未选中和已选无邮件分别显示。重置入口不重新选择旧地址。三套 14 项 Swift 测试通过。 |
| 75 | `feed-action-targets-01` | 订阅阅读流的标读和退订能辨认操作范围 | `43338827` | swift-targeted(1) | 495.0s | 阅读流批量标读按当前列表显示未读篇数，工具提示与辅助功能包含来源名和实际地址。单篇阅读、标读、星标和退订可核对目标。定向 7 项通过，覆盖全局 8、单来源 3 和 0，未实际改动状态。 |
| 76 | `reader-toolbar-status-01` | 窄窗收起更多操作时保留当前邮件状态 | `04d8a58a` | swift-targeted(1) | 480.9s | 窄阅读栏的更多操作保留单行，以圆环、帮助和读屏显示隐藏的活动状态。展开收起名称明确，草稿按实际按钮汇总。三套 9 项测试通过。 |
| 77 | `message-row-reading-context-01` | 邮件列表能核对完整主题和收发时间 | `a7b2e874` | swift-targeted(1) | 607.6s | 普通行和验证码行均可在稳定的主题区域核对完整主题、日期和时分。沿用阅读器空主题规则，留出右侧操作空间。3 套 12 项测试通过，覆盖跨年、时区及中英文。 |
| 78 | `sync-retry-timing-01` | 连接设置中的重试时间过期后正确显示等待状态 | `a34da87a` | swift-targeted(1) | 672.3s | 连接页同步与离线队列仅更新可见文案，重试到点显示等待，无计划与处理中根据原状态显示。6 项定向测试通过，覆盖到期前后、失败、无计划与两套语言资源。 |
| 79 | `inbox-reveal-lifecycle-01` | 刷新与手动滚动交错时保留用户选择位置 | `80d0aebc` | swift-targeted(1) | 632.7s | 定位与补核按最新选择和加载状态分别跟踪。刷新后只补未完成的定位，用户滚动或旧行宿主消失不会误操作新行。4 套 21 项测试通过，覆盖取消、换信和失效回调。 |
| 80 | `subscription-bulk-review-01` | 批量整理订阅时预览实际作用的来源 | `fca134fd` | swift-targeted(1) | 596.6s | 订阅多选时右栏展示同一窗口已选来源、邮箱与邮件总数，区分可见和被筛选隐藏的项目。退出与过期任务不会影响新会话。4 套 18 项测试和行数检查通过。 |
| 81 | `reader-recipient-disclosure-01` | 在邮件信头展开核对收件人和抄送地址 | `a349dfe5` | swift-targeted(1) | 492.8s | 普通邮件及已发送信头用原生按钮展开主送和抄送，按完整邮箱分行。草稿保留独立展示，密送不参与。5 套 28 项定向测试通过。 |
| 82 | `draft-cleanup-review-01` | 清理旧草稿前核对将移入废纸篓的具体邮件 | `6c010801` | swift-targeted(2) | 521.0s | 草稿清理按钮先列出当前旧草稿并可取消，确认前重新校验预览范围、目标和会话状态，清楚显示被分组隐藏的数量。10 项定向测试通过，未执行删除或移动。 |
| 83 | `attachment-search-scope-01` | 附件搜索能辨明当前账号和是否包含正文 | `91eed021` | swift-targeted(1) | 522.1s | 附件搜索提示和状态标明是否包含已索引正文，账号菜单可核对邮箱，索引操作和进度独立表达。15 项定向测试通过，未执行建索引。 |

## CLOSING_CLEANUP_QUEUE（待整理波/收官清零挂账）
（暂无）

## 已剥离黑名单
（暂无）

## UI_QA_DEFERRED 延迟视觉验收队列
（暂无）

## 轮次验收与视觉评分日志
| 轮次 | 交付数 | 视觉快检 | 累计交付 | 时间 |
| --- | --- | --- | --- | --- |
| R1 | 3 | PASS: 顺手修后复检: PASS/0，中文浅色 3.408、英文深色 3.440、窄窗交互后 3.266、验证码 3.479，均无警告。首屏正文 211pt，窄窗展开和收起均保留 163pt。窄窗后台缩放首帧抓图曾空白，AX 已确认 Web 内容存在。 | 3 | `2027-01-01T14:48:18+08:00` |
| R2 | 3 | PASS: PASS/0，搜索 3.429、推广 3.373、发件失败 3.425，命令面板复修后中英 3.353 / 3.425，无失败或警告。实测展开与收起技术信息、搜索和面板关闭。后台方向键未投递。 | 6 | `2027-01-01T15:07:39+08:00` |
| R3 | 3 | PASS: ui-qa 全部 PASS/0。收件箱 3.504，相关会话 3.297。写信 580 点 3.202、920 点 3.456。660 中文 3.213→3.131→3.064，600 英文 3.228→3.306→3.188，两图低于 3.2 目标，未发现越界。已验跟进和更多操作。 | 9 | `2027-01-01T15:26:35+08:00` |
| R4 | 3 | PASS: PASS/0，临时邮箱 3.373、已发送 3.208、草稿 3.403、附件 3.476。无失败或警告。实测日历类型完整、发件列表显示目标姓名、300 点临时邮箱生成按钮可见。 | 12 | `2027-01-01T15:41:45+08:00` |
| R5 | 3 | PASS: PASS/0，空搜索中文 3.347、英文 3.408，快捷键 3.362，侧栏复检中文 3.522、英文 3.516，均无警告。辅助信息实测未读数和账户数正确，Personal Gmail 全名可见。后台验证搜索输入和清除，未强制获取前台焦点测试方向键。 | 15 | `2027-01-01T16:05:00+08:00` |
| R6 | 3 | PASS: PASS/0。稍后处理 3.397/3.494，已发送与多人回复 3.396/3.542。首轮中文写信 2.833，合并标题栏并让窄窗默认单栏后 3.445，600 点英文 3.464，深色中文 3.423。抄送密送分别点开、回复全部收起再展开、转入独立写信窗口后收件人、抄送与正文实测保留。未发送。 | 18 | `2027-01-01T16:25:37+08:00` |
| R7 | 3 | PASS: PASS/0，紧凑跟进 3.362、稍后处理 3.363、中文跟进 3.433，翻译 3.424，中英文智能助手 3.379/3.501，收件箱 3.493。960 点下附件浏览往返 3.513/3.500。实测智能助手关闭、外部人数与原文、改期按钮完整。WebKit 首轮截图抓到尚未绘制的正文，等 AXW | 21 | `2027-01-01T16:46:47+08:00` |
| R8 | 3 | PASS: PASS/0，连接中英 3.341/3.406，空间设置 3.345/3.383，空间管理 3.231，写信 3.485/3.359。先后展开和收起两条不同诊断，仅显示选中项，未重试或丢弃。写信 600 至 820 点往返实测，三种手选模式和 290 字符草稿保持。空间管理弹窗可截图，后台不支持精确点击，切 | 24 | `2027-01-01T17:05:36+08:00` |
| R9 | 3 | PASS: 订阅 3.432/3.384，附件 3.425/3.469，规则英文 3.315、中文深色 3.160、展开 3.000。三轮内修复规则条件截断、按钮与对比度，最终单图均 PASS/0，无红线。中文深色和展开仍低于 3.2 加严目标。实测订阅筛选与搜索清空、规则模板展开收起，未修改规则、退订或打开附件。 | 27 | `2027-01-01T17:25:11+08:00` |
| R10 | 3 | PASS: PASS/0。中英文隐私体检 3.315/3.448、助手设置 3.328/3.284、正文就绪后的窄窗摘要 3.405/3.361，关闭后 3.472/3.456。实测筛选高危2、中危3、低危0，5项风险只有一个邮件入口。配置展开收起、关闭助手返回信头通过，未发真实请求。 | 30 | `2027-01-01T17:45:14+08:00` |
| R11 | 3 | PASS: PASS/0，统一收件箱常规 3.507、紧凑 3.391，附件 3.353/3.444，验证码 3.299/3.491，筛选较早 3.220/3.494。中英文切换计数 3/2/5 均正确。冷启动正文渲染后确认无残留进度，延迟指示器由状态及原生控件测试验证。未操作复制或归档。另记筛选后详情仍显示上封邮件， | 33 | `2027-01-01T18:08:14+08:00` |
| R12 | 3 | PASS: PASS/0，简报中文浅色 3.276、英文深色 3.359，订阅窄窗 3.501，AI 设置 3.364。演示中搜索无结果和筛选空状态均成功恢复，选中发件人与右栏一致；本机与 .local 地址提示会随输入切换，额外 8 张截图 3.264–3.431。合入后定向复核 19 项通过。未保存配置、连接服务或 | 36 | `2027-01-01T18:23:45+08:00` |
| R13 | 3 | PASS: 顺手修后复检: 复检全部 PASS/0。待回复 3.336、促销 3.389，会话常规 3.486、窄窗 3.326、手动展开 3.358、收起 3.399。初验会话越界已修复。连续 12 次中英文冷启动正确定位。960×675 缩窗选中行完整，展开收起后信头回到 361.5 点，正文位置不变。定向复测 2 | 39 | `2027-01-01T19:00:50+08:00` |
| R14 | 3 | PASS: PASS/0。草稿 3.242/3.437、验证码较早分组 3.248/3.471、快捷键总览 3.398/3.385、双键详情 3.386/3.285。中英文 13 个目标与返回、3/2/5 封筛选及失效选择清空均实测。单人草稿直接显示地址，抄送及多人映射由测试覆盖。未发送或操作剪贴板。 | 42 | `2027-01-01T19:22:05+08:00` |
| R15 | 3 | PASS: PASS/0。洞察双语 3.451/3.443，设置与跳转 3.377–3.401，筛选 3.303–3.476。实测 5 类邮箱保留可见选择、清除隐藏操作；修复筛选提示截断和英文单数。跳转至发信设置和回到顶部均有效。报表弹窗仅可截图，范围切换由测试覆盖。 | 45 | `2027-01-01T19:43:05+08:00` |
| R16 | 3 | PASS: PASS/0。已发送、草稿、附件、订阅与主收件箱 3.339–3.489，分组选中和数量切换实测 9 次正确。长地址只省略一次，四条件搜索及移除发件条件后中英文 3.223–3.378。主仓 22 项测试通过，未进行远程搜索。 | 48 | `2027-01-01T20:03:44+08:00` |
| R17 | 3 | PASS: PASS/0。6 张中英深浅色快照 3.324–3.440，核对标准设置 7 个开关，5 个专用开关另列。补充 ad8be10 后跟进列表实测 2→0→2，空废纸篓可返回收件箱。主仓 30 项回归通过，按键导航用例覆盖、未注入全局按键。 | 51 | `2027-01-01T20:20:24+08:00` |
| R18 | 3 | PASS: PASS/0。中英通用设置 12 个开关名称与状态均正确。验证码切换 6 次，分组及管理行保持在 146.5、182 点。订阅详情 960/1200 点阅读按钮位于管理区上方。补充侧栏 3408a6a 后 6 张复验 3.327–3.465，正文绘制后 3.404。37 项主仓用例通过，未执行退订、归档、复 | 54 | `2027-01-01T20:41:47+08:00` |
| R19 | 3 | PASS: PASS/0。5 张安装版截图 3.335–3.508，未读两种路径中英文各 2→0→2，恢复后无选择。应用锁和 5 分钟等待值、禁用状态均可读。收件箱和已发送仅一个名片按钮，VIP 与安全入口保留。44 项主仓测试通过，后台未能独立捕获名片浮窗。 | 57 | `2027-01-01T20:56:30+08:00` |
| R20 | 3 | PASS: PASS/0。两种语言均完成来源筛选和仅未读恢复，全局 8 篇不变，当前 8→3→0。验证码行高 118→82 点，首屏完整 3→4 封。3 个原生单选组和 4 个菜单名称与状态均独立。主仓 52 项测试通过，最终九张 3.322–3.490。额外英文旧码样本 3.124，门禁通过。演示启动补开主窗后 4  | 60 | `2027-01-01T21:21:16+08:00` |
| R21 | 3 | PASS: PASS/0。安装版 4 张 3.298–3.393，51 项测试通过。中英附件搜索和清除恢复成功。临时地址 3 组交叉选择正确，复验 8 次保留可见选择、清除隐藏操作且无列表重入警告。离线和账号 7 个操作目标可辨。额外临时邮箱与附件空态最低 3.095，已排地址及条件展示优化。 | 63 | `2027-01-01T21:42:05+08:00` |
| R22 | 3 | PASS: PASS/0。53 项主仓用例通过。中英文更多操作可往返，正文 163→191 点。安全标题和 3 种认证均完整，修复中文窄窗警告与隐私提示裁切后四图 3.354–3.530。更多操作、草稿、AI 和时间刷新共 7 图 3.303–3.517。真实跨周期检查位置，临界时间由注入时钟测试。 | 66 | `2027-01-01T22:02:43+08:00` |
| R23 | 3 | PASS: PASS/0。中英文实测图片分类搜索 invite.ics，单独移除分类保留关键词并恢复日历附件。窄窗临时邮箱完整地址可辨。通用页各 10 个菜单具备独立名称和值。31 项测试通过，8 张截图 3.249–3.430。直接启动曾取得焦点，已改用不激活的后台启动并在 10 次复测中确认无激活。 | 69 | `2027-01-01T22:23:08+08:00` |
| R24 | 3 | MINOR: 61 项定向测试通过。普通邮件 3 条建议、风险邮件 0 条。中英订阅筛选及复选 0→1→0，7 图 PASS/0，3.255–3.433。窄窗风险回复中英 3.411、3.335，默认窗口另有 2.912 的一次不确定评分。重复冷启发现一次选中行未进入视口，需修复复测。 | 72 | `2027-01-01T22:59:22+08:00` |
| R25 | 3 | PASS: 中英窄窗普通与风险邮件逐段查看，正文保留 191/192 点。临时邮箱无匹配和重置无旧地址，阅读流 8→3→0→8 同步更新，零未读禁用。64 项测试、18 张图 PASS/0，3.197–3.460。中文重置图略低于 3.2 目标。无实际标读、退订或发信。 | 75 | `2027-01-01T23:18:41+08:00` |
| R26 | 3 | PASS: 中英工具栏各两轮展开收起，29 行邮件系统文本含主题和日期。可见倒计时逐秒变化，观察 50 秒确认账号与离线队列分别到期。52 项测试、14 张图 PASS/0，3.233–3.528。核验发现演示库独立但复用默认套接字，已改为各次显式指定私有套接字重测，未执行实际重试。 | 78 | `2027-01-01T23:40:39+08:00` |
| R27 | 3 | PASS: 70 项测试、16 张图均 PASS/0，3.047–3.522。1 张低于 3.2 目标。收件人中英展开、收起，会议卡标题不再被截。两条同名订阅多选后，筛选隐藏的一项仍可核对。定位冷启、缩窗和待回复复验正常。一度检测演示窗口激活，守护中止，改为隐藏启动后 6 次均无激活。 | 81 | `2027-01-01T23:59:06+08:00` |
| R28 | 2 | 收官前余量补发 | 83 | `2027-01-02T00:01:44+08:00` |
