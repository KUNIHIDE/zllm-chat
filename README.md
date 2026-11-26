# ZLLM_CHAT

`ZLLM_CHAT` 是运行在 SAP GUI 中的 ABAP 开发助手。开发者通过事务 `ZAI` 提问，模型可以调用 SAP 工具读取活动源码、核实对象关系、查询运行诊断，再根据结果回答。已知运行基线为 SAP ECC 6.0、SAP_BASIS 7.40 SP03 和支持工具调用的 DeepSeek 模型。

**迁移包已按 abapGit 原生格式整理，可在目标沙箱试装。** `src/` 包含 32 个应用对象的 64 个运行文件。已核对源码、对象元数据、事务入口及屏幕流程。首次部署时，先安装 JSON 库和 LLM 客户端，再导入应用并配置模型连接。新系统的导入、激活和 GUI 运行仍待验收。[安装与验收](docs/INSTALL.md) · [外部依赖与版本记录](docs/DEPENDENCIES.md)

## 工具

| 工作内容 | 可调用工具 |
| --- | --- |
| 读取、检索活动 ABAP 源码 | `READ_SOURCE`、`SEARCH_SOURCE` |
| 查看 DDIC、对象元数据及静态调用关系 | `READ_DDIC`、`GET_OBJECT_INFO`、`FIND_REFERENCES`、`GET_CALL_HIERARCHY` |
| 定位增强及其实现 | `FIND_ENHANCEMENT`、`GET_ENHANCEMENT_INFO` |
| 查询 Dump、应用日志、后台作业和传输请求 | `READ_DUMP`、`READ_APPLICATION_LOG`、`READ_JOB`、`READ_TRANSPORT` |
| 分析直接依赖、Open SQL 上下文和活动源码语法 | `ANALYZE_DEPENDENCY`、`READ_SQL_CONTEXT`、`CHECK_SYNTAX` |

## 代码入口

| 对象 | 维护内容 |
| --- | --- |
| `ZAI`、`ZLLM_CHAT` | 事务入口、屏幕 0100、PBO 和 PAI |
| `ZLLM_CHAT_APP` | 发送、新会话、快捷操作与界面刷新 |
| `ZLLM_CHAT_SESSION` | 模型选择、工具注册、会话历史与调用轮次 |
| `ZLLM_CHAT_VIEW` | SAP GUI HTML Viewer、事件、表单与消息渲染 |
| `ZCL_AI_TOOL_*` | 工具参数、调用适配与返回结果 |
| `ZCL_AI_REPOSITORY` 等服务类 | SAP 仓库查询、索引、诊断和分析 |

应用迁移清单覆盖 32 个独立对象，包括 1 个事务、1 个报表、3 个 Include、15 个适配类和 12 个服务类。屏幕、GUI 状态和文本池随主报表迁移。[逐对象文件及校验值](docs/OBJECTS.csv) · [可直接粘贴的导出名单](docs/EXPORT.md)

## 每问的工具预算

- 同一批工具请求算一轮，按请求 ID 逐项执行。自动读取源码首段单独占一轮和一次调用。独立的业务动作澄清计入耗时和 Token，工具轮次为零。
- 常规上限为 10 轮。第 11 轮起，下一批必须包含本问尚未执行过的新查证请求。绝对上限默认 20，可通过 `initialize( iv_round_ceiling = 15 )` 在 10–20 之间配置。
- 每批最多 5 项，每问最多实际执行 30 次，同工具同参数最多执行 2 次。已取得的工具回执留在会话历史，可通过 `get_tool_trace( )` 按调用 ID 核对参数、状态和耗时。
- 执行预算按 4 分钟和模型累计报告的 320,000 Token 检查。接近 Token 上限时给最终汇总发送有长度上限的摘录，优先保留活动源码的完整行、调用关系和实现详情。原始回执保留在历史。SAP 工具调用是同步执行，单次超过 60 秒时会在该次返回后停止派发。

## 源码检索与调用追踪

- `SEARCH_SOURCE` 的 `main_program` 将检索限定在主程序及其 Include，`physical_include` 可进一步限定到单个 Include。结果包含可直接用于 `READ_SOURCE` 的参数。
- `GET_CALL_HIERARCHY` 的 `LOCAL_METH` 支持本地方法的入向与出向追踪。传入主程序和物理 Include，再提供 `本地类=>方法名` 或方法内的 `source_line`。返回调用边的活动源码坐标与节点定义位置，覆盖缺口见 `coverage`。
