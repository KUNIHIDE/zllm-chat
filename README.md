# ZLLM_CHAT

`ZLLM_CHAT` 是运行在 SAP GUI 中的 ABAP 开发助手。开发者通过事务 `ZAI` 提问，模型可以调用 SAP 工具读取活动源码、核实对象关系、查询运行诊断，再根据结果回答。已知运行基线为 SAP ECC 6.0、SAP_BASIS 7.40 SP03 和支持工具调用的 DeepSeek 模型。

迁移包使用 abapGit 原生格式，交付对象列在对象清单中。首次部署时，先安装 JSON 库和 LLM 客户端，再导入应用并配置模型连接。[对象清单](docs/OBJECTS.csv) · [安装与验收](docs/INSTALL.md) · [外部依赖与版本记录](docs/DEPENDENCIES.md)

## 工具

| 工作内容 | 可调用工具 |
| --- | --- |
| 读取、检索活动 ABAP 源码 | `READ_SOURCE`、`SEARCH_SOURCE` |
| 查看 DDIC、对象元数据及静态调用关系 | `READ_DDIC`、`GET_OBJECT_INFO`、`FIND_REFERENCES`、`GET_CALL_HIERARCHY` |
| 追踪活动源码中的变量传递、分支和提前退出 | [`TRACE_DATA_FLOW`、`TRACE_EXECUTION_PATH`](docs/CODE_TRACE.md) |
| 预览实际授权表数据、执行直接输入或活动源码中的受支持 SELECT | `READ_TABLE_DATA` |
| 读取订单长文本和指定接口日志消息 | `READ_BUSINESS_TEXT` |
| 搜索枫竹丹青的 SAP 配置文章并读取正文和分页 | `READ_FENGINFO` |
| 查询公开 SAP Help 正文、章节与版本 | `SEARCH_SAP_DOCS` |
| 核对采购订单项目的基于收货发票校验标志和当前收货 | `READ_PO_IV` |
| 查对象、包目录、活动源码、函数组和程序成员、程序文本、消息、经典屏幕、GUI Status 和语法 | `QUERY_ADT` |
| 定位增强及其实现 | `FIND_ENHANCEMENT`、`GET_ENHANCEMENT_INFO` |
| 查询 Dump、应用日志、后台作业和传输请求 | `READ_DUMP`、`READ_APPLICATION_LOG`、`READ_JOB`、`READ_TRANSPORT` |
| 核验当前账号在指定业务场景下的公司代码、工厂和销售组织权限 | `READ_ORG_AUTHORIZATIONS` |
| 列出本人已分配的权限对象，按授权实例查看活动、组织范围和字段值 | `READ_USER_AUTH_OBJECTS` |
| 分析直接依赖、Open SQL 上下文和活动源码语法 | `ANALYZE_DEPENDENCY`、`READ_SQL_CONTEXT`、`CHECK_SYNTAX` |
| 复演活动 SELECT 样例，追踪过滤并对照观测 | `REPLAY_SQL` |

`GET_OBJECT_INFO` 可通过 ADT 按名称前缀（至少三个字符加尾部 `*`）查询程序、Include、类、接口、开发包以及表、结构、数据元素和域。开发包与 DDIC 对象也支持精确定位。工具核对当前用户权限和实际包归属，索引到达候选上限时返回覆盖提示。

默认意图路由可从明确的业务故障或增强调查中推断一个标准 SAP GUI 事务候选，再用 `GET_OBJECT_INFO` 核对当前系统中的对象身份。用户指定的入口或渠道优先。候选查询计入当题工具预算，回答中应注明采用的入口假设。

`QUERY_ADT` 可以直接接收仓库查询，也可为专用工具补查对象身份、声明和源码。用 `CAPABILITIES` 查看已注册的操作。工具按当前 SAP 会话执行，输入中的包范围会传给适用的后续查询。`READ_ORG_AUTHORIZATIONS` 按组织类型和已验证的业务场景核验当前用户权限。 [查询能力与调用示例](docs/ADT_QUERY_CAPABILITIES.md)

## 代码入口

| 对象 | 维护内容 |
| --- | --- |
| `ZAI`、`ZLLM_CHAT` | 事务入口、屏幕 0100、PBO 和 PAI |
| `ZLLM_CHAT_APP` | 发送、新会话、快捷操作与界面刷新 |
| `ZLLM_CHAT_SESSION` | 模型选择、工具注册、会话历史与调用轮次 |
| `ZLLM_CHAT_VIEW` | SAP GUI HTML Viewer、事件、表单与消息渲染 |
| `ZAI_CHAT_ASYNC`、`ZCL_AI_CHAT_ASYNC_PIPE` | 同一 SAP 用户的后台会话、进度回传、技能快照和结果传输 |
| `ZAI_USER_PREF` | 当前客户端和账号的字号偏好 |
| `ZCL_AI_TOOL_*` | 工具参数、调用适配与返回结果 |
| `ZCL_AI_REPOSITORY` 等服务类 | SAP 仓库查询、索引、诊断和分析 |
| `ZCL_AI_ADT_READER` | 固定 ADT 请求、状态和 XML 解析 |

