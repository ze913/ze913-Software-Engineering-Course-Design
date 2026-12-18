# API 契约（接口设计）

> 版本：v1.0（2026-12-18，第 6 课检查点）｜ 作者：架构工程师 ｜ 评审：R-02
> 契约文件：[openapi.yaml](openapi.yaml)（OpenAPI 3.0.3，机器可读，可直接加载进 Swagger UI / Redocly）
> 教师清单三自检：每条接口有入参/出参/报错（openapi.yaml 逐条定义）；内外分清（§2 三张表）；OpenAPI 或等效文档（本文件 + openapi.yaml）

## 1. 契约纪律

- **契约＝门窗尺寸单**（第 6 课引入）：每个接口的入参、出参、报错白纸黑字；写了契约就不许随便改签名，改了就是毁约，调用方全崩。
- **报错也是契约的一部分**：只有「提供查询接口」一句话的不是契约——每条接口的 400/401/403/404/409/423/429 语义在 openapi.yaml 中逐条定义（§4 状态码语义表）。
- **变更流程**：接口变更走 change-request Issue → 兼容性评估（加字段=兼容；改字段名/类型/语义=不兼容，须版本号递增）→ 同步 openapi.yaml、本文件与追溯矩阵 → 关闭 Issue。
- **版本策略**：URL 前缀 `/api/v1`；不兼容变更新增 `/api/v2` 并保留旧版本一个迭代周期。
- **实现与契约的关系**：实现阶段用 springdoc-openapi 生成运行时契约并与本文件比对，不一致即缺陷（验收口径）；契约先行——先写契约后写实现。

## 2. 内外接口分清（清单三）

| 接口类别 | 载体 | 说明 |
|---|---|---|
| 给人用的界面（前端 ↔ 后端） | openapi.yaml 全部 30 个 REST 接口 | 本契约的主体；JSON over HTTP |
| 给外部系统的（仅出站） | SMTP 协议（SmtpMailAdapter）、HTTPS Webhook（ServerChanAdapter） | 无入站外部接口——减少攻击面；协议细节封装在基础设施层（overview-design.md §6） |
| 给内部模块的 | Service 方法签名（§3） | Java 接口，跨模块只允许调用对方 Service 的公开方法，禁止跨模块直接读对方的 Mapper |

## 3. 内部模块间接口（业务层 Service 方法签名节选）

> 完整签名在详细设计（第 7 课，构件级）中展开；此处固定模块间依赖关系（跨模块只认这些方法，禁止绕过）。

| Service | 公开方法（签名节选） | 跨模块调用方 |
|---|---|---|
| SearchService | `PagedResult<FoundItem> searchFound(filter, page, size)` | BrowseController |
| AuthService | `LoginResult register(req)` / `LoginResult login(req)` / `void logout(token)` / `TempPassword resetPassword(userId)` | AuthController、AdminController（重置密码） |
| PublishService | `LostItem publishLost(req, userId)` / `FoundItem publishFound(req, userId)` / `void takeDownFound(id, userId)` | PublishController |
| ClaimService | `Claim submit(foundItemId, req, userId)` / `void withdraw(id, userId)` | ClaimController |
| ReviewService | `Claim approve(id, req, adminId)` / `Claim reject(id, req, adminId)` / `FoundItem confirmReturn(id, adminId)` | ReviewController |
| AdminService | `void takeDownViolation(type, id, req, adminId)` / `void changeCategory(type, id, categoryId, adminId)` / `FoundItem createOffline(req, adminId)` / `User disable(id, req, adminId)` | AdminController |
| StatsService | `Dashboard dashboard()` | AdminController |
| ExportService | `CsvExport exportStatusLogs(filter)` | AdminController |
| MailService | `void enqueue(NotificationType, userId, params)` —— **投递立即异步执行，失败落重试队列** | ReviewService（审核通过/驳回）、AdminService（违规下架/禁用） |

> 依赖约束：MailService 是唯一被跨模块调用的基础设施入口（经 MailPort 端口，overview-design.md §6）；所有 Service 的状态变更必须同事务写 status_log（SRS §3.2 硬约束）。

## 4. 报错规范（统一 Error 结构）

所有非 2xx 响应体统一为 `{code, message, details?}`（openapi.yaml `components.schemas.Error`）：

| HTTP | code | 场景 | 对应需求 |
|---|---|---|---|
| 400 | VALIDATION_ERROR | 参数校验失败（特征描述 <10 字、驳回理由 <5 字、密码 <8 位、两次不一致、缺必填字段、分类不存在） | REQ-04/06/09/11 |
| 401 | UNAUTHORIZED / BAD_CREDENTIALS | 未登录 / 账号或密码错误 | REQ-17 / REQ-05 |
| 403 | FORBIDDEN | 越权（编辑他人记录、USER 调管理端接口）——并记审计日志 | REQ-08/17 |
| 404 | NOT_FOUND | 资源不存在 | REQ-03/08 |
| 409 | STATE_CONFLICT / CLAIM_LIMIT_EXCEEDED / DUPLICATE_ACCOUNT | 状态机不允许该流转 / 待审满 3 条 / 账号已存在 | SRS §3.2 / REQ-09 / REQ-04 |
| 423 | ACCOUNT_LOCKED | 连续 5 次密码错误锁定 10 分钟（details.lockedUntil） | REQ-05 |
| 429 | RATE_LIMITED | 10 分钟内第 4 条发布（防灌水） | REQ-06 |

