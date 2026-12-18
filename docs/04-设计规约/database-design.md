# 数据库设计（ER 图 + 表结构）

> 版本：v1.0（2026-12-18，第 6 课检查点）｜ 作者：架构工程师 ｜ 评审：R-02
> 依据：SRS §3.2 领域状态机、§3.3 核心数据实体、§4 非功能需求；MySQL 8 + utf8mb4 + InnoDB（SRS §1.4）
> 教师清单二自检：核心表齐（§6 用例↔表覆盖矩阵）；主外键讲得清（§5）；不重复存储（§4 三范式论证）
> 同步物：db/schema.sql（生产 DDL）；H2 测试库 schema 待测试基建落地同步（第 7 课）

## 1. 设计依据

SRS §3.3 需求层面固定 7 个核心数据实体。本设计将其落为 **8 张表**：7 个实体一对一落表，另新增 **category 分类字典表**（设计决策，见 §4.3 三范式论证——分类名是 REQ-02 检索条件与 REQ-14 管理员改分类的管理对象，按「一条信息只存一处」须独立成表）。

表命名与 SRS §3.3、models/class-diagram.mmd 实体名一致（User→`user`、LostItem→`lost_item`、FoundItem→`found_item`、Claim→`claim`、StatusLog→`status_log`、CollectionPoint→`collection_point`、Notification→`notification`）。

## 2. ER 图

源文件：[er.mmd](er.mmd)（Mermaid，可重新生成；语法经官方 @mermaid-js/parser 校验）

```mermaid
erDiagram
    USER ||--o{ LOST_ITEM : "发布"
    USER ||--o{ FOUND_ITEM : "发布/代录"
    USER ||--o{ CLAIM : "申请(claimant)/审核(reviewed_by)"
    USER ||--o{ NOTIFICATION : "接收"
    USER |o--o{ STATUS_LOG : "操作人(可空=系统)"
    CATEGORY ||--o{ LOST_ITEM : "分类"
    CATEGORY ||--o{ FOUND_ITEM : "分类"
    COLLECTION_POINT ||--o{ FOUND_ITEM : "代录来源(仅 OFFLINE)"
    FOUND_ITEM ||--o{ CLAIM : "被申请认领"

    USER {
        bigint id PK "自增主键"
        varchar account UK "学号/邮箱，REQ-04 唯一"
        varchar nickname "昵称，REQ-05 展示"
        varchar password_hash "BCrypt 60 位，NFR-02"
        enum role "USER/ADMIN，REQ-17（ADMIN 预置）"
        enum status "ACTIVE/DISABLED，REQ-16"
        tinyint login_fail_count "连续失败次数，REQ-05"
        datetime locked_until "锁定至，REQ-05 锁 10 分钟"
        datetime created_at
        datetime updated_at
    }

    CATEGORY {
        bigint id PK
        varchar name UK "分类名只存一处（3NF，REQ-14 改分类）"
    }

    LOST_ITEM {
        bigint id PK
        bigint publisher_id FK "→user.id，REQ-07/08"
        bigint category_id FK "→category.id，REQ-02 检索"
        varchar name "物品名，REQ-07 必填"
        varchar location "地点，REQ-07 必填"
        datetime lost_time "丢失时间，REQ-07 必填"
        varchar description "描述，可空"
        varchar contact "联系方式原值，读出时掩码（NFR-02）"
        enum contact_visible "PUBLIC/PRIVATE，REQ-07"
        enum status "SEEKING/COMPLETED/TAKEN_DOWN，SRS §3.2"
        datetime created_at
        datetime updated_at
    }

    FOUND_ITEM {
        bigint id PK
        bigint publisher_id FK "→user.id；代录时展示为代收点名称（REQ-15）"
        bigint category_id FK "→category.id，REQ-14 改分类"
        bigint collection_point_id FK "→collection_point.id，可空（仅 OFFLINE，REQ-15）"
        varchar name "物品名，REQ-06 必填"
        varchar location "拾获地点，REQ-06 必填"
        datetime found_time "拾获时间，REQ-06 必填"
        varchar description "描述，可空"
        enum source "USER/OFFLINE，REQ-15 来源标注"
        varchar return_location "归还地点（审核通过时填写；代录默认取代收点），REQ-13/15"
        enum status "PENDING_CLAIM/CLAIM_REVIEW/PENDING_RETURN/RETURNED/TAKEN_DOWN，SRS §3.2"
        datetime created_at
        datetime updated_at
    }

    CLAIM {
        bigint id PK
        bigint found_item_id FK "→found_item.id，REQ-09"
        bigint claimant_id FK "→user.id，REQ-09"
        varchar description "特征描述，≥10 字（业务层校验），REQ-09"
        enum status "REVIEWING/APPROVED/REJECTED/WITHDRAWN，SRS §3.2"
        varchar reject_reason "驳回理由 ≥5 字，可空，REQ-11"
        bigint reviewed_by FK "→user.id，可空"
        datetime reviewed_at "可空"
        datetime created_at
    }

    STATUS_LOG {
        bigint id PK
        enum entity_type "LOST_ITEM/FOUND_ITEM/CLAIM，多态关联（无 FK，见 §5）"
        bigint entity_id "对应实体 id"
        bigint operator_id FK "→user.id，可空（系统自动动作=null，REQ-11/14）"
        varchar operator_name "操作人昵称快照（审计例外，见 §4.3）"
        varchar from_status "原状态，REQ-20 五字段"
        varchar to_status "新状态，REQ-20 五字段"
        varchar reason "理由，REQ-20 五字段"
        datetime created_at "时间，REQ-20 五字段（按时间正序导出）"
    }

    COLLECTION_POINT {
        bigint id PK
        varchar name "代收点名称，REQ-03 展示 ≥3 个"
        varchar building "楼栋，REQ-03"
        varchar hours "开放时段，REQ-03"
        varchar location_desc "位置说明，REQ-03"
    }

    NOTIFICATION {
        bigint id PK
        bigint user_id FK "→user.id，REQ-13"
        enum type "CLAIM_APPROVED/CLAIM_REJECTED/CLAIM_AUTO_REJECTED/ITEM_TAKEN_DOWN"
        enum channel "SMTP/SERVER_CHAN，双通道（R-01）"
        varchar content "内容（物品名/编号/归还地点；驳回含理由原文），REQ-13"
        enum delivery_status "PENDING/SENT/FAILED，NFR-03 重试队列"
        tinyint retry_count "已重试次数 ≤3，REQ-13"
        datetime sent_at "可空"
        datetime created_at
    }
```

