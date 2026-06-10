# ccrl05462310 - claude (claude-opus-4-6-20260205)

用SQLite实现一个`schedule_jobs`表，支持定时任务注册（名称、cron表达式、执行命令）、状态管理和执行日志。创建DDL、插入示例数据（每天凌晨3点备份/每小时检查心跳），编写查询当前待执行任务的SQL。

## Requirements
- Language: SQL
- Type: 从零开发
- Model: claude
- 工作目录: project-155/claude/
- 必须在 project-155/claude/src/ 目录下创建所有代码文件
- 不要修改其他目录的文件
- Make sure the code is runnable