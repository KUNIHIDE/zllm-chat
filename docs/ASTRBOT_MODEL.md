# AstrBot 主模型桥接

SAP 的前台和后台会话、意图判断、继续查证、最终汇总、技能草稿及图片识别统一使用 `ZAI_ASTRBOT`。每个请求通过 AstrBot 配置的模型提供方完成一次推理。SAP 保存会话并执行工具，将工具结果按调用 ID 送回模型，然后检查轮数、调用次数、时间和单次上下文容量。单题累计 Token 默认只做统计。

AstrBot 接收完整的推理上下文，其中可能包括用户消息、SAP 工具结果或图片。主模型使用限定 SAP 应用服务器来源的内网 HTTP 入口。

## 安装与验证

1. 将 `astrbot/astrbot_plugin_zllm_chat_bridge/` 打成包含该目录的 ZIP，在 AstrBot 4.28.0 的插件页上传。填写一个已启用的 OpenAI 兼容 `provider_id`、与该提供方实际地址一致的 `approved_base_url`（含 API 路径），以及实际 SAP 应用服务器地址 `allowed_clients`。模型必须支持工具调用，需要识图时还须支持 `image_url`。
2. 主模型路径为 `POST /api/v1/webhooks/platforms/zllm-chat-model`。此专用内网入口无需应用凭据，桥接最多接收 8 MiB 请求和 1 MiB 模型回执。管理接口沿用 AstrBot 自身的授权设置。
3. ED1/800 复用 `Z_ASTRBOT_DOCS` 类型 G 目的地。连接测试可验证地址可达，完整推理用上述 POST 路径验证。
4. 在 LLM Client 的 Provider 配置中登记 `ZCL_AI_ASTRBOT_CLIENT` 和该目的地。添加模型键 `ZAI_ASTRBOT`，服务端模型名填 `sap-main`。SAP 始终调用这一模型键。实际模型由 AstrBot 的 `provider_id` 决定，更换模型只需调整 AstrBot 配置。
5. 先在后台验证纯文本回复、`READ_DDIC` 请求和结果的 ID 对应、继续查证及最终答案，再切换正式会话。另用受控 PNG 验图片和不支持图片时的报错。核对真实模型的有效上下文和输出限额是否覆盖 SAP 当前预算。

## 普通问答输出达到上限

桥接插件 1.5.1 保留 OpenAI 兼容接口的结束字段。升级时先激活 ZCL_AI_ASTRBOT_CLIENT 和 ZLLM_CHAT_SESSION，再更新桥接插件。旧插件仍传递 finish_reason，新版 SAP 可以据此处理输出到限。两端都更新后，非长度原因的空回执也有明确的错误码。

| 本次推理的结束情况 | 桥接回执 | SAP 会话处理 |
| --- | --- | --- |
| finish_reason 为 length，正文为空或只含空白 | HTTP 200，zai_state 为 PARTIAL，zai_reason 为 OUTPUT_TOKEN_LIMIT，保留用量 | 显示到限提示，有本题工具回执时附上已有证据 |
| finish_reason 为 length，有可见正文 | 同上，保留可见文字，去掉整批工具指令 | 展示截断警示和原文，停止本题，不重试或执行残缺的工具调用 |
| 正常结束或无结束标记，正文为空，也没有工具动作或拒答标记 | HTTP 502，MODEL_UNAVAILABLE | 提示未取得有效内容，可重试。内容过滤另行处理 |
| 正常答案或工具请求 | 沿用原协议 | 继续原有处理 |

普通问答直接读取本次 choice 的 finish_reason，不依赖深度任务状态。初答、工具返回后的回答与最终汇总采用同一判断。截断文字保留在原会话供查看，下一题沿用历史缺口提示，不把该段文字当成完整结论。模型单次输出达到上限不改变工具调用上限。

## 主答与工具证据