## 3. 表结构（完整 DDL 见 db/schema.sql）

### 3.1 user —— 账号与角色

| 字段 | 类型 | 约束 | 说明（对应需求） |
|---|---|---|---|
| id | BIGINT | PK AUTO_INCREMENT | 主键 |
| account | VARCHAR(64) | UNIQUE NOT NULL | 学号/邮箱；注册唯一性校验（REQ-04） |
| nickname | VARCHAR(32) | NOT NULL | 登录后展示昵称（REQ-05） |
| password_hash | VARCHAR(60) | NOT NULL | BCrypt 哈希，不可逆（NFR-02） |
| role | ENUM('USER','ADMIN') | NOT NULL DEFAULT 'USER' | RBAC 三角色之登录角色（REQ-17）；ADMIN 由部署者预置，不开放注册（SRS §2.2） |
| status | ENUM('ACTIVE','DISABLED') | NOT NULL DEFAULT 'ACTIVE' | 禁用账号（REQ-16）；禁用后登录被拒 |
| login_fail_count | TINYINT | NOT NULL DEFAULT 0 | 连续失败计数，登录成功清零（REQ-05） |
| locked_until | DATETIME | NULL | 连续 5 次错 → 锁 10 分钟；登录时校验（REQ-05） |
| must_change_password | TINYINT(1) | NOT NULL DEFAULT 0 | 首登强制修改：临时密码登录后必须先改密（REQ-18） |
| temp_password_expires_at | DATETIME | NULL | 临时密码过期时间（24 小时一次性，过期失效，REQ-18）；临时密码哈希复用 password_hash 列，不另存明文 |
| created_at / updated_at | DATETIME | NOT NULL | 审计与「7 天按天曲线」依据（REQ-19） |

### 3.2 category —— 分类字典（设计新增）

| 字段 | 类型 | 约束 | 说明 |
|---|---|---|---|
| id | BIGINT | PK AUTO_INCREMENT | 分类编号（引用编号，3NF） |
| name | VARCHAR(32) | UNIQUE NOT NULL | 分类名只存一处；改分类=改 found_item/lost_item 的 category_id（REQ-14） |

