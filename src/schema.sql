-- ============================================================
-- schedule_jobs 系统 DDL
-- 支持：定时任务注册、状态管理、执行日志
-- ============================================================

-- 任务注册表
CREATE TABLE IF NOT EXISTS schedule_jobs (
    id              INTEGER PRIMARY KEY AUTOINCREMENT,
    job_name        TEXT    NOT NULL UNIQUE,                          -- 任务名称（唯一）
    description     TEXT,                                              -- 任务描述
    cron_expression TEXT    NOT NULL,                                  -- cron 表达式，如 "0 3 * * *"
    command         TEXT    NOT NULL,                                  -- 待执行的命令
    status          TEXT    NOT NULL DEFAULT 'enabled'
                            CHECK (status IN ('enabled','disabled','paused')),
    created_at      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    last_run_at     DATETIME,                                          -- 上一次执行时间
    next_run_at     DATETIME,                                          -- 下一次预计执行时间
    max_retries     INTEGER NOT NULL DEFAULT 3,                        -- 最大重试次数
    retry_count     INTEGER NOT NULL DEFAULT 0                         -- 当前连续失败重试次数
);

-- 任务执行日志表
CREATE TABLE IF NOT EXISTS job_execution_logs (
    id            INTEGER PRIMARY KEY AUTOINCREMENT,
    job_id        INTEGER NOT NULL REFERENCES schedule_jobs(id)
                          ON DELETE CASCADE,                           -- 关联任务
    started_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    finished_at   DATETIME,
    status        TEXT    NOT NULL
                          CHECK (status IN ('running','success','failed')),
    output        TEXT,                                                 -- 标准输出
    error_message TEXT,                                                 -- 错误信息
    exit_code     INTEGER                                               -- 命令退出码
);

-- 索引：加速按任务查日志
CREATE INDEX IF NOT EXISTS idx_logs_job_id
    ON job_execution_logs(job_id);

-- 索引：加速查询待执行任务（enabled 且 next_run_at 已过期）
CREATE INDEX IF NOT EXISTS idx_jobs_pending
    ON schedule_jobs(status, next_run_at)
    WHERE status = 'enabled';

-- 视图：当前待执行任务
CREATE VIEW IF NOT EXISTS v_pending_jobs AS
SELECT
    id,
    job_name,
    description,
    cron_expression,
    command,
    next_run_at,
    last_run_at,
    retry_count,
    max_retries
FROM schedule_jobs
WHERE status = 'enabled'
  AND next_run_at <= CURRENT_TIMESTAMP
ORDER BY next_run_at ASC;
