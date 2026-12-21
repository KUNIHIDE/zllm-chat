# ZAI 查询能力与 ADT 调用链

ZAI 按问题选择查询能力。DeepSeek 提交工具名和结构化参数，SAP 后端核对当前客户端、登录身份、工作台权限及用户指定的包范围。`ZCL_AI_ADT_READER` 将已验证的 ADT 操作发往本地 `SADT_REST_RFC_ENDPOINT`，并检查返回状态、对象身份和响应格式。路径和请求格式由 ABAP 按功能项生成。 [共享 ADT 服务](../src/zcl_ai_adt_reader.clas.abap)

维护端探查 ED1 时使用 SAP JCo 登录指定系统和客户端，再调用 RFC 函数 `SADT_REST_RFC_ENDPOINT` 核对特定 ADT 资源。在 ZAI 中，DeepSeek 通过工具调用交给当前 ABAP 会话执行，SAP 身份取自该会话。两条链路可以复用相同的 ADT 请求验证和证据顺序。

## 现有工具的职责与 ADT 关系

深度查证已有页签时，可以写出事务、界面区域和带引号的页签名。事务入口唯一、工具可用且范围允许时，系统可先用标题查找客户代码中的赋值语句，再按实际命中回读实现。搜索未命中或有截断时，还需结合订阅方法、文本池与动态标题核对。标题重复时要核对宿主、层级和条件。标题匹配本身不能证明该页签在某次操作中出现。

发布前，复核器将已取得的源码、字典与界面证据和实施建议分开。点击证据可核对实际位置。类和接口的合并文档标明 ADT 行号，方法与函数按回执的物理 Include 行号显示。每条源码引文最多 20 个连续行，未展示的行不补造。相同来源中可唯一定位的条件字面值可另附片段。对明显把 `READ TABLE ... INTO` 读源说成写入目标的陈述，复核器检查所引语句。此检查只覆盖明确的直接操作，不能推断动态调用、引用传递或真实运行结果。增强类复核失败时可在原有预算内精简材料复核一次，不重复执行业务工具。