> 初始数据由 schema.sql 预置（证件卡片/电子产品/书籍文具/衣物鞋帽/水杯雨伞/钥匙饰品/其他）。新增分类不要求改任何业务表的 DDL（REQ-14 改分类只 update 编号）。

### 3.3 lost_item —— 失物记录

| 字段 | 类型 | 约束 | 说明 |
|---|---|---|---|
| id | BIGINT | PK | 主键（详情页/编辑目标） |
| publisher_id | BIGINT | FK→user.id NOT NULL | 发布者；越权编辑他人记录返回 403 依据（REQ-08） |
| category_id | BIGINT | FK→category.id NOT NULL | 分类检索条件（REQ-02） |
| name | VARCHAR(64) | NOT NULL | 物品名（必填，REQ-07） |
| location | VARCHAR(64) | NOT NULL | 丢失地点（必填，REQ-07） |
| lost_time | DATETIME | NOT NULL | 丢失时间（必填，REQ-07） |
| description | VARCHAR(500) | NULL | 描述；关键词包含匹配的范围（REQ-02） |
| contact | VARCHAR(64) | NULL | 联系方式**原值**存储；读出时按规则掩码（NFR-02），掩码逻辑在业务层不落库 |
| contact_visible | ENUM('PUBLIC','PRIVATE') | NOT NULL DEFAULT 'PRIVATE' | 公开/不公开即时同步详情页（REQ-07） |
| status | ENUM('SEEKING','COMPLETED','TAKEN_DOWN') | NOT NULL DEFAULT 'SEEKING' | 寻找中/已完成/已下架（SRS §3.2）；默认筛选排除非 SEEKING（REQ-08） |
| created_at / updated_at | DATETIME | NOT NULL | 编辑后时间戳同步更新（REQ-08） |

### 3.4 found_item —— 招领记录

| 字段 | 类型 | 约束 | 说明 |
|---|---|---|---|
| id | BIGINT | PK | 主键（认领申请的目标） |
| publisher_id | BIGINT | FK→user.id NOT NULL | 发布者/代录管理员 |
| category_id | BIGINT | FK→category.id NOT NULL | 分类（REQ-02/14） |
| collection_point_id | BIGINT | FK→collection_point.id NULL | 仅 source=OFFLINE 时非空；展示「来源：线下代收」且发布者显示代收点名称（REQ-15） |
| name / location / found_time | VARCHAR/DATETIME | NOT NULL | 4 必填字段之三（REQ-06 低门槛） |
| description | VARCHAR(500) | NULL | 描述（REQ-06 可选） |
| source | ENUM('USER','OFFLINE') | NOT NULL DEFAULT 'USER' | 来源标注（REQ-15） |
| return_location | VARCHAR(128) | NULL | 归还地点：审核通过时管理员填写（REQ-13 邮件含归还地点）；代录记录默认取代收点信息（REQ-15） |
| status | ENUM('PENDING_CLAIM','CLAIM_REVIEW','PENDING_RETURN','RETURNED','TAKEN_DOWN') | NOT NULL DEFAULT 'PENDING_CLAIM' | 待认领/认领待审/待归还/已归还/已下架（SRS §3.2） |
| created_at / updated_at | DATETIME | NOT NULL | created_at 兼作防灌水计数依据（REQ-06：10 分钟内第 4 条）；「待归还」超 7 天判断用 updated_at（REQ-12/19） |

### 3.5 claim —— 认领申请

| 字段 | 类型 | 约束 | 说明 |
|---|---|---|---|
| id | BIGINT | PK | 申请编号 |
| found_item_id | BIGINT | FK→found_item.id NOT NULL | 所属招领记录 |
| claimant_id | BIGINT | FK→user.id NOT NULL | 申请人（个人中心「我的申请」，REQ-10） |
| description | VARCHAR(500) | NOT NULL | 特征描述；≥10 字在业务层校验（REQ-09） |
| status | ENUM('REVIEWING','APPROVED','REJECTED','WITHDRAWN') | NOT NULL DEFAULT 'REVIEWING' | 审核中/已通过/已驳回/已撤回（SRS §3.2） |
| reject_reason | VARCHAR(200) | NULL | 驳回理由（≥5 字业务层校验）且申请人可见（REQ-11） |
| reject_type | ENUM('NORMAL','FALSE_CLAIM') | NULL | 驳回类型；FALSE_CLAIM＝冒领判定——「累计 3 次冒领判定可禁用」的数据载体（REQ-16）；计数由 COUNT 派生不冗余（§4.2） |
| reviewed_by | BIGINT | FK→user.id NULL | 审核管理员（留痕） |
| reviewed_at | DATETIME | NULL | 审核时间 |
| created_at | DATETIME | NOT NULL | 同记录待审 ≤3 条计数依据（REQ-09） |

