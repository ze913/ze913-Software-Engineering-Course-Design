# 概要设计（体系结构设计）

> 版本：v1.0（2026-12-18，第 6 课检查点）｜ 作者：架构工程师 ｜ 评审：R-02（评审单 docs/09-评审记录/R-02-概要设计.md）
> 依据：docs/02-SRS.md v1.3（定稿）、models/ 分析模型（类图 23 类/状态图 ×3/顺序图 ×5，R-01 评审通过）
> 教师三张清单自检：清单一 架构有据（§2 说得出「放弃了什么」；§4 每层职责一句话；§5 无「万能模块」）；清单二 数据库合理（database-design.md）；清单三 接口是契约（api-contract.md + openapi.yaml）

## 1. 设计依据与定位

概要设计三件套的定位（第 6 课引入）：**架构图＝整栋楼的平面图**（房间怎么分、走廊怎么连）、**数据库 ER 图＝家当台账**（有哪些表、什么关系）、**API 契约＝门窗尺寸单**（每个接口进出什么）。三张图齐了，写代码的人才知道往哪儿砌墙。

- 需求来源：SRS v1.3 全部 20 条功能需求 + 3 条非功能需求（NFR-01 性能 / NFR-02 安全 / NFR-03 可用性）
- 模型来源：models/ 分析模型（23 个分析类，R-01 评审通过）——设计是「把分析模型落到骨架」，类名、用例名与 SRS 用词一致
- 环境约束：JDK 17 + Spring Boot + MyBatis + MySQL 8（SRS §1.4）；单人一个仓库（docs/00）

## 2. 架构风格选型：单体分层（ADR-001）

**决策：单体 + 三层分层（界面/业务/数据）+ 端口适配补充（基础设施层）。**

### 2.1 为什么选它

| 理由 | 依据 |
|---|---|
| 单人一个仓库、一个进程部署调试链路最短 | docs/00 单人全流程；第 6 课教师对照表「小项目、人少、赶时间——课程设计首选」 |
| 并发假设 200（NFR-01）、记录量假设 500 条（SRS §1.4），单体能力绰绰有余 | SRS §4 NFR-01 |
| 与需求分析模型的 ECB 结构一脉相承：边界类→界面层、控制类→业务层、实体类→数据表，设计建立在定稿模型之上 | models/class-diagram.mmd（23 类，R-01） |
| 第 6 课布置「一到两周内产出能跑的功能切片」，单体分层迭代最快 | 第 6 课布置（迭代计划要求） |
| 状态机流转需要事务原子性（SRS §3.2 硬约束：每次状态变更写流转日志），单库事务最简单可靠 | SRS §3.2、REQ-12/20 |

### 2.2 放弃了什么（说不出放弃什么的选型等于没选）

| 放弃方案 | 放弃的理由 |
|---|---|
| 微服务 | 放弃独立部署、独立伸缩、技术栈异构。代价是服务发现、分布式事务、链路追踪、多服务部署矩阵——单人维护不现实；200 并发无独立伸缩需求。**若并发量级质变（>1 万）再评估拆分，先从缓存/读写分离入手（ADR-001 后果）** |
| 纯单体不分层（大泥球） | 放弃简单直接。代价是业务与 SQL 混杂、无法按层测试、模块边界不清——「模块边界＝上下文边界」，AI 辅助开发也需要清晰的模块切分 |
| DDD 战术分层 | 放弃富领域模型。本项目业务规则核心是状态机流转（SRS §3.2），服务层用例编排足以表达；DDD 建模成本高于收益 |

## 3. 架构图

源文件：[architecture.mmd](architecture.mmd)（Mermaid，可重新生成；语法经官方 @mermaid-js/parser 校验）

