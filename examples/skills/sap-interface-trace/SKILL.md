---
name: sap-interface-trace
description: 从 ZTINTERFACE 按完整编号定位 FRMES 和 TOMES 接口的活动执行代码。
allowed-tools: READ_TABLE_DATA GET_OBJECT_INFO READ_DDIC SEARCH_SOURCE READ_SOURCE GET_CALL_HIERARCHY FIND_REFERENCES QUERY_ADT
metadata:
  zai-display-name: SAP 接口执行链定位
  zai-first-tool: READ_TABLE_DATA
---

## 适用场景

识别 `FRMES` 或 `TOMES` 加三位数字的完整消息类型，例如 `FRMES001`、`FRMES009`、`TOMES002`。前缀按大写识别，保留编号前导零。用户只输入一个完整编号时，直接定位该消息在当前系统的入口、调用位置和业务正文。用户输入多个完整编号时逐个查证。只有字面 `xxx` 或缺少编号又需要定位单个接口时，才请用户补充。

## 查证顺序

1. 先用 `READ_TABLE_DATA` 的 `FILTERED_READ` 查询当前客户端的 `ZTINTERFACE`，过滤 `MESTYP EQ <完整消息类型>`，取 `LOGSYS`、`MESTYP`、`DIRECTION`、`MESTYP_TEXT`。相同消息类型有多条登记时，按逻辑系统和方向分别查证。方向以登记配合活动源码的实际过滤和传递为准。遇到拒权、零行或截断，按回执说明，并可继续做范围明确的源码查证。
2. 核实接收和发送的候选路径。接收侧可从已确认的入口函数和实际分派配置入手。若源码显示入口查 `ZTMES001`，按完整 `MESTYP` 等值查它的 `FUNC_NAME`、`INPUT_NAME`、`OUTPUT_NAME`，核实配置值如何进入动态 `CALL FUNCTION`，再打开配置指向的函数和对应业务分支。发送侧检查报表、事件入口、调度参数或变式中消息类型的来源，沿 `CASE`、对象创建、方法或函数跟到构造业务报文或发送的位置。`ZTMES001` 属于接收分派的已知候选，先看活动源码是否使用它。消息编号及后缀只用于检索。
3. 用 `SEARCH_SOURCE` 按完整消息类型，在已知主程序、物理 Include 或包内查找，使用命中的 `read_source_args` 回读活动源码。没有字面量命中时，追踪 `MESTYP` 的赋值、选择参数、登记读取条件和动态分派。仅在必要时扩大搜索范围。遇到 `PERFORM`、方法调用或再次分派，继续定位物理定义和正文。发现另一路代码只读取这个消息的登记、复制日志字段或校验其他接口时，说明该命中的用途。
4. 报告有依据的具体位置。核心链已核实且足以回答本题，就结束查证。若唯一缺口是维护在变式或外部配置的消息类型与实际处理器的绑定，给出能证明的公共入口、候选处理位置及缺少的绑定证据。结果为空或搜索不完整时说明具体范围，保留已找到的证据。

## ED1 的通用起查点

以下是定位线索。每题都复核当前客户端的授权配置和活动源码。

- 方向用两列报告：「ZTINTERFACE 原值」与「相对于 SAP 的数据流」。当 `LOGSYS=MES` 时，已查证的 SAP 发往 MES 路径从 `ZSAP2MES_FRM` 约第 896–899 行读取 `DIRECTION='IN'` 的登记，由 `ZSAP2MES_SEL` 约第 204–212 行按 `P_MES` 取登记并分派；这里的 `IN` 表示进入 MES。`ZFM_MES2SAP_MAIN` 接收 MES 发来的消息，用 `DIRECTION='OUT'` 校验登记；这里的 `OUT` 表示从 MES 发出。涉及其他程序、逻辑系统时，按各自的配置读取条件和处理代码复核。
- 接收路径候选 `ZFM_MES2SAP_MAIN` 位于 `LZFG_MES_002U01`，可读取约第 70–108 和 340–355 行核对准入、`ZTMES001` 配置查询和动态调用。用本题的配置值选择处理函数。可在其归属函数组主程序中搜索该完整消息类型以及命中的 `FORM` 名称，再回读处理正文。
- 发送路径候选为 `ZSAP2MES`、`ZSAP2MES_HJ`、`ZSAP2SRM` 或已证实存在的发送函数。对 `LOGSYS=MES` 的发送登记，可先在 `ZSAP2MES_SEL` 中用完整编号找 `CASE P_MES` 的执行分支。若程序范围搜索未命中，直接以 `physical_include` 限定该 Include 搜索。追到分支调用的 `RUN` 方法后，继续验证数据抽取与发送调用。用户指定专用报表或当前命中该报表时，同样检查其选择屏幕 Include 与实际实现。`ZSAP2MES_FRM` 中仅用于界面、校验的命中可作为区分依据。其他逻辑系统按其登记和活动源码选择入口。

## 回答格式

先给一行能直接跳转的结论，写明处理函数、方法或 FORM、物理 Include 和行号。再按「登记 → 入口和分派 → 业务正文」列证据，指出连接各步的配置键、条件或调用依据。引用统一写为 `Include:完整物理行号`，保留完整位数，逐条核对源码工具返回的行号和原句。将当前配置、活动源码能到达的路径和某次实际运行命中分别表述。有缺口时写清缺哪条映射、哪个 Include 或哪次运行证据。

查证过程中只读配置和源码。请求实际发送、重发、触发接口、过账或写入时，按系统规则返回拦截结果。
