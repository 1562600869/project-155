-- ============================================================
-- SQLite 定时任务管理系统
-- 包含：schedule_jobs 表、job_execution_logs 表
--       示例数据、待执行任务查询
-- ============================================================

-- ============================================================
-- 1. DDL: 创建 schedule_jobs 表
-- ============================================================
CREATE TABLE IF NOT EXISTS schedule_jobs (
    id              INTEGER PRIMARY KEY AUTOINCREMENT,
    job_name        TEXT    NOT NULL UNIQUE,          -- 任务名称
    cron_expression TEXT    NOT NULL,                 -- cron 表达式 (分 时 日 月 周)
    command         TEXT    NOT NULL,                 -- 执行命令
    description     TEXT    DEFAULT '',               -- 任务描述
    status          TEXT    NOT NULL DEFAULT 'active'  -- 状态: active / paused / disabled
                    CHECK (status IN ('active', 'paused', 'disabled')),
    max_retries     INTEGER NOT NULL DEFAULT 0,       -- 最大重试次数
    timeout_seconds INTEGER NOT NULL DEFAULT 3600,    -- 超时时间(秒)
    last_run_at     TEXT    DEFAULT NULL,             -- 上次执行时间 (ISO 8601)
    next_run_at     TEXT    DEFAULT NULL,             -- 下次计划执行时间 (ISO 8601)
    created_at      TEXT    NOT NULL DEFAULT (datetime('now', 'localtime')),
    updated_at      TEXT    NOT NULL DEFAULT (datetime('now', 'localtime'))
);

-- 为状态和下次执行时间创建索引，加速待执行任务查询
CREATE INDEX IF NOT EXISTS idx_jobs_status      ON schedule_jobs(status);
CREATE INDEX IF NOT EXISTS idx_jobs_next_run_at ON schedule_jobs(next_run_at);

-- 更新 updated_at 的触发器
CREATE TRIGGER IF NOT EXISTS trg_jobs_updated_at
AFTER UPDATE ON schedule_jobs
FOR EACH ROW
BEGIN
    UPDATE schedule_jobs
       SET updated_at = datetime('now', 'localtime')
     WHERE id = NEW.id;
END;