```mermaid
flowchart TB
    subgraph 客户端["客户端（浏览器 / 前端页面）"]
        UI["前端 SPA（清单三：给人用的界面，走 REST 契约）"]
    end

    subgraph 界面层["界面层 presentation —— 职责：管参数与权限的脸面，不写业务"]
        SEC["SecurityInterceptor（横切：RBAC 401/403 + 审计日志，REQ-17）"]
        BC["BrowseController（F01–F03 只读）"]
        AC["AuthController（F04/F05/F18）"]
        PC["PublishController（F06–F08）"]
        CC["ClaimController（F09/F10）"]
        RC["ReviewController（F11/F12）"]
        AD["AdminController（F14–F16/F19/F20，只转发）"]
    end

    subgraph 业务层["业务层 service —— 职责：管用例与状态机（事务边界）"]
        SS["SearchService（三条件检索 ≤2s）"]
        AS["AuthService（注册/登录锁定/临时密码）"]
        PS["PublishService（防灌水/脱敏/编辑下架）"]
        CLS["ClaimService（≥10 字/待审≤3 条/撤回回退）"]
        RS["ReviewService（审核通过驳回/归还闭环/自动驳回）"]
        AD2["AdminService（违规下架/改分类/代录/禁用）"]
        STS["StatsService（看板/超时清单）"]
        ES["ExportService（CSV 五字段+脱敏）"]
        MS["MailService（通知排队与重试，经 MailPort 调用）"]
    end

    subgraph 数据层["数据层 mapper —— 职责：管存取（CRUD，无业务规则）"]
        M["User / Category / LostItem / FoundItem / Claim / StatusLog / CollectionPoint / Notification Mapper"]
    end

    subgraph 基础设施层["基础设施层 infra —— 职责：管外部通道（信息隐藏＝提示词边界）"]
        MP["MailPort（端口，业务层只认识它）"]
        SMA["SmtpMailAdapter（主通道）"]
        SCA["ServerChanAdapter（备通道，风险 R-01 缓解）"]
    end

    subgraph 外部["外部系统"]
        DB[("MySQL 8（8 张表，事务保证状态机原子流转）")]
        SMTP["SMTP 邮件服务器（REQ-13）"]
        SC["Server酱 HTTP Webhook（备用通知，NFR-03）"]
    end

    UI -->|"HTTP JSON /api/v1（契约：openapi.yaml）"| SEC
    SEC --> BC
    SEC --> AC
    SEC --> PC
    SEC --> CC
    SEC --> RC
    SEC --> AD
    BC --> SS
    AC --> AS
    PC --> PS
    CC --> CLS
    RC --> RS
    AD --> AD2
    AD --> STS
    AD --> ES
    RS --> MS
    AD2 --> MS
    MS --> MP
    MP --> SMA
    MP --> SCA
    SMA -->|"SMTP 协议（仅出站）"| SMTP
    SCA -->|"HTTPS（仅出站）"| SC
    SS --> M
    AS --> M
    PS --> M
    CLS --> M
    RS --> M
    AD2 --> M
    STS --> M
    ES --> M
    M --> DB
```

> 横切说明：SecurityInterceptor 在界面层入口统一拦截（REQ-17，401/403 并记审计日志）；状态变更留痕（SRS §3.2 硬约束）由业务层每次状态流转经 StatusLogMapper 写日志，非独立横切模块。

## 4. 分层职责（一句话说得清；说不清的是「分层凑数」）

| 层 | 一句话职责 | 不该做的事 |
|---|---|---|
| 界面层 presentation | 管脸面：参数解析/校验、会话与 RBAC 入口、把结果装成契约里写好的 JSON | 不写业务规则、不拼 SQL、不直接调外部系统 |
| 业务层 service | 管用例与状态机：编排、事务边界、防灌水/待审上限/自动驳回/脱敏等业务规则 | 不认识 HTTP 细节、不写 SQL、不碰 SMTP 协议 |
| 数据层 mapper | 管存取：SQL 只做 CRUD 与查询，返回领域对象 | 不藏业务规则（状态流转合法性在业务层校验） |
| 基础设施层 infra | 管外部通道：SMTP 投递、通知重试队列的定时扫描 | 业务层只通过 MailPort 端口看到它（信息隐藏） |
| 横切 SecurityInterceptor | 管权限：接口层 RBAC 拦截（401/403）＋审计日志（REQ-17） | 不依赖任何业务逻辑，可独立测试；审计日志落应用日志（时间/账号/URI/IP/结果），与业务库流转日志（status_log）分家 |

**依赖规则**：只向下依赖（界面→业务→数据）；数据层不依赖业务层；业务层依赖基础设施的**接口（MailPort）而非实现**（依赖倒置——SMTP 细节藏进墙里，换通道/改模板不惊动业务层）。

## 5. 模块划分与职责（8 个模块，与 23 个分析类一一落位）

| 模块 | 界面层 | 业务层 | 数据层（表） | 覆盖用例 |
|---|---|---|---|---|
| 浏览检索 | BrowseController | SearchService | found_item / lost_item / category | F01、F02、F03 |
| 认证 | AuthController | AuthService | user | F04、F05、F18 |
| 发布管理 | PublishController | PublishService | lost_item / found_item / status_log | F06、F07、F08 |
| 认领申请 | ClaimController | ClaimService | claim / found_item / status_log | F09、F10 |
| 审核归还 | ReviewController | ReviewService | claim / found_item / status_log | F11、F12 |
| 邮件通知 | —（Review/Admin 服务触发） | MailService（经 MailPort） | notification | F13、NFR-03 |
| 管理端 | AdminController | AdminService / StatsService / ExportService | found_item / lost_item / user / claim / collection_point / status_log | F14、F15、F16、F19、F20 |
| 权限横切 | SecurityInterceptor | — | user（角色读取） | F17 |