> RBAC 约定：openapi.yaml 每个操作带 `x-role` 扩展标注（GUEST/USER/ADMIN），SecurityInterceptor 接口层强制（REQ-17）；前端隐藏按钮不作数——后端 401/403 是唯一防线。角色语义：**ADMIN ⊇ USER**（SRS §2.2「ADMIN：USER 全部」）——标注 USER 的端点 ADMIN 亦可访问；标注 ADMIN 的仅管理端。401/403 审计日志落**应用日志**（滚动文件：时间/账号/URI/IP/结果），不落业务库（与流转日志 status_log 分家，避免混淆；如需查询导出再评估审计表，属演进预案）。

## 5. 端点 → 需求映射（追溯链：接口不是凭空来的）

| 端点 | 方法 | x-role | 需求 | 验收标准要点 |
|---|---|---|---|---|
| /api/v1/items/found | GET | GUEST | REQ-01/02 | 分页不弹登录框；三条件组合过滤显示结果数；空结果引导文案 |
| /api/v1/items/lost | GET | GUEST | REQ-01/02 | 同上；默认「寻找中」 |
| /api/v1/items/found/{id} | GET | GUEST | REQ-03 | 六项详情；已归还不可再申请 |
| /api/v1/items/lost/{id} | GET | GUEST | REQ-03/07 | 六项详情；联系方式掩码规则 |
| /api/v1/collection-points | GET | GUEST | REQ-03 | ≥3 个代收点免注册 |
| /api/v1/auth/register | POST | GUEST | REQ-04 | 唯一性 409；成功即自动登录 |
| /api/v1/auth/login | POST | GUEST | REQ-05 | 401/423（锁定剩余时长） |
| /api/v1/auth/logout | POST | USER | REQ-05 | 会话失效 |
| /api/v1/auth/reset-password | POST | ADMIN | REQ-18 | 24h 一次性临时密码 |
| /api/v1/users/me/password | PUT | USER | REQ-18 | 首登强制修改 |
| /api/v1/items/lost | POST | USER | REQ-07 | 必填 4 字段；脱敏；公开设置 |
| /api/v1/items/found | POST | USER | REQ-06 | 必填 4 字段；429 防灌水 |
| /api/v1/items/lost/{id} | PUT | USER | REQ-08 | 越权 403；时间戳同步 |
| /api/v1/items/found/{id} | PUT | USER | REQ-08 | 越权 403 |
| /api/v1/items/lost/{id}/complete | POST | USER | REQ-08 | 已完成移出默认筛选 |
| /api/v1/items/lost/{id}/take-down | POST | USER | REQ-08 | 保留已下架标签 |
| /api/v1/items/found/{id}/take-down | POST | USER | REQ-08 | 待审申请存在 → 409（管理员处理） |
| /api/v1/claims | GET | USER | REQ-10 | 四状态 + 驳回理由 |
| /api/v1/claims/{id} | GET | USER | REQ-10 | 非本人 403 |
| /api/v1/items/found/{id}/claims | POST | USER | REQ-09 | ≥10 字；≤3 条；已归还 409 |
| /api/v1/claims/{id}/withdraw | POST | USER | REQ-10 | 全部撤回回退待认领 |
| /api/v1/admin/claims | GET | ADMIN | REQ-11 | 特征描述与物品对照 |
| /api/v1/admin/claims/{id}/approve | POST | ADMIN | REQ-11/13 | 自动驳回其余；邮件立即投递不阻断 |
| /api/v1/admin/claims/{id}/reject | POST | ADMIN | REQ-11/13 | 理由 ≥5 字可见 |
| /api/v1/admin/items/found/{id}/return-confirm | POST | ADMIN | REQ-12 | 终态留痕 |
| /api/v1/admin/items/{itemType}/{id}/take-down-violation | POST | ADMIN | REQ-14 | 原因可见；自动驳回并通知 |
| /api/v1/admin/items/{itemType}/{id}/category | PUT | ADMIN | REQ-14 | 新分类命中旧分类不出现 |
| /api/v1/admin/items/found/offline | POST | ADMIN | REQ-15 | 来源标注；发布者显示代收点名 |
| /api/v1/admin/users | GET | ADMIN | REQ-16 | 关键词检索用户 |
| /api/v1/admin/users/{id}/disable | POST | ADMIN | REQ-16 | 未处理申请自动驳回 |
| /api/v1/admin/users/{id}/enable | POST | ADMIN | REQ-16 | 历史数据不受影响 |
| /api/v1/admin/dashboard | GET | ADMIN | REQ-19 | 4 计数 + 占比 + 7 天曲线（误差 0）+ 超时清单 + 通知失败 N 条 |
| /api/v1/admin/export/status-logs | GET | ADMIN | REQ-20 | CSV 五字段时间正序脱敏 |

> 33 行 = 33 个端点 ×（入参/出参/报错定义在 openapi.yaml）；20 个功能需求全覆盖，NFR-02（脱敏）与 NFR-03（通知降级）在端点语义中落地。

## 6. 敏感信息与示例数据

- openapi.yaml 示例数据一律占位符，无真实学号/邮箱/手机号（NFR-02、AI 使用原则五）；
- 密钥（SMTP 口令、Server酱 key）只存在于部署环境变量，**不出现在任何契约/文档/代码中**。

## 修订记录

| 版本 | 日期 | 变更 |
|---|---|---|
| v1.0 | 2026-12-18 | 初稿：契约纪律、内外接口三表、内部方法签名、报错规范、端点→需求映射（33 条） |