| 工具 | 首选场景与证据 | ADT 在链路中的位置 |
| --- | --- | --- |
| `GET_OBJECT_INFO` | 核对精确对象、事务入口、对象名和包。按名称前缀查询时可使用至少三个字符加末尾 `*`。 | 先按相应输入走仓库能力。开发包、DDIC 元数据和前缀搜索可直接使用 ADT 索引，自动识别模式的仓库查询未命中时也可补查。以对象目录复核命中和包。 |
| `QUERY_ADT` | 显式提出的 ADT 查询，按操作类型返回结构化结果和证据来源。 | 共享 ADT 服务与 SAP 后端索引的独立工具入口。具体操作见下一节。 |
| `READ_SOURCE` | 回读活动 ABAP 源码和指定物理行范围。用 `next_start_line` 接续同一范围。 | 专用入口保留物理对象和行号口径。ADT 源码文档、合并类文档和物理 Include 的坐标须分别标识。 |
| `SEARCH_SOURCE` | 在指定包、主程序或物理 Include 内查源码词或模式。 | ADT 对象名搜索可帮助缩小候选。源码命中以搜索返回的对象、行和 `read_source_args` 复核。 |
| `READ_DDIC` | 查活动表、结构、数据元素、域及字段或固定值定义。 | ADT 对象索引帮助确认身份。字段口径以活动 DDIC 接口的定义回执为准。 |
| `READ_TABLE_DATA` | 预览活动透明表的实际授权行，按用户直接输入或指定的活动源码执行受支持的 SELECT。 | 当前客户端内，经活动 DDIC、表和行授权校验的数据库查询。源码查询附物理位置，结果由页面按回执直接显示。 |
| `READ_BUSINESS_TEXT` | 按业务键或 SAPscript 技术键读取订单长文本，按日志键读取接口消息。 | 当前客户端内，按业务对象和事务检查显示权限。 [支持的来源和键](BUSINESS_TEXT.md) |
| `FIND_REFERENCES` | 查目标对象的静态引用，并按物理调用点回读。`package_name` 限定引用方。 | 本版复用专用引用索引。候选对象、索引条目和源码确认的引用位置分别报告。 |
| `GET_CALL_HIERARCHY` | 追踪入向或出向调用边；本地方法还须明确主程序、物理 Include 和方法或所在行。 | ADT 对象结构及 Include 上下文可定位搜索起点。调用边和位置由编译索引及活动源码核实。 |
| `ANALYZE_DEPENDENCY` | 分析单个活动报表或全局类的直接依赖，返回目标、关系和源码位置。 | ADT 可补查目标身份。依赖分析沿用活动源码和活动元数据，指定包作用于源对象，依赖目标可在其他包。 |
| `FIND_ENHANCEMENT` | 按事务、主程序、物理 Include、增强点查找增强候选。 | ADT 可确认开发对象及源码结构。增强候选由 SAP 增强框架和源码匹配确认。 |
| `GET_ENHANCEMENT_INFO` | 核对已知 BAdI、SMOD、源代码增强或 `USEREXIT_` 的定义与实现证据。 | ADT 可补查实现类或源码身份；框架关系和实现状态以专用工具为准。 |
| `CHECK_SYNTAX` | 对活动 ABAP 对象做语法诊断；方法的检查范围是所在类。 | 由共享 ADT 服务提交固定的检查操作，结果包含实际检查对象和可用的源码定位。 |
| `READ_SQL_CONTEXT` | 从活动源码定位 Open SQL `SELECT`，核对物理行列、表和参数来源。 | 对象或 Include 的查找可通过 ADT 补充，SQL 结构以活动源码和 DDIC 为证。 |
| `REPLAY_SQL` | 按活动 `SELECT` 的位置验证绑定或重查已开放的授权业务样例。 | 数据由 SAP 业务授权筛选；ADT 用在开发对象导航。 |
| `READ_DUMP` | 查询当前客户端与登录用户可见的 ST22 错误和记录的终止位置。 | 发现终止位置后可用仓库工具回读源码；错误事实以 ST22 记录为证。 |
| `READ_APPLICATION_LOG` | 按对象、子对象和时间读取授权的 SLG1 短消息。 | 查询和授权由应用日志接口处理。 |
| `READ_JOB` | 按作业名称、次数、日期、状态、调度人或步骤程序查询 SM37。 | 运行和步骤配置由作业工具核对；步骤程序的元数据可另查。 |
| `READ_ORG_AUTHORIZATIONS` | 按当前登录用户及客户端核对公司代码、工厂或销售组织的授权。支持精确组织代码、列表和仅计数。 | 每个已验证的场景配置 SAP 授权对象、活动和完整组织条件。清单直接由 SAP 回执生成。 |
| `READ_TRANSPORT` | 在 CTS 显示权限下读取精确请求、直接任务和对象清单。 | 传输归属以 CTS 回执为证；清单中的开发对象可按需使用仓库或 ADT 查身份。 |

## `QUERY_ADT` 功能项与证据

<!-- BEGIN QUERY_ADT_OPERATIONS -->