> **「万能模块」警戒**（第 6 课点评）：AdminController 挂 5 个用例但**只转发不写业务**——违规下架/改分类/代录/禁用归 AdminService，看板统计归 StatsService，导出归 ExportService。每个服务一句话职责见表（与 models/README 类职责一句话表一致，R-01 评审澄清）。

## 6. 外部集成点设计（SRS §1.3 唯一外部集成点：SMTP 邮件）

- **端口-适配器**：业务层只依赖 `MailPort`（接口），实现为 `SmtpMailAdapter`（主通道）；`ServerChanAdapter`（备通道，HTTP Webhook，Server酱）——风险 R-01 缓解方案「SMTP 双通道 + Server酱 备用」的设计落地。
- **投递链路（REQ-13「1 分钟内收到」）**：审核动作提交事务后**立即**异步投递一次（秒级）；投递失败落 `notification` 表（PENDING），定时任务每 5 分钟扫描重试，**最多 3 次**；仍失败记告警日志并在统计页显示「通知失败 N 条」（NFR-03）。
- **审核不阻断（NFR-03）**：审核结果 2 秒内落库（含状态流转日志），通知走队列——通知不是唯一信息通道，申请人登录个人中心仍能看到审核结果。
- **内外接口分清**（清单三）：给人用的界面 = REST API（openapi.yaml）；给外部系统的 = SMTP 协议/HTTP Webhook（仅出站，无入站外部接口）；给内部模块的 = Service 方法签名（api-contract.md §3）。

## 7. 与需求分析模型的承接（ECB → 分层，设计建立在定稿模型上）

| 分析模型（models/，R-01） | 设计落位 | 说明 |
|---|---|---|
| 边界类 ×6（Browse/Auth/Publish/Claim/Review/AdminController） | 界面层 Controller ×6 | 名字、职责、覆盖用例不变 |
| 控制类 ×9（Search/Auth/Publish/Claim/Review/Admin/Stats/Export/MailService） | 业务层 Service ×9 | 事务边界在业务层；MailService 依赖 MailPort（设计新增的端口抽象） |
| 实体类 ×7（User/LostItem/FoundItem/Claim/StatusLog/CollectionPoint/Notification） | 数据层 8 张表 | 一对一落表；设计新增 category 字典表（见 database-design.md §4.3 三范式论证） |
| 横切 SecurityInterceptor | 界面层入口拦截 | REQ-17，401/403 + 审计日志 |
| 外部参与者 SMTP | 基础设施层适配器 | REQ-13，双通道 |

## 8. 可测试性与可演进性（AI 时代设计属性）

- **可测试性**：分层 + 端口让每层可独立测试——Controller 用 MockMvc（mock 掉 Service）、Service 用 Mockito（mock 掉 Mapper 与 MailPort）、Mapper 用 H2 集成测试；NFR-03「SMTP 不可达审核不阻断」用 mock MailPort 直接测，不必真的断网。
- **可演进性**：状态机集中在业务层（一处改流转规则）；ENUM 状态在 DB 层兜底（database-design.md §7）；并发增长预案＝缓存→读写分离→再评估拆服务（ADR-001）。
- **AI 时代设计三句话**（第 6 课引入）：
  1. **模块边界＝上下文边界**——每个模块（§5 表一行）就是给 AI 的一包上下文：改发布功能只给 Publish 模块的文件；
  2. **高内聚低耦合＝AI 可理解性**——一个模块只讲一件事（每层/每模块一句话职责已写进 §4/§5），AI 才读得懂改得对；
  3. **信息隐藏＝提示词边界**——SMTP 协议细节、脱敏规则内部实现藏在适配器/服务内，改邮件模板不需要把基础设施细节写进业务层提示词。

## 9. 评审记录

- 评审类型：设计评审（第 6 课检查点：概要设计规约评审签字——架构图＋数据库 ER＋API 契约）
- 评审 Issue：[#35](https://github.com/ze913/ze913-Software-Engineering-Course-Design/issues/35)（review 标签）｜ 评审单归档：docs/09-评审记录/R-02-概要设计.md
- 评审签字：<u>ze913（架构工程师，AI 辅助复核；清单一/二/三 对照结论见评审单）2026-12-18</u>

## 修订记录

| 版本 | 日期 | 变更 |
|---|---|---|
| v1.0 | 2026-12-18 | 初稿：单体分层选型论证（ADR-001）、架构图、分层/模块职责、外部集成点（SMTP 双通道）、可测试性/可演进性 |
