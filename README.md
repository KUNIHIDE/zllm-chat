# ZLLM_CHAT

`ZLLM_CHAT` 是运行在 SAP GUI 中的 ABAP 开发助手。开发者通过事务 `ZAI` 提问，模型可以调用 SAP 工具读取活动源码、核实对象关系、查询运行诊断，再根据结果回答。已知运行基线为 SAP ECC 6.0、SAP_BASIS 7.40 SP03 和支持工具调用的 DeepSeek 模型。

迁移包使用 abapGit 原生格式，交付对象列在对象清单中。首次部署时，先安装 JSON 库和 LLM 客户端，再导入应用并配置模型连接。[对象清单](docs/OBJECTS.csv) · [安装与验收](docs/INSTALL.md) · [外部依赖与版本记录](docs/DEPENDENCIES.md)

[实施框架与进度](docs/ROADMAP.md) · [技术资料与项目知识](docs/SAP_KNOWLEDGE.md)

## 验收状态

**2026-12-30 · 第二大阶段优化正式结案。** 本阶段仅接收已验证的成果，未验事项与开放风险继续留档。下一阶段尚未启动。

**2026-12-30 · 整体综合验收按已验证范围正式结案。** 已核实单笔采购首问、受控库存回放及部分工具与会话行为。全功能覆盖仍有缺口，包括 F035 容量淘汰、深度源码取证、GUI 下载与重开、跨进程恢复及 C22 末包计量。B53-04 查询约束、B6-R01 澄清恢复两项 P1 继续开放。

[验收边界与项目进度](docs/ROADMAP.md) · [工具结果与限制](docs/TOOL_OPTIMIZATION.md)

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
| `ZLLM_CHAT_SESSION` | 前后台共享入口，管理会话生命周期、状态和调查编排 |
| `ZLLM_CHAT_S_EVIDENCE` | 证据卡、源码行号核对和回执摘录排序 |
| `ZLLM_CHAT_S_INPUT` | 图片和技能输入 |
| `ZLLM_CHAT_S_TOOLS` | 工具证据、原件恢复和源码导航 |
| `ZLLM_CHAT_S_KNOWLEDGE` | 项目知识、源码对齐和 SAP 资料 |
| `ZLLM_CHAT_S_FORMAT` | 查表、追踪、文档和通用回执的格式化 |
| `ZLLM_CHAT_VIEW` | SAP GUI HTML Viewer、事件、表单与消息渲染 |
| `ZAI_CHAT_ASYNC`、`ZCL_AI_CHAT_ASYNC_PIPE` | 同一 SAP 用户的后台会话、进度回传、技能快照和结果传输 |
| `ZAI_USER_PREF` | 当前客户端和账号的字号偏好 |
| `ZCL_AI_TOOL_*` | 工具参数、调用适配与返回结果 |
| `ZCL_AI_REPOSITORY` 等服务类 | SAP 仓库查询、索引、诊断和分析 |
| `ZCL_AI_ADT_READER` | 固定 ADT 请求、状态和 XML 解析 |

