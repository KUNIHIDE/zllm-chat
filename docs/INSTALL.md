# 离线安装与验收

## 目前只有源系统时

可以将根目录的 `.abapgit.xml` 和 `src/` 归档成离线 ZIP，并将源码和安装文档纳入版本管理。首次跨系统安装待验证。

把首次导入留到取得独立的目标开发或测试系统之后。源系统内的其他客户端共享这些 ABAP 开发对象；另建包也会遇到同名的报表、类和事务。无需在源系统回导 ZIP 或删除现有对象来验包。[SAP 7.40 仓库对象说明](https://help.sap.com/docs/SAP_NETWEAVER_AS_ABAP_FOR_SOH_740/4a368c163b08418890a406d413933ba7/a7bb4a3793a0ca76e10000009b38f839.html)

等独立目标系统可用，再按下文安装依赖、导入包含根目录 `.abapgit.xml` 和 `src/` 的应用 ZIP，完成激活和 GUI 验收。

## 本版交付核对

函数组包含自己的主程序、TOP Include 和远程函数。交付包使用运行源码，开发测试单独保留。对象清单记录 ED1 活动源码和交付文件的指纹。文档工具的空凭据模板只登记交付文件指纹。[对象清单](OBJECTS.csv)

异步执行依赖 `ZCL_AI_CHAT_ASYNC_PIPE` 和函数组 `ZAI_CHAT_ASYNC` 中可远程调用的 `Z_AI_CHAT_WORKER`。函数组和主报表共用 `ZLLM_CHAT_SESSION`。启用界面前应先激活这些依赖和 `ZAI_USER_PREF`。后台使用本机 aRFC 的 `NONE` 目标，沿用当前 SAP 客户端和用户，并核查 `ZAI` 事务的访问权限。

技能管理依赖全局技能表 `ZAI_SKILL`、个人技能表 `ZAI_SKILL_PERSON`、对应的锁对象 `EZAI_SKILL` 和 `EZAI_SKILL_PERS`，以及共享工具目录 `ZCL_AI_TOOL_CATALOG`。先激活表和锁，再激活技能管理类和聊天报表。管理员需有 `S_TABU_NAM` 对相应技能表的更改权限。工具访问审计使用 `ZAI_TOOL_AUDIT`。[技能管理](SKILLS.md)

SQL 样例重查还需要目标系统具备 ZMM020 对应的活动报表、DDIC 对象和业务授权。源码指纹发生变化时，先重新验证目标语句和授权路径。[SQL 数据诊断](SQL_DIAGNOSTICS.md)

`zllm_chat.prog.screen_0100.abap` 保存屏幕流程逻辑。流程引用的四个模块均出现在主报表中。报表 XML 包含屏幕 0100、GUI 状态 `STATUS_0100` 和文本池。事务 XML 指向 `ZLLM_CHAT` 的屏幕 0100。后续重新导出时可复用按类型整理的名单。[按对象导出](EXPORT.md)

## 1. 准备安装包与目标包

准备 JSON 库、`llm_client` 的 `702` 分支和本应用三个独立的安装包。按上游版本记录选择已验证或准备在沙箱验证的版本。应用 ZIP 应保留根目录的 `.abapgit.xml` 和完整的 `src/`，源码使用 LF 换行。[依赖与兼容性](DEPENDENCIES.md)

为每个仓库选择独立的目标包。先在对象目录核对同名对象，特别是事务 `ZAI`、报表 `ZLLM_CHAT` 和全局类 `ZCL_AI_REPOSITORY`。已有本地实现时，先比较版本并确定归属再导入。[abapGit 包规则](https://docs.abapgit.org/user-guide/reference/packages.html)

## 2. 导入并激活

1. 用英语登录目标开发系统，运行已安装的 abapGit。在 **New Offline** 中指定项目名称和目标包，选择 **Import ZIP**，检查对象列表，再执行 **Pull ZIP**。[abapGit 离线导入](https://docs.abapgit.org/user-guide/projects/offline/import-zip.html)
2. 依次安装并激活 JSON 库、LLM 客户端，再导入聊天应用。对于已安装的依赖，先核实版本与活动状态。每次 Pull 后处理激活错误，再继续下一个仓库。
3. 在 SE24 核实 `Z_UI2_JSON`、`ZCL_LLM_FACTORY`、`ZCL_LLM_CLIENT_DEEPSEEK` 和 `ZCL_LLM_SO_JS_OA` 均活动。先激活 `ZLLM_CHAT_HIST` 透明表，再激活 `EZLLM_CHAT_OWNER` 锁对象，由 SAP 生成锁函数。在 SE80 检查 `ZLLM_CHAT`、四个 Include、屏幕 `0100` 和 GUI 状态 `STATUS_0100`，在 SE93 检查事务 `ZAI` 指向程序 `ZLLM_CHAT` 的屏幕 `0100`。传输包含表定义，目标客户端留存本地会话数据。
4. 安装或更新后确认 abapGit 差异中没有遗漏的类，并检查所有改动对象已激活。若 ZAI 只提示「未能接收后台查证结果」，先查同一时刻的 ST22。若 `ZCL_AI_TRANSPORT_READER` 的转储指出 `MAY_READ_DIRECTORY` 不存在，比较 `ZCL_AI_TRANSPORT_READER` 与 `ZCL_AI_REPOSITORY`，将旧版对象同步到同一提交后重新激活。

## 3. 配置目标客户端

1. 在 SM59 创建或选择 HTTP 目的地（类型 G）。填写目标服务的主机、端口和匹配的路径前缀。启用 HTTPS 时配置相应 SSL 客户端的证书信任。
2. 在 LLM 客户端库提供的 Provider 配置界面维护 Provider 类和实际 SM59 目的地。使用上游 DeepSeek 类时先按其认证方式配置凭据。[认证实现](DEPENDENCIES.md#模型认证)
3. 在模型配置中将应用使用的模型键 `DEEPSEEK_LOCAL` 映射到该 Provider，并指定服务端已部署且支持工具调用的模型。登录实际使用的 SAP 客户端检查配置。
4. 用计划运行应用的账号执行下面的 GUI 测试。纯文本回复可验证模型请求，工具结果还取决于 SAP 账号对所查对象的显示权限。

### 会话存档

每个客户端内，每个 SAP 登录账号可保存 20 个会话，其中最多 10 个可置顶。满额时首次保存新会话会移除最后聊天时间最早的普通会话。置顶后需先取消置顶才能删除。进入 ZAI 时默认打开空白新会话，历史会话可从左栏点开。通用 SAP 表查询入口会拒绝访问存档表。

已有旧版存档时保留原数据，升级后的程序可直接读取旧格式，会话再次保存时按新格式写回。回退应用时保留数据表。在新窗口中打开已暂停的历史会话时，重新提交问题即可查证。归档的表查询显示执行摘要，查看数据时按当前权限发起查询。

### 启用图片识别

视觉请求使用当前客户端 `DEEPSEEK_LOCAL` 映射的模型 ID，模型必须支持 `image_url`。当该模型配置的 Provider 为 `ZCL_LLM_CLIENT_DEEPSEEK`、SM59 目的地为 `ZLLM_DEEPSEEK`，且当前账号可以显示该类源码时，视觉请求可复用活动 `SET_AUTH` 中唯一且直接设置的 Bearer 认证值。认证值仅传给原目的地，请求 URI 仍由该目的地的路径前缀加 `/chat/completions` 组成。

其他环境可在 `SM59` 配置类型 G 的 `ZAI_VISION`，填写完整的 Chat Completions 路径（例如 `/v1/chat/completions`），由该目的地或内网模型网关处理认证。视觉客户端复用 SAP 模型访问授权，并独立发送一次图片。 [请求格式](https://api-docs.deepseek.com/guides/vision/)

在 SAP GUI for Windows 打开 `ZAI`，添加一张 PNG 或 JPEG，再发送问题。每条消息可附一张图，最大 2 MiB、长边 4,096 像素、总计 900 万像素。先用含明确错误原文的截图核对识别，再问它结合活动源码解释原因。后续对话使用识别文字，识别成功、移除附件或关闭会话时释放原图。

## 配置 SAP Help 查询

在 AstrBot 中保留一个名为 `SAP-DOCS` 的配置，并提供 Tavily 搜索和正文提取工具。为调用方建只含 `chat` 权限的 OpenAPI Key。SAP 使用专用普通身份 `zai_sap_docs`，每次请求使用新的会话。配置名称在各环境保持一致，AstrBot 配置 ID 可随环境变化。

1. 在 ED1 的 `SM59` 创建类型 `G` 的 `Z_ASTRBOT_DOCS`。目标主机填 `192.168.30.64`，服务号填 `6185`。路径前缀、代理主机及代理端口留空。
2. 「登录与安全」选择不使用用户、不发送 SAP 登录票据、SSL 不活动。关闭目的地跟踪，保存后测试连接。若测试的是根路径 `/`，服务可能返回 HTTP 404。匿名 API 探活路径是 `/api/v1/openapi.json`。
3. 部署并激活工具后，在 ED1 的 `SE24` 打开 `ZCL_AI_TOOL_SEARCH_SAP_DOCS`，把 `SET_AUTH` 中 `lc_token` 的空值替换为完整的 AstrBot `chat` Key，保存并激活。只填 Key 本身，方法会设置 `Authorization: Bearer` 请求头。HTTP 会在网络中明文传输该值，部署源码中的值也可由具有相应 SAP 源码显示权限的账号查看。仓库和导出版本保留空值。
4. 从 ZAI 指定一个受支持的 SAP Help 正文链接，核对工具返回的正文、版本和官方链接。该入口会实际调用 AstrBot，可用于验收连接。HTTP 401 或 403 时核对服务的 Key 和 `chat` 授权。配置名错误时核对 AstrBot 是否有 `SAP-DOCS`。

本地精选覆盖 SAP ERP 6.0 EHP8 的三个主题。销售范围可读 `Use` 节选和 `Features` 的组合规则，创建销售订单可读文章中的初始录入和售达方确定节选，基于收货的发票校验可读 `Use` 节选及 `Prerequisites` 的两项前提。主题、产品、目标版本和章节范围相符时，回执包含 `retrieval=CURATED`、采集日期和覆盖范围，`attempts=0` 表示此次没有发出 HTTP 请求。简短标准问题命中经核对的中文条目时可直接展示这些条目。

用户指定链接时按原版本及语言参数提取一次。其他已登记的主题查询使用公开标准词搜索一次，SAP 选中候选页后提取一次。单次 AstrBot HTTP 回执的原始处理上限为 512 KiB，超过时回执报告正文未核实。未指定版本时可返回有正文但版本未知的资料。指定版本需要正文支持。若章节缺失或提取失败，回执给出对应状态。核对具体采购订单时，订单键和收货历史留在 ED1。

## 4. SAP GUI 冒烟测试

| 操作 | 通过条件 |
| --- | --- |
| 输入 `/nZAI`，调整窗口大小，再退出并重新进入 | 聊天屏幕正常打开，消息区可用，窗口缩放后仍可操作发送按钮 |
| 新建会话，发送“请用中文回复：连接成功” | 收到正常中文回复，同一条消息没有重复发送 |
| 点“读取 SAP 源码”，程序名输入 `ZLLM_CHAT` 并发送 | 当前问题的工具调用链默认收起，点击可按轮查看 `READ_SOURCE` 和参数。回答直接显示活动源码，可与 SE38 活动版本对照行号、换行 |
| 发送“只在应用实际安装包内用 SEARCH_SOURCE 搜索 ZLLM_CHAT 报表声明”，把包名明确写进问题 | 工具参数显示目标包，已知文本能命中，返回的物理对象和行号可回读 |
| 发送“用 READ_DDIC 查看 T000 的 MANDT 字段” | 工具追踪显示 `READ_DDIC`，字段信息与 SE11 一致，模型能根据工具结果作答 |
| 在左栏新建两条会话，分别发送一条消息，置顶其中一条，然后退出并重开 ZAI | 「我的会话」显示当前账号的存档。点击标题可恢复正文及追问。置顶在上方，删除前须取消置顶 |
| 用测试账号保存 20 个会话，其中置顶 10 个，再新建并发送一条消息 | 总数保持 20，系统替换最后聊天时间最早的普通会话。第 11 条置顶被拒绝，已置顶会话仍可打开 |

迁移验收以活动对象核对及上表的目标系统实测为准。
