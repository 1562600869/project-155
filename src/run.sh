#!/usr/bin/env bash
# 运行 schedule_jobs.sql 并展示结果
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
DB_FILE="${SCRIPT_DIR}/schedule_jobs.db"

# 清除旧数据库（如果存在），确保干净运行
rm -f "$DB_FILE"

echo "=== 初始化数据库: ${DB_FILE} ==="
sqlite3 "$DB_FILE" < "${SCRIPT_DIR}/schedule_jobs.sql"

echo ""
echo "=== 数据库创建成功 ==="
echo ""

# 展示表结构
echo "--- schedule_jobs 表结构 ---"
sqlite3 -header "$DB_FILE" "PRAGMA table_info(schedule_jobs);"
echo ""

echo "--- job_execution_logs 表结构 ---"
sqlite3 -header "$DB_FILE" "PRAGMA table_info(job_execution_logs);"
echo ""

# 展示所有任务
echo "--- 所有注册的定时任务 ---"
sqlite3 -header -column "$DB_FILE" "
SELECT id, job_name, cron_expression, status, next_run_at
FROM schedule_jobs
ORDER BY id;
"
echo ""

# 展示待执行任务
echo "--- 当前待执行的任务 (next_run_at <= 当前时间) ---"
sqlite3 -header -column "$DB_FILE" "
SELECT id, job_name, cron_expression, command, next_run_at
FROM schedule_jobs
WHERE status = 'active'
  AND next_run_at IS NOT NULL
  AND next_run_at <= datetime('now', 'localtime')
ORDER BY next_run_at ASC;
"
echo ""

# 展示执行日志
echo "--- 执行日志 ---"
sqlite3 -header -column "$DB_FILE" "
SELECT l.id, j.job_name, l.start_time, l.status, l.exit_code,
       COALESCE(l.output, l.error_message) AS result
FROM job_execution_logs l
JOIN schedule_jobs j ON j.id = l.job_id
ORDER BY l.start_time DESC;
"
echo ""

# 展示统计
echo "--- 任务执行统计 ---"
sqlite3 -header -column "$DB_FILE" "
SELECT j.job_name,
       COUNT(*) AS total,
       SUM(CASE WHEN l.status='success' THEN 1 ELSE 0 END) AS success,
       SUM(CASE WHEN l.status='failed' THEN 1 ELSE 0 END) AS failed
FROM job_execution_logs l
JOIN schedule_jobs j ON j.id = l.job_id
GROUP BY j.job_name;
"

echo ""
echo "=== 完成 ==="