| 操作 | 输入与结果 | 证据来源 |
| --- | --- | --- |
| `CAPABILITIES` | 查询本版工具注册的操作、适用对象类型和证据来源。 | `ZAI_QUERY_CATALOG`，反映当前部署的操作目录。单次操作仍受目标系统版本和用户权限约束。 |
| `OBJECT_INFO` | 按精确名称核对对象、包和事务入口。查函数组显式用 `FUGR`，已核实的活动宿主在 `source_target`。 | `SAP_REPOSITORY_AND_ADT`，复用仓库身份解析及适用的 ADT 接口。 |
| `OBJECT_SEARCH` | 按精确对象名或至少三个字符加末尾 `*` 查 ADT 对象索引，可指定对象类型和包。 | `ADT_OBJECT_SEARCH`，由目录身份和包校验候选。若按输出预算截断，回执会注明覆盖限制。 |
| `PACKAGE_CONTENTS` | 输入精确开发包，可按 `R3TR` 对象类型筛选。仅返回该包的直属且可见目录项，默认最多 20 项，上限 40 项。 | `ADT_PACKAGE_AND_TADIR`，ADT 核实包，SAP 后端查询 `TADIR` 并核对对象级显示权限。 |
| `ACTIVE_SOURCE` | 读取 `PROG`、`INCL`、`CLAS`、`INTF` 或 `FUNC` 活动文档，默认 120 行，上限 200 行，可用 `next_start_line` 接续。 | `ADT_ACTIVE_SOURCE_DOCUMENT`。全局类和函数的 ADT 文档行号与物理 Include 行号各有口径。函数先由仓库核对活动对象、真实函数组和包，再验证 ADT 回执中的实际函数容器。 |
| `OBJECT_STRUCTURE` | 活动 `CLAS`、`INTF` 返回原有声明。`FUGR`、`PROG` 按 `node_kind` 读取一层函数、Include 或屏幕，默认 20 项，上限 40 项。 | 类和接口走活动 ADT 结构。函数组和程序走 `ACTIVE_REPOSITORY_STRUCTURE`，结合活动目录、宿主源码和编译索引。 |
| `INCLUDE_CONTEXT` | 输入活动 `INCL` 物理名称，可指定精确包。返回同一范围内可见的主程序。 | `ADT_INCLUDE_METADATA_AND_D010INC`，使用 ADT Include 元数据与 `D010INC` 索引联合核对。 |
| `PROGRAM_TEXT` | 按活动 `PROG` 或 `INCL`、语言、文本类别和可选键读程序标题、选择文本或文本符号。共享 Include 有多宿主时指定 `owner_program`。 | 活动文本池。选择文本标为词典来源时，从已核实的声明及 DDIC 标签取值。 |
| `MESSAGE_TEXT` | 精确 `MSAG` 和三位编号；可指定语言、`SHORT` 或 `LONG` 及最多四个已知值。 | 原调用沿用 ADT 短文本。带细节的调用从 `T100` 与活动 `NA` 文档核实语言，分别返回模板、实传值和还原后的文本。 |
| `SCREEN_DETAILS` | 按精确宿主 `PROG` 和四位 `screen_number` 查经典屏幕元素、流程和 PBO/PAI 模块。 | `ACTIVE_DYNPRO`，流程行号与 ABAP 模块正文行号分别返回。 |
| `GUI_STATUS` | 按精确宿主 `PROG`、`gui_status` 和可选语言查功能码及已赋键。 | `ACTIVE_GUI_STATUS`，读取活动 CUA。`function_key` 是 SAP 编号，`function_key_label` 提供已核实的键名。SAP GUI 的功能码与 HTML SAPEVENT 分别核对。 |
| `CHECK_SYNTAX` | 接收活动报表、Include、全局类或方法，返回语法诊断，方法的检查范围是所在类。 | `ADT_ACTIVE_SYNTAX_CHECK`，复用专用 `CHECK_SYNTAX` 的活动版检查，不保存或激活对象。 |

<!-- END QUERY_ADT_OPERATIONS -->

ED1 为 SAP_BASIS 7.40 SP03。实测 Include 主程序列表路径返回 `404`，包树接口的样例响应约为 3.1 MB、8,774 个节点，ADT 数据预览两个已探测入口均返回 `404`。原生函数组资源可读取元数据和主程序文档，已探测的函数模块集合路径返回 `500`。原生消息单条路径对已存在的编号也可能返回空值。ADT Where-Used 的精确包查询漏掉已知引用，对正确和无关主程序给出相同候选，且行号为 `0`。静态引用由 `FIND_REFERENCES` 核对范围与物理行。以上表格列出实现的查询操作，目标系统支持情况以实际回执为准。 [安装与验收](INSTALL.md)

开发对象的显示权限、应用表数据权限以及 FI 等业务权限需要分别核查。业务授权清单须注明业务场景、授权对象和活动。运行过账、执行报表、数据写入和改变开发对象状态不属于 ADT 查询目录。

`FUGR`、`PROG` 结构页按节点名称排序。`next_request` 包含下一页的原根、包、类别和游标。`search_scope` 可用于接续 `SEARCH_SOURCE`，函数节点提供精确到物理 Include 的范围，再由调用方填写关键词。`owned` 表示同一仓库对象拥有，`DIRECT_INCLUDE` 表示在活动宿主正文定位到 `INCLUDE` 语句，`INDEX_REFERENCE` 表示目前只核实了 `D010INC` 索引。`external_package` 标识已授权但在其他包的候选。显式限定包时，后续查询继续沿用该范围。

## 组织权限查询口径