### 3.6 status_log —— 流转日志（三段留痕硬约束）

| 字段 | 类型 | 约束 | 说明 |
|---|---|---|---|
| id | BIGINT | PK | 日志编号 |
| entity_type | ENUM('LOST_ITEM','FOUND_ITEM','CLAIM') | NOT NULL | 多态关联的类型侧（见 §5） |
| entity_id | BIGINT | NOT NULL | 多态关联的实例侧 |
| operator_id | BIGINT | FK→user.id NULL | 操作人；**系统自动动作（自动驳回）为 NULL**（REQ-11/14） |
| operator_name | VARCHAR(32) | NOT NULL | 操作人昵称快照；系统动作='系统'（审计例外，见 §4.3） |
| from_status / to_status | VARCHAR(32) | NOT NULL | 原/新状态（REQ-20 五字段之二、三） |
| reason | VARCHAR(200) | NOT NULL | 变更理由（五字段之四；驳回理由原文等） |
| created_at | DATETIME | NOT NULL | 变更时间（五字段之一；导出按时间正序，REQ-20） |

> SRS §3.2 硬约束：**每次状态变更必须写本表**（时间、操作人、原状态、新状态、理由），由业务层在状态流转的同一事务内写入——支撑「100% 归还留痕」目标（REQ-12/20）。

### 3.7 collection_point —— 线下代收点

| 字段 | 类型 | 约束 | 说明 |
|---|---|---|---|
| id | BIGINT | PK | 代收点编号 |
| name | VARCHAR(64) | NOT NULL | 名称（≥3 个展示，REQ-03） |
| building | VARCHAR(64) | NOT NULL | 楼栋（REQ-03） |
| hours | VARCHAR(64) | NOT NULL | 开放时段（REQ-03） |
| location_desc | VARCHAR(200) | NULL | 位置说明（REQ-03） |

> 只做信息展示与代录引用，不建楼管账号体系（SRS §1.2 明确不做）。

### 3.8 notification —— 通知记录（NFR-03 重试队列）

| 字段 | 类型 | 约束 | 说明 |
|---|---|---|---|
| id | BIGINT | PK | 通知编号 |
| user_id | BIGINT | FK→user.id NOT NULL | 接收人 |
| type | ENUM('CLAIM_APPROVED','CLAIM_REJECTED','CLAIM_AUTO_REJECTED','ITEM_TAKEN_DOWN') | NOT NULL | 审核通过/驳回/系统自动驳回/违规下架通知（REQ-13/14） |
| channel | ENUM('SMTP','SERVER_CHAN') | NOT NULL | 主通道/备通道（风险 R-01 双通道） |
| content | VARCHAR(1000) | NOT NULL | 含物品名/编号/归还地点；驳回含理由原文（REQ-13） |
| delivery_status | ENUM('PENDING','SENT','FAILED') | NOT NULL DEFAULT 'PENDING' | 投递状态（重试队列状态机） |
| retry_count | TINYINT | NOT NULL DEFAULT 0 | 已重试次数，≤3（REQ-13「每 5 分钟重试最多 3 次」） |
| sent_at | DATETIME | NULL | 投递成功时间 |
| created_at | DATETIME | NOT NULL | 入队时间（重试扫描按此排序） |

## 4. 三范式论证（教师清单二：「哪条信息存了两处」现场查）

### 4.1 一条信息只存一处，其余用编号引用

| 信息 | 只存处 | 其余表怎么引用 |
|---|---|---|
| 分类名 | category.name（唯一） | found_item/lost_item 只存 category_id——改分类只 update 一条记录的编号，新分类立即在检索命中、旧分类不再出现（REQ-14） |
| 代收点名称/楼栋/开放时段 | collection_point | found_item 只存 collection_point_id——改开放时段只改一处，详情页与代录记录自动同步（REQ-03/15） |
| 联系方式 | lost_item.contact（原值一份） | 掩码不落库，读出时由业务层统一掩码——不存在「两份联系方式不一致」（NFR-02） |
| 昵称 | user.nickname | 列表/详情/审核页一律 JOIN user 取当前昵称，不复制进 claim/found_item |

