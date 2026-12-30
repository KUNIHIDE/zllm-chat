# 深度查证的 SAP 技术资料与项目知识

深度查证已读到可校验的活动源码时，ZAI 可以把相关的 ABAP 技术资料附到这一轮请求。资料解释语言或框架语义，当前系统的对象、条件、调用位置和数据仍要从本题工具回执核实。普通问答不加载这份资料。

## 如何选择资料

- [ZLLM_CHAT_SESSION](../src/zllm_chat_session.prog.abap) 的本地类 `LCL_SAP_KNOWLEDGE` 复用 `CURRENT_SOURCE` 和 `ADT_SOURCE` 核验坐标。只看本题最近六份 `READ_SOURCE` 或 `QUERY_ADT` 回执，最多扫描三页有效源码。ADT 仅接受 `ACTIVE_SOURCE` 正文。单份 JSON 上限 64,000 字符，单页源码上限 500 行和 32,000 字符。
- 每页独立执行 `SCAN ABAP-SOURCE`。根据语句位置、关键字和操作数选主题，跳过注释和文本内容。静态词法特征仅用于检索，未命中不能证明程序缺少某项功能。跨页截断、宏、动态调用和缺失的声明都可能影响识别。
- 主题按语法特征的优先级和页的新旧排序。同一主题只取一次，每次最多四条，资料正文及标记合计不超过 900 字符。标记 `[SAP-KB][主题编号]` 便于在发送副本中核对。知识库只提供参考说明，不改动工具调用、业务权限或答案。
- 仅对有余量的深度请求追加资料，并计入输入估算。缺少有效源码、技能首查未完成、需要腾出上下文空间或剩余预算过少时可不附加。原始回执和会话历史保持不变。不会为检索额外调用模型、访问网站或执行被分析的代码。

## 项目知识来自本题已取得的资料

项目术语随系统、语言和业务场景变化。深度查证在有需要时使用模型已请求、当前用户已获准读取的元数据。没有另建公共词库，没有把一个人的业务记录作为另一个人的知识来源。

| 资料 | 取材范围 | 用途与限制 |
|---|---|---|
| `[STATIC-LINK]` | 调用图与执行路径、数据流回执 | 核对调用者、活动版本、行列、目标和参数。位置参数还要和被调定义及参数关系对上。条件或版本对不上时保留缺口。最多三项。 |
| `[SOURCE-LINK]` | 源码页、静态追踪、SQL 诊断回执 | 按同一物理 Include 和指纹区分覆盖、部分交集和不可合并。SQL 只比较对应语句、身份、入参和提供的运行编号。相同编号只支持已观测的点。 |
| `[PROJECT-KB]` | `READ_DDIC`、`QUERY_ADT`、`GET_OBJECT_INFO` | 字段、数据元素、域值、程序文本、事务说明、屏幕元素和功能码保留宿主及可识别的语言、来源、调用 ID。相同文字可能来自不同字段。取值、后续覆盖和业务含义要再读代码或业务记录。 |
| `[SAP-KB]` | 已核实的活动源码 | 解释基础技术语义，选择规则见上文。 |

本地类 `LCL_PROJECT_KNOWLEDGE` 最多解析八份候选回执，单份不超过 128,000 字符，合计不超过 192,000 字符。按原问与技术键、标签的重合度排序，完全相同的条目只保留最近的调用 ID。最多给出八条，保留不同来源和有歧义的候选，超出范围会标明。没有取到匹配资料时可不追加，不能据此认定对应字段或功能不存在。

## 上下文管理

每轮从本题原始回执重建发送副本。先保留工具原文、技能和答复空间，按需压缩并恢复窗口，再按上表顺序逐项检查剩余额度。技能首查尚未完成时跳过补充资料。补充资料不会作为新的历史指令或检查点副本保存，模型回答中的引用仍可能进入会话。AstrBot 会保存深度任务的最近一次请求。

- 深度模式按单次 1,048,576 Token 估算，在 85% 处预留 32,000 Token 给输出。另有 3,670,016 字节的传输保护门槛。这里计算消息正文、调用和估计开销，实际网络包还包括工具描述与转义。累计用量和单次上下文分开统计。
- 先缩旧索引，再缩旧正文，最后才处理最近两轮。原文恢复沿用当前题的调用 ID，按原始偏移取页，发送时保留最近八个不同窗口。相同原文不会再整份附送。旧会话中的摘要不能用来代替本题已取得的原文。
- 单次排版按消息位置保存字节数，缩短时只计算新内容的大小并扣减差额。每轮重算，不跨轮复用旧长度。位置的用途仅限同一份排版副本，与证据身份无关。

## 升级顺序

先激活 `ZCL_AI_REPOSITORY`、`ZCL_AI_TOOL_READ_SOURCE`，再激活 `ZLLM_CHAT_SESSION`。校验 `ZLLM_CHAT` 和 `SAPLZAI_CHAT_ASYNC`。保留旧的页内行号，已核实映射的回执增加物理 Include、起止行和活动源码 SHA-256。类和接口的合并文档保留文档坐标。旧回执缺少映射时不补造位置。检查本系统的实际对象包和迁移清单，局部包对象需单独核对是否随系统迁移。

## 资料来源与维护

下表是对 SAP Help 公开章节的中文释义索引。版本表示资料来源，具体系统的行为还要核对其版本、接口声明及实际调用环境。部分旧链接可能经 SAP 门户重定向。

