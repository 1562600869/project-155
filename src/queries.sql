-- ============================================================
-- 常用查询语句
-- ============================================================

-- ============================================================
-- 1. 查询当前所有待执行的任务（next_run_at 已过且状态为 enabled）
-- ============================================================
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

-- 也可以直接使用视图
-- SELECT * FROM v_pending_jobs;

-- ============================================================
-- 2. 查看所有已注册的任务及其状态概览
-- ============================================================
SELECT
    j.id,
    j.job_name,
    j.cron_expression,
    j.command,
    j.status,
    j.last_run_at,
    j.next_run_at,
    COUNT(l.id) AS total_runs,
    SUM(CASE WHEN l.status = 'success' THEN 1 ELSE 0 END) AS success_count,
    SUM(CASE WHEN l.status = 'failed'  THEN 1 ELSE 0 END) AS fail_count
FROM schedule_jobs j
LEFT JOIN job_execution_logs l ON l.job_id = j.id
GROUP BY j.id
ORDER BY j.job_name;

-- ============================================================
-- 3. 查询某个任务的最近 N 条执行日志（以 daily_db_backup 为例）
-- ============================================================
SELECT
    l.id,
    j.job_name,
    l.started_at,
    l.finished_at,
    l.status,
    l.output,
    l.error_message,
    l.exit_code,
    CAST((julianday(l.finished_at) - julianday(l.started_at)) * 86400 AS INTEGER)
        AS duration_seconds
FROM job_execution_logs l
JOIN schedule_jobs j ON j.id = l.job_id
WHERE j.job_name = 'daily_db_backup'
ORDER BY l.started_at DESC
LIMIT 20;

-- ============================================================
-- 4. 任务执行完毕后更新 next_run_at 和 last_run_at
--    （调度器在执行成功后调用，需外部根据 cron 表达式计算下一次时间）
-- ============================================================
UPDATE schedule_jobs
SET
    last_run_at  = CURRENT_TIMESTAMP,
    next_run_at  = :next_run_time,   -- 由调度器根据 cron 计算传入
    updated_at   = CURRENT_TIMESTAMP,
    retry_count  = 0                 -- 成功后重置重试计数
WHERE id = :job_id;

-- ============================================================
-- 5. 任务执行失败时记录日志并更新重试计数
-- ============================================================
-- 5a. 插入失败日志
INSERT INTO job_execution_logs (job_id, started_at, finished_at, status, error_message, exit_code)
VALUES (:job_id, :started_at, CURRENT_TIMESTAMP, 'failed', :error_msg, :exit_code);

-- 5b. 更新任务重试计数；超过最大重试次数则自动禁用
UPDATE schedule_jobs
SET
    retry_count = retry_count + 1,
    status      = CASE
                      WHEN retry_count + 1 >= max_retries THEN 'disabled'
                      ELSE status
                  END,
    updated_at  = CURRENT_TIMESTAMP
WHERE id = :job_id;

-- ============================================================
-- 6. 暂停 / 恢复任务
-- ============================================================
-- 暂停
UPDATE schedule_jobs
SET status = 'paused', updated_at = CURRENT_TIMESTAMP
WHERE job_name = 'hourly_heartbeat';

-- 恢复
UPDATE schedule_jobs
SET status = 'enabled', updated_at = CURRENT_TIMESTAMP
WHERE job_name = 'hourly_heartbeat' AND status = 'paused';

-- ============================================================
-- 7. 查看连续失败且已被自动禁用的任务
-- ============================================================
SELECT
    id,
    job_name,
    cron_expression,
    command,
    retry_count,
    max_retries,
    last_run_at
FROM schedule_jobs
WHERE status = 'disabled'
  AND retry_count >= max_retries;

-- ============================================================
-- 8. 删除已禁用的任务及其执行日志（级联删除由外键保证）
-- ============================================================
DELETE FROM schedule_jobs
WHERE status = 'disabled'
  AND job_name = 'monthly_cleanup';