### 4.2 状态「看起来两处」的澄清（重点论证）

`found_item.status`（认领待审）与 `claim.status`（审核中）**不是重复存储**：

- 语义不同：前者是**物品**状态机（SRS §3.2 招领记录状态机），后者是**申请**生命周期（认领申请状态机）——需求把两者定为两个独立状态机，各自有合法流转；
- 用途不同：物品列表页按 found_item.status 筛选；审核列表按 claim.status 过滤——删除任何一列都无法同时高效服务两类查询；
- **一致性靠事务而非派生**：状态迁移（提交申请→物品转认领待审；通过→物品转待归还+其余申请自动驳回）在业务层**同一事务**内原子完成，并同事务写 status_log 留痕。派生列会牺牲「每次状态变更写日志」的硬约束（SRS §3.2）。

### 4.2b 「累计 3 次冒领判定」的计数不落库（可派生数据不冗余）

REQ-16 要求「累计 3 次冒领判定可禁用」。设计上只存**事实**（claim.reject_type='FALSE_CLAIM'），不存派生计数列——「累计 N 次」由 `COUNT(claim WHERE claimant_id=? AND reject_type='FALSE_CLAIM')` 在驳回动作时现算（管理端低频动作，无性能问题）。存计数列的风险是计数与明细不一致（经典冗余失效点：明细回滚/人工改单时计数漂移）。计数在业务层（ReviewService 驳回时判定 → AdminService 禁用建议）计算。

### 4.3 一个自觉的 3NF 例外（审计快照）

`status_log.operator_name` 存昵称**快照**而非只存 operator_id：REQ-20 要求日志「完整无遗漏」且昵称可被修改——若只存编号，导出时 JOIN 得到的昵称是**当下**的昵称，历史日志内容会随用户改名而变，违背审计留痕本意。审计日志保留当时值是通行做法（REQ-20 压过 3NF），已在 ER 图标注「审计例外」。同理 status_log 的 from_status/to_status 用 VARCHAR 而非 ENUM：状态值随状态机演进可能新增，日志表是**追加只写**表，历史值不允许被 DDL 变更重写。

## 5. 主外键关系表

| 关系 | 基数 | 外键 | 说明 |
|---|---|---|---|
| user → lost_item | 1:N | lost_item.publisher_id | 一个用户可发布多条失物（REQ-07/08 越权 403 判断） |
| user → found_item | 1:N | found_item.publisher_id | 发布/代录（REQ-06/15） |
| user → claim（申请） | 1:N | claim.claimant_id | 我的申请列表（REQ-10） |
| user → claim（审核） | 1:N | claim.reviewed_by | 审核留痕（可空） |
| user → notification | 1:N | notification.user_id | 一人多条通知（REQ-13） |
| user → status_log | 0..N:N | status_log.operator_id | 操作人可空（系统自动动作，REQ-11/14） |
| category → lost_item / found_item | 1:N | category_id | 分类检索与改分类（REQ-02/14） |
| collection_point → found_item | 1:N（可空） | collection_point_id | 仅 OFFLINE 代录（REQ-15） |
| found_item → claim | 1:N | claim.found_item_id | 一条招领对多条申请（待审 ≤3，REQ-09） |
| status_log → 三实体 | 多态，无 FK | entity_type + entity_id | MySQL 无多态外键；一致性由业务层事务保证（SRS §3.2 硬约束）；索引 (entity_type, entity_id) 支撑按记录查轨迹（详情页/REQ-20 导出） |

## 6. 用例 ↔ 表覆盖矩阵（教师清单二：「每个用例动的数据，表里找得到吗」）

| 用例 | 动的表 | 用例 | 动的表 |
|---|---|---|---|
| F01 浏览列表 | found_item / lost_item / category / collection_point | F11 审核申请 | claim / found_item / status_log / notification |
| F02 检索 | found_item / lost_item / category | F12 确认归还 | found_item / status_log |
| F03 详情+代收点 | found_item / lost_item / collection_point | F13 邮件通知 | notification（投递）+ user（地址） |
| F04 注册 | user | F14 违规下架/改分类 | found_item / lost_item / claim / status_log / notification |
| F05 登录退出 | user（fail_count/locked_until） | F15 代录 | found_item / collection_point / status_log |
| F06 发布招领 | found_item / status_log | F16 禁用账号 | user / claim / status_log |
| F07 发布失物 | lost_item / status_log | F17 RBAC | user（角色）+ 审计日志 |
| F08 编辑/下架/找回 | lost_item / found_item / status_log | F18 人工重置密码 | user（临时密码哈希） |
| F09 提交认领申请 | claim / found_item / status_log | F19 统计看板 | found_item / lost_item / claim / notification |
| F10 查看/撤回申请 | claim / found_item / status_log | F20 导出日志 | status_log / user（昵称脱敏） |

