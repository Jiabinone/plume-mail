# Plume Mail 自动进化账本 (Evolution Ledger)

<!-- LEDGER_STATE_START
{
  "branch": "auto-evolve/20270101",
  "base_branch": "main",
  "started_at": "2027-01-01T14:15:14+08:00",
  "last_completed_round": 0,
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
    }
  ],
  "blacklist": [],
  "ui_qa_deferred": [],
  "closing_cleanup_queue": [],
  "rounds": [],
  "cleanup_batches_done": 0,
  "ui_since_last_qa": 3,
  "pending_round_items": [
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
    }
  ],
  "recent_ui_tickets": [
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
    }
  ]
}
LEDGER_STATE_END -->

## 当前状态
- **演化分支**：`auto-evolve/20270101`
- **基准分支**：`main`
- **启动时间**：`2027-01-01T14:15:14+08:00`
- **最近完成轮次**：`0`
- **已交付项数**：`3`
- **已剥离黑名单项数**：`0`
- **延迟视觉验收队列数**：`0`
- **待收官清零挂账数**：`0`

## 已交付的功能
| # | ID | 标题 | Commit | 门禁 | 耗时 | 说明 |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `inbox-row-hierarchy-01` | 压缩列表标记并突出邮件主题 | `f3ebaae6` | swift-targeted(1) | 668.8s | 用现有流式布局合并状态与标签，窄列自动换行，悬浮操作给发件人及主题留出空间。2 项标签边界测试通过。 |
| 2 | `sidebar-account-fit-01` | 让侧栏账号名在窄栏中可辨认 | `dac49660` | swift-targeted(1) | 806.7s | 侧栏按可用宽度显示账号，优先保留当前收件箱，溢出列表可滚动并显示完整邮箱。账号排序、空列表与溢出等 4 项定向测试通过。 |
| 3 | `reader-body-first-01` | 为正文保留首屏阅读空间 | `a14a9f67` | swift-targeted(1) | 1122.9s | 按实际可用高度限制信头与辅助卡片，首屏保留正文并固定风险提示和快捷回复。行动清单默认收起，整行可展开。阅读区、详情工具栏和视图回归共 15 项通过。 |

## CLOSING_CLEANUP_QUEUE（待整理波/收官清零挂账）
（暂无）

## 已剥离黑名单
（暂无）

## UI_QA_DEFERRED 延迟视觉验收队列
（暂无）

## 轮次验收与视觉评分日志
（暂无）
