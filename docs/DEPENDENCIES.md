# 外部依赖与版本记录

应用从 SAP 系统内调用这两个上游项目。两个项目的源码分别由上游维护，目标系统可复用已安装且兼容的版本。

| 安装顺序 | 项目 | 已核实的依赖 | 版本依据 |
| --- | --- | --- | --- |
| 1 | [SAP/abap-to-json](https://github.com/SAP/abap-to-json) | 原环境的 `ZCL_LLM_COMMON` 引用 `Z_UI2_JSON` | 源系统实装提交或原安装包指纹待补齐 |
| 2 | [abap-ai/llm_client，702 分支](https://github.com/abap-ai/llm_client/tree/702) | 工厂、客户端接口、工具接口、DDIC 类型，以及 DeepSeek 类所引用的 OpenAI 子包对象 | 已找到原环境保留的 `llm_client-702.zip`，下方列出归档指纹。源系统活动对象与该包之间的完整差异尚待核对 |

**已核实的客户端候选安装包**为 `llm_client-702.zip`。其 ZIP 注释记录提交 `c9ecb8e254fc8ebdcf90826430389a05c8ef6fad`，整个 ZIP 的 SHA-256 为 `b6426bf6a1c6cca5ecddfea0364c2be031ebedb8bbe61cb39c7b723c84fc864f`。这两个值可用于辨认相同归档。JSON 库目前缺少同样可核对的安装包或提交。

优先使用能追溯到已运行系统的提交或安装包。只有 ZIP 时，记录文件名与 SHA-256。采用另一版本时，记录目标 SAP_BASIS 和组件补丁级别，并执行实际导入、激活和模型调用验收。上游把 `702` 标为尽力维护的低版本移植。[702 分支说明](https://github.com/abap-ai/llm_client/blob/702/README.md)

## SAP_BASIS 7.40 兼容性

- JSON 库应提供可在目标系统激活的 `Z_UI2_JSON`。上游当前的 `Z_UI2_JSON2` 依赖 7.57 及以上版本的内核 JSON 接口。在 7.40 沙箱复核选定提交的整包激活结果。[上游版本说明](https://github.com/SAP/abap-to-json/blob/main/docs/z_ui2_json2.md)
- 检查客户端库活动源码实际使用的 JSON 类、异常接口与默认 BAdI 实现。早期安装记录提到适配 `/UI2/CL_JSON`、`IF_T100_DYN_MSG` 和 `ZLLM_DEFAULTS`。尚缺逐项版本差异，应先检查目标系统是否需要对应调整。
- `ZCL_LLM_CLIENT_DEEPSEEK->CREATE_STRUCTURED_OUTPUT` 静态引用 `ZCL_LLM_SO_JS_OA`。部署 DeepSeek 时需确保 OpenAI 子包提供的该类及其依赖已经激活。[上游实现](https://github.com/abap-ai/llm_client/blob/c9ecb8e254fc8ebdcf90826430389a05c8ef6fad/src/deepseek/zcl_llm_client_deepseek.clas.abap#L59-L61)

## 模型认证

维护者确认，在 `ZCL_LLM_CLIENT_DEEPSEEK` 类中，源系统只改过 `SET_AUTH`，该方法直接使用现场密钥。应用仓库排除整个上游类。目标系统在自身环境配置认证，源系统密钥及其赋值代码不参与迁移。

已核对的上游 `SET_AUTH` 会解密 Provider 配置的认证值并设置 HTTP 请求头。如果采用这一实现，需在目标系统配置相应的加密实现和凭据。如果网关负责认证，请核对最终请求的认证头与网关要求，并用实际模型请求验证。[上游认证方法](https://github.com/abap-ai/llm_client/blob/c9ecb8e254fc8ebdcf90826430389a05c8ef6fad/src/deepseek/zcl_llm_client_deepseek.clas.abap#L46-L57)