-- ============================================================
-- 2. DDL: 创建 job_execution_logs 表（执行日志）
-- ============================================================
CREATE TABLE IF NOT EXISTS job_execution_logs (
    id            INTEGER PRIMARY KEY AUTOINCREMENT,
    job_id        INTEGER NOT NULL,                   -- 关联 schedule_jobs.id
    start_time    TEXT    NOT NULL DEFAULT (datetime('now', 'localtime')),
    end_time      TEXT    DEFAULT NULL,
    status        TEXT    NOT NULL DEFAULT 'running'   -- running / success / failed
                  CHECK (status IN ('running', 'success', 'failed')),
    exit_code     INTEGER DEFAULT NULL,               -- 进程退出码
    output        TEXT    DEFAULT '',                  -- 标准输出
    error_message TEXT    DEFAULT '',                  -- 错误信息
    retry_count   INTEGER NOT NULL DEFAULT 0,          -- 当前重试次数
    FOREIGN KEY (job_id) REFERENCES schedule_jobs(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_logs_job_id     ON job_execution_logs(job_id);
CREATE INDEX IF NOT EXISTS idx_logs_start_time ON job_execution_logs(start_time);
CREATE INDEX IF NOT EXISTS idx_logs_status     ON job_execution_logs(status);

-- ============================================================
-- 3. 插入示例数据
-- ============================================================

-- 示例1: 每天凌晨3点执行数据库备份
INSERT INTO schedule_jobs (job_name, cron_expression, command, description, status, max_retries, timeout_seconds, next_run_at)
VALUES (
    'daily_backup',
    '0 3 * * *',
    '/usr/local/bin/backup.sh --full --compress',
    '每天凌晨3点执行全量数据库备份',
    'active',
    3,
    7200,
    datetime('now', 'localtime', 'start of day', '+1 day', '+3 hours')
);

-- 示例2: 每小时检查服务心跳
INSERT INTO schedule_jobs (job_name, cron_expression, command, description, status, max_retries, timeout_seconds, next_run_at)
VALUES (
    'hourly_heartbeat_check',
    '0 * * * *',
    '/usr/local/bin/heartbeat_check.sh --services=all',
    '每小时检查所有服务心跳状态',
    'active',
    1,
    300,
    strftime('%Y-%m-%d %H:00:00', 'now', 'localtime', '+1 hour')
);

-- 示例3: 一个已暂停的任务（用于展示状态过滤）
INSERT INTO schedule_jobs (job_name, cron_expression, command, description, status, next_run_at)
VALUES (
    'weekly_report',
    '0 8 * * 1',
    '/usr/local/bin/gen_report.sh --weekly',
    '每周一早8点生成周报（已暂停）',
    'paused',
    NULL
);

-- 插入一些历史执行日志
INSERT INTO job_execution_logs (job_id, start_time, end_time, status, exit_code, output)
VALUES (
    1,
    datetime('now', 'localtime', '-1 day', '+3 hours'),
    datetime('now', 'localtime', '-1 day', '+3 hours', '+15 minutes'),
    'success',
    0,
    'Backup completed: db_backup_20260609.tar.gz (256MB)'
);

INSERT INTO job_execution_logs (job_id, start_time, end_time, status, exit_code, output)
VALUES (
    2,
    datetime('now', 'localtime', '-1 hour'),
    datetime('now', 'localtime', '-1 hour', '+10 seconds'),
    'success',
    0,
    'All 5 services healthy'
);

INSERT INTO job_execution_logs (job_id, start_time, end_time, status, exit_code, error_message, retry_count)
VALUES (
    2,
    datetime('now', 'localtime', '-2 hours'),
    datetime('now', 'localtime', '-2 hours', '+30 seconds'),
    'failed',
    1,
    'Service api-gateway: connection timeout',
    1
);

-- ============================================================
-- 4. 查询当前待执行的任务
--    条件: 状态为 active 且 next_run_at <= 当前时间
-- ============================================================

-- 查询所有待执行任务（到期且活跃的）
SELECT
    j.id,
    j.job_name,
    j.cron_expression,
    j.command,
    j.description,
    j.status,
    j.next_run_at,
    j.last_run_at,
    j.max_retries,
    j.timeout_seconds
FROM schedule_jobs j
WHERE j.status = 'active'
  AND j.next_run_at IS NOT NULL
  AND j.next_run_at <= datetime('now', 'localtime')
ORDER BY j.next_run_at ASC;

-- ============================================================
-- 5. 附加实用查询
-- ============================================================

-- 5a. 查看所有任务及最近一次执行状态
SELECT
    j.id,
    j.job_name,
    j.cron_expression,
    j.status        AS job_status,
    j.next_run_at,
    l.start_time    AS last_exec_time,
    l.status        AS last_exec_status,
    l.output        AS last_exec_output
FROM schedule_jobs j
LEFT JOIN (
    SELECT job_id, start_time, status, output,
           ROW_NUMBER() OVER (PARTITION BY job_id ORDER BY start_time DESC) AS rn
    FROM job_execution_logs
) l ON l.job_id = j.id AND l.rn = 1
ORDER BY j.id;

-- 5b. 查看指定任务的执行历史
SELECT
    l.id            AS log_id,
    j.job_name,
    l.start_time,
    l.end_time,
    l.status,
    l.exit_code,
    l.output,
    l.error_message,
    l.retry_count
FROM job_execution_logs l
JOIN schedule_jobs j ON j.id = l.job_id
WHERE j.job_name = 'hourly_heartbeat_check'
ORDER BY l.start_time DESC;

-- 5c. 统计各任务的成功/失败次数
SELECT
    j.job_name,
    COUNT(*)                                    AS total_runs,
    SUM(CASE WHEN l.status = 'success' THEN 1 ELSE 0 END) AS success_count,
    SUM(CASE WHEN l.status = 'failed'  THEN 1 ELSE 0 END) AS fail_count,
    ROUND(
        100.0 * SUM(CASE WHEN l.status = 'success' THEN 1 ELSE 0 END) / COUNT(*),
        1
    ) AS success_rate_pct
FROM job_execution_logs l
JOIN schedule_jobs j ON j.id = l.job_id
GROUP BY j.job_name
ORDER BY j.job_name;
