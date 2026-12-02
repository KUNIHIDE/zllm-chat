# 离线安装与验收

## 目前只有源系统时

可以将根目录的 `.abapgit.xml` 和 `src/` 归档成离线 ZIP，并将源码和安装文档纳入版本管理。本版包含 39 个应用对象，首次跨系统安装待验证。

把首次导入留到取得独立的目标开发或测试系统之后。源系统内的其他客户端共享这些 ABAP 开发对象；另建包也会遇到同名的报表、类和事务。无需在源系统回导 ZIP 或删除现有对象来验包。[SAP 7.40 仓库对象说明](https://help.sap.com/docs/SAP_NETWEAVER_AS_ABAP_FOR_SOH_740/4a368c163b08418890a406d413933ba7/a7bb4a3793a0ca76e10000009b38f839.html)

等独立目标系统可用，再按下文安装依赖、导入包含根目录 `.abapgit.xml` 和 `src/` 的应用 ZIP，完成激活和 GUI 验收。

## 本版交付核对

正式交付包含 34 个类、1 个报表、3 个 Include、1 个事务，共 39 份对象 XML 和 39 份 ABAP 文件。交付包使用运行源码，开发测试单独保留。对象清单分别记录 ED1 开发活动版的 ADT 指纹和交付主源码的指纹。[对象清单](OBJECTS.csv)

SQL 样例重查还需要目标系统具备 ZMM020 对应的活动报表、DDIC 对象和业务授权。源码指纹发生变化时，先重新验证目标语句和授权路径。[SQL 数据诊断](SQL_DIAGNOSTICS.md)

`zllm_chat.prog.screen_0100.abap` 保存屏幕流程逻辑。流程引用的四个模块均出现在主报表中。报表 XML 包含屏幕 0100、GUI 状态 `STATUS_0100` 和文本池。事务 XML 指向 `ZLLM_CHAT` 的屏幕 0100。后续重新导出时可复用按类型整理的名单。[按对象导出](EXPORT.md)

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

### 启用图片识别

视觉请求使用当前客户端 `DEEPSEEK_LOCAL` 映射的模型 ID，模型必须支持 `image_url`。当该模型配置的 Provider 为 `ZCL_LLM_CLIENT_DEEPSEEK`、SM59 目的地为 `ZLLM_DEEPSEEK`，且当前账号可以显示该类源码时，视觉请求可复用活动 `SET_AUTH` 中唯一且直接设置的 Bearer 认证值。认证值仅传给原目的地，请求 URI 仍由该目的地的路径前缀加 `/chat/completions` 组成。

其他环境可在 `SM59` 配置类型 G 的 `ZAI_VISION`，填写完整的 Chat Completions 路径（例如 `/v1/chat/completions`），由该目的地或内网模型网关处理认证。视觉客户端复用 SAP 模型访问授权，并独立发送一次图片。 [请求格式](https://api-docs.deepseek.com/guides/vision/)

在 SAP GUI for Windows 打开 `ZAI`，添加一张 PNG 或 JPEG，再发送问题。每条消息可附一张图，最大 2 MiB、长边 4,096 像素、总计 900 万像素。先用含明确错误原文的截图核对识别，再问它结合活动源码解释原因。后续对话使用识别文字，识别成功、移除附件或关闭会话时释放原图。

## 4. SAP GUI 冒烟测试

| 操作 | 通过条件 |
| --- | --- |
| 输入 `/nZAI`，调整窗口大小，再退出并重新进入 | 聊天屏幕正常打开，消息区可用，窗口缩放后仍可操作发送按钮 |
| 新建会话，发送“请用中文回复：连接成功” | 收到正常中文回复，同一条消息没有重复发送 |
| 点“读取 SAP 源码”，程序名输入 `ZLLM_CHAT` 并发送 | 工具请求显示 `READ_SOURCE`，返回活动源码。与 SE38 活动版本对照行号、换行 |
| 发送“只在应用实际安装包内用 SEARCH_SOURCE 搜索 ZLLM_CHAT 报表声明”，把包名明确写进问题 | 工具参数显示目标包，已知文本能命中，返回的物理对象和行号可回读 |
| 发送“用 READ_DDIC 查看 T000 的 MANDT 字段” | 工具追踪显示 `READ_DDIC`，字段信息与 SE11 一致，模型能根据工具结果作答 |

迁移验收以活动对象核对及上表的目标系统实测为准。