`READ_ORG_AUTHORIZATIONS` 是组织权限的统一工具。`organization_type=CAPABILITIES` 列出已验证场景。指定组织类型后可以用 `organization_code` 查精确代码，留空则查询该类组织。`result_view` 支持 `LIST` 和 `COUNT`，工具以同一授权判定生成两种结果。只问某类组织时，`scope` 留空并在回答中带出默认业务口径。

| 组织类型 | 默认业务口径 | SAP 核验 |
| --- | --- | --- |
| `COMPANY_CODE` 公司代码 | `FI_DOC_DISPLAY`，FI 会计凭证显示的公司代码级权限 | 对 `T001` 中的组织检查 `F_BKPF_BUK` 的 `BUKRS` 和活动 `03`。 |
| `PLANT` 工厂 | `MATERIAL_MASTER_DISPLAY`，物料主数据显示的工厂级权限 | 对 `T001W` 中的工厂检查 `M_MATE_WRK` 的 `WERKS` 和活动 `03`。 |
| `SALES_ORG` 销售组织 | `SALES_DOCUMENT_DISPLAY`，销售凭证显示的销售范围级权限 | 对 `TVTA` 中已配置的 `VKORG`、`VTWEG`、`SPART` 完整组合检查 `V_VBAK_VKO` 和活动 `03`。至少一个销售范围通过后才返回其销售组织。 |

单据、物料及其他业务动作可能有额外授权。增加组织或业务场景时，在 `ZCL_AI_TOOL_READ_ORG_AUTH` 的场景目录中登记候选来源及实际授权规则，复用查询入口和回执。工具只接受已登记的场景，输入字段不选择任意表、用户或授权对象。授权检查明确停用时，回执标记为不可核验。达到扫描上限时，数量是已核验的下界。列表达到展示上限且扫描完整时，仍回显准确总数。

## ED1 的其他 ADT 模块

以下范围来自 ED1 的 ADT 服务目录和定向探测。目录中出现一项服务，只表示它可以被发现。

| 模块 | 当前可用的查证链路 | 待验证的读取功能 |
| --- | --- | --- |
| 仓库与源码 | `QUERY_ADT` 目录、身份、名称、活动源码、结构和 Include 上下文。专用工具查物理行、静态引用、调用链和增强。 | 节点路径、类型树、完整名称映射。 |
| DDIC 与业务数据 | ADT 确认 DDIC 对象身份，`READ_DDIC` 查字段和域，`READ_SQL_CONTEXT` 与 `REPLAY_SQL` 查受支持的 SQL 样例。 | DDL 源码及词典接口、外部视图、数据库过程代理、通用数据预览。 |
| 监控与传输 | `READ_DUMP`、`READ_APPLICATION_LOG`、`READ_JOB` 和 `READ_TRANSPORT` 使用相应 SAP 后端。 | Profiler 跟踪文件、Feed、数据提供者、CTS 查询资源。 |
| 编辑器导航 | `INCLUDE_CONTEXT` 查主程序，专用工具查静态调用点。 | 导航目标、类型层次、元素详情、编辑器行号映射。 |
| Web Dynpro、FPM、UI5 和服务代理 | 服务目录已识别这些模块。 | WDA 实体与视图、FPM 配置、UI5 BSP 文件及运行库版本、服务代理和合约。 |
| 开发检查 | `CHECK_SYNTAX` 检查活动对象。 | ATC、ABAP Unit 和性能诊断的已有结果读取。 |

## 按问题决定调用顺序

1. **先确定用户要核对的事实。** 对象名不确定时先定位身份和入口。对象、范围和目标已经明确时直接查下一项证据。用户名、包、客户端和活动版本贯穿后续调用。
2. **先用结构或索引缩小候选。** 想知道有哪些声明就查类或接口结构。想知道 Include 关联哪些主程序就查 Include 上下文。想知道谁引用方法就查静态引用。用户问的是某个实现或精确位置时，取命中的物理对象和坐标继续。
3. **按证据关系选择回读。** 调用点使用 `read_source_args` 核实活动源码。SQL 列、域、主数据含义分别验证 DDIC 和应用证据。索引证明候选，活动源码证明静态位置，运行状态以对应运行记录为证。
4. **按状态处理补查。** `NO_AUTHORITY` 终止当前授权范围内的查证。指定包的查询返回 `NOT_FOUND` 时按原包报告。`SEARCH_INCOMPLETE`、`limited` 或截断结果注明覆盖缺口，并保留包范围缩小关键词或续查。`ADT_UNSUPPORTED` 表示当前版本或系统的对应接口不可用，可以使用语义一致且独立核权的 SAP 后端能力。
5. **拿到所需证据就回答。** 只问身份时通常只需对象回执。只问声明时用结构回复。要准确行号、有效范围或实际运行结果时才继续查下一步。保留查询条件、证据来源、范围和缺失项。

