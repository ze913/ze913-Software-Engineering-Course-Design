# 分析模型包（models/）

> 第 4 课检查点：`models/` 目录建立，模型源文件（Mermaid .mmd）经 PR 合并。
> 2026-12-07 由 docs/03-需求分析模型/ 整体迁入（变更记录 CR-01）；docs/03 保留为索引。
> 规则不变：**每张图一个 PR**；模型须能手工绘制（期末考查）；「为再生成而设计」——.mmd 入库、图随时重新生成。

## 文件清单

| 模型 | 文件 | 状态 |
|---|---|---|
| 用例图 | usecase-diagram.mmd | v1（2026-11-30 初稿，PR #28；2026-12-07 迁入） |
| 类图（23 个分析类） | class-diagram.mmd | v1（2026-12-07，待评审） |
| 状态图 ×3（关键类，含异常路径） | state-FoundItem.mmd / state-LostItem.mmd / state-Claim.mmd | v1（2026-12-07，待评审） |
| 顺序图 ×5（关键场景，与用例一一对应） | sequence-F06 / -F09 / -F11 / -F12 / -F17 | v1（2026-12-07，待评审） |
| CRC 卡 | crc-cards.md | 未开始（第 5 课定稿时评估） |
| 用例活动图（细化用例） | activity-<用例名>.mmd | 未开始（第 5 课定稿时评估） |

## 互查三问对照（对话4 组间互查）

### 问一：类图覆盖所有用例吗？——类图 ↔ 用例覆盖矩阵

| 模块 | 边界类 | 控制类 | 实体类 | 覆盖用例 |
|---|---|---|---|---|
| 浏览检索 | BrowseController | SearchService | FoundItem、LostItem、CollectionPoint | F01、F02、F03 |
| 认证 | AuthController | AuthService | User | F04、F05、F18 |
| 发布管理 | PublishController | PublishService | LostItem、FoundItem、StatusLog | F06、F07、F08 |
| 认领申请 | ClaimController | ClaimService | Claim、FoundItem、StatusLog | F09、F10 |
| 审核归还 | ReviewController | ReviewService | Claim、FoundItem、StatusLog | F11、F12 |
| 邮件通知 | —（由 Review/Admin 服务触发） | MailService | Notification、SMTP（外部） | F13、NFR-03 |
| 管理端 | AdminController | AdminService、StatsService、ExportService | FoundItem、LostItem、User、Claim、CollectionPoint、StatusLog | F14、F15、F16、F19、F20 |
| 权限横切 | —（接口层拦截） | SecurityInterceptor | User | F17 |

合计 23 个分析类（≥15 ✓）：实体 7＋边界 6＋控制 9＋横切 1；SMTP 为外部系统（次参与者）。

### 问二：状态图遗漏异常路径吗？——失败场景对照

| 状态图 | 异常路径（互查"专挑失败场景"） |
|---|---|
| state-FoundItem | 待审全部撤回/驳回 → 回退"待认领"（F10/F11）；违规下架 → "已下架"终态＋待审自动驳回（F14）；"待归还"超 7 天 → 超时清单（F12） |
| state-LostItem | 管理员违规下架（F14）；发布者自主下架（F08） |
| state-Claim | 申请人撤回（F10）；系统自动驳回（物品被下架/被他人认领，F11/F14）；驳回理由不足 5 字 → 拒绝（F11） |

自查口诀已内嵌每张图注释：**每个状态有进有出，初态一个、终态明确**。

### 问三：顺序图与用例对应吗？——顺序图 ↔ 用例表

| 顺序图 | 对应用例 | 主参与者 | 场景 |
|---|---|---|---|
| sequence-F06 | UC-F06 发布招领 | USER | 必填校验、防灌水、写日志 |
| sequence-F09 | UC-F09 提交认领申请 | USER | 特征描述 ≥10 字、待审 ≤3 条 |
| sequence-F11 | UC-F11 审核认领申请 | ADMIN | 通过/驳回、自动驳回其余、触发 F13 邮件（含失败重试） |
| sequence-F12 | UC-F12 确认归还 | ADMIN | 终态留痕、超时清单 |
| sequence-F17 | UC-F17 RBAC 权限隔离 | GUEST/USER/ADMIN | 401/403 拦截＋审计日志 |

> 剩余用例（F01/02/03/04/05/07/08/10/13/14/15/16/18/19/20）以类图＋状态图覆盖；其中 F13 已在 sequence-F11 中展示触发点与重试路径。

## 一致性要求

- 每张图顶部注释标注来源需求编号（REQ-ID），保证需求 → 模型可追溯（docs/10-追溯矩阵.md 已回填）；
- 类名/用例名与 SRS 用词一致（§3.1 用例清单、§3.3 数据实体）；
- 只画到"能指导设计"（分几个模块、数据放哪），不画数据库字段与函数签名；
- 语法与一致性由人工评审（AI 只做一致性检查建议，五总则：验证而非信任）；本批文件已用官方 `@mermaid-js/parser` 逐张通过语法校验。

## Mermaid 渲染

- 本地：VS Code Markdown Preview Mermaid Support
- 线上：https://mermaid.live
