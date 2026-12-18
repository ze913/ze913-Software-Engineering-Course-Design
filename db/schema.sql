-- 生产建表脚本（MySQL 8，utf8mb4，InnoDB）
-- 依据：docs/04-设计规约/database-design.md v1.0（第 6 课检查点，评审 R-02）
-- 结构变更必须同步 docs/04-设计规约/database-design.md 与 src/test/resources/schema.sql（H2 测试库，待测试基建落地时同步）
-- 三范式白话版：一条信息只存一处，其余用编号引用

CREATE TABLE IF NOT EXISTS `user` (
  id               BIGINT       NOT NULL AUTO_INCREMENT COMMENT '主键',
  account          VARCHAR(64)  NOT NULL                COMMENT '学号/邮箱，唯一（REQ-04）',
  nickname         VARCHAR(32)  NOT NULL                COMMENT '昵称（REQ-05）',
  password_hash    VARCHAR(60)  NOT NULL                COMMENT 'BCrypt 哈希（NFR-02，不可逆）',
  role             ENUM('USER','ADMIN') NOT NULL DEFAULT 'USER' COMMENT 'RBAC 角色（REQ-17；ADMIN 预置，SRS §2.2）',
  status           ENUM('ACTIVE','DISABLED') NOT NULL DEFAULT 'ACTIVE' COMMENT '账号状态（REQ-16）',
  login_fail_count TINYINT      NOT NULL DEFAULT 0      COMMENT '连续失败计数（REQ-05）',
  locked_until     DATETIME     NULL                    COMMENT '锁定至（REQ-05 锁 10 分钟）',
  must_change_password   TINYINT(1) NOT NULL DEFAULT 0  COMMENT '首登强制修改（REQ-18：临时密码登录后必须先改密）',
  temp_password_expires_at DATETIME NULL                 COMMENT '临时密码过期时间（REQ-18：24 小时一次性，过期失效；临时密码哈希复用 password_hash 列）',
  created_at       DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at       DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_user_account (account)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='账号与角色';

CREATE TABLE IF NOT EXISTS category (
  id   BIGINT      NOT NULL AUTO_INCREMENT COMMENT '分类编号（其余表只存编号，3NF）',
  name VARCHAR(32) NOT NULL                COMMENT '分类名只存一处（REQ-02/14）',
  PRIMARY KEY (id),
  UNIQUE KEY uk_category_name (name)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='分类字典（设计新增，见 database-design.md §4.3）';

CREATE TABLE IF NOT EXISTS lost_item (
  id              BIGINT       NOT NULL AUTO_INCREMENT COMMENT '主键',
  publisher_id    BIGINT       NOT NULL                COMMENT '发布者（越权 403 判断，REQ-08）',
  category_id     BIGINT       NOT NULL                COMMENT '分类编号（REQ-02 检索）',
  name            VARCHAR(64)  NOT NULL                COMMENT '物品名（必填，REQ-07）',
  location        VARCHAR(64)  NOT NULL                COMMENT '丢失地点（必填，REQ-07）',
  lost_time       DATETIME     NOT NULL                COMMENT '丢失时间（必填，REQ-07）',
  description     VARCHAR(500) NULL                    COMMENT '描述（REQ-02 关键词范围）',
  contact         VARCHAR(64)  NULL                    COMMENT '联系方式原值，读出时掩码（NFR-02）',
  contact_visible ENUM('PUBLIC','PRIVATE') NOT NULL DEFAULT 'PRIVATE' COMMENT '公开/不公开（REQ-07）',
  status          ENUM('SEEKING','COMPLETED','TAKEN_DOWN') NOT NULL DEFAULT 'SEEKING' COMMENT '寻找中/已完成/已下架（SRS §3.2）',
  created_at      DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at      DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '编辑后时间戳同步（REQ-08）',
  PRIMARY KEY (id),
  KEY idx_lost_publisher (publisher_id),
  KEY idx_lost_status_category (status, category_id),
  CONSTRAINT fk_lost_publisher FOREIGN KEY (publisher_id) REFERENCES `user` (id),
  CONSTRAINT fk_lost_category  FOREIGN KEY (category_id)  REFERENCES category (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='失物记录';

CREATE TABLE IF NOT EXISTS collection_point (
  id            BIGINT       NOT NULL AUTO_INCREMENT COMMENT '代收点编号',
  name          VARCHAR(64)  NOT NULL                COMMENT '名称（REQ-03 展示 ≥3 个）',
  building      VARCHAR(64)  NOT NULL                COMMENT '楼栋（REQ-03）',
  hours         VARCHAR(64)  NOT NULL                COMMENT '开放时段（REQ-03）',
  location_desc VARCHAR(200) NULL                    COMMENT '位置说明（REQ-03）',
  PRIMARY KEY (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='线下代收点（只做信息展示与代录引用，SRS §1.2）';

CREATE TABLE IF NOT EXISTS found_item (
  id                  BIGINT       NOT NULL AUTO_INCREMENT COMMENT '主键（认领申请目标）',
  publisher_id        BIGINT       NOT NULL                COMMENT '发布者/代录管理员',
  category_id         BIGINT       NOT NULL                COMMENT '分类编号（REQ-02/14）',
  collection_point_id BIGINT       NULL                    COMMENT '仅 OFFLINE 代录非空（REQ-15）',
  name                VARCHAR(64)  NOT NULL                COMMENT '物品名（必填，REQ-06）',
  location            VARCHAR(64)  NOT NULL                COMMENT '拾获地点（必填，REQ-06）',
  found_time          DATETIME     NOT NULL                COMMENT '拾获时间（必填，REQ-06）',
  description         VARCHAR(500) NULL                    COMMENT '描述（REQ-06 可选）',
  source              ENUM('USER','OFFLINE') NOT NULL DEFAULT 'USER' COMMENT '来源标注（REQ-15）',
  return_location     VARCHAR(128) NULL                    COMMENT '归还地点（REQ-13 邮件内容；代录默认取代收点，REQ-15）',
  status              ENUM('PENDING_CLAIM','CLAIM_REVIEW','PENDING_RETURN','RETURNED','TAKEN_DOWN') NOT NULL DEFAULT 'PENDING_CLAIM' COMMENT '待认领/认领待审/待归还/已归还/已下架（SRS §3.2）',
  created_at          DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '防灌水计数依据（REQ-06：10 分钟内第 4 条）',
  updated_at          DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '待归还超 7 天判断依据（REQ-12/19）',
  PRIMARY KEY (id),
  KEY idx_found_publisher (publisher_id),
  KEY idx_found_status_category (status, category_id),
  KEY idx_found_status_updated (status, updated_at),
  CONSTRAINT fk_found_publisher FOREIGN KEY (publisher_id) REFERENCES `user` (id),
  CONSTRAINT fk_found_category  FOREIGN KEY (category_id)  REFERENCES category (id),
  CONSTRAINT fk_found_point     FOREIGN KEY (collection_point_id) REFERENCES collection_point (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='招领记录';

CREATE TABLE IF NOT EXISTS claim (
  id            BIGINT       NOT NULL AUTO_INCREMENT COMMENT '申请编号',
  found_item_id BIGINT       NOT NULL                COMMENT '所属招领记录（REQ-09）',
  claimant_id   BIGINT       NOT NULL                COMMENT '申请人（我的申请，REQ-10）',
  description   VARCHAR(500) NOT NULL                COMMENT '特征描述，≥10 字业务层校验（REQ-09）',
  status        ENUM('REVIEWING','APPROVED','REJECTED','WITHDRAWN') NOT NULL DEFAULT 'REVIEWING' COMMENT '审核中/已通过/已驳回/已撤回（SRS §3.2）',
  reject_reason VARCHAR(200) NULL                    COMMENT '驳回理由 ≥5 字且申请人可见（REQ-11）',
  reject_type   ENUM('NORMAL','FALSE_CLAIM') NULL    COMMENT '驳回类型；FALSE_CLAIM=冒领判定（累计 3 次可禁用，REQ-16；计数派生不冗余，见 database-design.md §4.2）',
  reviewed_by   BIGINT       NULL                    COMMENT '审核管理员（留痕）',
  reviewed_at   DATETIME     NULL                    COMMENT '审核时间',
  created_at    DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '同记录待审 ≤3 条计数依据（REQ-09）',
  PRIMARY KEY (id),
  KEY idx_claim_item_status (found_item_id, status),
  KEY idx_claim_claimant (claimant_id),
  CONSTRAINT fk_claim_item     FOREIGN KEY (found_item_id) REFERENCES found_item (id),
  CONSTRAINT fk_claim_claimant FOREIGN KEY (claimant_id)   REFERENCES `user` (id),
  CONSTRAINT fk_claim_reviewer FOREIGN KEY (reviewed_by)   REFERENCES `user` (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='认领申请';

CREATE TABLE IF NOT EXISTS status_log (
  id            BIGINT        NOT NULL AUTO_INCREMENT COMMENT '日志编号',
  entity_type   ENUM('LOST_ITEM','FOUND_ITEM','CLAIM') NOT NULL COMMENT '多态关联类型侧（无 FK，见 database-design.md §5）',
  entity_id     BIGINT        NOT NULL                COMMENT '多态关联实例侧',
  operator_id   BIGINT        NULL                    COMMENT '操作人；系统自动动作=null（REQ-11/14）',
  operator_name VARCHAR(32)   NOT NULL                COMMENT '操作人昵称快照；系统动作=系统（审计例外，database-design.md §4.3）',
  from_status   VARCHAR(32)   NOT NULL                COMMENT '原状态（REQ-20 五字段）',
  to_status     VARCHAR(32)   NOT NULL                COMMENT '新状态（REQ-20 五字段）',
  reason        VARCHAR(200)  NOT NULL                COMMENT '变更理由（REQ-20 五字段）',
  created_at    DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '时间（REQ-20 五字段，按时间正序导出）',
  PRIMARY KEY (id),
  KEY idx_log_entity_time (entity_type, entity_id, created_at),
  CONSTRAINT fk_log_operator FOREIGN KEY (operator_id) REFERENCES `user` (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='流转日志（SRS §3.2 硬约束：每次状态变更必须写入）';

CREATE TABLE IF NOT EXISTS notification (
  id              BIGINT        NOT NULL AUTO_INCREMENT COMMENT '通知编号',
  user_id         BIGINT        NOT NULL                COMMENT '接收人',
  type            ENUM('CLAIM_APPROVED','CLAIM_REJECTED','CLAIM_AUTO_REJECTED','ITEM_TAKEN_DOWN') NOT NULL COMMENT '通知类型（REQ-13/14）',
  channel         ENUM('SMTP','SERVER_CHAN') NOT NULL   COMMENT '主/备通道（风险 R-01 双通道）',
  content         VARCHAR(1000) NOT NULL                COMMENT '内容（物品名/编号/归还地点；驳回含理由原文，REQ-13）',
  delivery_status ENUM('PENDING','SENT','FAILED') NOT NULL DEFAULT 'PENDING' COMMENT '投递状态（NFR-03 重试队列）',
  retry_count     TINYINT       NOT NULL DEFAULT 0      COMMENT '已重试次数 ≤3（REQ-13）',
  sent_at         DATETIME      NULL                    COMMENT '投递成功时间',
  created_at      DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '入队时间（重试扫描排序）',
  PRIMARY KEY (id),
  KEY idx_notify_queue (delivery_status, retry_count, created_at),
  CONSTRAINT fk_notify_user FOREIGN KEY (user_id) REFERENCES `user` (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='通知记录（重试队列：每 5 分钟扫描，最多 3 次，NFR-03）';

-- 种子数据：分类字典（初始 7 类；新增分类只 INSERT 本表，不动业务表 DDL）
INSERT INTO category (name) VALUES
  ('证件卡片'), ('电子产品'), ('书籍文具'), ('衣物鞋帽'), ('水杯雨伞'), ('钥匙饰品'), ('其他')
ON DUPLICATE KEY UPDATE name = name;

-- 种子数据：线下代收点（≥3 个，REQ-03）
INSERT INTO collection_point (name, building, hours, location_desc) VALUES
  ('图书馆服务台', '图书馆', '8:00-22:00', '图书馆一楼大厅服务台'),
  ('教学楼A楼管处', '教学楼A', '7:00-21:00', '教学楼A一层值班室'),
  ('宿舍楼B楼管处', '宿舍楼B', '24小时', '宿舍楼B一层宿管窗口')
ON DUPLICATE KEY UPDATE name = name;
