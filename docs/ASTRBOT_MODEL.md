# AstrBot 主模型桥接

SAP 的前台和后台会话、意图判断、继续查证、最终汇总、技能草稿及图片识别统一使用 `ZAI_ASTRBOT`。每个请求通过 AstrBot 配置的模型提供方完成一次推理。SAP 保存会话并执行工具，将工具结果按调用 ID 送回模型，然后继续原有的轮数、次数和 Token 预算判断。

AstrBot 接收完整的推理上下文，其中可能包括用户消息、SAP 工具结果或图片。主模型使用限定 SAP 应用服务器来源的内网 HTTP 入口。

## 安装与验证

1. 将 `astrbot/astrbot_plugin_zllm_chat_bridge/` 打成包含该目录的 ZIP，在 AstrBot 4.28.0 的插件页上传。填写一个已启用的 OpenAI 兼容 `provider_id`、与该提供方实际地址一致的 `approved_base_url`（含 API 路径），以及实际 SAP 应用服务器地址 `allowed_clients`。模型必须支持工具调用，需要识图时还须支持 `image_url`。
2. 主模型路径为 `POST /api/v1/webhooks/platforms/zllm-chat-model`。此专用内网入口无需应用凭据，桥接最多接收 8 MiB 请求和 1 MiB 模型回执。管理接口沿用 AstrBot 自身的授权设置。
3. ED1/800 复用 `Z_ASTRBOT_DOCS` 类型 G 目的地。连接测试可验证地址可达，完整推理用上述 POST 路径验证。
4. 在 LLM Client 的 Provider 配置中登记 `ZCL_AI_ASTRBOT_CLIENT` 和该目的地。添加模型键 `ZAI_ASTRBOT`，服务端模型名填 `sap-main`。SAP 始终调用这一模型键。实际模型由 AstrBot 的 `provider_id` 决定，更换模型只需调整 AstrBot 配置。
5. 先在后台验证纯文本回复、`READ_DDIC` 请求和结果的 ID 对应、继续查证及最终答案，再切换正式会话。另用受控 PNG 验图片和不支持图片时的报错。核对真实模型的有效上下文和输出限额是否覆盖 SAP 当前预算。

## 来源网段和连接排错

桥接插件 1.3.0 的 `allowed_clients` 可以混用单个 IP 和 CIDR 网段。例如，`["192.168.5.0/24", "127.0.0.1"]` 同时覆盖该网段和本机回环地址。保存后重载插件。填写 AstrBot 实际看到的连接来源，经过 NAT 时可能是出口地址。网段内的主机均可访问模型和知识入口。

收到 HTTP 403 `NOT_AN_INTERNAL_CLIENT` 时，在 Docker 主机用 `docker logs --since 5m astrbot 2>&1 | grep ZAI_SOURCE_DENIED` 查看桥接日志。日志给出入口和来源 IP。

## FengInfo 知识检索

桥接插件 1.2.0 提供 `POST /api/v1/webhooks/platforms/zllm-chat-knowledge`。安装并启用 FengInfo SAP 知识插件 0.5.0 后，入口按 `query` 或 `url` 直接调用 `FENGINFO_SEARCH` 或 `FENGINFO_READ`。SAP 只注册一个 `READ_FENGINFO`。模型从搜索回执选择文章并发出阅读请求。知识入口只接受同一来源白名单内的请求，搜索只发送标准事务码或已支持的公开主题，文章只接受 FengInfo 首页链接。

插件端保持无会话；主推理失败时没有旧模型自动回退。切换可以通过回退本次 SAP 活动对象完成，原 `DEEPSEEK_LOCAL` 配置可留存供诊断。

本地桥接回归使用 AstrBot 4.28.0 平台 Webhook 和受控模型回执，可在已安装该版本 Python 环境中运行 `python -m unittest discover -s astrbot -p test_bridge.py`。生产模型的能力以实际后端验收为准。[AstrBot 4.28.0 Webhook 路由](https://github.com/AstrBotDevs/AstrBot/blob/v4.28.0/astrbot/dashboard/api/platform.py)
