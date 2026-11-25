# 离线安装与验收

## 目前只有源系统时

可以直接归档离线 ZIP，并将包含源码和安装文档的仓库纳入版本管理。本版已核对 32 个对象和 ZIP 内的全部原生文件，交付状态可记录为“源系统导出及文件核对通过，首次跨系统安装待验证”。如果目的是保存当前可用版本，到这里即可。

把首次导入留到取得独立的目标开发或测试系统之后。源系统内的其他客户端共享这些 ABAP 开发对象；另建包也会遇到同名的报表、类和事务。无需在源系统回导 ZIP 或删除现有对象来验包。[SAP 7.40 仓库对象说明](https://help.sap.com/docs/SAP_NETWEAVER_AS_ABAP_FOR_SOH_740/4a368c163b08418890a406d413933ba7/a7bb4a3793a0ca76e10000009b38f839.html)

等独立目标系统可用，再按下文安装依赖、导入包含根目录 `.abapgit.xml` 和 `src/` 的应用 ZIP，完成激活和 GUI 验收。

## 本版交付核对

原生导出包含 27 个类、1 个报表、3 个 Include、1 个事务，共 32 份对象 XML 和 33 份 ABAP 文件。31 份主源码和 1 份类测试源码与 ED1 活动副本逐字节比对，仅文件末尾换行有差异。交付源码保留 abapGit 原生字节，对象清单分别记录 ADT 基线和交付主源码的指纹。[对象清单](OBJECTS.csv)

第 33 份 ABAP 文件 `zllm_chat.prog.screen_0100.abap` 保存屏幕流程逻辑。流程引用的四个模块均出现在主报表中。报表 XML 包含屏幕 0100、GUI 状态 `STATUS_0100` 和文本池。事务 XML 指向 `ZLLM_CHAT` 的屏幕 0100。后续重新导出时可复用按类型整理的名单。[按对象导出](EXPORT.md)

## 1. 准备安装包与目标包

准备 JSON 库、`llm_client` 的 `702` 分支和本应用三个独立的安装包。按上游版本记录选择已验证或准备在沙箱验证的版本。应用 ZIP 应保留根目录的 `.abapgit.xml` 和完整的 `src/`，源码使用 LF 换行。[依赖与兼容性](DEPENDENCIES.md)

为每个仓库选择独立的目标包。先在对象目录核对同名对象，特别是事务 `ZAI`、报表 `ZLLM_CHAT` 和全局类 `ZCL_AI_REPOSITORY`。已有本地实现时，先比较版本并确定归属再导入。[abapGit 包规则](https://docs.abapgit.org/user-guide/reference/packages.html)

## 2. 导入并激活

1. 用英语登录目标开发系统，运行已安装的 abapGit。在 **New Offline** 中指定项目名称和目标包，选择 **Import ZIP**，检查对象列表，再执行 **Pull ZIP**。[abapGit 离线导入](https://docs.abapgit.org/user-guide/projects/offline/import-zip.html)
2. 依次安装并激活 JSON 库、LLM 客户端，再导入聊天应用。对于已安装的依赖，先核实版本与活动状态。每次 Pull 后处理激活错误，再继续下一个仓库。
3. 在 SE24 核实 `Z_UI2_JSON`、`ZCL_LLM_FACTORY`、`ZCL_LLM_CLIENT_DEEPSEEK` 和 `ZCL_LLM_SO_JS_OA` 均活动。在 SE80 检查 `ZLLM_CHAT`、三个 Include、屏幕 `0100` 和 GUI 状态 `STATUS_0100`，在 SE93 检查事务 `ZAI` 指向程序 `ZLLM_CHAT` 的屏幕 `0100`。

## 3. 配置目标客户端

1. 在 SM59 创建或选择 HTTP 目的地（类型 G）。填写目标服务的主机、端口和匹配的路径前缀。启用 HTTPS 时配置相应 SSL 客户端的证书信任。
2. 在 LLM 客户端库提供的 Provider 配置界面维护 Provider 类和实际 SM59 目的地。使用上游 DeepSeek 类时先按其认证方式配置凭据。[认证实现](DEPENDENCIES.md#模型认证)
3. 在模型配置中将应用使用的模型键 `DEEPSEEK_LOCAL` 映射到该 Provider，并指定服务端已部署且支持工具调用的模型。登录实际使用的 SAP 客户端检查配置。
4. 用计划运行应用的账号执行下面的 GUI 测试。纯文本回复可验证模型请求，工具结果还取决于 SAP 账号对所查对象的显示权限。

## 4. SAP GUI 冒烟测试

| 操作 | 通过条件 |
| --- | --- |
| 输入 `/nZAI`，调整窗口大小，再退出并重新进入 | 聊天屏幕正常打开，消息区可用，窗口缩放后仍可操作发送按钮 |
| 新建会话，发送“请用中文回复：连接成功” | 收到正常中文回复，同一条消息没有重复发送 |
| 点“读取 SAP 源码”，程序名输入 `ZLLM_CHAT` 并发送 | 工具请求显示 `READ_SOURCE`，返回活动源码。与 SE38 活动版本对照行号、换行 |
| 发送“只在应用实际安装包内用 SEARCH_SOURCE 搜索 ZLLM_CHAT 报表声明”，把包名明确写进问题 | 工具参数显示目标包，已知文本能命中，返回的物理对象和行号可回读 |
| 发送“用 READ_DDIC 查看 T000 的 MANDT 字段” | 工具追踪显示 `READ_DDIC`，字段信息与 SE11 一致，模型能根据工具结果作答 |

若运行内嵌 ABAP Unit，部分用例依赖原开发包名或原环境的测试对象。单独记录这些用例，检查目标环境是否具备样例。对迁移结果的判断以活动对象核对及上表的目标系统实测为准。
