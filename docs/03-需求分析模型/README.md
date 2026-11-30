# 需求分析模型包

> 规则：Mermaid 源文件入库，**每张图一个 PR**；模型须能手工绘制（期末考查）。

## 文件清单

| 模型 | 文件 | 状态 |
|---|---|---|
| 用例图 | usecase-diagram.mmd | 初稿 v1（2026-11-30，待评审） |
| 用例活动图 ×3（细化用例） | activity-<用例名>.mmd | 未开始 |
| CRC 卡 | crc-cards.md | 未开始 |
| 类图（≥15 个分析类） | class-diagram.mmd | 未开始 |
| 状态图 ×2（关键类） | state-<类名>.mmd | 未开始 |
| 顺序图（关键场景，可选） | sequence-*.mmd | — |

## 一致性要求

- 每张图顶部注释来源需求编号（REQ-ID），保证需求→模型可追溯；
- 类名/用例名与 SRS 用词一致；
- 语法与一致性由人工评审（AI 只做一致性检查建议，五总则：验证而非信任）。

## Mermaid 渲染

- 本地：VS Code Markdown Preview Mermaid Support
- 线上：https://mermaid.live