SAP 保留主模型回答。适用的代码查证会在答复中附上本题的[工具回执摘录](CODE_TRACE.md#主答与证据卡)。选段、排序和展示在 SAP 内完成，不为核对结论追加模型请求。达到调查上限时，仍按原有预算汇总或展示已有回执。

要判断某个分支是否实际执行，请将调用点、返回码和消息中断条件与当次运行记录对照。静态源码只能说明可能的路径。

## 来源网段和连接排错

排查 504 时先区分 SAP 通信错误和桥接返回的 `MODEL_TIMEOUT`。当前主桥接满载返回 429，模型客户端超时为 80 秒，外围总时限为 85 秒。

桥接插件 1.3.0 的 `allowed_clients` 可以混用单个 IP 和 CIDR 网段。例如，`["192.168.5.0/24", "127.0.0.1"]` 同时覆盖该网段和本机回环地址。保存后重载插件。填写 AstrBot 实际看到的连接来源，经过 NAT 时可能是出口地址。网段内的主机均可访问模型和知识入口。

收到 HTTP 403 `NOT_AN_INTERNAL_CLIENT` 时，在 Docker 主机用 `docker logs --since 5m astrbot 2>&1 | grep ZAI_SOURCE_DENIED` 查看桥接日志。日志给出入口和来源 IP。

## FengInfo 知识检索

桥接插件 1.2.0 提供 `POST /api/v1/webhooks/platforms/zllm-chat-knowledge`。安装并启用 FengInfo SAP 知识插件 0.5.0 后，入口按 `query` 或 `url` 直接调用 `FENGINFO_SEARCH` 或 `FENGINFO_READ`。SAP 只注册一个 `READ_FENGINFO`。模型从搜索回执选择文章并发出阅读请求。知识入口只接受同一来源白名单内的请求，搜索只发送标准事务码或已支持的公开主题，文章只接受 FengInfo 首页链接。

ZAI 接受带页码的文章链接。SAP 用首页向桥接请求文章，核对分页结果后仅把指定页的正文和该页链接交给模型。

## SAP Help 官方文档检索

查询工具第一批更新了桥接目录中的 `sap_help.py`。迁移时需同步该文件，已有 1.5.1 安装包的版本号无法区分本次单文件修复。按主题检索先确认同产品下的完整主题，保留限定词和顺序，再核对页面元数据及正文中存在的首个一级标题。支持标点、部分冠词与规则单复数差异。同义改写可能少命中。

只给官方链接时按该页核实。链接与主题同时给出时，核实到的页面标题与请求主题不符会返回 `NO_MATCH`，只在说明中提供安全长度内的元数据标题，来源为空。不应据此认定页面不存在。产品、版本或语言不符仍单独报告。

桥接插件 1.4.0 提供 `POST /api/v1/webhooks/platforms/zllm-chat-sap-help`，沿用同一来源白名单。插件从 SAP Help 公开服务取文章正文，验证页面、产品、版本和语言，按实际标题提取章节。该入口发送已登记的公开主题、产品、版本、章节或校验过的官方正文链接。配置 SAP Help 主题查询时，容器需要能访问 `help.sap.com`。需要登录的 Note 全文由用户在登录后查看，回执可注明公开正文提到的 Note 编号。

本地回归可运行 `python -m unittest discover -s astrbot -p test_sap_help.py`。

## ZAI 个人记忆

在 ZAI 输入「`/记住偏好` 先用业务语言给结论」即可保存。也可以用「请记住我的偏好：…」。发送 `/我的记忆` 查看编号，发送 `/归档记忆 12` 停止使用该条偏好。每个 SAP 系统、客户端和登录账号分别保存，新会话沿用本人偏好。ZAI 每次最多加载 10 条，仅用于答复的表达和格式。普通问答不会新增记忆。

普通和深度模式下，单独发出的个人记忆命令和回执只在当次显示，不占用会话名额，也不作为技能生成素材。明确保存的偏好仍由 LivingMemory 管理。`/归档记忆` 用于停用指定偏好。历史会话不会因这次升级批量重写。

部署使用 LivingMemory 的本机接口，以及通知插件 `astrbot_plugin_zllm_chat_notify` 0.5.0 和已有的 `Z_ASTRBOT_NOTIFY` 目的地。LivingMemory 启用本机接口，绑定 `127.0.0.1:7801`，使用批准的内网嵌入模型，关闭聊天自动学习和 Agent 记忆工具。为该入口签发仅限 `zai-preferences` 人格的服务凭据，并在通知插件数据目录配置 `livingmemory.key`，文件权限为 `0600`。请求由原有的 SAP 应用服务器来源、客户端和目的地凭据验证，账号由 SAP 运行时提供。凭据文件留在 Docker 数据目录。

通知和记忆共用插件数据目录下的 `ingress.json`。保留已有认证配置，`sources` 可填 `["192.168.5.0/24"]`，`tenants` 按系统和客户端精确登记，例如 `["ED1/800", "QAS/800", "PRD/800"]`。两项独立核对，未将各系统分别绑定到某个 IP。只将目的地凭据交给受信任的 SAP 系统。新系统还要单独核对微信收件人范围和[周期派送作业](INSTALL.md)。

在 ED1 对应的 AstrBot 4.28.0 容器内，用 NumPy 2.2.6 和 FAISS 1.11.0 通过了实际索引测试。LivingMemory 2.18.1 还需应用 [元数据兼容补丁](../astrbot/patches/livingmemory-2.18.1-metadata.patch)，让单条读取和归档能处理旧版宿主返回的 JSON 字符串。升级插件时重新验证这两处兼容性。验收包括两账号跨会话召回、跨账号归档被拒，以及归档后新会话不再召回该条偏好。[LivingMemory 外部接口](https://lxfight-s-astrbot-plugins.github.io/astrbot_plugin_livingmemory/external-api)

## 附件处理

AstrBot 桥接插件 1.5.0 提供 `/api/v1/webhooks/platforms/zllm-chat-attachments`，沿用主模型目的地和 SAP 来源白名单。当前 Linux Docker 容器使用已有的 Pillow、pypdf、python-docx、openpyxl 和 python-pptx。解析在限时、限内存的独立进程内完成。OCR 图片通过已配置的内网模型处理，文档先提取文字和单元格再交给主对话。接口只接受文件名与内容，本地文件路径留在 SAP GUI。

PDF 最多检查前 12 页，PowerPoint 最多前 15 张，Excel 最多前 8 张工作表、每表 80 行和 20 列。每份文档提取的正文最多 2,600 字符。图片检查输入像素，并转换为最长边 2,400 像素以内的 JPEG。复测用多张图片加 CSV，以及 PDF、DOCX、XLSX、PPTX 同批上传，核对图片代号、文件编号和表格实际值。

## 主模型回退

插件端保持无会话；主推理失败时没有旧模型自动回退。切换可以通过回退本次 SAP 活动对象完成，原 `DEEPSEEK_LOCAL` 配置可留存供诊断。

本地桥接回归使用 AstrBot 4.28.0 平台 Webhook 和受控模型回执，可在已安装该版本 Python 环境中运行 `python -m unittest discover -s astrbot -p test_bridge.py`。生产模型的能力以实际后端验收为准。[AstrBot 4.28.0 Webhook 路由](https://github.com/AstrBotDevs/AstrBot/blob/v4.28.0/astrbot/dashboard/api/platform.py)
