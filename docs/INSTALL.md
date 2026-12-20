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
3. 在 SE24 核实 `Z_UI2_JSON`、`ZCL_LLM_FACTORY`、`ZCL_LLM_CLIENT_BASE` 和 `ZCL_LLM_SO_JS_OA` 已活动。激活 `ZCL_AI_ASTRBOT_CLIENT` 后激活聊天应用。先激活 `ZLLM_CHAT_HIST` 透明表，再激活 `EZLLM_CHAT_OWNER` 锁对象，由 SAP 生成锁函数。在 SE80 检查 `ZLLM_CHAT`、四个 Include、屏幕 `0100` 和 GUI 状态 `STATUS_0100`，在 SE93 检查事务 `ZAI` 指向程序 `ZLLM_CHAT` 的屏幕 `0100`。传输包含表定义，目标客户端留存本地会话数据。
4. 安装或更新后确认 abapGit 差异中没有遗漏的类，并检查所有改动对象已激活。若 ZAI 只提示「未能接收后台查证结果」，先查同一时刻的 ST22。若 `ZCL_AI_TRANSPORT_READER` 的转储指出 `MAY_READ_DIRECTORY` 不存在，比较 `ZCL_AI_TRANSPORT_READER` 与 `ZCL_AI_REPOSITORY`，将旧版对象同步到同一提交后重新激活。

## 3. 配置目标客户端

先部署并验证 AstrBot 的主模型桥接，再配置 SAP 的 `ZAI_ASTRBOT` 模型键和对应 SM59 目的地。使用真实前台或后台会话验证纯文本和 SAP 工具调用。[AstrBot 主模型桥接](ASTRBOT_MODEL.md)

### 会话存档

每个客户端内，每个 SAP 登录账号可保存 20 个会话，其中最多 10 个可置顶。满额时首次保存新会话会移除最后聊天时间最早的普通会话。置顶后需先取消置顶才能删除。进入 ZAI 时默认打开空白新会话，历史会话可从左栏点开。通用 SAP 表查询入口会拒绝访问存档表。

已有旧版存档时保留原数据，升级后的程序可直接读取旧格式，会话再次保存时按新格式写回。回退应用时保留数据表。在新窗口中打开已暂停的历史会话时，重新提交问题即可查证。归档的表查询显示执行摘要，查看数据时按当前权限发起查询。

### 上传图片和文档

在 SAP GUI for Windows 的 `ZAI` 中点「添加附件」，可以一次多选，也可以再次添加。发送前可以逐个移除。每题最多 4 个文件，单个不超过 2 MiB，合计不超过 4 MiB。技能上传仍在技能管理入口。

- 图片支持 PNG、JPG、JPEG、WebP、BMP、GIF。图片会按文件编号一次发给支持 `image_url` 的内网模型，动画只读取第一帧。
- 文档支持 PDF、DOCX、XLSX、PPTX。PDF 提取文字层，纯扫描页可转成图片后再上传。XLSX 读取已保存的单元格值，公式不会重算。[PDF 文字提取说明](https://pypdf.readthedocs.io/en/6.21.0/user/extract-text.html)
- 文本支持 TXT、CSV、TSV、Markdown、JSON、XML、LOG、ABAP、SQL。文档和文本只用于阅读和分析。回执会指出无法读取的文件和已截断的内容。

附件读取成功后释放原文件，回答和会话只使用提取结果。部署要求 AstrBot 桥接插件 1.5.0。 [附件运行要求](ASTRBOT_MODEL.md#附件处理)

## 启用 FengInfo 知识检索

在 AstrBot 安装并启用 `astrbot_plugin_sap_knowledge` 0.5.0 和 ZLLM_CHAT 桥接插件 1.2.0 或更高版。复用主模型的 `Z_ASTRBOT_DOCS` 目的地。发“查枫竹丹青关于 OPPR 的配置说明”可验证搜索和正文读取。提供文章首页时读取文章。提供带页码的链接时，只把已取得的指定页正文交给模型。若该页超出文章读取范围，会明确告知。

回执注明第三方资料的版本与覆盖范围。SAP 单据号、客户名、源码和完整问题不进入 FengInfo 知识请求。

## 需求管理与微信通知

业务员完成一段问答后，可点左栏「从对话生成技能」，也可在聊天里明确要求把刚才的流程整理成技能。ZAI 从最近四轮相关问答和可用的工具回执摘要提炼规则和输入参数。重新打开的旧会话可使用留存的问答和执行记录。可以在预览页补充适用范围或业务规则并重新生成。

模型判断现有工具够用时，从预览下载 `SKILL.md`，到「技能管理」上传使用。有明确能力缺口时，预览显示具体原因，业务员点击「确认提交并发送微信资料包」后才进入投递队列。证据不足时可补充条件再生成。已提交的开发需求和投递状态可在「需求管理」查看。业务员使用 SAP 登录身份提交，开发者通过个人微信私聊配对。

安装 `astrbot_plugin_zllm_chat_notify` 0.3.0 或更新版本，启用个人微信适配器。为 ED1 配置独立的 `Z_ASTRBOT_NOTIFY` HTTP 目的地和通知入口，核对来源、SAP 系统和客户端。SAP 保存需求摘要和通知事件，需求详情可以查看投递状态。AstrBot 将 `SKILL.md`、实现说明及已生成的 ABAP 草稿打成 ZIP，临时保留七天供投递。后台报表 `ZAI_REUSE_DISPATCH` 定期派送，微信收到带 SAP 提交账号和实现逻辑的消息及 ZIP。微信接口接收状态以插件回执为准。

新业务工具在 `ZCL_AI_TOOL_CATALOG=>MANAGED` 登记实现和对应修订。审批状态保存在 `ZAI_REUSE_APPR`，只有获准试用人员可用 `ZAI_REUSE_TRIAL` 运行试用版本。正式批准后工具才进入普通会话目录。管理界面需要具备相应 SAP 权限的 `ABAP*` 账号。代码、运输和目录登记由 ABAP 开发人员处理。

## 启用 SAP Help 官方文档检索

在 AstrBot 安装并启用 ZLLM_CHAT 桥接插件 1.4.0，允许容器访问 `help.sap.com` 的 HTTPS 服务。SAP 复用主模型的 `Z_ASTRBOT_DOCS` 目的地。注册活动类 `ZCL_AI_TOOL_SAP_HELP`，工具显示名为 `SEARCH_SAP_DOCS`。

发送“查 SAP ERP 6.0 基于收货的发票校验，给出前提和 SAP Help 链接”。检查工具回执包含正文条目、产品、版本和 `Prerequisites`。用户给出受支持的官方正文链接时，按链接中的版本和语言取证。缺失的章节、登录后才能查看的 Note 全文和当前系统的实际表现分别说明。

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