## 可以参考的链路

| 用户怎么问 | 可复用的证据顺序 |
| --- | --- |
| `ZMM020` 对应哪个程序 | `GET_OBJECT_INFO` 直接核对事务身份、入口程序和包。若进一步问源码用途，读命中的活动程序。 |
| 找出某开发包下的类，再查其中关于某关键词的源码 | 先用 `QUERY_ADT` 的 `PACKAGE_CONTENTS` 按 `CLAS` 缩小目录。若已知类名前缀，用 `OBJECT_SEARCH` 定位候选。代码正文由 `SEARCH_SOURCE` 在该包内搜索，再按物理位置回读。 |
| `ZCL_AI_TOOL_GET_OBJ_INFO` 声明了哪些方法 | `QUERY_ADT` 的 `OBJECT_STRUCTURE` 核对声明。若追问 `EXECUTE` 做了什么，用 `READ_SOURCE` 查实际方法实现。 |
| `ZMGD1` 中哪个函数处理物料长文本 | 先读 `OBJECT_STRUCTURE` 的 `FUNCTION`，再按实际主程序、包和物理 Include 用 `SEARCH_SOURCE` 缩小查找，按 `read_source_args` 回读活动正文。函数名仅用于定位。 |
| `ZSHOW_TEXT` 的活动中文 `TEXT-001` 是什么 | `PROGRAM_TEXT` 传 `PROG`、`ZSHOW_TEXT`、`ZH`、`SYMBOL` 和 `TEXT-001`。 |
| `ZLLM_CHAT` 的 `0100` 屏幕和 `STATUS_0100` 有哪些功能码 | `SCREEN_DETAILS` 查屏幕流程，按模块位置确认实际设置的 GUI Status，再用 `GUI_STATUS` 核对功能键。 |
| `ZLLM_CHAT_VIEW` 被哪些主程序使用 | `QUERY_ADT` 的 `INCLUDE_CONTEXT` 核对可见主程序。若追问某个主程序内的直接引用位置，限定该程序再查引用或源码。 |
| 消息 `F5 312` 的短文本是什么 | `QUERY_ADT` 的 `MESSAGE_TEXT` 精确核对 `F5` 与字符串 `312`。若要知道程序为何触发该消息，查实际出错位置或限定包搜索源码。 |
| 从某个事务的保存按钮找到可写增强 | 先核对事务入口和实际操作模式，再查按钮命令与保存分支的活动源码。用 `FIND_ENHANCEMENT` 收集候选，核对候选在该分支的调用位置、接口参数方向以及当前活动实现。需要证明运行时命中时，用该次执行的记录或跟踪补证。 |
| 某个字段为何让 `SELECT` 查不到指定样例 | `READ_SQL_CONTEXT` 核对源码位置与参数，再按绑定是否齐全选择 `REPLAY_SQL` 的 `PLAN` 或 `REPLAY`，对比当前样例证据与历史观测。 |
| 查当前账号有哪些公司代码、工厂、销售组织 | 使用 `READ_ORG_AUTHORIZATIONS`，按所问组织类型执行相应的已验证场景。一次询问多个组织时可以同一轮发起多项查询。 |

接入新 ADT 操作时，先在目标版本验证确切请求和响应，确认它能补充哪种证据，再纳入工具参数和后端校验。联调同时覆盖命中、空结果、拒权、包外候选、结果上限和模型是否能在证据充分时结束查询。工具权限按当前 SAP 登录账号执行。 [ADT 适配类](../src/zcl_ai_tool_query_adt.clas.abap) · [会话注册与工具预算](../src/zllm_chat_session.prog.abap)