前台报表 `ZLLM_CHAT` 和后台函数池 `SAPLZAI_CHAT_ASYNC` 均通过 `ZLLM_CHAT_SESSION` 引入以上五个共享 Include。维护文档披露或紧凑回执时，可在 [FORMAT](src/zllm_chat_s_format.prog.abap) 内用固定回执独立验证 `LCL_DOC_RECEIPT` 和 `LCL_RECEIPT_FORMAT`。会话仍决定所用证据、额度和 SQL 范围。[导入顺序](docs/INSTALL.md#共享会话依赖)

屏幕、GUI 状态和文本池随主报表迁移。[逐对象文件及校验值](docs/OBJECTS.csv) · [可直接粘贴的导出名单](docs/EXPORT.md) · [技能管理](docs/SKILLS.md)

回答中的 Markdown 网页链接显示标题，长网址折叠显示。鼠标悬停可查看原地址，点击后由 SAP GUI 调用系统默认浏览器。支持 HTTP、HTTPS 和以 www. 开头的网址，代码内的地址保留为文本。

发送后可以继续编辑下一条草稿。「新会话」按钮旁显示执行状态，SESSION 卡片左侧显示会话编号，右侧显示本次用时（分:秒）。普通和深度模式都从提交开始计时，到页面收到完成、暂停或失败状态时停止，包含排队与等待刷新时间。继续或重试时重新计时，接回任务只显示本页用时。聊天区失去焦点时暂停自动查询进度，以便在 SAP 命令框输入事务码。点回聊天区后继续刷新。暂停、继续和失败重试使用独立按钮。当前请求结束后，草稿仍由用户手动发送。页首字号支持 85%、100%、115%、130%、150%、175%、200% 和 250%，点击百分比恢复 100%。

历史会话中的「执行记录」按轮次展示已保存的工具名，同轮同名合并。当前页的「工具调用链」还包含提案及参数，这些内容不随执行记录归档。旧记录未保存的明细和耗时无法补回。

## 每问的工具预算

- 同一批工具请求算一轮，按请求 ID 逐项执行。自动读取源码首段单独占一轮和一次调用。独立的业务动作澄清计入耗时和 Token，工具轮次为零。
- 普通问答默认最多 40 轮，可通过 `initialize( iv_round_ceiling = 15 )` 在 10–40 之间配置。第 10 轮后有新的只读查证请求就自动继续。证据够用或达到上限时，按已有证据作答。
- SQL 诊断沿用同一轮次预算。证据足够时可以提前作答，同一批可以执行多个相互独立的查证。
- 每批最多 5 项，普通问答每题最多实际执行 100 次，同工具同参数最多执行 2 次。可通过 `get_tool_trace( )` 按调用 ID 核对参数、状态和耗时。SAP 工具同步执行，单次超过 60 秒会在该次返回后停止派发。
- 普通问答总预算为 360 秒。常规调查在 270 秒时转入收尾，预留 90 秒。SQL 诊断和增强专项在 180 秒时转入收尾，预留 180 秒。预算在步骤边界检查。若剩余时间不足 90 秒，系统不再请求模型汇总。
- 普通和深度问答默认只统计单题累计 Token，不再因此暂停、提前压缩或跳过汇总。单次上下文接近上限时仍会压缩并预留回答空间。增强路径的源码超过 32,000 字符、源码搜索或增强查找超过 48,000 字符时也可能提前摘录。

### 深度查证

- SAP 与 AstrBot 整题上限均为 30 分钟，SAP 会预留收尾时间。AstrBot 从任务创建时计时，排队和断线期间继续计时。升级已有插件时将 `task_timeout_seconds` 配置为 `1800` 后重载，保留 `step_timeout_seconds = 85`。每 40 轮自动接续，整题最多 100 次工具调用。
- 当前内网模型的单次窗口为 1,048,576 Token。更换模型时重新核实运行窗口并检查 `gc_deep_context`。每次优先用本题原文组装，累计用量不会提前触发摘要。保留输出和传输空间，预计输入达到窗口的 85% 减 32,000 Token 或接近传输限制时，先精简旧检索结果，再精简较早的正文，最后考虑最近两轮。业务回执和公开文档仍执行原有保护。
- 发生精简后，模型可用 `RESTORE_RECEIPT` 按原 `call_id` 和从 0 开始的 `offset` 回读已获准的本题源码类回执。每页最多 32,000 字符，下一页用 `next_offset`。须按回执提供的偏移依次翻页，可以复读已读页。请求中保留最近 8 个不同分片供跨页核对。每次恢复占一次工具调用，无需重新访问业务数据。工具自身没有返回的部分仍需分页查询。表数据、权限详情和业务样例重放不开放此入口。
- 当前任务的检查点限压缩后 4 MiB。恢复页只保存位置和状态，原文仍从该任务的证据取回。旧会话的归档摘要无法还原为历史业务数据。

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
