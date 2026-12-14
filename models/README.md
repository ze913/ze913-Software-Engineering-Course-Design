# 分析模型包（models/）

> 第 4 课检查点：`models/` 目录建立，模型源文件（Mermaid .mmd）经 PR 合并。
> 2026-12-07 由 docs/03-需求分析模型/ 整体迁入（变更记录 CR-01）；docs/03 保留为索引。
> 规则不变：**每张图一个 PR**；模型须能手工绘制（期末考查）；「为再生成而设计」——.mmd 入库、图随时重新生成。

## 文件清单

| 模型 | 文件 | 状态 |
|---|---|---|
| 用例图 | usecase-diagram.mmd | v1（2026-11-30 初稿，PR #28；2026-12-07 迁入；2026-12-14 随定稿 R-01） |
| 类图（23 个分析类） | class-diagram.mmd | v1 定稿（2026-12-07 入库，2026-12-14 评审通过 R-01） |
| 状态图 ×3（关键类，含异常路径） | state-FoundItem.mmd / state-LostItem.mmd / state-Claim.mmd | v1 定稿（2026-12-07 入库，2026-12-14 评审通过 R-01） |
| 顺序图 ×5（关键场景，与用例一一对应） | sequence-F06 / -F09 / -F11 / -F12 / -F17 | v1 定稿（2026-12-07 入库，2026-12-14 评审通过 R-01） |
| CRC 卡 | crc-cards.md | 不单独交付（第 5 课定稿评估结论，见下） |
| 用例活动图（细化用例） | activity-<用例名>.mmd | 不单独交付（第 5 课定稿评估结论，见下） |

> 第 5 课定稿评估结论（review Issue #31 意见 4 闭环）：
> - **CRC 卡不单独交付**——检查点定稿清单为"类/状态/顺序图源文件合并"；CRC 卡在课堂上用作评审演练工具（Ch10），其"每个类一句话职责"的作用已固化在本 README「类职责一句话」表与 class-diagram.mmd 的操作标注中。
> - **活动图不单独交付**——行为建模三视角中检查点要求"状态图管一生＋顺序图管一次交互"；活动图（管一条流程）非本期交付物，关键用例流程已由顺序图 ×5 覆盖。若后续设计阶段需要补充，走 change-request 流程申请。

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

> 边界类＝角色入口、只做转发不做业务：AdminController 挂 5 个用例（F14/15/16/19/20）即此模式——业务职责分给 AdminService / StatsService / ExportService，不构成"万能类"（R-01 评审澄清）。

### 类职责一句话（第 5 课评审清单1 证据："每个类一句话职责说得出吗"）

| 层 | 类 | 一句话职责 | 指回需求 |
|---|---|---|---|
| 实体 | User | 管账号与角色状态（正常/禁用、USER/ADMIN） | REQ-04/05/16/18 |
| 实体 | LostItem | 管失物信息与"寻找中/已完成/已下架"生命周期 | REQ-07/08/14 |
| 实体 | FoundItem | 管招领信息与"待认领→已归还"全生命周期 | REQ-06/09/11/12 |
| 实体 | Claim | 管认领申请与审核结果（≥10 字描述、≥5 字驳回理由） | REQ-09/10/11 |
| 实体 | StatusLog | 管每次状态变更的留痕（时间/操作人/前后状态/理由） | REQ-20 |
| 实体 | CollectionPoint | 管线下代收点展示信息 | REQ-03/15 |
| 实体 | Notification | 管通知内容与投递状态（≤3 次重试） | REQ-13、NFR-03 |
| 边界 | BrowseController | 游客只读浏览/检索入口 | F01–F03 |
| 边界 | AuthController | 注册/登录/密码重置入口 | F04/F05/F18 |
| 边界 | PublishController | 发布与维护入口 | F06–F08 |
| 边界 | ClaimController | 认领申请入口 | F09/F10 |
| 边界 | ReviewController | 审核与归还入口 | F11/F12 |
| 边界 | AdminController | 管理端入口（只转发不做业务） | F14–F16/F19/F20 |
| 控制 | SearchService | 三条件组合检索与计数（≤2 秒） | REQ-02、NFR-01 |
| 控制 | AuthService | 注册校验/登录与锁定/临时密码重置 | REQ-04/05/18 |
| 控制 | PublishService | 发布防灌水/编辑下架/联系方式脱敏 | REQ-06/07/08、NFR-02 |
| 控制 | ClaimService | 提交校验/待审上限/撤回回退 | REQ-09/10 |
| 控制 | ReviewService | 审核通过与驳回/其余自动驳回/确认归还 | REQ-11/12 |
| 控制 | AdminService | 违规下架/改分类/代录/禁用账号 | REQ-14/15/16 |
| 控制 | StatsService | 看板统计/超时清单 | REQ-19/12 |
| 控制 | ExportService | CSV 导出/敏感字段脱敏 | REQ-20、NFR-02 |
| 控制 | MailService | 邮件投递与失败重试（NFR-03 降级） | REQ-13、NFR-03 |
| 横切 | SecurityInterceptor | 接口层 RBAC 拦截＋审计日志 | REQ-17 |
| 外部 | SMTP | 邮件投递（外部系统·次参与者） | REQ-13 |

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
