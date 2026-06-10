-- ============================================================
-- 示例数据 & 模拟执行日志
-- ============================================================

-- 任务1：每天凌晨 3:00 执行数据库备份
INSERT INTO schedule_jobs (
    job_name,
    description,
    cron_expression,
    command,
    status,
    next_run_at
) VALUES (
    'daily_db_backup',
    '每天凌晨3点执行数据库全量备份',
    '0 3 * * *',
    '/opt/scripts/db_backup.sh --full --compress',
    'enabled',
    datetime('now', 'start of day', '+1 day', '+3 hours')   -- 下一个凌晨3点
);

-- 任务2：每小时检查系统心跳
INSERT INTO schedule_jobs (
    job_name,
    description,
    cron_expression,
    command,
    status,
    next_run_at
) VALUES (
    'hourly_heartbeat',
    '每小时检查一次服务心跳状态',
    '0 * * * *',
    '/opt/scripts/heartbeat_check.sh --timeout 30',
    'enabled',
    datetime('now', '+1 hour')                                    -- 下一个整点（近似）
);

-- 任务3（附加示例）：每周一上午 9:00 生成周报
INSERT INTO schedule_jobs (
    job_name,
    description,
    cron_expression,
    command,
    status,
    next_run_at
) VALUES (
    'weekly_report',
    '每周一上午9点自动生成并发送周报',
    '0 9 * * 1',
    '/opt/scripts/generate_weekly_report.sh --email admin@example.com',
    'enabled',
    datetime('now', '+5 days', 'start of day', '+9 hours')   -- 约5天后的9:00（演示用）
);

-- 任务4（附加示例）：已禁用的清理任务
INSERT INTO schedule_jobs (
    job_name,
    description,
    cron_expression,
    command,
    status,
    next_run_at
) VALUES (
    'monthly_cleanup',
    '每月1日清理过期日志（已禁用）',
    '0 2 1 * *',
    '/opt/scripts/cleanup_logs.sh --older-than 90d',
    'disabled',
    NULL
);

-- ============================================================
-- 模拟执行日志（用于演示查询）
-- ============================================================

-- daily_db_backup 的成功日志
INSERT INTO job_execution_logs (job_id, started_at, finished_at, status, output, exit_code)
SELECT id,
       datetime('now', '-1 day', '+3 hours'),
       datetime('now', '-1 day', '+3 hours', '+5 minutes'),
       'success',
       'Backup completed: db_full_20260609_030000.sql.gz (256MB)',
       0
FROM schedule_jobs WHERE job_name = 'daily_db_backup';

-- hourly_heartbeat 最近两次成功日志
INSERT INTO job_execution_logs (job_id, started_at, finished_at, status, output, exit_code)
SELECT id,
       datetime('now', '-2 hours'),
       datetime('now', '-2 hours', '+2 seconds'),
       'success',
       'All 5 services healthy',
       0
FROM schedule_jobs WHERE job_name = 'hourly_heartbeat';

INSERT INTO job_execution_logs (job_id, started_at, finished_at, status, output, exit_code)
SELECT id,
       datetime('now', '-1 hour'),
       datetime('now', '-1 hour', '+3 seconds'),
       'success',
       'All 5 services healthy',
       0
FROM schedule_jobs WHERE job_name = 'hourly_heartbeat';