| 主题编号 | 用途 | 资料版本 | SAP Help 章节 |
|---|---|---|---|
| `branch_path` | 还原条件分支的完整前提 | SAP NetWeaver 7.31 | [Branching Conditionally](https://help.sap.com/docs/SAP_NETWEAVER_731_BW_ABAP/cfae740a0a21455dbe6e510c2d86e36a/fceb3571358411d1829f0000e829fbfe.html?locale=en-US&state=PRODUCTION&version=7.31.21) |
| `loop_exit` | 分清跳过本轮和退出循环 | SAP NetWeaver 7.31 | [Loops](https://help.sap.com/docs/SAP_NETWEAVER_731_BW_ABAP/cfae740a0a21455dbe6e510c2d86e36a/fceb3564358411d1829f0000e829fbfe.html?locale=en-US&state=PRODUCTION&version=7.31.23) |
| `block_return` | 过程提前返回与后续赋值 | SAP Library · ABAP Programming (BC-ABA) · SNC 7.0 EHP1 | [Structure of the Processing Logic](https://help.sap.com/saphelp_snc700_ehp01/helpdata/en/fc/eb2d74358411d1829f0000e829fbfe/content.htm?no_cache=true) |
| `local_scope` | 同名变量与跨调用保留的值 | SAP NetWeaver 7.31 | [Local Data in the Subroutine](https://help.sap.com/docs/SAP_NETWEAVER_731_BW_ABAP/cfae740a0a21455dbe6e510c2d86e36a/9fdb982c35c111d1829f0000e829fbfe.html?locale=en-US&state=PRODUCTION&version=7.31.27) |
| `form_params` | 子例程参数的改写与回传 | SAP NetWeaver 7.0 EHP1 | [The Parameter Interface](https://help.sap.com/docs/SAP_NETWEAVER_701/6da3d9466c4b1014a5a2e370bd8c5dc8/9fdb984635c111d1829f0000e829fbfe.html) |
| `read_subrc` | 按读表语句解释返回码 | SAP Library · ABAP Programming (BC-ABA) · SNC 7.0 EHP1 | [Reading Lines of Tables](https://help.sap.com/saphelp_snc700_ehp01/helpdata/en/fc/eb35f8358411d1829f0000e829fbfe/content.htm?no_cache=true) |
| `dynamic_assign` | 动态分配失败后的字段符号 | SAP NetWeaver 7.0 | [Basic Forms of the ASSIGN Statement](https://help.sap.com/docs/SAP_NETWEAVER_700/10a002cd6c531014b5e1cb16d2455072/fceb38d5358411d1829f0000e829fbfe.html?locale=en-US) |
| `row_alias` | 内表行的副本与直接访问 | SAP NetWeaver 7.31 | [Access Methods to Individual Table Entries](https://help.sap.com/docs/SAP_NETWEAVER_731_BW_ABAP/cfae740a0a21455dbe6e510c2d86e36a/fceb3612358411d1829f0000e829fbfe.html?locale=en-US&version=7.31.21) |
| `table_header` | 内表表头与表体分别清空 | SAP NetWeaver 7.31 | [Initializing Internal Tables](https://help.sap.com/docs/SAP_NETWEAVER_731_BW_ABAP/cfae740a0a21455dbe6e510c2d86e36a/fceb384e358411d1829f0000e829fbfe.html) |
| `enhancement` | 插入增强与替换增强 | SAP NetWeaver 7.40 | [Explicit Enhancement Options in ABAP Source Code](https://help.sap.com/docs/SAP_NETWEAVER_740/46a2cfc13d25463b8b9a3d2a3c3ba0d9/56ee9441026aae5fe10000000a1550b0.html) |
| `function_exit` | 识别经典函数模块出口 | SAP NetWeaver 7.40 | [Creating Customer-Specific Function Modules](https://help.sap.com/docs/SAP_NETWEAVER_740/2b28ffa716c24348903f8ffbfeb81df8/c819764143b111d1896f0000e8322d00.html) |
| `badi_filter` | 核对依赖过滤条件的增强实现 | SAP NetWeaver 7.0 | [Calling a Filter-Dependent Classic BAdI](https://help.sap.com/docs/SAP_NETWEAVER_700/12aa7f056c531014aa5bca7aee037e55/9a31d527dd0e6f479836b0c9ed49266c.html?version=7.0.39) |
| `dynpro_flow` | 按屏幕事件追踪对话模块 | SAP NetWeaver 7.0 | [Dynpro Flow Logic](https://help.sap.com/docs/SAP_NETWEAVER_700/a85596deeb19418982bee031d1fd1427/4a43f2175bc52baee10000000a421937.html) |
| `pai_message` | 错误和警告如何影响屏幕输入 | SAP NetWeaver 7.31 | [Messages on Screens](https://help.sap.com/docs/SAP_NETWEAVER_731_BW_ABAP/f68e489816e043f1add91d69a6842931/4a43ba685a503f04e10000000a421937.html) |
| `fm_exception` | 函数模块异常与可见的输出 | SAP NetWeaver 7.31 | [Calling Function Modules](https://help.sap.com/docs/SAP_NETWEAVER_731_BW_ABAP/cfae740a0a21455dbe6e510c2d86e36a/9fdb98ef35c111d1829f0000e829fbfe.html) |
| `luw_update` | 更新任务的登记与完成 | SAP NetWeaver 7.31 | [Synchronous and Asynchronous Updating](https://help.sap.com/docs/SAP_NETWEAVER_731_BW_ABAP/979cf1522d164bf7a781796efd8850ee/6b96ee764b054c5f929dea77ffcf7a6b.html?version=7.31.27) |

新增主题时，在 `ARTICLE` 中维护通用技术资料，在 `INDEX_PAGE` 中以语法结构选择主题，并补充上表。用实际语句、注释与字面量分别核对正反例。不要用业务对象名、题目词组或预期结论作为检索条件。发布时只需迁移包含本地类的 Include 并校验主程序及异步宿主。无需单独导入资料、配置外部服务或开通新工具。