> 结论：20 个用例全部落在 8 张表上，无「表里找不到的数据」。

## 7. 状态机落库（SRS §3.2 → ENUM 合法值）

| 实体 | ENUM 值（DB 层兜底） | 合法流转校验位置 |
|---|---|---|
| lost_item.status | SEEKING / COMPLETED / TAKEN_DOWN | 业务层状态机（SRS §3.2 失物记录表 3 行流转） |
| found_item.status | PENDING_CLAIM / CLAIM_REVIEW / PENDING_RETURN / RETURNED / TAKEN_DOWN | 业务层状态机（SRS §3.2 招领记录表 7 行流转；RETURNED/TAKEN_DOWN 为终态） |
| claim.status | REVIEWING / APPROVED / REJECTED / WITHDRAWN | 业务层状态机（SRS §3.2 认领申请表 5 行流转） |

规则：**合法流转在业务层集中校验**（一处改流转规则），DB 的 ENUM 作为最后防线（非法值写不进库）；每次流转**同事务**写 status_log（SRS §3.2 硬约束）。

## 8. 索引与性能（NFR-01：三条件检索 ≤2 秒）

| 表 | 索引 | 服务场景 |
|---|---|---|
| found_item | (status, category_id) | 默认筛选（状态）+分类检索（REQ-02）；(status, updated_at) 支持超时清单（待归还超 7 天，REQ-12/19） |
| lost_item | (status, category_id) | 同上（寻找中默认筛选+分类） |
| claim | (found_item_id, status) | 同记录待审 ≤3 条校验、通过后其余自动驳回（REQ-09/11）；(claimant_id) 我的申请（REQ-10） |
| status_log | (entity_type, entity_id, created_at) | 按记录查轨迹、导出按时间正序（REQ-20） |
| notification | (delivery_status, retry_count, created_at) | 重试队列每 5 分钟扫描（REQ-13/NFR-03） |
| user | UNIQUE(account) | 登录/注册唯一性（REQ-04/05） |

- 关键词「包含匹配」（LIKE '%kw%'）在 500 条记录假设下毫秒级（SRS §1.4 规模假设）；量级超 1 万条再评估全文索引/ES（演进预案，不提前设计）。
- 200 并发（NFR-01）：查询均走索引或小表全扫，无 join 大表风险；95% 2 秒内返回在迭代 3 用验收用例实测（NFR-01 的 Given/When/Then）。

## 9. 敏感字段与合规（NFR-02）

- 密码只存 **BCrypt 哈希**（VARCHAR(60)），无明文/可逆存储（NFR-02 第一场景：直接查库不可见密码）；
- 联系方式存**原值一份**（见 §4.1），**读出时掩码**：游客/非本人/非管理员 → 中间四位掩码；PUBLIC 且已登录 → 完整；本人/管理员 → 完整（REQ-07）；CSV 导出统一脱敏，不含完整手机号（REQ-20）；
- 采集字段仅 account/nickname/password（NFR-02 第三场景），不采集身份证/住址/家庭信息——表结构上就没有对应列（「不存在」比「不显示」更彻底）。

## 10. 同步与迁移约定

- 生产 DDL：db/schema.sql（MySQL 8，utf8mb4，InnoDB，含初始分类与代收点种子数据）；
- 测试库：H2 内存库 schema 待测试基建落地时同步（第 7 课测试计划），承诺写入 schema.sql 头注释；
- 后续结构变更走 PR 模板「是否涉及数据库」流程：改 schema.sql + 同步 database-design.md 本文件 + 变更记录登记，不允许只改一半。

## 修订记录

| 版本 | 日期 | 变更 |
|---|---|---|
| v1.0 | 2026-12-18 | 初稿：ER 图、8 表结构、三范式论证（含审计快照例外）、主外键关系、用例覆盖矩阵、状态机落库、索引与合规 |