屏幕、GUI 状态和文本池随主报表迁移。[逐对象文件及校验值](docs/OBJECTS.csv) · [可直接粘贴的导出名单](docs/EXPORT.md) · [技能管理](docs/SKILLS.md)

发送后可以继续编辑下一条草稿。执行状态显示在「新会话」按钮后，暂停、继续和失败重试使用独立按钮。当前请求结束后，草稿仍由用户手动发送。页首字号支持 85%、100%、115%、130%、150%、175%、200% 和 250%，点击百分比恢复 100%。

## 每问的工具预算

- 同一批工具请求算一轮，按请求 ID 逐项执行。自动读取源码首段单独占一轮和一次调用。独立的业务动作澄清计入耗时和 Token，工具轮次为零。
- 每题默认最多 20 轮，可通过 `initialize( iv_round_ceiling = 15 )` 在 10–20 之间配置。第 10 轮后有新的只读查证请求就自动继续。证据够用或达到上限时，按已有证据作答。
- SQL 诊断沿用同一轮次预算。证据足够时可以提前作答，同一批可以执行多个相互独立的查证。
- 每批最多 5 项，每问最多实际执行 50 次，同工具同参数最多执行 2 次。已取得的工具回执留在会话历史，可通过 `get_tool_trace( )` 按调用 ID 核对参数、状态和耗时。
- 每题执行预算为 4 分钟，默认累计 1,000,000 Token。当已用 Token 加下一次预计输入达到累计预算的 90%，或单次预计输入达到 968,000 Token 时，先压缩发给模型的工具回执再估算。单次输入门槛为 1M 上下文预留 32,000 Token。普通查证中，增强路径的源码回执超过 32,000 字符、源码搜索或增强查找回执超过 48,000 字符时才摘录。原始回执保留在历史。SAP 工具调用是同步执行，单次超过 60 秒时会在该次返回后停止派发。

## 源码检索与调用追踪

- `SEARCH_SOURCE` 的 `main_program` 将检索限定在主程序及其 Include，`physical_include` 可进一步限定到单个 Include。结果包含可直接用于 `READ_SOURCE` 的参数。
- `GET_CALL_HIERARCHY` 的 `LOCAL_METH` 支持本地方法的入向与出向追踪。传入主程序和物理 Include，再提供 `本地类=>方法名` 或方法内的 `source_line`。返回调用边的活动源码坐标与节点定义位置，覆盖缺口见 `coverage`。

## SQL 样例诊断

`REPLAY_SQL` 根据活动 SELECT 的物理坐标验证绑定，再按授权业务键重查当前样例。它可以列出下游 ABAP 候选、比较调用者提供的运行观测，或对给出的样例做内存推演。ED1 开放了 ZMM020 当前库存的三个已验证语句。[覆盖、输入与证据口径](docs/SQL_DIAGNOSTICS.md)

`READ_TABLE_DATA` 支持查阅当前客户端内符合条件的活动透明表，也支持用户直接输入或引用活动源码中的受支持 SELECT。每张来源表沿用 SAP 的数据显示检查，界面从查询回执生成表格。[表和字段的查询范围](docs/SQL_DIAGNOSTICS.md#直接查表与只读-select)

`READ_USER_AUTH_OBJECTS` 的清单依据当前用户主记录中分配的权限配置。查看明细时，同一授权实例内的字段和值一起返回。某个实例缺少活动值时，回执标明覆盖不完整。助手管理员查询指定账号还需要 SAP 对目标用户组的显示权限。每笔单据由业务工具另行核验。

## 后台作业组合查询

`READ_JOB` 支持组合日期、ABAP 步骤程序、调度者和当前状态。结果回显筛选范围和匹配步骤。[使用和 SM37 对照](docs/READ_JOB.md)

## 业务长文本和接口日志

`READ_BUSINESS_TEXT` 可按业务单号或完整 SAPscript 技术键读取销售订单及采购订单的抬头和项目长文本，以及生产订单的抬头和工序长文本。它也可从 `ZCOMLOG` 和 `ZSRMLOG` 读取指定日志的返回类型与消息。[查询示例](docs/BUSINESS_TEXT.md)

`READ_FENGINFO` 通过 AstrBot 搜索枫竹丹青的公开 SAP 配置文章，按实际阅读页引用正文。回执会注明第三方来源、版本未核实或分页不完整。当前系统的单据和配置仍由 SAP 只读工具核对。[知识检索配置](docs/INSTALL.md#启用-fenginfo-知识检索)

`SEARCH_SAP_DOCS` 通过 AstrBot 查询公开 SAP Help，并直接读取官网提供的文章正文。回执附上产品、可核实的版本、语言、章节和链接。可以按受支持的标准主题查找，也可以提供 SAP Help 正文链接。[SAP Help 检索配置](docs/INSTALL.md#启用-sap-help-官方文档检索)

`READ_PO_IV` 按订单和项目号在 ED1 核对采购订单显示权限、基于收货的发票校验标志及当前收货历史。已归档、不完整或无法解释的历史会标为证据不足。历史发票录入顺序需要该次实际凭证。

SAP Note 只作为公开 SAP Help 正文中的提示。需要说明时保留正文中可核实的编号，注明全文、修正内容和适用性未查证。文档工具不发起 SAP Note 在线查询，回答不附 SAP Note 链接。
