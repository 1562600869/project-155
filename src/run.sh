#!/bin/bash
# ============================================================
# run.sh - 初始化数据库并运行验证查询
# 用法: bash src/run.sh
# ============================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
DB_FILE="$SCRIPT_DIR/schedule.db"

# 清理旧数据库
rm -f "$DB_FILE"

echo "=========================================="
echo " 1. 创建表结构 (schema.sql)"
echo "=========================================="
sqlite3 "$DB_FILE" < "$SCRIPT_DIR/schema.sql"
echo "✓ 表 schedule_jobs, job_execution_logs 及视图 v_pending_jobs 创建成功"
echo ""

echo "=========================================="
echo " 2. 插入示例数据 (seed.sql)"
echo "=========================================="
sqlite3 "$DB_FILE" < "$SCRIPT_DIR/seed.sql"
echo "✓ 示例任务和执行日志插入成功"
echo ""

echo "=========================================="
echo " 3. 所有已注册任务一览"
echo "=========================================="
sqlite3 -header -column "$DB_FILE" "
SELECT
    id,
    job_name,
    cron_expression,
    status,
    next_run_at
FROM schedule_jobs
ORDER BY id;
"
echo ""

echo "=========================================="
echo " 4. 当前待执行任务（next_run_at <= now）"
echo "=========================================="
sqlite3 -header -column "$DB_FILE" "
SELECT
    id,
    job_name,
    cron_expression,
    command,
    next_run_at
FROM v_pending_jobs;
"

# 如果没有待执行任务，说明 next_run_at 都在未来，这是正常的
PENDING_COUNT=$(sqlite3 "$DB_FILE" "SELECT COUNT(*) FROM v_pending_jobs;")
if [ "$PENDING_COUNT" -eq 0 ]; then
    echo "（当前无待执行任务 — 所有任务的 next_run_at 均在未来，这是正常状态）"
    echo ""
    echo "模拟：将 hourly_heartbeat 的 next_run_at 设为过去时间以演示..."
    sqlite3 "$DB_FILE" "
        UPDATE schedule_jobs
        SET next_run_at = datetime('now', '-1 hour')
        WHERE job_name = 'hourly_heartbeat';
    "
    echo ""
    echo "=========================================="
    echo " 4b. 再次查询待执行任务"
    echo "=========================================="
    sqlite3 -header -column "$DB_FILE" "
    SELECT
        id,
        job_name,
        cron_expression,
        command,
        next_run_at
    FROM v_pending_jobs;
    "
fi

echo ""
echo "=========================================="
echo " 5. 任务执行统计（含日志汇总）"
echo "=========================================="
sqlite3 -header -column "$DB_FILE" "
SELECT
    j.job_name,
    j.status,
    COUNT(l.id) AS total_runs,
    SUM(CASE WHEN l.status = 'success' THEN 1 ELSE 0 END) AS ok,
    SUM(CASE WHEN l.status = 'failed'  THEN 1 ELSE 0 END) AS fail
FROM schedule_jobs j
LEFT JOIN job_execution_logs l ON l.job_id = j.id
GROUP BY j.id
ORDER BY j.job_name;
"

echo ""
echo "=========================================="
echo " 6. daily_db_backup 最近执行日志"
echo "=========================================="
sqlite3 -header -column "$DB_FILE" "
SELECT
    l.started_at,
    l.finished_at,
    l.status,
    l.output,
    l.exit_code
FROM job_execution_logs l
JOIN schedule_jobs j ON j.id = l.job_id
WHERE j.job_name = 'daily_db_backup'
ORDER BY l.started_at DESC;
"

echo ""
echo "=========================================="
echo " ✓ 所有验证通过！数据库文件: $DB_FILE"
echo "=========================================="
