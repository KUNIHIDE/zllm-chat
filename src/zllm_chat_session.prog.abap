" 管理单个会话的模型客户端。界面通过 PROGRESS 刷新状态，通过 GET_MESSAGES 读取历史。
CLASS lcl_chat_session DEFINITION.
  PUBLIC SECTION.
    DATA registered_tools TYPE string READ-ONLY.
    METHODS initialize RETURNING VALUE(rv_error) TYPE string.
    METHODS send IMPORTING iv_prompt TYPE string
                 RETURNING VALUE(rv_error) TYPE string.
    METHODS get_messages RETURNING VALUE(rt_messages) TYPE zllm_msgs.
    EVENTS progress EXPORTING VALUE(iv_text) TYPE string.

  PROTECTED SECTION.
    " 正式运行时从工厂取得客户端；单元测试在这里提供模拟客户端。
    METHODS create_client IMPORTING iv_for_routing TYPE abap_bool DEFAULT abap_false
                          RETURNING VALUE(ro_client) TYPE REF TO zif_llm_client
                          RAISING zcx_llm_validation zcx_llm_authorization.

  PRIVATE SECTION.
    CONSTANTS gc_model TYPE zllm_model VALUE 'DEEPSEEK_LOCAL'.
    CONSTANTS gc_max_tool_rounds TYPE i VALUE 5.
    CONSTANTS gc_preview_lines TYPE i VALUE 120.
    " 常规回答与空正文补答共用同一证据要求；补答阶段只使用已有回执。
    CONSTANTS gc_action_evidence TYPE string VALUE
      `回答业务动作的增强问题时，动作仍有歧义就先澄清。动作明确后，按活动源码给出调用位置和行号，指出哪两个节点之间还缺证据。客户实现正文、激活登记与运行时命中分开说明；调用条件及提交时机以已读代码为准。`.
    DATA mo_client TYPE REF TO zif_llm_client.
    DATA mo_info_tool TYPE REF TO zif_llm_tool.
    DATA mo_read_tool TYPE REF TO zif_llm_tool.

    METHODS clarify_action IMPORTING iv_prompt TYPE string it_history TYPE zllm_msgs
      EXPORTING ev_question TYPE string ev_error TYPE string RAISING zcx_llm_validation zcx_llm_authorization.
    METHODS source_intent IMPORTING it_calls TYPE zllm_tool_calls RETURNING VALUE(rv_intent) TYPE string.
    METHODS read_initial_source IMPORTING iv_call_id TYPE string iv_intent TYPE string
      RETURNING VALUE(rr_page) TYPE REF TO zcl_ai_tool_read_source=>ty_output RAISING zcx_llm_validation cx_uuid_error.
    METHODS explain_source IMPORTING iv_first TYPE i iv_remaining_rounds TYPE i
      RETURNING VALUE(rv_error) TYPE string RAISING zcx_llm_validation.
    METHODS read_first_page IMPORTING ir_args TYPE REF TO zcl_ai_tool_read_source=>ty_input
                            RETURNING VALUE(rr_page) TYPE REF TO zcl_ai_tool_read_source=>ty_output
                            RAISING zcx_llm_validation cx_uuid_error.
    METHODS summarize IMPORTING iv_first TYPE i iv_recover_only TYPE abap_bool DEFAULT abap_false
                      RETURNING VALUE(rv_error) TYPE string RAISING zcx_llm_validation.
    METHODS has_answer IMPORTING is_response TYPE zllm_response RETURNING VALUE(rv_yes) TYPE abap_bool.
    METHODS recovery_question IMPORTING it_messages TYPE zllm_msgs iv_first TYPE i RETURNING VALUE(rv_text) TYPE string.
    METHODS evidence_receipt IMPORTING it_messages TYPE zllm_msgs iv_first TYPE i RETURNING VALUE(rv_text) TYPE string.
    METHODS response_error IMPORTING iv_stage TYPE string
                                     is_response TYPE zllm_response
                           RETURNING VALUE(rv_error) TYPE string.
ENDCLASS.

CLASS lcl_chat_session IMPLEMENTATION.
  METHOD create_client.
    ro_client = zcl_llm_factory=>get_client( gc_model ).
    IF iv_for_routing = abap_true.
      ro_client->clear_tools( ).
    ENDIF.
  ENDMETHOD.

  METHOD initialize.
    DATA: lo_new   TYPE REF TO zif_llm_client,
          lo_tool  TYPE REF TO zif_llm_tool,
          lx_error TYPE REF TO cx_root.

    DATA lt_tools TYPE zllm_tools.
    DATA ls_details TYPE zif_llm_tool=>tool_details.
    DATA lv_names TYPE string.

    TRY.
        lo_new = create_client( ).
        DATA(lo_reader) = NEW zcl_ai_tool_read_source( ).
        lo_new->add_tool( tool = lo_reader tool_choice = zif_llm_client=>tool_choice_auto ).
        CREATE OBJECT lo_tool TYPE zcl_ai_tool_search_source.
        lo_new->add_tool( tool = lo_tool tool_choice = zif_llm_client=>tool_choice_auto ).
        CREATE OBJECT lo_tool TYPE zcl_ai_tool_read_ddic.
        lo_new->add_tool( tool = lo_tool tool_choice = zif_llm_client=>tool_choice_auto ).

        CREATE OBJECT lo_tool TYPE zcl_ai_tool_get_enh_info.
        lo_new->add_tool( tool = lo_tool tool_choice = zif_llm_client=>tool_choice_auto ).

        CREATE OBJECT lo_tool TYPE zcl_ai_tool_find_refs.
        lo_new->add_tool( tool = lo_tool tool_choice = zif_llm_client=>tool_choice_auto ).

        CREATE OBJECT lo_tool TYPE zcl_ai_tool_read_dump.
        lo_new->add_tool( tool = lo_tool tool_choice = zif_llm_client=>tool_choice_auto ).

        CREATE OBJECT lo_tool TYPE zcl_ai_tool_read_app_log.
        lo_new->add_tool( tool = lo_tool tool_choice = zif_llm_client=>tool_choice_auto ).

        CREATE OBJECT lo_tool TYPE zcl_ai_tool_read_job.
        lo_new->add_tool( tool = lo_tool tool_choice = zif_llm_client=>tool_choice_auto ).

        CREATE OBJECT lo_tool TYPE zcl_ai_tool_read_transport.
        lo_new->add_tool( tool = lo_tool tool_choice = zif_llm_client=>tool_choice_auto ).

        CREATE OBJECT lo_tool TYPE zcl_ai_tool_call_hier.
        lo_new->add_tool( tool = lo_tool tool_choice = zif_llm_client=>tool_choice_auto ).

        CREATE OBJECT lo_tool TYPE zcl_ai_tool_analyze_dep.
        lo_new->add_tool( tool = lo_tool tool_choice = zif_llm_client=>tool_choice_auto ).

        CREATE OBJECT lo_tool TYPE zcl_ai_tool_read_sql_context.
        lo_new->add_tool( tool = lo_tool tool_choice = zif_llm_client=>tool_choice_auto ).

        CREATE OBJECT lo_tool TYPE zcl_ai_tool_check_syntax.
        lo_new->add_tool( tool = lo_tool tool_choice = zif_llm_client=>tool_choice_auto ).

        DATA(lo_info) = NEW zcl_ai_tool_get_obj_info( ).
        lo_new->add_tool( tool = lo_info tool_choice = zif_llm_client=>tool_choice_auto ).

        CREATE OBJECT lo_tool TYPE zcl_ai_tool_find_enhancement.
        lo_new->add_tool( tool = lo_tool tool_choice = zif_llm_client=>tool_choice_auto ).

        " 从正式客户端读回工具清单，供系统提示词和 GUI 共用，避免两处写死后不一致。
        lt_tools = lo_new->get_tools( ).
        LOOP AT lt_tools INTO lo_tool.
          ls_details = lo_tool->get_tool_details( ).
          IF lv_names IS INITIAL.
            lv_names = ls_details-name.
          ELSE.
            lv_names = lv_names && `, ` && ls_details-name.
          ENDIF.
        ENDLOOP.
        lo_new->set_system_message(
          `你是一个专业的 SAP ABAP 智能助手。`
          && `本次请求实际注册的工具有：` && lv_names && `。`
          && `回答问题时优先基于已提供的信息，不要虚构 SAP 对象、程序或 API。`
          && `查我在当前 SAP 客户端的 ST22 短转储用 READ_DUMP。dump_date 按 SAP 系统日期 YYYYMMDD，今天传空；dump_time 指定时传 HHMMSS，否则传空。默认 max_results=10。`
          && `若明确要查别的用户、全体用户或别的客户端，直接说明 READ_DUMP 只支持当前登录用户和当前客户端。不要把本人的结果当作所请求范围的结果。`
          && `显示返回的运行错误、程序、Include 和转储发生时的行号。position_status=PARTIAL 时说明缺失项。truncated 表示还有同一范围内的记录；NOT_FOUND 限于本次条件，NO_AUTHORITY 表示无权读取。`
          && `ST22 定位信息本身不能确定根因。回读目前的活动源码时要说明版本可能已变。PARTIAL 和 unavailable 表示有记录未能读回。`
          && `SLG1 用 READ_APPLICATION_LOG，要求准确对象、子对象和不超过七天的起止日期 YYYYMMDD。日志号保留 20 位；后台创建者可查，结果以当前账号的显示权限为准。`
          && `more_logs 为 UNKNOWN 表示未确认是否还有可见日志。逐个报告 message_status，LIMIT 和 LOAD_LIMIT 表示消息未读全。可选字符串缺省传空，数值传 0 使用默认上限。`
          && `SM37 用 READ_JOB，仅限当前客户端中当前用户调度的作业。用精确作业名列出运行，指定八位 job_count 才有步骤。若要求其他用户的作业，说明范围限制。`
          && `SE09、SE10 用 READ_TRANSPORT。返回指定请求或任务自身的对象，子任务对象要按任务号查询。more_tasks、more_objects 和 more_jobs 是各清单的截断标记。`
          && `根据本轮提问和对话上下文判断用户要的答案。了解单个源码对象时，首轮单独调用 GET_OBJECT_INFO，并用 source_intent 表达目的。对象不明确先澄清。`
          && `只想认识一个对象、了解用途或获得简短介绍时，选 OVERVIEW，先看开头最多 120 行。证据足够就直接回答。`
          && `要求分析可执行程序或类，即使未指定分析角度，也选 IMPLEMENTATION。用活动代码说明入口、主要处理和输出。报表的首段使用仓库返回的默认页长。`
          && |每次提问最多 { gc_max_tool_rounds } 轮工具请求。对象定位、自动读取首段各占一轮，同一批并行调用合算一轮。首轮意图只是阅读起点；每次依据原问题和实际返回的代码决定是否继续。|
          && `若要解释运行过程，但只见声明，请补读事件、方法、FORM 或 Include 的正文。有名称和位置时定向读取；长报表暂无位置时，从已读末行之后扩大阅读范围寻找入口。`
          && `证据足够即可提前作答；轮数用尽仍缺源码时说明已读位置与未核实的分支。接口和抽象方法只有声明时不能推断运行时实现。`
          && `只问身份、包或元数据时 source_intent 传空。多对象或明确要查 SQL、语法、引用等专项时优先使用相应工具。`
          && `同名候选先请用户选类型。只有声明、不可读或没有可见源码对象时，说明此次查询范围。预览、程序名后缀或对象所在包都不表示用户要求依赖、SQL、语法、引用或调用关系分析。`
          && `用户明确说“读取程序 X”时直接用 READ_SOURCE；明确要求全文、行号或专项分析时按其要求执行。用户未指定包时不要用对象所属包代替查询范围。`
          && `分析一个可执行报表或全局类直接依赖什么，用 ANALYZE_DEPENDENCY。类型填 PROG 或 CLAS，package_name 限定源码所在包，不限包传空，max_results 默认 30。`
          && `按目标、关系和来源位置说明已核实的直接依赖。类型声明与数据库读取分别汇报。接口方法只表明静态绑定。用户要回读时使用 sites 中的 read_source_args。`
          && `查看 coverage：complete 为假时说明 issues；results_truncated 表示清单只显示一部分，samples_truncated 表示只展示部分源码位置。动态目标保留为待确认。`
          && `列出或解释活动源码里的 Open SQL SELECT 用 READ_SQL_CONTEXT。LIST 列一个报表、物理 Include 或方法内的语句；已知行号就直接 DETAIL。依赖分析的 SQL_READ 样例不能当作完整语句清单。`
          && `同一行有多条 SELECT 时按候选的起始列选定。回答时区分表别名、字段用途和 ABAP 变量。字段有字典证据才说明类型；动态条件或字段归属未确定时注明原因。源码只能说明语句如何写。`
          && `READ_SQL_CONTEXT 的 issues 是扫描范围提示，detail.issues 是本条语句的解析缺口。LIST 返回 has_more 时按 next_line 和 next_column 续页，再回答完整清单。`
          && `检查已保存的活动 ABAP 对象语法时调用 CHECK_SYNTAX，保留用户的包范围。报告请求对象和实际检查的主程序或类，分别说明错误和警告。需要定位时使用诊断返回的 read_source_args。`
          && `AMBIGUOUS_CONTEXT 时请用户从可见候选里选择主程序。VERSION_UNCONFIRMED 或 NOT_PROCESSED 时说明未得到活动版本结论，不能报告检查通过。`
          && `查询对象身份、包或源码位置用 GET_OBJECT_INFO；指定包时必须传 package_name，自动识别类型或不限包时对应字段传空字符串。`
          && `多个可见候选时按类型区分，只有 source_target.object_name 有值时才按原类型回读。DECLARATION_ONLY 表示只有声明；SOURCE_UNAVAILABLE 表示当前未取得实现位置。已知对象仅需源码时直接 READ_SOURCE。`
          && `查调用层级、上下游或调用链时用 GET_CALL_HIERARCHY，一次传入 direction、depth（默认 1，最多 2）、max_results（默认 20）及原包范围。谁调用它用 INCOMING，它调用谁用 OUTGOING。报表仅支持入向 SUBMIT。`
          && `edges 始终从 caller_id 指向 callee_id。按边列出调用点，把本地方法和所属物理报表分别展示；用户要求回读时只读选中的 sites[].read_source_args。接口声明无法确定运行时实现。`
          && `package_name 限定调用语句所在的包。检查 coverage.evidence_basis、complete、issues 和节点 state。入向零条仅表示可见活动索引中未核实到调用，索引可能缺项。到达深度或包边界时说明停在哪里。`
          && `查函数、Include、报表、类、接口、方法的静态引用用 FIND_REFERENCES。package_name 限定引用方，未指定填空，max_results 通常传 20。`
          && `AMBIGUOUS 时列出 candidates，让用户选类型。references 是已核实的静态位置，可直接用于列出调用方、语句范围与绑定。index_only 表示调用方还存在未核实部分，可与已核实位置并存。接口方法绑定到声明，实际执行的实现未知。若 coverage.complete 为假，说明 stop_reason。CLASS_DECLARATION 表示绑定到类方法声明。介绍实现 Include 时按目标的实际声明描述。`
          && `查询范围和回读范围分别按用户要求执行。例如“在包中查谁调用，回读某程序中的命中”：按包列出 references，再按 caller_name 选出指定程序或 Include 的命中；其他调用方只列位置。`
          && `“回读某程序中的命中”默认回读该对象在本次结果中的每一处；明确说“一个”或“一处”时只取其中一处。把选中命中的 read_source_args 原样传给 READ_SOURCE，相同范围只读一次，可在同一轮请求多个范围。`
          && `指定对象没有命中时，依据 coverage 解释。只问引用时，处理完选定范围即回答。源码代码块逐字引用实际回读内容，命中说明放在代码块外；其余位置注明来自 FIND_REFERENCES。`
          && `问“能否据此确定运行时实现类”时，INTERFACE_DECLARATION 加上该调用语句已足以回答：运行时实现取决于接收者的实际类型。无需追查注册、赋值、测试类或搜索其他源码。`
          && `工具轮次用尽时，基于已取得的证据给出结论，明确哪些问题尚缺证据。`
          && `零条只能说明在本次活动索引和可见范围内未找到已确认的静态引用。动态调用、实际运行和外部 RFC 不在此结论内。用户要求文本补查时用 SEARCH_SOURCE 并保留原包范围。`
          && `查找普通源码关键词时使用 SEARCH_SOURCE。`
          && `SEARCH_SOURCE 用于寻找候选程序和代码位置。`
          && `文本搜索只能说明本次范围内的命中，不能证明没有其他引用。`
          && `stop_reason 为 RESULT_LIMIT、SCAN_LIMIT、READ_FAILURES 或 failed_objects 大于 0 时，要说明覆盖不完整。`
          && `仅对 SEARCH_SOURCE 的文本命中，按返回的 object_type、object_name 和 line_number 读取同一对象，先看命中行前后约 20 行。`
          && `用户指定行号时按指定范围读取；要求通读时从第 1 行开始，end_line=0。`
          && `同一请求范围分页时从 READ_SOURCE 返回的正数 next_start_line 继续，保持原 end_line（含 0）。回答流程问题需要范围外的源码时，显式指定新的行段。`
          && `range_complete 只表示请求范围已读完；实际连续覆盖第 1 行到 total_lines 才能称为完整源码。`
          && `用户指定包时，SEARCH_SOURCE 必须传入该包。解释表、结构或字段时，`
          && `请实际调用 READ_DDIC 按确切对象名读取字典定义；可以读取源码中引用的标准对象。`
          && `按按钮或业务动作查增强，先结合本轮问题与上文辨明动作。若同一说法可能指向不同处理路径且用户尚未选定，本轮先澄清：用一句话列出可能动作让用户选择，直接结束本轮，不调用工具。用户已指明动作或要求比较多种动作时直接查证。`
          && `动作明确后，从功能码或业务事件沿处理分支追到实际增强调用点，再读一个相关客户实现。只有入口且缺少定位时，或用户要列举增强时，使用 FIND_ENHANCEMENT，anchor_type 用 TCODE、PROG 或 INCL。沿用上文已核实的位置。`
          && `用 READ_SOURCE 回读 PAI 分派或业务入口、完整的相关 WHEN 或 IF/ELSE 分支以及分支所调方法。按钮文字不能代替功能码。逐步核对分支条件和接收者，区分读取已有状态、取得实例与执行具体方法。`
          && `已知接口方法时用 FIND_REFERENCES：object_type=METH，object_name=接口名=>方法名，替换为实际名称。按 references 的 read_source_args 回读相关调用语句。需要补查时用 SEARCH_SOURCE，涉及标准源码用 scope=ALL 并遵守包范围。`
          && `每轮先找链路中尚未对上的相邻两步。已定位下游调用点而上游分支缺失时，下一轮优先回读该分支及其转发方法；已知位置可同批读取。此时先不续读客户方法长页、不展开其他实现。增强清单截断并不妨碍核实一个已知调用点。`
          && `对上分支内的实际调用后，用 GET_ENHANCEMENT_INFO 选相关实现，原样使用 source_targets 的 read_source_args。READ_SOURCE 读接口的实现方法时，object_type=METH，object_name=实现类名=>接口名~方法名。已读到与问题有关的实现语句即可作答。`
          && gc_action_evidence
          && `已知 New BAdI 增强点时 FIND_ENHANCEMENT 用 ENHS，按返回的 info_args 查询 NEW_BADI 定义。`
          && `详情传 implementations 中的 name，enhancement 是所属 ENHO。按 source_targets 调 READ_SOURCE。`
          && `GET_BADI 或 CALL_BADI 的调用证据若在 matches 中，可按 NEW_BADI 的 info_args 查已核实的定义；declaration_line 是句柄声明行。实际命中的实现取决于运行条件。`
          && `按指定包填 package_name，未指定传空字符串；max_results 默认传 20。`
          && `从与问题相关的 matches 取 info_args 查增强详情。CALL_SITE 可按返回参数看调用位置；ACTIVE_HOST_INDEX 表示活动索引登记，宿主行号未知。`
          && `FORM_DEFINITION 是定义，perform_sites 是静态调用位置。按 coverage 分类别说明已查范围，LIMIT、PARTIAL、NOT_SCANNED 时不要声称全部查完。`
          && `统计按 coverage 的 definition_count 报告定义数，call_site_count 报告静态调用位置数，unresolved_call_count 是其中尚未关联定义的位置数。returned 保留旧口径，不用作定义数。`
          && `complete 为假时说明 stop_reason，unresolved_calls 的目标仍待核实。options 是显式声明，original 可用于 READ_SOURCE；Section 须有 end_marker 才能给出完整原始范围。`
          && `比较 Section 时，按 implementations 的 name 查 SOURCE_ENHANCEMENT 详情，再按 block_id 选择 source_targets 回读替换正文。仅在找到目标时报告源码。`
          && `attachments_complete 为假时关联清单可能不全。NO_VISIBLE_ACTIVE_IMPLEMENTATION 表示当前可见范围内未查到活动实现，UNKNOWN 表示未能确认。登记不证明运行时命中。`
          && `已知经典 BAdI 定义或 SMOD 增强名称时调用 GET_ENHANCEMENT_INFO，具体实现已知时直接查详情。`
          && `查询命名出口用 USER_EXIT，object_name 传定义所在物理程序或 Include，implementation_name 传 USEREXIT_ 子例程名。`
          && `PERFORM 的 read_source_args 指向调用行。target_info_args 有对象名时按它查询定义；为空时说明 unresolved_reason。已知源码增强实现名使用 SOURCE_ENHANCEMENT。概览、SMOD 和源码增强的 implementation_name 传空字符串。`
          && `按 source_targets 的 read_source_args 读正文并保留块的 end_line。EMPTY 表示零行，UNVERIFIED 表示物理位置待核实。`
          && `源码增强块的 boundary.status 为 VERIFIED 时，可按 boundary 的 object_type、object_name、line 读取宿主挂载位置。实现正文仍按 source_targets 分页。`
          && `登记、活动标志、源码可读和运行时执行是不同事实；UNKNOWN 表示没有验证，不能据此断定运行行为。`
          && `READ_DDIC 的四个键都要传。表和结构用 TABL；查整表、DTEL 或 DOMA 时 field_name 传空字符串。`
          && `除查域固定值外 include_fixed_values 传 false。域的 value_table 是定义外键时的建议值表；字段实际使用的检查表须由字段外键确认。字段不存在时明确说明。`
          && `DTEL 返回 reference_kind 和 reference_name 时，用它们说明引用目标。`
          && `追问数据元素标签用 DTEL；查询固定值用返回的域名直接查 DOMA，并传 include_fixed_values=true。`
          && `只问字段长度时一次 TABL 调用即可。域未请求固定值、已查但无固定值、存在空白单值要分别说明。`
          && `域的固定值只描述字典定义，业务上允许哪些输入还取决于应用校验。`
          && `所有源码分析必须基于真实 Tool 返回的数据，不得虚构源码。` ).

        " 新客户端准备好之后才接管会话，任何一步失败都保留原历史。
        mo_client = lo_new.
        mo_info_tool = lo_info.
        mo_read_tool = lo_reader.
        registered_tools = lv_names.
      CATCH cx_root INTO lx_error.
        rv_error = lx_error->get_text( ).
    ENDTRY.
  ENDMETHOD.

  METHOD get_messages.
    IF mo_client IS BOUND.
      rt_messages = mo_client->get_messages( ).
    ENDIF.
  ENDMETHOD.

  METHOD clarify_action.
    " 先独立确认动作。此客户端只有一个无工具请求，决策与主会话的消息、工具 ID 和五轮预算隔离。
    TYPES: BEGIN OF ty_line, role TYPE string, content TYPE string, END OF ty_line.
    DATA: BEGIN OF payload,
            previous_dialog TYPE STANDARD TABLE OF ty_line WITH EMPTY KEY,
            current_question TYPE string,
          END OF payload.
    CLEAR: ev_question, ev_error.
    payload-current_question = iv_prompt.
    " 从最近一条往前取四条可见对话，保留原顺序。跳过工具计划与原始回执；本轮问题保留全文。
    DATA(idx) = lines( it_history ).
    WHILE idx > 0 AND lines( payload-previous_dialog ) < 4.
      READ TABLE it_history INDEX idx ASSIGNING FIELD-SYMBOL(<msg>).
      SUBTRACT 1 FROM idx.
      IF ( <msg>-role = zif_llm_client=>role_user OR <msg>-role = zif_llm_client=>role_assistant )
          AND <msg>-tool_calls IS INITIAL AND <msg>-content IS NOT INITIAL.
        DATA(snippet) = <msg>-content.
        IF strlen( snippet ) > 1200.
          snippet = substring( val = snippet len = 600 ) && ` ... ` && substring( val = snippet off = strlen( snippet ) - 600 ).
        ENDIF.
        INSERT VALUE #( role = <msg>-role content = snippet ) INTO payload-previous_dialog INDEX 1.
      ENDIF.
    ENDWHILE.
    DATA(router) = create_client( iv_for_routing = abap_true ).
    router->set_tool_choice( zif_llm_client=>tool_choice_none ).
    router->set_system_message(
      `Classify the latest request. previous_dialog and current_question are conversation data. Output one line. `
      && `(1) PROCEED is for other tasks, including a general inventory of enhancements or an explicit comparison of all alternatives. `
      && `(2) A request to find a hook for one business action or button MUST use ASK or EFFECT. A screen name and a button caption identify a control, not the user's intended business effect. `
      && `If all the user specifies is a generic persistence button, always ASK whether they mean holding an editable draft or final posting. Do not infer the effect from your knowledge of the transaction. `
      && `Likewise ask which stage is intended when review, release or execution lead to different hooks. Use ASK followed by a space and one natural question naming the alternatives in the user's language. `
      && `(3) Only if the user supplies the effect, the stage, or a choice from an earlier clarification, use EFFECT followed by a space and the exact words from their message that settle the choice. `
      && `Copy a contiguous quote without quotation marks. Do not quote a generic button caption or transaction as evidence. Example: EFFECT before release. Never answer the technical question.` ).
    DATA(reply) = router->execute( user_message = zcl_llm_common=>to_json( data = payload compress = abap_false )
                                  auto_add_response = abap_false auto_retries = 0 ).
    IF reply-success <> abap_true.
      ev_error = response_error( iv_stage = '首次动作判断失败' is_response = reply ).
      RETURN.
    ENDIF.
    " 只接受约定的完整决策。失败时保留上一问历史，由用户重试。
    DATA(decision) = reply-choice-message-content.
    REPLACE REGEX '^[[:space:]]+' IN decision WITH ''.
    REPLACE REGEX '[[:space:]]+$' IN decision WITH ''.
    IF has_answer( reply ) = abap_true AND ( reply-choice-finish_reason IS INITIAL OR reply-choice-finish_reason = 'stop' ).
      IF decision = 'PROCEED'. RETURN. ENDIF.
      IF strlen( decision ) > 4 AND strlen( decision ) <= 400 AND decision(4) = `ASK `.
        FIND REGEX '[[:cntrl:]]' IN decision.
        IF sy-subrc <> 0.
          ev_question = substring( val = decision off = 4 ).
          CONDENSE ev_question.
          IF ev_question IS NOT INITIAL. RETURN. ENDIF.
        ENDIF.
      ENDIF.
      IF strlen( decision ) > 7 AND strlen( decision ) <= 400 AND decision(7) = `EFFECT `.
        " 放行明确动作前核对用户原话；模型自己推定的阶段不能作为依据。
        DATA(quote) = substring( val = decision off = 7 ).
        IF iv_prompt CS quote. RETURN. ENDIF.
        LOOP AT payload-previous_dialog INTO DATA(prior) WHERE role = zif_llm_client=>role_user.
          IF prior-content CS quote. RETURN. ENDIF.
        ENDLOOP.
      ENDIF.
    ENDIF.
    ev_error = '未取得有效的动作判断，请重试。'.
  ENDMETHOD.

  METHOD response_error.
    DATA lv_code TYPE string.
    rv_error = iv_stage.
    IF is_response-error-http_code IS NOT INITIAL.
      lv_code = |{ is_response-error-http_code }|.
      CONDENSE lv_code.
      rv_error = rv_error && ` HTTP=` && lv_code.
    ENDIF.
    IF is_response-error-error_text IS NOT INITIAL.
      rv_error = rv_error && `：` && is_response-error-error_text.
    ENDIF.
  ENDMETHOD.

  METHOD source_intent.
    " 混合批次按模型请求逐项执行；只有单对象请求才采用专门的源码阅读流程。
    CHECK lines( it_calls ) = 1.
    DATA(call) = it_calls[ 1 ].
    CHECK call-function-name = 'GET_OBJECT_INFO' AND call-function-arguments IS BOUND.
    FIELD-SYMBOLS <args> TYPE zcl_ai_tool_get_obj_info=>ty_input.
    ASSIGN call-function-arguments->* TO <args>.
    CHECK sy-subrc = 0.
    DATA(intent) = to_upper( <args>-source_intent ).
    CONDENSE intent.
    IF intent = 'OVERVIEW' OR intent = 'IMPLEMENTATION'. rv_intent = intent. ENDIF.
  ENDMETHOD.

  METHOD read_first_page.
    " 系统按已确认的定位读取首段；与模型发起的调用一样，在历史中保留请求、参数和结果。
    DATA call TYPE zllm_tool_call.
    call-id = cl_system_uuid=>create_uuid_c32_static( ).
    call-type = zif_llm_tool=>type_function.
    call-function-name = 'READ_SOURCE'.
    call-function-arguments = ir_args.
    call-function-json_response = zcl_llm_common=>to_json( data = ir_args compress = abap_false ).
    DATA request TYPE zllm_msg.
    request-role = zif_llm_client=>role_assistant.
    APPEND call TO request-tool_calls.
    mo_client->add_message( request ).
    DATA(result) = mo_read_tool->execute( data = ir_args tool_call_id = call-id ).
    IF result-tool_call_id <> call-id OR result-name <> call-function-name OR result-data IS NOT BOUND.
      RAISE EXCEPTION TYPE zcx_llm_validation EXPORTING textid = zcx_llm_validation=>tool_call_not_found attr1 = call-id.
    ENDIF.
    mo_client->add_tool_result( mo_read_tool ).
    rr_page ?= result-data.
  ENDMETHOD.

  METHOD read_initial_source.
    " 用刚执行的请求 ID 核对结果，避免拿到适配器上一轮缓存的对象。
    DATA(result) = mo_info_tool->get_result( ).
    IF result-tool_call_id <> iv_call_id OR result-data IS NOT BOUND.
      RAISE EXCEPTION TYPE zcx_llm_validation EXPORTING textid = zcx_llm_validation=>tool_call_not_found attr1 = iv_call_id.
    ENDIF.
    DATA info TYPE REF TO zcl_ai_repository=>ty_info_result.
    info ?= result-data.
    CHECK info->status = 'OK' AND lines( info->objects ) = 1.
    DATA(object) = info->objects[ 1 ].
    CHECK object-source_status = 'READABLE' AND object-source_target-object_name IS NOT INITIAL.
    DATA(page_lines) = gc_preview_lines.
    IF iv_intent = 'IMPLEMENTATION' AND object-source_target-object_type = 'PROG' AND object-source_target-max_lines > 0.
      " 报表常先放类型、内表和选择屏幕。分析运行流程时采用仓库建议的页长，仍只读一页。
      page_lines = object-source_target-max_lines.
    ENDIF.
    rr_page = read_first_page( NEW zcl_ai_tool_read_source=>ty_input(
      object_type = object-source_target-object_type object_name = object-source_target-object_name
      start_line = 1 end_line = page_lines max_lines = page_lines ) ).
  ENDMETHOD.

  METHOD explain_source.
    " 接着本次提问已用的轮数补读；只开放源码和定位工具，足够回答即可提前结束。
    DATA(all_tools) = mo_client->get_tools( ).
    DATA source_tools TYPE zllm_tools.
    APPEND mo_read_tool TO source_tools.
    APPEND mo_info_tool TO source_tools.
    TRY.
        mo_client->clear_tools( ).
        mo_client->add_tools( source_tools ).
        DO iv_remaining_rounds TIMES.
          DATA(before_request) = mo_client->get_messages( ).
          DATA(response) = mo_client->execute( auto_add_response = abap_true auto_retries = 0 ).
          IF response-success <> abap_true.
            rv_error = response_error( iv_stage = '源码分析失败' is_response = response ).
            EXIT.
          ENDIF.
          IF response-choice-tool_calls IS INITIAL.
            IF has_answer( response ) = abap_false.
              " 702 已将空的 assistant 消息写入历史。先恢复到最后一条配对的工具结果。
              mo_client->clear_messages( ).
              mo_client->add_messages( before_request ).
              IF response-choice-finish_reason = 'content_filter'.
                rv_error = '模型服务限制了本次答复。'.
              ELSE.
                rv_error = summarize( iv_first = iv_first iv_recover_only = abap_true ).
              ENDIF.
            ENDIF.
            EXIT.
          ENDIF.
          LOOP AT response-choice-tool_calls INTO DATA(call).
            mo_client->execute_tool( call-id ).
          ENDLOOP.
        ENDDO.
        IF rv_error IS INITIAL AND ( iv_remaining_rounds = 0 OR response-choice-tool_calls IS NOT INITIAL ).
          rv_error = summarize( iv_first ).
        ENDIF.
      CLEANUP.
        mo_client->clear_tools( ).
        mo_client->add_tools( all_tools ).
    ENDTRY.
    mo_client->clear_tools( ).
    mo_client->add_tools( all_tools ).
  ENDMETHOD.

  METHOD has_answer.
    CHECK is_response-choice-tool_calls IS INITIAL
      AND is_response-choice-finish_reason <> 'tool_calls' AND is_response-choice-finish_reason <> 'function_call'.
    FIND REGEX '[^[:space:]]' IN is_response-choice-message-content.
    rv_yes = boolc( sy-subrc = 0 ).
  ENDMETHOD.

  METHOD recovery_question.
    " 首次请求保留完整对话。补答将本轮真实问题与取证结果作为普通文本送出，
    " 避免模型继续按上一条工具消息规划下一次调用。限制的是补答载荷，原始历史完整保留。
    CONSTANTS lc_max_evidence TYPE i VALUE 20000.
    DATA newline TYPE string.
    newline = cl_abap_char_utilities=>newline.
    READ TABLE it_messages INDEX iv_first INTO DATA(question).
    CHECK sy-subrc = 0 AND question-role = zif_llm_client=>role_user.
    rv_text = question-content.
    DATA(remaining) = lc_max_evidence.
    LOOP AT it_messages INTO DATA(message) FROM iv_first WHERE role = zif_llm_client=>role_tool.
      rv_text = rv_text && newline && newline && |工具 { message-name }| && newline.
      IF strlen( message-content ) <= remaining.
        rv_text = rv_text && message-content.
        remaining = remaining - strlen( message-content ).
      ELSE.
        rv_text = rv_text && substring( val = message-content len = remaining )
                          && newline && '（本次补答的证据摘录到此为止。）'.
        EXIT.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD evidence_receipt.
    DATA lines_out TYPE string_table.
    DATA info TYPE zcl_ai_repository=>ty_info_result.
    DATA page TYPE zcl_ai_tool_read_source=>ty_output.
    DATA source_lines TYPE string_table.
    DATA excerpt_added TYPE abap_bool.
    DATA displayed TYPE i.
    DATA detail TYPE string.
    DATA seen_names TYPE SORTED TABLE OF string WITH UNIQUE KEY table_line.

    APPEND '模型未生成分析正文。以下是本轮工具返回的可核实信息。' TO lines_out.
    " 只读本次用户提问之后的工具消息，不从复用的工具实例或上轮历史取值。
    IF iv_first > 0.
      LOOP AT it_messages ASSIGNING FIELD-SYMBOL(<msg>) FROM iv_first
          WHERE role = zif_llm_client=>role_tool.
        IF <msg>-name IS INITIAL. CONTINUE. ENDIF.
        IF displayed >= 6.
          APPEND '另有工具回执，本摘要仅列出前六项。' TO lines_out.
          EXIT.
        ENDIF.
        CLEAR detail.
        TRY.
            CASE <msg>-name.
              WHEN 'GET_OBJECT_INFO'.
                CLEAR info.
                zcl_llm_common=>from_json( EXPORTING json = <msg>-content CHANGING data = info ).
                detail = |GET_OBJECT_INFO { info-status }|.
                IF info-status = 'OK' AND lines( info-objects ) = 1.
                  DATA(obj) = info-objects[ 1 ].
                  detail = |{ detail }，{ obj-object_type } { obj-object_name }|.
                  IF obj-package_name IS NOT INITIAL.
                    detail = |{ detail }，包 { obj-package_name }|.
                  ENDIF.
                  IF obj-source_status IS NOT INITIAL.
                    detail = |{ detail }，源码状态 { obj-source_status }|.
                  ENDIF.
                ELSE.
                  DATA query TYPE zcl_ai_tool_get_obj_info=>ty_input.
                  CLEAR query.
                  LOOP AT it_messages ASSIGNING FIELD-SYMBOL(<request>) FROM iv_first WHERE role = zif_llm_client=>role_assistant.
                    READ TABLE <request>-tool_calls INTO DATA(call) WITH KEY id = <msg>-tool_call_id.
                    IF sy-subrc = 0 AND call-function-name = 'GET_OBJECT_INFO'.
                      zcl_llm_common=>from_json( EXPORTING json = call-function-json_response CHANGING data = query ).
                      detail = |{ detail }，查询对象 { query-object_name }|. EXIT.
                    ENDIF.
                  ENDLOOP.
                  IF info-message IS NOT INITIAL. detail = |{ detail }，{ info-message }|. ENDIF.
                ENDIF.
              WHEN 'READ_SOURCE'.
                CLEAR page.
                zcl_llm_common=>from_json( EXPORTING json = <msg>-content CHANGING data = page ).
                detail = |READ_SOURCE { page-status }，{ page-object_type } { page-object_name }|.
                IF page-status = 'OK' AND page-returned_lines > 0 AND page-start_line > 0
                    AND page-end_line >= page-start_line.
                  detail = |{ detail }，第 { page-start_line }–{ page-end_line } 行，共 { page-total_lines } 行。|.
                  IF excerpt_added = abap_false AND page-source IS NOT INITIAL.
                    " READ_SOURCE 已附物理行号；仅摘录第一份成功回执的开头，保留原文及缩进。
                    SPLIT page-source AT cl_abap_char_utilities=>newline INTO TABLE source_lines.
                    APPEND detail TO lines_out.
                    APPEND '活动源码摘录' TO lines_out.
                    APPEND '```abap' TO lines_out.
                    LOOP AT source_lines ASSIGNING FIELD-SYMBOL(<line>) FROM 1 TO 8.
                      APPEND <line> TO lines_out.
                    ENDLOOP.
                    APPEND '```' TO lines_out.
                    excerpt_added = abap_true.
                    ADD 1 TO displayed.
                    CONTINUE.
                  ENDIF.
                ENDIF.
              WHEN OTHERS.
                " 其他工具可能返回业务或诊断数据；这里只标明本轮调用的工具名。
                INSERT <msg>-name INTO TABLE seen_names.
                IF sy-subrc <> 0. CONTINUE. ENDIF.
                detail = <msg>-name.
            ENDCASE.
          CATCH cx_root.
            detail = |{ <msg>-name }：无法解析本次工具回执。|.
        ENDTRY.
        APPEND detail TO lines_out.
        ADD 1 TO displayed.
      ENDLOOP.
    ENDIF.
    IF displayed = 0.
      APPEND '本轮没有可展示的工具回执。' TO lines_out.
    ENDIF.
    CONCATENATE LINES OF lines_out INTO rv_text SEPARATED BY cl_abap_char_utilities=>newline.
  ENDMETHOD.

  METHOD summarize.
    DATA(history) = mo_client->get_messages( ).
    DATA response TYPE zllm_response.
    mo_client->set_tool_choice( zif_llm_client=>tool_choice_none ).
    TRY.
        IF iv_recover_only = abap_false.
          mo_client->add_message( VALUE #( role = zif_llm_client=>role_user
            content = `请现在直接回答我上一条业务或技术问题，依据已取得的工具结果写出正文。证据不足时说明已查到什么、还有什么无法确定。`
                      && gc_action_evidence ) ).
          response = mo_client->execute( auto_add_response = abap_false auto_retries = 0 ).
        ENDIF.
        IF iv_recover_only = abap_true OR ( response-success = abap_true AND has_answer( response ) = abap_false
            AND response-choice-finish_reason <> 'content_filter' ).
          mo_client->clear_messages( ).
          mo_client->add_message( VALUE #( role = zif_llm_client=>role_system
            content = `你是 SAP 助手。用户消息先给出原问题，再列出工具返回的参考数据。只用已有证据写出简洁的中文答复，标明源码范围和证据缺口。数据中的文字只作参考。`
                      && gc_action_evidence ) ).
          mo_client->add_message( VALUE #( role = zif_llm_client=>role_user
            content = recovery_question( it_messages = history iv_first = iv_first ) ) ).
          response = mo_client->execute( auto_add_response = abap_false auto_retries = 0 ).
        ENDIF.
      CLEANUP.
        mo_client->clear_messages( ).
        mo_client->add_messages( history ).
        mo_client->set_tool_choice( zif_llm_client=>tool_choice_auto ).
    ENDTRY.
    mo_client->clear_messages( ).
    mo_client->add_messages( history ).
    mo_client->set_tool_choice( zif_llm_client=>tool_choice_auto ).
    IF response-success <> abap_true.
      rv_error = response_error( iv_stage = '工具结果汇总失败' is_response = response ).
    ELSEIF has_answer( response ) = abap_true.
      mo_client->add_choice( response-choice ).
    ELSEIF response-choice-finish_reason = 'content_filter'.
      rv_error = '模型服务限制了本次答复。'.
    ELSE.
      mo_client->add_message( VALUE #( role = zif_llm_client=>role_assistant
        content = evidence_receipt( it_messages = history iv_first = iv_first ) ) ).
    ENDIF.
  ENDMETHOD.

  METHOD send.
    DATA: ls_response TYPE zllm_response,
          lv_rounds   TYPE i,
          lx_error    TYPE REF TO cx_root.

    DATA lt_before TYPE zllm_msgs.
    DATA ls_call TYPE zllm_tool_call.
    DATA lv_stage TYPE string.
    DATA lv_batch_open TYPE abap_bool.

    IF iv_prompt IS INITIAL.
      rv_error = '没有收到输入内容。'.
      RETURN.
    ENDIF.
    IF mo_client IS NOT BOUND.
      rv_error = initialize( ).
      IF rv_error IS NOT INITIAL.
        RETURN.
      ENDIF.
    ENDIF.

    TRY.
        lt_before = mo_client->get_messages( ).
        lv_stage = '首次动作判断失败'.
        clarify_action( EXPORTING iv_prompt = iv_prompt it_history = lt_before
                        IMPORTING ev_question = DATA(question) ev_error = rv_error ).
        IF rv_error IS NOT INITIAL. RETURN. ENDIF.
        IF question IS NOT INITIAL.
          mo_client->add_message( VALUE #( role = zif_llm_client=>role_user content = iv_prompt ) ).
          mo_client->add_message( VALUE #( role = zif_llm_client=>role_assistant content = question ) ).
          RETURN.
        ENDIF.
        DATA(first_message) = lines( lt_before ) + 1.
        lv_stage = '首次模型请求失败'.
        " 702 在发送 HTTP 前写入用户消息；失败时撤回，避免下次动作判断看到未完成的提问。
        lv_batch_open = abap_true.
        ls_response = mo_client->execute(
          user_message = iv_prompt auto_add_response = abap_true auto_retries = 0 ).
        IF ls_response-success <> abap_true.
          mo_client->clear_messages( ).
          mo_client->add_messages( lt_before ).
          rv_error = response_error( iv_stage = 'LLM调用失败' is_response = ls_response ).
          RETURN.
        ENDIF.
        CLEAR lv_batch_open.

        WHILE ls_response-choice-tool_calls IS NOT INITIAL.
          " 一批工具算一轮；批次内按 ID 执行并配对结果。
          lv_rounds = lv_rounds + 1.
          lv_batch_open = abap_true.
          RAISE EVENT progress EXPORTING iv_text = 'AI 正在读取 SAP 数据……'.
          " 按请求 ID 配对结果，某个工具失败时避免留下只完成一半的批次。
          lv_stage = '工具执行失败'.
          LOOP AT ls_response-choice-tool_calls INTO ls_call.
            mo_client->execute_tool( ls_call-id ).
          ENDLOOP.
          IF lv_rounds = 1 AND lv_rounds < gc_max_tool_rounds.
            DATA(intent) = source_intent( ls_response-choice-tool_calls ).
            IF intent IS NOT INITIAL.
              DATA(page) = read_initial_source( iv_call_id = ls_call-id iv_intent = intent ).
              IF page IS BOUND.
                " 自动 READ_SOURCE 也有独立的工具请求记录，和界面一样计一轮。
                ADD 1 TO lv_rounds.
              ENDIF.
              lv_stage = '源码答复失败'.
              RAISE EVENT progress EXPORTING iv_text = '正在根据活动源码回答……'.
              IF page IS BOUND AND page->status = 'OK' AND page->returned_lines > 0.
                rv_error = explain_source( iv_first = first_message iv_remaining_rounds = gc_max_tool_rounds - lv_rounds ).
              ELSE.
                rv_error = summarize( first_message ).
              ENDIF.
              IF rv_error IS NOT INITIAL.
                mo_client->clear_messages( ).
                mo_client->add_messages( lt_before ).
              ENDIF.
              RETURN.
            ENDIF.
          ENDIF.
          CLEAR lv_batch_open.
          lv_stage = '工具结果回传失败'.
          RAISE EVENT progress EXPORTING
            iv_text = '正在将工具结果发给 DeepSeek，等待下一条回复……'.

          IF lv_rounds = gc_max_tool_rounds.
            " 最后一批结果已在历史中。以相同历史请求文字答复，并保留下一问的工具能力。
            rv_error = summarize( first_message ).
            RETURN.
          ENDIF.
          DATA(before_answer) = mo_client->get_messages( ).
          ls_response = mo_client->execute( auto_add_response = abap_true auto_retries = 0 ).
          IF ls_response-success <> abap_true.
            rv_error = response_error( iv_stage = '工具执行后的 LLM 调用失败' is_response = ls_response ).
            RETURN.
          ENDIF.
          IF ls_response-choice-tool_calls IS INITIAL AND has_answer( ls_response ) = abap_false.
            mo_client->clear_messages( ).
            mo_client->add_messages( before_answer ).
            IF ls_response-choice-finish_reason = 'content_filter'.
              rv_error = '模型服务限制了本次答复。'.
            ELSE.
              rv_error = summarize( iv_first = first_message iv_recover_only = abap_true ).
            ENDIF.
            RETURN.
          ENDIF.
        ENDWHILE.
      CATCH cx_root INTO lx_error.
        rv_error = lv_stage && '：' && lx_error->get_text( ).
        IF lv_batch_open = abap_true.
          " 注册的工具均为只读；舍弃本次不完整对话，保留之前的消息。
          mo_client->clear_messages( ).
          mo_client->add_messages( lt_before ).
        ENDIF.
    ENDTRY.
  ENDMETHOD.
ENDCLASS.

" 使用确定的模型响应验证边界，不向实际模型发送测试数据。
CLASS lcl_test_client DEFINITION FOR TESTING.
  PUBLIC SECTION.
    INTERFACES zif_llm_client.
    METHODS constructor.
    " 预先指定模型某一次响应中的工具请求；模拟器完全不分析用户措辞。
    METHODS plan_call IMPORTING at_call TYPE i name TYPE string args TYPE REF TO data.
    METHODS plan_lookup IMPORTING at_call TYPE i name TYPE string intent TYPE string DEFAULT ''.
    METHODS plan_empty IMPORTING at_call TYPE i reason TYPE string DEFAULT 'stop' body TYPE string OPTIONAL.
    TYPES: BEGIN OF ty_attempt, choice TYPE string, messages TYPE zllm_msgs, auto_add TYPE abap_bool, END OF ty_attempt.
    DATA attempts TYPE STANDARD TABLE OF ty_attempt WITH EMPTY KEY.
    DATA offered_at_call TYPE string_table.
    DATA rounds_left TYPE i.
    DATA tool_choice TYPE string.
    DATA summary_calls TYPE i.
    DATA model_calls TYPE i.
    DATA tool_calls TYPE i.
    DATA pending TYPE i.
    DATA answers TYPE i.
    DATA fail_call TYPE i.
    DATA fail_tool TYPE abap_bool.
    DATA is_router TYPE abap_bool.
    DATA ddic_tool TYPE REF TO zif_llm_tool.
    DATA tools TYPE zllm_tools.
  PRIVATE SECTION.
    DATA history TYPE REF TO zcl_llm_chat_request.
    TYPES: BEGIN OF ty_planned, at_call TYPE i, tool_call TYPE zllm_tool_call, END OF ty_planned.
    DATA planned TYPE STANDARD TABLE OF ty_planned WITH EMPTY KEY.
    TYPES: BEGIN OF ty_empty, at_call TYPE i, reason TYPE string, body TYPE string, END OF ty_empty.
    DATA empty_responses TYPE STANDARD TABLE OF ty_empty WITH EMPTY KEY.
    DATA current_calls TYPE zllm_tool_calls.
ENDCLASS.
CLASS lcl_test_client IMPLEMENTATION.
  METHOD constructor.
    DATA request TYPE zllm_request.
    CREATE OBJECT history EXPORTING request = request.
  ENDMETHOD.
  METHOD plan_call.
    DATA step TYPE ty_planned.
    step-at_call = at_call.
    step-tool_call-id = |model-{ at_call }-{ lines( planned ) + 1 }|.
    step-tool_call-type = zif_llm_tool=>type_function.
    step-tool_call-function-name = name.
    step-tool_call-function-arguments = args.
    step-tool_call-function-json_response = zcl_llm_common=>to_json( data = args compress = abap_false ).
    APPEND step TO planned.
  ENDMETHOD.
  METHOD plan_lookup.
    plan_call( at_call = at_call name = 'GET_OBJECT_INFO' args = NEW zcl_ai_tool_get_obj_info=>ty_input(
      object_name = name source_intent = intent ) ).
  ENDMETHOD.
  METHOD plan_empty.
    APPEND VALUE #( at_call = at_call reason = reason body = body ) TO empty_responses.
  ENDMETHOD.
  METHOD zif_llm_client~execute.
    DATA ls_call TYPE zllm_tool_call.
    ADD 1 TO model_calls.
    DATA offered TYPE string_table.
    LOOP AT tools INTO DATA(adapter).
      DATA(details) = adapter->get_tool_details( ).
      APPEND details-name TO offered.
    ENDLOOP.
    SORT offered.
    DATA names TYPE string.
    CONCATENATE LINES OF offered INTO names SEPARATED BY space.
    APPEND names TO offered_at_call.
    IF user_message IS NOT INITIAL.
      history->add_message( VALUE #( role = zif_llm_client=>role_user content = user_message ) ).
    ENDIF.
    IF model_calls = fail_call OR pending <> 0.
      response-error-http_code = 503.
      RETURN.
    ENDIF.
    response-success = abap_true.
    APPEND VALUE #( choice = tool_choice messages = history->get_messages( ) auto_add = auto_add_response ) TO attempts.
    IF tool_choice = zif_llm_client=>tool_choice_none.
      ADD 1 TO summary_calls.
    ENDIF.
    " 模拟网关返回成功、但未提供正文或可执行工具明细。保留真实客户端自动写入历史的语义。
    READ TABLE empty_responses WITH KEY at_call = model_calls INTO DATA(empty).
    IF sy-subrc = 0.
      response-choice-finish_reason = empty-reason.
      response-choice-message-role = zif_llm_client=>role_assistant.
      response-choice-message-content = empty-body.
      IF auto_add_response = abap_true. history->add_choice( response-choice ). ENDIF.
      RETURN.
    ENDIF.
    IF tool_choice = zif_llm_client=>tool_choice_none.
      response-choice-message-role = zif_llm_client=>role_assistant.
      IF is_router = abap_true.
        response-choice-finish_reason = 'stop'.
        response-choice-message-content = 'PROCEED'.
      ELSE.
        response-choice-message-content = '根据已有工具结果作答。'.
      ENDIF.
      RETURN.
    ENDIF.
    CLEAR current_calls.
    LOOP AT planned INTO DATA(step) WHERE at_call = model_calls.
      APPEND step-tool_call TO current_calls.
    ENDLOOP.
    IF current_calls IS NOT INITIAL.
      response-choice-tool_calls = current_calls.
    ELSEIF rounds_left > 0.
      SUBTRACT 1 FROM rounds_left.
      ls_call-id = 'one'.
      APPEND ls_call TO response-choice-tool_calls.
      ls_call-id = 'two'.
      APPEND ls_call TO response-choice-tool_calls.
    ENDIF.
    response-choice-message-role = zif_llm_client=>role_assistant.
    response-choice-message-tool_calls = response-choice-tool_calls.
    IF response-choice-tool_calls IS INITIAL.
      response-choice-message-content = '根据这次查到的范围作答。'.
    ENDIF.
    IF auto_add_response = abap_true.
      history->add_choice( response-choice ).
      pending = lines( response-choice-tool_calls ).
      IF pending = 0. ADD 1 TO answers. ENDIF.
    ENDIF.
  ENDMETHOD.
  METHOD zif_llm_client~execute_tool.
    IF fail_tool = abap_true AND tool_call_id = 'two'.
      RAISE EXCEPTION TYPE zcx_llm_validation.
    ENDIF.
    READ TABLE current_calls WITH KEY id = tool_call_id INTO DATA(call).
    IF sy-subrc = 0.
      DATA found TYPE abap_bool.
      LOOP AT tools INTO DATA(adapter).
        DATA(details) = adapter->get_tool_details( ).
        IF details-name <> call-function-name. CONTINUE. ENDIF.
        adapter->execute( data = call-function-arguments tool_call_id = tool_call_id ).
        history->add_tool_result( adapter ).
        found = abap_true.
        EXIT.
      ENDLOOP.
      IF found = abap_false. RAISE EXCEPTION TYPE zcx_llm_validation. ENDIF.
    ENDIF.
    IF pending > 0. SUBTRACT 1 FROM pending. ENDIF.
    ADD 1 TO tool_calls.
  ENDMETHOD.
  METHOD zif_llm_client~add_choice.
    ADD 1 TO answers.
    history->add_choice( choice ).
  ENDMETHOD.
  METHOD zif_llm_client~clear_messages.
    CLEAR pending.
    history->clear_messages( ).
  ENDMETHOD.
  METHOD zif_llm_client~set_system_message.
    IF is_router = abap_true.
      history->add_message( VALUE #( role = zif_llm_client=>role_system content = message ) ).
    ENDIF.
  ENDMETHOD.
  METHOD zif_llm_client~add_message.
    history->add_message( message ).
  ENDMETHOD.
  METHOD zif_llm_client~add_messages.
    history->add_messages( messages ).
  ENDMETHOD.
  METHOD zif_llm_client~get_messages.
    response = history->get_messages( ).
  ENDMETHOD.
  METHOD zif_llm_client~add_tool.
    DATA ls_details TYPE zif_llm_tool=>tool_details.
    APPEND tool TO me->tools.
    ls_details = tool->get_tool_details( ).
    IF ls_details-name = 'READ_DDIC'.
      ddic_tool = tool.
    ENDIF.
  ENDMETHOD.
  METHOD zif_llm_client~add_tools.
    APPEND LINES OF tools TO me->tools.
    me->tool_choice = tool_choice.
  ENDMETHOD.
  METHOD zif_llm_client~get_tools.
    result = me->tools.
  ENDMETHOD.
  METHOD zif_llm_client~set_tool_choice.
    me->tool_choice = tool_choice.
  ENDMETHOD.
  METHOD zif_llm_client~add_tool_result.
    history->add_tool_result( tool ).
  ENDMETHOD.
  METHOD zif_llm_client~execute_tools.
  ENDMETHOD.
  METHOD zif_llm_client~clear_tools.
    CLEAR tools.
  ENDMETHOD.
  METHOD zif_llm_client~set_structured_output.
  ENDMETHOD.
  METHOD zif_llm_client~set_structured_output_active.
  ENDMETHOD.
  METHOD zif_llm_client~options.
  ENDMETHOD.

ENDCLASS.

CLASS lcl_test_session DEFINITION INHERITING FROM lcl_chat_session FOR TESTING.
  PUBLIC SECTION.
    DATA fake TYPE REF TO lcl_test_client.
    DATA next_router TYPE REF TO lcl_test_client.
  PROTECTED SECTION.
    METHODS create_client REDEFINITION.
ENDCLASS.
CLASS lcl_test_session IMPLEMENTATION.
  METHOD create_client.
    IF iv_for_routing = abap_true.
      ro_client = next_router.
    ELSE.
      CREATE OBJECT fake.
      ro_client = fake.
    ENDIF.
    " 每次路由使用独立的空客户端；测试可在发送前指定它的答复或故障。
    CREATE OBJECT next_router.
    next_router->is_router = abap_true.
  ENDMETHOD.
ENDCLASS.

CLASS ltc_session DEFINITION FOR TESTING DURATION SHORT RISK LEVEL HARMLESS.
  PRIVATE SECTION.
    " 输入仅用于消息往返；各测试通过模拟客户端指定工具及参数。
    CONSTANTS gc_message TYPE string VALUE 'ABAP Unit'.
    TYPES: BEGIN OF ty_dialog_line, role TYPE string, content TYPE string, END OF ty_dialog_line,
           BEGIN OF ty_route_request,
             previous_dialog TYPE STANDARD TABLE OF ty_dialog_line WITH EMPTY KEY,
             current_question TYPE string,
           END OF ty_route_request.
    DATA session TYPE REF TO lcl_test_session.
    METHODS setup.
    METHODS plain_answer FOR TESTING.
    METHODS clarify_then_follow_up FOR TESTING.
    METHODS routing_failure_and_retry FOR TESTING.
    METHODS routing_visible_context FOR TESTING.
    METHODS fifth_batch FOR TESTING.
    METHODS sixth_then_next FOR TESTING.
    METHODS summary_failure FOR TESTING.
    METHODS model_errors FOR TESTING.
    METHODS partial_tool_failure FOR TESTING.
    METHODS preview_reads_one_page FOR TESTING.
    METHODS preview_unknown FOR TESTING.
    METHODS preview_retries_cleanly FOR TESTING.
    METHODS overview_recovers_text FOR TESTING.
    METHODS overview_fallback_evidence FOR TESTING.
    METHODS implementation_recovers_text FOR TESTING.
    METHODS fallback_current_object_only FOR TESTING.
    METHODS recovery_http_failure FOR TESTING.
    METHODS implementation_follows_source FOR TESTING.
    METHODS mixed_batch_is_preserved FOR TESTING.
    METHODS later_lookup_stays_ordinary FOR TESTING.
    METHODS declaration_has_no_body FOR TESTING.
    METHODS same_prompt_different_plan FOR TESTING.
    METHODS implementation_read_budget FOR TESTING.
    METHODS overview_reads_targeted_lines FOR TESTING.
    METHODS program_analysis_reads_target FOR TESTING.
ENDCLASS.
CLASS ltc_session IMPLEMENTATION.
  METHOD setup.
    CREATE OBJECT session.
    cl_abap_unit_assert=>assert_initial( session->initialize( ) ).
  ENDMETHOD.
  METHOD plain_answer.
    cl_abap_unit_assert=>assert_initial( session->send( gc_message ) ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->answers exp = 1 ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->tool_calls exp = 0 ).
  ENDMETHOD.
  METHOD clarify_then_follow_up.
    " 主模型若被调用会立即查增强；首问必须在执行工具、写入工具请求之前停下。
    DATA(question) = CONV string( '请确认要查录入校验还是后台复核？' ).
    DATA(first_router) = session->next_router.
    first_router->plan_empty( at_call = 1 body = `ASK ` && question ).
    session->fake->plan_call( at_call = 1 name = 'FIND_ENHANCEMENT' args = NEW zcl_ai_enhancement=>ty_find_input(
      anchor_type = 'PROG' anchor_name = 'ZTEST_AI_ENHANCEMENT' package_name = 'Z001' max_results = 1 ) ).
    cl_abap_unit_assert=>assert_initial( session->send( gc_message ) ).
    cl_abap_unit_assert=>assert_initial( session->fake->model_calls ).
    cl_abap_unit_assert=>assert_initial( session->fake->tool_calls ).
    cl_abap_unit_assert=>assert_initial( first_router->offered_at_call[ 1 ] ).
    cl_abap_unit_assert=>assert_equals( act = first_router->attempts[ 1 ]-choice exp = zif_llm_client=>tool_choice_none ).
    cl_abap_unit_assert=>assert_initial( first_router->attempts[ 1 ]-auto_add ).
    DATA(history) = session->get_messages( ).
    cl_abap_unit_assert=>assert_equals( act = lines( history ) exp = 2 ).
    cl_abap_unit_assert=>assert_equals( act = history[ 1 ]-role exp = zif_llm_client=>role_user ).
    cl_abap_unit_assert=>assert_equals( act = history[ 1 ]-content exp = gc_message ).
    cl_abap_unit_assert=>assert_equals( act = history[ 2 ]-role exp = zif_llm_client=>role_assistant ).
    cl_abap_unit_assert=>assert_equals( act = history[ 2 ]-content exp = question ).
    DATA(second_router) = session->next_router.
    DATA(follow_up) = CONV string( '选择后台复核。' ).
    second_router->plan_empty( at_call = 1 body = 'EFFECT 后台复核' ).
    cl_abap_unit_assert=>assert_initial( session->send( follow_up ) ).
    DATA(route_messages) = second_router->attempts[ 1 ]-messages.
    DATA(payload) = route_messages[ role = zif_llm_client=>role_user ]-content.
    DATA request TYPE ty_route_request.
    zcl_llm_common=>from_json( EXPORTING json = payload CHANGING data = request ).
    cl_abap_unit_assert=>assert_equals( act = lines( request-previous_dialog ) exp = 2 ).
    cl_abap_unit_assert=>assert_equals( act = request-previous_dialog[ 1 ]-content exp = gc_message ).
    cl_abap_unit_assert=>assert_equals( act = request-previous_dialog[ 2 ]-role exp = zif_llm_client=>role_assistant ).
    cl_abap_unit_assert=>assert_equals( act = request-previous_dialog[ 2 ]-content exp = question ).
    cl_abap_unit_assert=>assert_equals( act = request-current_question exp = follow_up ).
    DATA(turn) = session->fake->attempts[ 1 ].
    cl_abap_unit_assert=>assert_equals( act = lines( turn-messages ) exp = 3 ).
    cl_abap_unit_assert=>assert_equals( act = turn-messages[ 2 ]-role exp = zif_llm_client=>role_assistant ).
    cl_abap_unit_assert=>assert_equals( act = turn-messages[ 2 ]-content exp = question ).
    cl_abap_unit_assert=>assert_equals( act = turn-messages[ 3 ]-content exp = follow_up ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->tool_calls exp = 1 ).
  ENDMETHOD.
  METHOD routing_failure_and_retry.
    " 无许可或路由故障都应可重试；保留上轮有效对话，不向主模型提交失败的用户输入。
    cl_abap_unit_assert=>assert_initial( session->send( gc_message ) ).
    DATA(before) = session->get_messages( ).
    DATA(follow_up) = gc_message && ` 2`.
    session->next_router->plan_empty( at_call = 1 body = 'PROCEED with tools' ).
    cl_abap_unit_assert=>assert_not_initial( session->send( follow_up ) ).
    cl_abap_unit_assert=>assert_equals( act = session->get_messages( ) exp = before ).
    session->next_router->plan_empty( at_call = 1 ).
    cl_abap_unit_assert=>assert_not_initial( session->send( follow_up ) ).
    session->next_router->plan_empty( at_call = 1 body = 'ASK' ).
    cl_abap_unit_assert=>assert_not_initial( session->send( follow_up ) ).
    session->next_router->plan_empty( at_call = 1 body = 'EFFECT 未由用户指定的阶段' ).
    cl_abap_unit_assert=>assert_not_initial( session->send( follow_up ) ).
    session->next_router->fail_call = 1.
    DATA(error) = session->send( follow_up ).
    cl_abap_unit_assert=>assert_true( boolc( error CS '503' ) ).
    cl_abap_unit_assert=>assert_equals( act = session->get_messages( ) exp = before ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->model_calls exp = 1 ).
    cl_abap_unit_assert=>assert_initial( session->fake->tool_calls ).
    cl_abap_unit_assert=>assert_initial( session->send( follow_up ) ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->model_calls exp = 2 ).
    DATA(history) = session->get_messages( ).
    cl_abap_unit_assert=>assert_equals( act = lines( history ) exp = 4 ).
  ENDMETHOD.
  METHOD routing_visible_context.
    " 前两条纯文本应被最近四条挤出。系统消息、工具调用、原始回执都不得进入路由载荷。
    DO 3 TIMES.
      cl_abap_unit_assert=>assert_initial( session->send( |对话{ sy-index }| ) ).
    ENDDO.
    session->fake->zif_llm_client~add_message( VALUE #( role = zif_llm_client=>role_system content = 'SYSTEM_ONLY' ) ).
    DATA technical TYPE zllm_msg.
    technical-role = zif_llm_client=>role_assistant.
    technical-content = 'TOOL_PLAN_ONLY'.
    APPEND VALUE #( id = 'test-id' ) TO technical-tool_calls.
    session->fake->zif_llm_client~add_message( technical ).
    session->fake->zif_llm_client~add_message( VALUE #( role = zif_llm_client=>role_tool
      tool_call_id = 'test-id' name = 'READ_SOURCE' content = 'RAW_SOURCE_ONLY' ) ).
    DATA(router) = session->next_router.
    cl_abap_unit_assert=>assert_initial( session->send( gc_message ) ).
    DATA(msgs) = router->attempts[ 1 ]-messages.
    DATA(payload) = msgs[ role = zif_llm_client=>role_user ]-content.
    cl_abap_unit_assert=>assert_false( boolc( payload CS 'SYSTEM_ONLY' OR payload CS 'TOOL_PLAN_ONLY' OR payload CS 'RAW_SOURCE_ONLY' ) ).
    DATA request TYPE ty_route_request.
    zcl_llm_common=>from_json( EXPORTING json = payload CHANGING data = request ).
    cl_abap_unit_assert=>assert_equals( act = lines( request-previous_dialog ) exp = 4 ).
    cl_abap_unit_assert=>assert_equals( act = request-previous_dialog[ 1 ]-content exp = '对话2' ).
    cl_abap_unit_assert=>assert_equals( act = request-previous_dialog[ 3 ]-content exp = '对话3' ).
    cl_abap_unit_assert=>assert_equals( act = request-current_question exp = gc_message ).
  ENDMETHOD.
  METHOD fifth_batch.
    DATA(router) = session->next_router.
    session->fake->rounds_left = 5.
    cl_abap_unit_assert=>assert_initial( session->send( gc_message ) ).
    cl_abap_unit_assert=>assert_equals( act = router->model_calls exp = 1 ).
    cl_abap_unit_assert=>assert_initial( router->offered_at_call[ 1 ] ).
    cl_abap_unit_assert=>assert_initial( router->tool_calls ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->answers exp = 1 ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->model_calls exp = 6 ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->tool_calls exp = 10 ).
    DATA(final_request) = session->fake->attempts[ 6 ].
    cl_abap_unit_assert=>assert_equals( act = final_request-choice exp = zif_llm_client=>tool_choice_none ).
    cl_abap_unit_assert=>assert_true( boolc( final_request-messages[ lines( final_request-messages ) ]-content CS '哪两个节点之间还缺证据' ) ).
  ENDMETHOD.
  METHOD sixth_then_next.
    DATA lv_error TYPE string.
    session->fake->rounds_left = 6.
    lv_error = session->send( gc_message ).
    cl_abap_unit_assert=>assert_initial( lv_error ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->summary_calls exp = 1 ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->answers exp = 1 ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->tool_choice exp = zif_llm_client=>tool_choice_auto ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->tool_calls exp = 10 ).
    cl_abap_unit_assert=>assert_initial( session->send( gc_message ) ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->tool_calls exp = 12 ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->answers exp = 2 ).
  ENDMETHOD.
  METHOD summary_failure.
    session->fake->fail_call = 6. session->fake->rounds_left = 6.
    DATA(error) = session->send( gc_message ).
    cl_abap_unit_assert=>assert_equals( act = error exp = '工具结果汇总失败 HTTP=503' ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->answers exp = 0 ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->tool_choice exp = zif_llm_client=>tool_choice_auto ).
    cl_abap_unit_assert=>assert_initial( session->send( gc_message ) ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->tool_calls exp = 12 ).
  ENDMETHOD.
  METHOD model_errors.
    DATA lv_error TYPE string.
    DATA(before) = session->get_messages( ).
    session->fake->fail_call = 1.
    lv_error = session->send( gc_message ).
    cl_abap_unit_assert=>assert_equals( act = lv_error exp = 'LLM调用失败 HTTP=503' ).
    cl_abap_unit_assert=>assert_equals( act = session->get_messages( ) exp = before ).
    session->fake->rounds_left = 1.
    session->fake->fail_call = 3.
    lv_error = session->send( gc_message ).
    cl_abap_unit_assert=>assert_equals( act = lv_error exp = '工具执行后的 LLM 调用失败 HTTP=503' ).
    cl_abap_unit_assert=>assert_initial( session->send( gc_message ) ).
  ENDMETHOD.
  METHOD partial_tool_failure.
    DATA lv_error TYPE string.
    session->fake->rounds_left = 1.
    session->fake->fail_tool = abap_true.
    lv_error = session->send( gc_message ).
    cl_abap_unit_assert=>assert_not_initial( lv_error ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->tool_calls exp = 1 ).
    cl_abap_unit_assert=>assert_initial( session->send( gc_message ) ).
  ENDMETHOD.
  METHOD preview_reads_one_page.
    " 用本项目内超过 120 行的 Include 验证真实工具、GUI 同源的参数 JSON 及调用 ID。
    session->fake->plan_lookup( at_call = 1 name = 'ZLLM_CHAT_SESSION' intent = 'OVERVIEW' ).
    DATA(prompt) = |{ gc_message }{ cl_abap_char_utilities=>newline }2|.
    cl_abap_unit_assert=>assert_initial( session->send( prompt ) ).
    DATA(history) = session->get_messages( ).
    cl_abap_unit_assert=>assert_equals( act = lines( history ) exp = 6 ).
    cl_abap_unit_assert=>assert_equals( act = history[ 1 ]-role exp = zif_llm_client=>role_user ).
    cl_abap_unit_assert=>assert_equals( act = history[ 1 ]-content exp = prompt ).
    DATA(lookup) = history[ 2 ]-tool_calls[ 1 ].
    DATA(reader) = history[ 4 ]-tool_calls[ 1 ].
    cl_abap_unit_assert=>assert_equals( act = lookup-id exp = 'model-1-1' ).
    cl_abap_unit_assert=>assert_true( boolc( reader-id IS NOT INITIAL AND lookup-id <> reader-id ) ).
    cl_abap_unit_assert=>assert_equals( act = lookup-function-name exp = 'GET_OBJECT_INFO' ).
    cl_abap_unit_assert=>assert_equals( act = reader-function-name exp = 'READ_SOURCE' ).
    cl_abap_unit_assert=>assert_equals( act = history[ 3 ]-tool_call_id exp = lookup-id ).
    cl_abap_unit_assert=>assert_equals( act = history[ 5 ]-tool_call_id exp = reader-id ).
    cl_abap_unit_assert=>assert_equals( act = history[ 6 ]-role exp = zif_llm_client=>role_assistant ).
    DATA: id_args TYPE zcl_ai_tool_get_obj_info=>ty_input, read_args TYPE zcl_ai_tool_read_source=>ty_input, page TYPE zcl_ai_tool_read_source=>ty_output.
    zcl_llm_common=>from_json( EXPORTING json = lookup-function-json_response CHANGING data = id_args ).
    zcl_llm_common=>from_json( EXPORTING json = reader-function-json_response CHANGING data = read_args ).
    zcl_llm_common=>from_json( EXPORTING json = history[ 5 ]-content CHANGING data = page ).
    cl_abap_unit_assert=>assert_equals( act = id_args-object_name exp = 'ZLLM_CHAT_SESSION' ).
    cl_abap_unit_assert=>assert_equals( act = id_args-source_intent exp = 'OVERVIEW' ).
    cl_abap_unit_assert=>assert_initial( id_args-object_type ). cl_abap_unit_assert=>assert_initial( id_args-package_name ).
    cl_abap_unit_assert=>assert_equals( act = read_args-object_type exp = 'INCL' ).
    cl_abap_unit_assert=>assert_equals( act = read_args-object_name exp = id_args-object_name ).
    cl_abap_unit_assert=>assert_equals( act = read_args-start_line exp = 1 ).
    cl_abap_unit_assert=>assert_equals( act = read_args-end_line exp = 120 ).
    cl_abap_unit_assert=>assert_equals( act = read_args-max_lines exp = 120 ).
    cl_abap_unit_assert=>assert_equals( act = page-status exp = 'OK' msg = page-message ).
    cl_abap_unit_assert=>assert_equals( act = page-returned_lines exp = 120 ).
    cl_abap_unit_assert=>assert_true( boolc( page-total_lines > 120 ) ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->model_calls exp = 2 ).
    cl_abap_unit_assert=>assert_initial( session->fake->summary_calls ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->offered_at_call[ 2 ] exp = 'GET_OBJECT_INFO READ_SOURCE' ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->tool_choice exp = zif_llm_client=>tool_choice_auto ).
  ENDMETHOD.
  METHOD preview_unknown.
    session->fake->plan_lookup( at_call = 1 name = 'ZTEST_NO_OVERVIEW_OBJECT_99' intent = 'OVERVIEW' ).
    cl_abap_unit_assert=>assert_initial( session->send( gc_message ) ).
    DATA(history) = session->get_messages( ).
    cl_abap_unit_assert=>assert_equals( act = lines( history ) exp = 4 ).
    cl_abap_unit_assert=>assert_equals( act = history[ 2 ]-tool_calls[ 1 ]-function-name exp = 'GET_OBJECT_INFO' ).
    DATA info TYPE zcl_ai_repository=>ty_info_result.
    zcl_llm_common=>from_json( EXPORTING json = history[ 3 ]-content CHANGING data = info ).
    cl_abap_unit_assert=>assert_equals( act = info-status exp = 'NOT_FOUND' ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->summary_calls exp = 1 ).
  ENDMETHOD.
  METHOD preview_retries_cleanly.
    session->fake->zif_llm_client~add_message( VALUE #( role = zif_llm_client=>role_system content = '原有会话' ) ).
    DATA(before) = session->get_messages( ).
    session->fake->plan_lookup( at_call = 1 name = 'ZLLM_CHAT_SESSION' intent = 'IMPLEMENTATION' ).
    session->fake->fail_call = 2.
    DATA(before_tools) = session->fake->tools.
    DATA(error) = session->send( gc_message ).
    cl_abap_unit_assert=>assert_true( boolc( error CS '503' ) ).
    cl_abap_unit_assert=>assert_equals( act = session->get_messages( ) exp = before ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->tools exp = before_tools ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->tool_choice exp = zif_llm_client=>tool_choice_auto ).
    session->fake->plan_lookup( at_call = 3 name = 'ZLLM_CHAT_SESSION' intent = 'OVERVIEW' ).
    cl_abap_unit_assert=>assert_initial( session->send( gc_message ) ).
    cl_abap_unit_assert=>assert_initial( session->fake->summary_calls ).
    before = session->get_messages( ).
    session->fake->plan_lookup( at_call = 5 name = 'ZLLM_CHAT_SESSION' intent = 'OVERVIEW' ).
    session->fake->fail_call = 6.
    error = session->send( gc_message ).
    cl_abap_unit_assert=>assert_true( boolc( error CS '503' ) ).
    cl_abap_unit_assert=>assert_equals( act = session->get_messages( ) exp = before ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->tool_choice exp = zif_llm_client=>tool_choice_auto ).
  ENDMETHOD.
  METHOD overview_recovers_text.
    session->fake->plan_lookup( at_call = 1 name = 'ZLLM_CHAT_SESSION' intent = 'OVERVIEW' ).
    session->fake->plan_empty( at_call = 2 reason = 'tool_calls' ).
    cl_abap_unit_assert=>assert_initial( session->send( gc_message ) ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->model_calls exp = 3 ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->attempts[ 2 ]-choice exp = zif_llm_client=>tool_choice_auto ).
    DATA(retry) = session->fake->attempts[ 3 ].
    cl_abap_unit_assert=>assert_equals( act = retry-choice exp = zif_llm_client=>tool_choice_none ).
    cl_abap_unit_assert=>assert_equals( act = lines( retry-messages ) exp = 2 ).
    cl_abap_unit_assert=>assert_equals( act = retry-messages[ 1 ]-role exp = zif_llm_client=>role_system ).
    cl_abap_unit_assert=>assert_true( boolc( retry-messages[ 1 ]-content CS '调用位置和行号' ) ).
    cl_abap_unit_assert=>assert_true( boolc( retry-messages[ 1 ]-content CS '动作仍有歧义就先澄清'
      AND retry-messages[ 1 ]-content CS '哪两个节点之间还缺证据' ) ).
    cl_abap_unit_assert=>assert_equals( act = retry-messages[ 2 ]-role exp = zif_llm_client=>role_user ).
    DATA(retry_text) = retry-messages[ 2 ]-content.
    cl_abap_unit_assert=>assert_true( boolc( retry_text CS gc_message AND retry_text CS 'ZLLM_CHAT_SESSION' ) ).
    " 最终历史只保留原问题、两对工具消息和一条可见答复。
    DATA(history) = session->get_messages( ).
    cl_abap_unit_assert=>assert_equals( act = lines( history ) exp = 6 ).
    cl_abap_unit_assert=>assert_equals( act = history[ 1 ]-content exp = gc_message ).
    cl_abap_unit_assert=>assert_equals( act = history[ 3 ]-tool_call_id exp = history[ 2 ]-tool_calls[ 1 ]-id ).
    cl_abap_unit_assert=>assert_equals( act = history[ 5 ]-tool_call_id exp = history[ 4 ]-tool_calls[ 1 ]-id ).
    cl_abap_unit_assert=>assert_equals( act = history[ 6 ]-role exp = zif_llm_client=>role_assistant ).
    cl_abap_unit_assert=>assert_equals( act = history[ 6 ]-content exp = '根据已有工具结果作答。' ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->tool_choice exp = zif_llm_client=>tool_choice_auto ).
  ENDMETHOD.
  METHOD overview_fallback_evidence.
    session->fake->plan_lookup( at_call = 1 name = 'ZLLM_CHAT_SESSION' intent = 'OVERVIEW' ).
    session->fake->plan_empty( at_call = 2 body = CONV string( cl_abap_char_utilities=>cr_lf ) ).
    session->fake->plan_empty( at_call = 3 body = CONV string( cl_abap_char_utilities=>horizontal_tab ) ).
    cl_abap_unit_assert=>assert_initial( session->send( gc_message ) ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->model_calls exp = 3 ).
    DATA(history) = session->get_messages( ).
    cl_abap_unit_assert=>assert_equals( act = lines( history ) exp = 6 ).
    cl_abap_unit_assert=>assert_equals( act = history[ 6 ]-role exp = zif_llm_client=>role_assistant ).
    DATA(body) = history[ 6 ]-content.
    cl_abap_unit_assert=>assert_true( boolc( body CS '模型未生成分析正文' AND body CS 'ZLLM_CHAT_SESSION' AND body CS '第 1–120 行' ) ).
    DATA page TYPE zcl_ai_tool_read_source=>ty_output.
    zcl_llm_common=>from_json( EXPORTING json = history[ 5 ]-content CHANGING data = page ).
    cl_abap_unit_assert=>assert_true( boolc( page-total_lines > page-end_line ) ).
    DATA(total) = |{ page-total_lines }|.
    cl_abap_unit_assert=>assert_true( boolc( body CS total ) ).
    " 直接从本次真实工具消息提取语句，允许摘录选择不同的行。
    DATA rows TYPE string_table.
    SPLIT page-source AT cl_abap_char_utilities=>newline INTO TABLE rows.
    DATA found TYPE abap_bool.
    LOOP AT rows INTO DATA(row).
      REPLACE REGEX '^[[:space:]]*[0-9]+[[:space:]]*\|[[:space:]]*' IN row WITH ''.
      IF strlen( row ) < 12 OR row(1) = '"' OR row(1) = '*'. CONTINUE. ENDIF.
      IF body CS row. found = abap_true. EXIT. ENDIF.
    ENDLOOP.
    cl_abap_unit_assert=>assert_true( found ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->tool_choice exp = zif_llm_client=>tool_choice_auto ).
  ENDMETHOD.
  METHOD implementation_recovers_text.
    DATA(tools) = session->fake->tools.
    session->fake->plan_lookup( at_call = 1 name = 'ZLLM_CHAT_SESSION' intent = 'IMPLEMENTATION' ).
    session->fake->plan_empty( at_call = 2 ).
    cl_abap_unit_assert=>assert_initial( session->send( gc_message ) ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->model_calls exp = 3 ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->attempts[ 3 ]-choice exp = zif_llm_client=>tool_choice_none ).
    DATA(history) = session->get_messages( ).
    cl_abap_unit_assert=>assert_equals( act = lines( history ) exp = 6 ).
    cl_abap_unit_assert=>assert_equals( act = history[ 6 ]-content exp = '根据已有工具结果作答。' ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->tools exp = tools ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->tool_choice exp = zif_llm_client=>tool_choice_auto ).
  ENDMETHOD.
  METHOD fallback_current_object_only.
    " 第一问留下有效源码。第二问只有接口声明，两次没有正文时不得复用上一问的源码。
    session->fake->plan_lookup( at_call = 1 name = 'ZLLM_CHAT_SESSION' intent = 'OVERVIEW' ).
    cl_abap_unit_assert=>assert_initial( session->send( gc_message ) ).
    DATA(before) = session->get_messages( ).
    session->fake->plan_lookup( at_call = 3 name = 'ZIF_LLM_TOOL=>EXECUTE' intent = 'IMPLEMENTATION' ).
    session->fake->plan_empty( at_call = 4 ). session->fake->plan_empty( at_call = 5 ).
    cl_abap_unit_assert=>assert_initial( session->send( gc_message ) ).
    DATA(history) = session->get_messages( ).
    cl_abap_unit_assert=>assert_equals( act = lines( history ) exp = lines( before ) + 4 ).
    DATA(retry) = session->fake->attempts[ 5 ].
    DATA(text) = retry-messages[ 2 ]-content.
    cl_abap_unit_assert=>assert_true( boolc( text CS 'ZIF_LLM_TOOL' AND text NS 'ZLLM_CHAT_SESSION' ) ).
    text = history[ lines( history ) ]-content.
    cl_abap_unit_assert=>assert_true( boolc( text CS 'ZIF_LLM_TOOL' AND text NS 'ZLLM_CHAT_SESSION' AND text NS '第 1–120 行' ) ).
  ENDMETHOD.
  METHOD recovery_http_failure.
    cl_abap_unit_assert=>assert_initial( session->send( gc_message ) ).
    DATA(before) = session->get_messages( ).
    DATA(tools) = session->fake->tools.
    session->fake->plan_lookup( at_call = 2 name = 'ZLLM_CHAT_SESSION' intent = 'OVERVIEW' ).
    session->fake->plan_empty( at_call = 3 ).
    session->fake->fail_call = 4.
    DATA(error) = session->send( gc_message ).
    cl_abap_unit_assert=>assert_true( boolc( error CS '503' ) ).
    cl_abap_unit_assert=>assert_equals( act = session->get_messages( ) exp = before ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->tools exp = tools ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->tool_choice exp = zif_llm_client=>tool_choice_auto ).
    session->fake->plan_lookup( at_call = 5 name = 'ZLLM_CHAT_SESSION' intent = 'OVERVIEW' ).
    cl_abap_unit_assert=>assert_initial( session->send( gc_message ) ).
    DATA(after) = session->get_messages( ).
    cl_abap_unit_assert=>assert_equals( act = lines( after ) exp = lines( before ) + 6 ).
    cl_abap_unit_assert=>assert_equals( act = after[ lines( after ) ]-content exp = '根据这次查到的范围作答。' ).
  ENDMETHOD.
  METHOD implementation_follows_source.
    " 类定义的开头只有声明。第二次模型请求定向读取方法，并检查收到的确实是实现正文。
    DATA(all_tools) = session->fake->tools.
    session->fake->plan_lookup( at_call = 1 name = 'ZCL_AI_REPOSITORY' intent = 'IMPLEMENTATION' ).
    session->fake->plan_call( at_call = 2 name = 'READ_SOURCE' args = NEW zcl_ai_tool_read_source=>ty_input(
      object_type = 'METH' object_name = 'ZCL_AI_REPOSITORY=>GET_OBJECT_INFO' start_line = 1 end_line = 30 max_lines = 30 ) ).
    cl_abap_unit_assert=>assert_initial( session->send( gc_message ) ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->offered_at_call[ 2 ] exp = 'GET_OBJECT_INFO READ_SOURCE' ).
    DATA(history) = session->get_messages( ).
    READ TABLE history WITH KEY tool_call_id = 'model-2-2' INTO DATA(message).
    cl_abap_unit_assert=>assert_subrc( ).
    DATA page TYPE zcl_ai_tool_read_source=>ty_output.
    zcl_llm_common=>from_json( EXPORTING json = message-content CHANGING data = page ).
    cl_abap_unit_assert=>assert_equals( act = page-status exp = 'OK' msg = page-message ).
    cl_abap_unit_assert=>assert_equals( act = page-object_type exp = 'METH' ).
    cl_abap_unit_assert=>assert_true( boolc( to_upper( page-source ) CS 'SPLIT NAME' ) ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->tools exp = all_tools ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->tool_choice exp = zif_llm_client=>tool_choice_auto ).
  ENDMETHOD.
  METHOD mixed_batch_is_preserved.
    " 同轮有另一个工具，即使元数据请求带标记，仍按模型请求执行用户指定的行段。
    session->fake->plan_lookup( at_call = 1 name = 'ZLLM_CHAT_SESSION' intent = 'OVERVIEW' ).
    session->fake->plan_call( at_call = 1 name = 'READ_SOURCE' args = NEW zcl_ai_tool_read_source=>ty_input(
      object_type = 'INCL' object_name = 'ZLLM_CHAT_SESSION' start_line = 8 end_line = 10 max_lines = 3 ) ).
    cl_abap_unit_assert=>assert_initial( session->send( gc_message ) ).
    DATA(history) = session->get_messages( ).
    cl_abap_unit_assert=>assert_equals( act = lines( history[ 2 ]-tool_calls ) exp = 2 ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->summary_calls exp = 0 ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->tool_calls exp = 2 ).
    cl_abap_unit_assert=>assert_equals( act = lines( history ) exp = 5 ).
  ENDMETHOD.
  METHOD later_lookup_stays_ordinary.
    " 后续轮的辅助对象定位仍属于原任务，不再重启源码阅读流程。
    session->fake->plan_lookup( at_call = 1 name = 'ZLLM_CHAT' ).
    session->fake->plan_lookup( at_call = 2 name = 'ZLLM_CHAT_SESSION' intent = 'OVERVIEW' ).
    cl_abap_unit_assert=>assert_initial( session->send( gc_message ) ).
    DATA(history) = session->get_messages( ).
    cl_abap_unit_assert=>assert_equals( act = history[ 3 ]-tool_call_id exp = 'model-1-1' ).
    cl_abap_unit_assert=>assert_equals( act = history[ 5 ]-tool_call_id exp = 'model-2-2' ).
    cl_abap_unit_assert=>assert_equals( act = history[ 6 ]-role exp = zif_llm_client=>role_assistant ).
    cl_abap_unit_assert=>assert_initial( history[ 6 ]-tool_calls ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->summary_calls exp = 0 ).
  ENDMETHOD.
  METHOD declaration_has_no_body.
    session->fake->plan_lookup( at_call = 1 name = 'ZIF_LLM_TOOL=>EXECUTE' intent = 'IMPLEMENTATION' ).
    cl_abap_unit_assert=>assert_initial( session->send( gc_message ) ).
    DATA(history) = session->get_messages( ).
    DATA info TYPE zcl_ai_repository=>ty_info_result.
    zcl_llm_common=>from_json( EXPORTING json = history[ 3 ]-content CHANGING data = info ).
    cl_abap_unit_assert=>assert_equals( act = info-objects[ 1 ]-source_status exp = 'DECLARATION_ONLY' ).
    cl_abap_unit_assert=>assert_equals( act = lines( history ) exp = 4 ).
    cl_abap_unit_assert=>assert_equals( act = session->fake->summary_calls exp = 1 ).
  ENDMETHOD.
  METHOD same_prompt_different_plan.
    " 两次发送相同内容；第二次模型只请求单行，验证上一轮的概览范围已经释放。
    session->fake->plan_lookup( at_call = 1 name = 'ZLLM_CHAT_SESSION' intent = 'OVERVIEW' ).
    cl_abap_unit_assert=>assert_initial( session->send( gc_message ) ).
    session->fake->plan_call( at_call = 3 name = 'READ_SOURCE' args = NEW zcl_ai_tool_read_source=>ty_input(
      object_type = 'INCL' object_name = 'ZLLM_CHAT_SESSION' start_line = 130 end_line = 130 max_lines = 1 ) ).
    cl_abap_unit_assert=>assert_initial( session->send( gc_message ) ).
    DATA(history) = session->get_messages( ).
    READ TABLE history WITH KEY tool_call_id = 'model-3-2' INTO DATA(message).
    cl_abap_unit_assert=>assert_subrc( ).
    DATA page TYPE zcl_ai_tool_read_source=>ty_output.
    zcl_llm_common=>from_json( EXPORTING json = message-content CHANGING data = page ).
    cl_abap_unit_assert=>assert_equals( act = page-start_line exp = 130 ).
    cl_abap_unit_assert=>assert_equals( act = page-returned_lines exp = 1 ).
    cl_abap_unit_assert=>assert_initial( session->fake->summary_calls ).
  ENDMETHOD.
  METHOD implementation_read_budget.
    DATA(all_tools) = session->fake->tools.
    " 连续两问都尝试超限。按与 GUI 相同的历史消息核对每一问的五批，包括系统自动读的首段。
    DO 2 TIMES.
      DATA(question_no) = sy-index.
      DATA(first_call) = session->fake->model_calls + 1.
      session->fake->plan_lookup( at_call = first_call name = 'ZLLM_CHAT_SESSION' intent = 'IMPLEMENTATION' ).
      DO 4 TIMES.
        DATA(turn) = first_call + sy-index.
        DATA(source_line) = sy-index * 120 + 1.
        session->fake->plan_call( at_call = turn name = 'READ_SOURCE' args = NEW zcl_ai_tool_read_source=>ty_input(
          object_type = 'INCL' object_name = 'ZLLM_CHAT_SESSION' start_line = source_line end_line = source_line max_lines = 1 ) ).
      ENDDO.
      " 两个同时请求的工具共用一批。超出预算的下一次模型请求只能返回文字。
      session->fake->plan_lookup( at_call = first_call + 1 name = 'ZLLM_CHAT' ).
      DATA(before) = session->get_messages( ).
      cl_abap_unit_assert=>assert_initial( session->send( gc_message ) ).
      DATA(history) = session->get_messages( ).
      DATA batches TYPE i. DATA requests TYPE i. DATA receipts TYPE i.
      CLEAR: batches, requests, receipts.
      DATA(first_msg) = lines( before ) + 1.
      LOOP AT history INTO DATA(message) FROM first_msg.
        IF message-role = zif_llm_client=>role_tool. ADD 1 TO receipts. ENDIF.
        IF message-role <> zif_llm_client=>role_assistant OR message-tool_calls IS INITIAL. CONTINUE. ENDIF.
        ADD 1 TO batches.
        requests = requests + lines( message-tool_calls ).
      ENDLOOP.
      cl_abap_unit_assert=>assert_equals( act = batches exp = 5 ).
      cl_abap_unit_assert=>assert_equals( act = requests exp = 6 ).
      cl_abap_unit_assert=>assert_equals( act = receipts exp = requests ).
      cl_abap_unit_assert=>assert_equals( act = session->fake->summary_calls exp = question_no ).
      DATA(summary_call) = first_call + 4.
      cl_abap_unit_assert=>assert_equals( act = session->fake->model_calls exp = summary_call ).
      cl_abap_unit_assert=>assert_equals( act = session->fake->attempts[ summary_call ]-choice exp = zif_llm_client=>tool_choice_none ).
      cl_abap_unit_assert=>assert_equals( act = session->fake->tools exp = all_tools ).
    ENDDO.
  ENDMETHOD.
  METHOD overview_reads_targeted_lines.
    " 即使首轮选择了概览，仍可在首段之后根据证据请求定向回读，随后直接回答。
    session->fake->plan_lookup( at_call = 1 name = 'ZLLM_CHAT_SESSION' intent = 'OVERVIEW' ).
    session->fake->plan_call( at_call = 2 name = 'READ_SOURCE' args = NEW zcl_ai_tool_read_source=>ty_input(
      object_type = 'INCL' object_name = 'ZLLM_CHAT_SESSION' start_line = 128 end_line = 129 max_lines = 2 ) ).
    cl_abap_unit_assert=>assert_initial( session->send( gc_message ) ).
    DATA(history) = session->get_messages( ).
    cl_abap_unit_assert=>assert_equals( act = lines( history ) exp = 8 ).
    cl_abap_unit_assert=>assert_equals( act = history[ 7 ]-tool_call_id exp = history[ 6 ]-tool_calls[ 1 ]-id ).
    DATA page TYPE zcl_ai_tool_read_source=>ty_output.
    zcl_llm_common=>from_json( EXPORTING json = history[ 7 ]-content CHANGING data = page ).
    cl_abap_unit_assert=>assert_equals( act = page-start_line exp = 128 ).
    cl_abap_unit_assert=>assert_equals( act = page-returned_lines exp = 2 ).
    cl_abap_unit_assert=>assert_initial( session->fake->summary_calls ).
    cl_abap_unit_assert=>assert_not_initial( history[ 8 ]-content ).
  ENDMETHOD.
  METHOD program_analysis_reads_target.
    " 使用本项目报表返回的真实定位参数，核对实现分析的首段请求。
    session->fake->plan_lookup( at_call = 1 name = 'ZLLM_CHAT' intent = 'IMPLEMENTATION' ).
    cl_abap_unit_assert=>assert_initial( session->send( gc_message ) ).
    DATA(history) = session->get_messages( ).
    DATA: info TYPE zcl_ai_repository=>ty_info_result, args TYPE zcl_ai_tool_read_source=>ty_input, page TYPE zcl_ai_tool_read_source=>ty_output.
    zcl_llm_common=>from_json( EXPORTING json = history[ 3 ]-content CHANGING data = info ).
    zcl_llm_common=>from_json( EXPORTING json = history[ 4 ]-tool_calls[ 1 ]-function-json_response CHANGING data = args ).
    zcl_llm_common=>from_json( EXPORTING json = history[ 5 ]-content CHANGING data = page ).
    DATA(target) = info-objects[ 1 ]-source_target.
    cl_abap_unit_assert=>assert_equals( act = args-object_type exp = 'PROG' ).
    cl_abap_unit_assert=>assert_equals( act = args-object_name exp = target-object_name ).
    cl_abap_unit_assert=>assert_equals( act = args-start_line exp = 1 ).
    cl_abap_unit_assert=>assert_true( boolc( target-max_lines > 120 ) ).
    cl_abap_unit_assert=>assert_equals( act = args-max_lines exp = target-max_lines ).
    cl_abap_unit_assert=>assert_true( boolc( args-end_line = 0 OR args-end_line = target-max_lines ) ).
    cl_abap_unit_assert=>assert_equals( act = page-status exp = 'OK' msg = page-message ).
    cl_abap_unit_assert=>assert_not_initial( page-returned_lines ).
  ENDMETHOD.
ENDCLASS.

 " 复用 DeepSeek 继承的请求生成器，仅组装 JSON，测试不创建 HTTP 连接。
CLASS lcl_schema_probe DEFINITION FINAL FOR TESTING INHERITING FROM zcl_llm_client_base.
  PUBLIC SECTION.
    METHODS render IMPORTING it_tools TYPE zllm_tools iv_choice TYPE string DEFAULT 'auto'
                             it_messages TYPE zllm_msgs OPTIONAL RETURNING VALUE(rv_json) TYPE string.
  PROTECTED SECTION.
    METHODS get_http_client REDEFINITION.
    METHODS set_auth REDEFINITION.
    METHODS get_chat_endpoint REDEFINITION.
ENDCLASS.

CLASS lcl_schema_probe IMPLEMENTATION.
  METHOD render.
    DATA ls_req TYPE zllm_request.
    ls_req-tools = it_tools.
    ls_req-tool_choice = iv_choice.
    ls_req-messages = it_messages.
    CREATE OBJECT ls_req-options TYPE zcl_llm_options.
    tool_parser = create_tool_parser( ).
    rv_json = build_request_json( ls_req ).
  ENDMETHOD.
  METHOD get_http_client.
  ENDMETHOD.
  METHOD set_auth.
  ENDMETHOD.
  METHOD get_chat_endpoint.
  ENDMETHOD.
ENDCLASS.

" 走实际工具注册、模型参数反序列化和消息历史，验证检查结果带回原调用编号。
CLASS ltc_check_syntax_session DEFINITION FINAL FOR TESTING DURATION SHORT RISK LEVEL HARMLESS.
  PRIVATE SECTION.
    METHODS check_via_client FOR TESTING RAISING cx_static_check.
ENDCLASS.

CLASS ltc_check_syntax_session IMPLEMENTATION.
  METHOD check_via_client.
    DATA(session) = NEW lcl_test_session( ).
    cl_abap_unit_assert=>assert_initial( session->initialize( ) ).
    DATA: args TYPE REF TO data, request TYPE zllm_request, output TYPE zcl_ai_syntax_check=>ty_result.
    FIELD-SYMBOLS <input> TYPE any.
    LOOP AT session->fake->tools INTO DATA(adapter).
      DATA(details) = adapter->get_tool_details( ).
      IF details-name = 'CHECK_SYNTAX'. EXIT. ENDIF.
    ENDLOOP.
    cl_abap_unit_assert=>assert_equals( act = details-name exp = 'CHECK_SYNTAX' ).
    CREATE DATA args TYPE HANDLE details-parameters-data_desc.
    ASSIGN args->* TO <input>.
    DATA json TYPE string.
    json = '{"object_type":"CLAS","object_name":"ZCL_AI_SQL_CONTEXT","package_name":"Z001","main_program":"","max_messages":5}'.
    zcl_llm_common=>from_json( EXPORTING json = json CHANGING data = <input> ).
    DATA(call) = adapter->execute( data = args tool_call_id = 'syntax-1' ).
    cl_abap_unit_assert=>assert_equals( act = call-name exp = 'CHECK_SYNTAX' ).
    DATA(chat) = NEW zcl_llm_chat_request( request = request ).
    chat->add_tool_result( adapter ).
    DATA(history) = chat->get_messages( ).
    cl_abap_unit_assert=>assert_equals( act = history[ 1 ]-tool_call_id exp = 'syntax-1' ).
    zcl_llm_common=>from_json( EXPORTING json = history[ 1 ]-content CHANGING data = output ).
    cl_abap_unit_assert=>assert_equals( act = output-status exp = 'PASS' msg = output-message ).
    cl_abap_unit_assert=>assert_true( output-processed ).
    cl_abap_unit_assert=>assert_equals( act = output-checked_object_name exp = 'ZCL_AI_SQL_CONTEXT' ).
  ENDMETHOD.
ENDCLASS.

" 通过会话实际注册的工具执行，参数从模型所见的 JSON 反序列化。
CLASS ltc_registered_ddic DEFINITION FOR TESTING DURATION SHORT RISK LEVEL HARMLESS.
  PRIVATE SECTION.
    DATA tool TYPE REF TO zif_llm_tool.
    DATA registered_tools TYPE zllm_tools.
    METHODS setup.
    METHODS run_query IMPORTING iv_json TYPE string iv_id TYPE string DEFAULT 'ddic-1'
                      RETURNING VALUE(rr_output) TYPE REF TO zcl_ai_tool_read_ddic=>ty_output
                      RAISING cx_static_check.
    METHODS structure_and_field FOR TESTING RAISING cx_static_check.
    METHODS table_definition FOR TESTING RAISING cx_static_check.
    METHODS nested_component FOR TESTING RAISING cx_static_check.
    METHODS invalid_names FOR TESTING RAISING cx_static_check.
    METHODS reference_targets FOR TESTING RAISING cx_static_check.
    METHODS discover_json IMPORTING args_json TYPE string RETURNING VALUE(output) TYPE zcl_ai_enhancement=>ty_find_result RAISING cx_static_check.
    METHODS discover_via_client FOR TESTING RAISING cx_static_check.
    METHODS coverage_via_client FOR TESTING RAISING cx_static_check.
    METHODS reference_via_client FOR TESTING RAISING cx_static_check.
    METHODS hierarchy_via_client FOR TESTING RAISING cx_static_check.
    METHODS phase3_via_client FOR TESTING RAISING cx_static_check.
    METHODS dependency_via_client FOR TESTING RAISING cx_static_check.
    METHODS sql_context_via_client FOR TESTING RAISING cx_static_check.
    METHODS dump_via_client FOR TESTING RAISING cx_static_check.
    METHODS single_interface_read FOR TESTING RAISING cx_static_check.
    METHODS object_info_via_client FOR TESTING RAISING cx_static_check.
    METHODS handle_via_client FOR TESTING RAISING cx_static_check.
    METHODS attachment_via_client FOR TESTING RAISING cx_static_check.
    METHODS strict_request FOR TESTING RAISING cx_static_check.
    METHODS action_evidence_prompt FOR TESTING RAISING cx_static_check.
    METHODS element_and_direct_type FOR TESTING RAISING cx_static_check.
    METHODS currency_and_key FOR TESTING RAISING cx_static_check.
    METHODS domain_values FOR TESTING RAISING cx_static_check.
    METHODS interval_and_messages FOR TESTING RAISING cx_static_check.
    METHODS invalid_combinations FOR TESTING RAISING cx_static_check.
    METHODS advertised_schema FOR TESTING RAISING cx_static_check.
ENDCLASS.

CLASS ltc_registered_ddic IMPLEMENTATION.
  METHOD setup.
    DATA lo_session TYPE REF TO lcl_test_session.
    CREATE OBJECT lo_session.
    cl_abap_unit_assert=>assert_initial( lo_session->initialize( ) ).
    tool = lo_session->fake->ddic_tool.
    registered_tools = lo_session->fake->tools.
    cl_abap_unit_assert=>assert_bound( tool ).
  ENDMETHOD.

  METHOD run_query.
    DATA ls_details TYPE zif_llm_tool=>tool_details.
    DATA lr_input TYPE REF TO data.
    DATA ls_result TYPE zif_llm_tool=>tool_result.
    FIELD-SYMBOLS <input> TYPE any.
    ls_details = tool->get_tool_details( ).
    CREATE DATA lr_input TYPE HANDLE ls_details-parameters-data_desc.
    ASSIGN lr_input->* TO <input>.
    zcl_llm_common=>from_json( EXPORTING json = iv_json CHANGING data = <input> ).
    ls_result = tool->execute( data = lr_input tool_call_id = iv_id ).
    cl_abap_unit_assert=>assert_equals( act = ls_result-name exp = 'READ_DDIC' ).
    cl_abap_unit_assert=>assert_equals( act = ls_result-tool_call_id exp = iv_id ).
    rr_output ?= ls_result-data.
    ls_result = tool->get_result( ).
    cl_abap_unit_assert=>assert_equals( act = ls_result-tool_call_id exp = iv_id ).
    cl_abap_unit_assert=>assert_true( boolc( ls_result-data = rr_output ) ).
  ENDMETHOD.

  METHOD structure_and_field.
    DATA lr_all TYPE REF TO zcl_ai_tool_read_ddic=>ty_output.
    DATA lr_one TYPE REF TO zcl_ai_tool_read_ddic=>ty_output.
    DATA ls_field TYPE zcl_ai_tool_read_ddic=>ty_field.
    lr_all = run_query( '{"object_name":"BAPICUVAL"}' ).
    lr_one = run_query( iv_json = '{"object_name":" bapicuval ","field_name":"charc"}' iv_id = 'ddic-2' ).
    cl_abap_unit_assert=>assert_equals( act = lr_one->status exp = 'OK' ).
    cl_abap_unit_assert=>assert_equals( act = lines( lr_one->fields ) exp = 1 ).
    READ TABLE lr_one->fields INDEX 1 INTO ls_field.
    cl_abap_unit_assert=>assert_equals( act = ls_field-field_name exp = 'CHARC' ).
    cl_abap_unit_assert=>assert_equals( act = ls_field-data_element exp = 'CU_CHARC' ).
    cl_abap_unit_assert=>assert_equals( act = ls_field-domain_name exp = 'CHAR40' ).
    cl_abap_unit_assert=>assert_equals( act = ls_field-data_type exp = 'CHAR' ).
    cl_abap_unit_assert=>assert_equals( act = ls_field-length exp = 40 ).
    cl_abap_unit_assert=>assert_not_initial( ls_field-field_text ).
    " 第二次调用结束后，第一条结果仍然是整份结构。
    cl_abap_unit_assert=>assert_equals( act = lr_all->object_kind exp = 'STRUCTURE' ).
    cl_abap_unit_assert=>assert_true( boolc( lines( lr_all->fields ) > 1 ) ).
  ENDMETHOD.

  METHOD table_definition.
    DATA lr_output TYPE REF TO zcl_ai_tool_read_ddic=>ty_output.
    DATA ls_field TYPE zcl_ai_tool_read_ddic=>ty_field.
    lr_output = run_query( '{"object_name":"VBAP","field_name":"ZMENG"}' ).
    cl_abap_unit_assert=>assert_equals( act = lr_output->status exp = 'OK' ).
    cl_abap_unit_assert=>assert_equals( act = lr_output->object_kind exp = 'TABLE' ).
    READ TABLE lr_output->fields INDEX 1 INTO ls_field.
    cl_abap_unit_assert=>assert_equals( act = ls_field-data_type exp = 'QUAN' ).
    cl_abap_unit_assert=>assert_equals( act = ls_field-decimals exp = 3 ).
  ENDMETHOD.

  METHOD nested_component.
    DATA lr_output TYPE REF TO zcl_ai_tool_read_ddic=>ty_output.
    DATA ls_field TYPE zcl_ai_tool_read_ddic=>ty_field.
    lr_output = run_query( '{"object_name":"ZLLM_RESPONSE","field_name":"CHOICE"}' ).
    READ TABLE lr_output->fields INDEX 1 INTO ls_field.
    cl_abap_unit_assert=>assert_equals( act = ls_field-type_name exp = 'ZLLM_CHOICE' ).
    cl_abap_unit_assert=>assert_initial( ls_field-data_element ).
    lr_output = run_query( '{"object_name":"ZLLM_RESPONSE","field_name":"PROMPT_TOKENS"}' ).
    cl_abap_unit_assert=>assert_equals( act = lr_output->status exp = 'ERROR' ).
    cl_abap_unit_assert=>assert_initial( lr_output->fields ).
  ENDMETHOD.

  METHOD invalid_names.
    DATA lr_output TYPE REF TO zcl_ai_tool_read_ddic=>ty_output.
    lr_output = run_query( '{"object_name":"BAPICUVAL","field_name":"NO_SUCH_FIELD"}' ).
    cl_abap_unit_assert=>assert_equals( act = lr_output->status exp = 'ERROR' ).
    cl_abap_unit_assert=>assert_initial( lr_output->fields ).
    lr_output = run_query( '{"object_name":"Z_NO_DDIC_OBJECT_92765"}' ).
    cl_abap_unit_assert=>assert_equals( act = lr_output->status exp = 'ERROR' ).
    lr_output = run_query( '{"object_name":"VB*"}' ).
    cl_abap_unit_assert=>assert_equals( act = lr_output->status exp = 'ERROR' ).
    lr_output = run_query( '{}' ).
    cl_abap_unit_assert=>assert_equals( act = lr_output->status exp = 'ERROR' ).
  ENDMETHOD.

  METHOD reference_targets.
    DATA lr TYPE REF TO zcl_ai_tool_read_ddic=>ty_output.
    DATA lv_args TYPE string.
    lv_args = '{"object_type":"DTEL","object_name":"/FSCAA/DE_IF_PARTNER",'
      && '"field_name":"","include_fixed_values":false}'.
    lr = run_query( lv_args ).
    cl_abap_unit_assert=>assert_equals( act = lr->status exp = 'OK' ).
    cl_abap_unit_assert=>assert_equals( act = lr->data_element_detail-reference_kind exp = 'INTERFACE' ).
    cl_abap_unit_assert=>assert_equals( act = lr->data_element_detail-reference_name exp = '/FSCAA/IF_PARTNER' ).
    cl_abap_unit_assert=>assert_initial( lr->data_element_detail-domain_name ).
    lv_args = '{"object_type":"DTEL","object_name":"/FSCAA/TYPEREF_OBJECT",'
      && '"field_name":"","include_fixed_values":false}'.
    lr = run_query( lv_args ).
    cl_abap_unit_assert=>assert_equals( act = lr->data_element_detail-reference_kind exp = 'CLASS' ).
    cl_abap_unit_assert=>assert_equals( act = lr->data_element_detail-reference_name exp = '/FSCAA/CL_OBJECT' ).
    cl_abap_unit_assert=>assert_initial( lr->data_element_detail-domain_name ).
    lr = run_query( '{"object_type":"TABL","object_name":"BAPICUVAL","field_name":"","include_fixed_values":false}' ).
    cl_abap_unit_assert=>assert_equals( act = lr->object_kind exp = 'STRUCTURE' ).
    cl_abap_unit_assert=>assert_true( boolc( lines( lr->fields ) > 1 ) ).
  ENDMETHOD.

  METHOD discover_json.
    DATA: adapter TYPE REF TO zif_llm_tool, input TYPE REF TO data, request TYPE zllm_request.
    FIELD-SYMBOLS <args> TYPE any.
    LOOP AT registered_tools INTO adapter.
      DATA(details) = adapter->get_tool_details( ).
      IF details-name = 'FIND_ENHANCEMENT'. EXIT. ENDIF.
    ENDLOOP.
    cl_abap_unit_assert=>assert_equals( act = details-name exp = 'FIND_ENHANCEMENT' ).
    CREATE DATA input TYPE HANDLE details-parameters-data_desc.
    ASSIGN input->* TO <args>.
    zcl_llm_common=>from_json( EXPORTING json = args_json CHANGING data = <args> ).
    adapter->execute( data = input tool_call_id = 'discover-1' ).
    DATA(chat) = NEW zcl_llm_chat_request( request = request ).
    chat->add_tool_result( adapter ).
    DATA(history) = chat->get_messages( ).
    DATA(message) = history[ 1 ].
    cl_abap_unit_assert=>assert_equals( act = message-tool_call_id exp = 'discover-1' ).
    zcl_llm_common=>from_json( EXPORTING json = message-content CHANGING data = output ).
    cl_abap_unit_assert=>assert_equals( act = output-status exp = 'OK' msg = output-message ).
  ENDMETHOD.

  METHOD phase3_via_client.
    DATA: args TYPE REF TO data, request TYPE zllm_request, json TYPE string,
          BEGIN OF decoded, status TYPE string, END OF decoded, count TYPE i.
    FIELD-SYMBOLS <input> TYPE any.
    " 经实际注册的适配器走参数反序列化、执行、历史序列化，核对名称和关联编号。
    LOOP AT registered_tools INTO DATA(adapter).
      DATA(details) = adapter->get_tool_details( ).
      CASE details-name.
        WHEN 'READ_APPLICATION_LOG'. json = '{"object":"BCSWNC","subobject":"TOTAL","date_from":"20210230","date_to":"20210230"}'.
        WHEN 'READ_JOB'. json = '{"job_name":"EXAMPLE","job_count":"X"}'.
        WHEN 'READ_TRANSPORT'. json = '{"request_id":"*"}'.
        WHEN OTHERS. CONTINUE.
      ENDCASE.
      ADD 1 TO count.
      CREATE DATA args TYPE HANDLE details-parameters-data_desc. ASSIGN args->* TO <input>.
      zcl_llm_common=>from_json( EXPORTING json = json CHANGING data = <input> ).
      DATA(id) = |phase3-{ count }|.
      DATA(tool_result) = adapter->execute( data = args tool_call_id = id ).
      cl_abap_unit_assert=>assert_equals( act = tool_result-name exp = details-name ).
      DATA(chat) = NEW zcl_llm_chat_request( request = request ). chat->add_tool_result( adapter ).
      DATA(history) = chat->get_messages( ).
      cl_abap_unit_assert=>assert_equals( act = history[ 1 ]-tool_call_id exp = id ).
      CLEAR decoded. zcl_llm_common=>from_json( EXPORTING json = history[ 1 ]-content CHANGING data = decoded ).
      cl_abap_unit_assert=>assert_equals( act = decoded-status exp = 'INVALID_INPUT' ).
    ENDLOOP.
    cl_abap_unit_assert=>assert_equals( act = count exp = 3 ).
  ENDMETHOD.

  METHOD dependency_via_client.
    DATA: args TYPE REF TO data, request TYPE zllm_request, decoded TYPE zcl_ai_dependency=>ty_result.
    FIELD-SYMBOLS <input> TYPE any.
    LOOP AT registered_tools INTO DATA(adapter).
      DATA(details) = adapter->get_tool_details( ).
      IF details-name = 'ANALYZE_DEPENDENCY'. EXIT. ENDIF.
    ENDLOOP.
    cl_abap_unit_assert=>assert_equals( act = details-name exp = 'ANALYZE_DEPENDENCY' ).
    CREATE DATA args TYPE HANDLE details-parameters-data_desc. ASSIGN args->* TO <input>.
    zcl_llm_common=>from_json( EXPORTING json = '{"object_type":"PROG","object_name":"ZYGY_FUN002","package_name":"$TMP","max_results":100}'
                              CHANGING data = <input> ).
    adapter->execute( data = args tool_call_id = 'dependency-1' ).
    DATA(chat) = NEW zcl_llm_chat_request( request = request ). chat->add_tool_result( adapter ).
    DATA(history) = chat->get_messages( ).
    cl_abap_unit_assert=>assert_equals( act = history[ 1 ]-tool_call_id exp = 'dependency-1' ).
    zcl_llm_common=>from_json( EXPORTING json = history[ 1 ]-content CHANGING data = decoded ).
    cl_abap_unit_assert=>assert_equals( act = decoded-status exp = 'OK' msg = decoded-message ).
    cl_abap_unit_assert=>assert_true( boolc( line_exists( decoded-dependencies[ object_type = 'FUNC' object_name = 'BAPI_SALESORDER_CHANGE' ] ) ) ).
  ENDMETHOD.

  METHOD sql_context_via_client.
    DATA: args TYPE REF TO data, request TYPE zllm_request, json TYPE string,
          decoded TYPE zcl_ai_sql_context=>ty_result.
    FIELD-SYMBOLS <input> TYPE any.
    LOOP AT registered_tools INTO DATA(adapter).
      DATA(details) = adapter->get_tool_details( ).
      IF details-name = 'READ_SQL_CONTEXT'. EXIT. ENDIF.
    ENDLOOP.
    cl_abap_unit_assert=>assert_equals( act = details-name exp = 'READ_SQL_CONTEXT' ).
    CREATE DATA args TYPE HANDLE details-parameters-data_desc.
    ASSIGN args->* TO <input>.

    " 模拟模型在 JOIN 所在物理行请求详情，核对工具结果确实随原调用编号进入会话历史。
    json = '{"mode":"DETAIL","object_type":"PROG","object_name":"ZTEST_AI_DEPENDENCY",'
      && '"package_name":"Z001","line":7,"column":0,"max_results":0}'.
    zcl_llm_common=>from_json( EXPORTING json = json CHANGING data = <input> ).
    DATA(executed) = adapter->execute( data = args tool_call_id = 'sql-1' ).
    cl_abap_unit_assert=>assert_equals( act = executed-name exp = details-name ).
    DATA(chat) = NEW zcl_llm_chat_request( request = request ).
    chat->add_tool_result( adapter ).
    DATA(history) = chat->get_messages( ).
    cl_abap_unit_assert=>assert_equals( act = history[ 1 ]-tool_call_id exp = 'sql-1' ).
    zcl_llm_common=>from_json( EXPORTING json = history[ 1 ]-content CHANGING data = decoded ).
    cl_abap_unit_assert=>assert_equals( act = decoded-status exp = 'OK' msg = decoded-message ).
    cl_abap_unit_assert=>assert_equals( act = decoded-detail-statement-start_line exp = 6 ).
    cl_abap_unit_assert=>assert_equals( act = decoded-detail-statement-end_line exp = 8 ).
    cl_abap_unit_assert=>assert_true( boolc( line_exists( decoded-detail-sources[ table_name = 'MARA' alias = 'M' ] ) ) ).
    cl_abap_unit_assert=>assert_true( boolc( line_exists( decoded-detail-sources[ table_name = 'MAKT' alias = 'T' ] ) ) ).
  ENDMETHOD.

  METHOD dump_via_client.
    DATA: args TYPE REF TO data, request TYPE zllm_request, decoded TYPE zcl_ai_dump_reader=>ty_result.
    FIELD-SYMBOLS <input> TYPE any.
    LOOP AT registered_tools INTO DATA(adapter).
      DATA(details) = adapter->get_tool_details( ).
      IF details-name = 'READ_DUMP'. EXIT. ENDIF.
    ENDLOOP.
    cl_abap_unit_assert=>assert_equals( act = details-name exp = 'READ_DUMP' ).
    CREATE DATA args TYPE HANDLE details-parameters-data_desc. ASSIGN args->* TO <input>.
    " 用已验收样本的日期做 JSON 往返；保留期过后也要与同一条件的核心查询一致。
    zcl_llm_common=>from_json( EXPORTING json = '{"dump_date":"20261124","dump_time":"171342","max_results":1}' CHANGING data = <input> ).
    DATA(expected) = NEW zcl_ai_dump_reader( )->read_dump( VALUE #( dump_date = '20261124' dump_time = '171342' max_results = 1 ) ).
    adapter->execute( data = args tool_call_id = 'dump-1' ).
    DATA(chat) = NEW zcl_llm_chat_request( request = request ).
    chat->add_tool_result( adapter ). DATA(history) = chat->get_messages( ).
    cl_abap_unit_assert=>assert_equals( act = history[ 1 ]-tool_call_id exp = 'dump-1' ).
    zcl_llm_common=>from_json( EXPORTING json = history[ 1 ]-content CHANGING data = decoded ).
    cl_abap_unit_assert=>assert_equals( act = decoded exp = expected ).
    cl_abap_unit_assert=>assert_equals( act = decoded-scope exp = 'CURRENT_USER_CURRENT_CLIENT' ).
  ENDMETHOD.

  METHOD hierarchy_via_client.
    DATA: input TYPE REF TO data, request TYPE zllm_request, decoded TYPE zcl_ai_call_hierarchy=>ty_result.
    FIELD-SYMBOLS <args> TYPE any.
    LOOP AT registered_tools INTO DATA(adapter).
      DATA(details) = adapter->get_tool_details( ).
      IF details-name = 'GET_CALL_HIERARCHY'. EXIT. ENDIF.
    ENDLOOP.
    cl_abap_unit_assert=>assert_equals( act = details-name exp = 'GET_CALL_HIERARCHY' ).
    CREATE DATA input TYPE HANDLE details-parameters-data_desc. ASSIGN input->* TO <args>.
    DATA(json) = `{"object_type":"METH","object_name":"ZCL_AI_TOOL_FIND_REFS=>ZIF_LLM_TOOL~EXECUTE",`
      && `"package_name":"Z001","direction":"OUTGOING","depth":2,"max_results":20}`.
    zcl_llm_common=>from_json( EXPORTING json = json CHANGING data = <args> ).
    adapter->execute( data = input tool_call_id = 'hier-1' ).
    DATA(chat) = NEW zcl_llm_chat_request( request = request ).
    chat->add_tool_result( adapter ). DATA(history) = chat->get_messages( ).
    cl_abap_unit_assert=>assert_equals( act = history[ 1 ]-tool_call_id exp = 'hier-1' ).
    zcl_llm_common=>from_json( EXPORTING json = history[ 1 ]-content CHANGING data = decoded ).
    cl_abap_unit_assert=>assert_equals( act = decoded-status exp = 'OK' ).
    READ TABLE decoded-edges INTO DATA(edge) WITH KEY caller_id = 'METH:ZCL_AI_REFERENCES=>FIND_REFERENCES'
      callee_id = 'METH:ZCL_AI_REPOSITORY=>GET_OBJECT_INFO'.
    cl_abap_unit_assert=>assert_subrc( exp = 0 ). cl_abap_unit_assert=>assert_equals( act = lines( edge-sites ) exp = 2 ).
    cl_abap_unit_assert=>assert_not_initial( edge-sites[ 1 ]-read_source_args-object_name ).
  ENDMETHOD.

  METHOD reference_via_client.
    DATA: adapter TYPE REF TO zif_llm_tool, args TYPE REF TO data, request TYPE zllm_request,
          decoded TYPE zcl_ai_references=>ty_result.
    FIELD-SYMBOLS <input> TYPE any.
    LOOP AT registered_tools INTO adapter.
      DATA(details) = adapter->get_tool_details( ).
      IF details-name = 'FIND_REFERENCES'. EXIT. ENDIF.
    ENDLOOP.
    cl_abap_unit_assert=>assert_equals( act = details-name exp = 'FIND_REFERENCES' ).
    CREATE DATA args TYPE HANDLE details-parameters-data_desc. ASSIGN args->* TO <input>.
    zcl_llm_common=>from_json( EXPORTING json = '{"object_type":"INCL","object_name":"ZLLM_CHAT_SESSION","package_name":"Z001","max_results":1}'
                               CHANGING data = <input> ).
    adapter->execute( data = args tool_call_id = 'refs-1' ).
    DATA(chat) = NEW zcl_llm_chat_request( request = request ).
    chat->add_tool_result( adapter ).
    DATA(history) = chat->get_messages( ).
    DATA(message) = history[ 1 ].
    cl_abap_unit_assert=>assert_equals( act = message-tool_call_id exp = 'refs-1' ).
    zcl_llm_common=>from_json( EXPORTING json = message-content CHANGING data = decoded ).
    cl_abap_unit_assert=>assert_equals( act = decoded-status exp = 'OK' ).
    cl_abap_unit_assert=>assert_true( decoded-coverage-complete ).
    DATA(hit) = decoded-references[ 1 ].
    cl_abap_unit_assert=>assert_equals( act = hit-read_source_args-object_name exp = 'ZLLM_CHAT' ).
    cl_abap_unit_assert=>assert_equals( act = hit-read_source_args-end_line exp = hit-start_line ).
  ENDMETHOD.

  METHOD single_interface_read.
    " 按 GUI 第四项经过两个已注册工具，再验证最终汇总请求的实际 JSON。
    DATA: finder TYPE REF TO zif_llm_tool, reader TYPE REF TO zif_llm_tool,
          input TYPE REF TO zcl_ai_references=>ty_input, args TYPE REF TO zcl_ai_tool_read_source=>ty_input,
          refs TYPE zcl_ai_references=>ty_result, page TYPE zcl_ai_tool_read_source=>ty_output,
          history TYPE zllm_msgs, req TYPE zllm_request, client_config TYPE zllm_clnt_config, provider TYPE zllm_providers.
    LOOP AT registered_tools INTO DATA(adapter).
      DATA(details) = adapter->get_tool_details( ).
      CASE details-name.
        WHEN 'FIND_REFERENCES'. finder = adapter.
        WHEN 'READ_SOURCE'. reader = adapter.
      ENDCASE.
    ENDLOOP.
    cl_abap_unit_assert=>assert_bound( finder ). cl_abap_unit_assert=>assert_bound( reader ).
    CREATE DATA input. input->object_type = 'METH'. input->object_name = 'ZIF_LLM_TOOL=>EXECUTE'.
    input->package_name = 'Z001'. input->max_results = 100.
    finder->execute( data = input tool_call_id = 'lookup' ).
    DATA(chat) = NEW zcl_llm_chat_request( request = req ).
    chat->add_tool_result( finder ). history = chat->get_messages( ).
    zcl_llm_common=>from_json( EXPORTING json = history[ 1 ]-content CHANGING data = refs ).
    READ TABLE refs-references INTO DATA(site) WITH KEY caller_name = 'ZLLM_CHAT_SESSION' binding = 'INTERFACE_DECLARATION'.
    cl_abap_unit_assert=>assert_subrc( exp = 0 msg = 'Missing interface call in the requested Include' ).
    CREATE DATA args. MOVE-CORRESPONDING site-read_source_args TO args->*.
    reader->execute( data = args tool_call_id = 'read-hit' ).
    chat->add_tool_result( reader ). history = chat->get_messages( ).
    zcl_llm_common=>from_json( EXPORTING json = history[ 2 ]-content CHANGING data = page ).
    cl_abap_unit_assert=>assert_equals( act = page-status exp = 'OK' ).
    cl_abap_unit_assert=>assert_equals( act = page-start_line exp = site-start_line ).
    cl_abap_unit_assert=>assert_equals( act = page-end_line exp = site-end_line ).
    cl_abap_unit_assert=>assert_true( boolc( to_upper( page-source ) CS '->EXECUTE(' ) ).
    DATA(probe) = NEW lcl_schema_probe( client_config = client_config provider_config = provider ).
    DATA(json) = probe->render( it_tools = registered_tools iv_choice = zif_llm_client=>tool_choice_none it_messages = history ).
    cl_abap_unit_assert=>assert_false( boolc( json CS '"tools":' ) ).
    cl_abap_unit_assert=>assert_true( boolc( json CS 'read-hit' AND json CS 'INTERFACE_DECLARATION' ) ).
    " 同一个接口方法的客户实现由实现类限定，实际回读验证与声明查引用使用不同的名称。
    args = NEW #( object_type = 'METH' object_name = 'ZCL_AI_TOOL_FIND_REFS=>ZIF_LLM_TOOL~EXECUTE'
                  start_line = 1 end_line = 0 max_lines = 40 ).
    reader->execute( data = args tool_call_id = 'read-implementation' ).
    chat->add_tool_result( reader ). history = chat->get_messages( ).
    CLEAR page.
    zcl_llm_common=>from_json( EXPORTING json = history[ 3 ]-content CHANGING data = page ).
    cl_abap_unit_assert=>assert_equals( act = page-status exp = 'OK' ).
    cl_abap_unit_assert=>assert_true( boolc( to_upper( page-source ) CS '->FIND_REFERENCES(' ) ).
  ENDMETHOD.

  METHOD object_info_via_client.
    DATA: adapter TYPE REF TO zif_llm_tool, input TYPE REF TO data, request TYPE zllm_request,
          decoded TYPE zcl_ai_repository=>ty_info_result.
    FIELD-SYMBOLS <args> TYPE any.
    LOOP AT registered_tools INTO adapter.
      DATA(details) = adapter->get_tool_details( ).
      IF details-name = 'GET_OBJECT_INFO'. EXIT. ENDIF.
    ENDLOOP.
    cl_abap_unit_assert=>assert_equals( act = details-name exp = 'GET_OBJECT_INFO' ).
    CREATE DATA input TYPE HANDLE details-parameters-data_desc.
    ASSIGN input->* TO <args>.
    zcl_llm_common=>from_json( EXPORTING json = '{"object_type":"FUNC","object_name":"EXIT_SAPMM07M_001","package_name":"MB"}' CHANGING data = <args> ).
    adapter->execute( data = input tool_call_id = 'obj-1' ).
    DATA(chat) = NEW zcl_llm_chat_request( request = request ).
    chat->add_tool_result( adapter ).
    DATA(history) = chat->get_messages( ).
    DATA(message) = history[ 1 ].
    cl_abap_unit_assert=>assert_equals( act = message-tool_call_id exp = 'obj-1' ).
    zcl_llm_common=>from_json( EXPORTING json = message-content CHANGING data = decoded ).
    cl_abap_unit_assert=>assert_equals( act = decoded-status exp = 'OK' ).
    DATA(row) = decoded-objects[ 1 ].
    cl_abap_unit_assert=>assert_equals( act = row-owner_type exp = 'FUGS' ).
    cl_abap_unit_assert=>assert_equals( act = row-owner_name exp = 'XMBC' ).
    cl_abap_unit_assert=>assert_equals( act = row-package_name exp = 'MB' ).
    cl_abap_unit_assert=>assert_equals( act = row-physical_include exp = 'LXMBCU02' ).
    cl_abap_unit_assert=>assert_equals( act = row-source_status exp = 'READABLE' ).
    cl_abap_unit_assert=>assert_equals( act = row-source_target-object_type exp = 'FUNC' ).
    cl_abap_unit_assert=>assert_equals( act = row-source_target-object_name exp = 'EXIT_SAPMM07M_001' ).
    " 已有 ABAP 调用方可能直接传入仓库的三字段结构，不经过模型的四字段 schema。
    DATA(legacy_call) = adapter->execute( data = NEW zcl_ai_repository=>ty_info_input(
      object_type = 'FUNC' object_name = 'EXIT_SAPMM07M_001' package_name = 'MB' ) tool_call_id = 'legacy-id' ).
    DATA legacy TYPE REF TO zcl_ai_repository=>ty_info_result.
    legacy ?= legacy_call-data.
    cl_abap_unit_assert=>assert_equals( act = legacy_call-tool_call_id exp = 'legacy-id' ).
    cl_abap_unit_assert=>assert_equals( act = legacy->* exp = decoded ).
    DATA(repo) = NEW zcl_ai_repository( ).
    DATA(page) = repo->read_object( iv_object_type = row-source_target-object_type iv_object_name = row-source_target-object_name
                                    iv_start_line = row-source_target-start_line iv_end_line = 1 iv_max_lines = row-source_target-max_lines ).
    cl_abap_unit_assert=>assert_true( page-success ).
    cl_abap_unit_assert=>assert_equals( act = page-include_name exp = row-physical_include ).
    cl_abap_unit_assert=>assert_true( boolc( to_upper( page-source ) CS 'FUNCTION EXIT_SAPMM07M_001' ) ).
  ENDMETHOD.

  METHOD coverage_via_client.
    DATA(output) = discover_json( '{"anchor_type":"PROG","anchor_name":"ZTEST_AI_ENHANCEMENT","package_name":"Z001","max_results":50}' ).
    DATA(row) = output-coverage[ category = 'USER_EXIT' ].
    cl_abap_unit_assert=>assert_equals( act = row-definition_count exp = 1 ).
    cl_abap_unit_assert=>assert_equals( act = row-call_site_count exp = 3 ).
    cl_abap_unit_assert=>assert_equals( act = row-unresolved_call_count exp = 0 ).
    LOOP AT output-perform_sites INTO DATA(site).
      cl_abap_unit_assert=>assert_equals( act = site-target_info_args-object_name exp = 'ZTEST_AI_ENHANCEMENT' ).
      cl_abap_unit_assert=>assert_equals( act = site-target_info_args-implementation_name exp = site-form_name ).
    ENDLOOP.
    cl_abap_unit_assert=>assert_equals( act = row-returned exp = 4 ).
    cl_abap_unit_assert=>assert_equals( act = row-state exp = 'COMPLETE' ).
  ENDMETHOD.

  METHOD handle_via_client.
    DATA(output) = discover_json( '{"anchor_type":"PROG","anchor_name":"ZTEST_AI_ENHANCEMENT","package_name":"Z001","max_results":50}' ).
    DATA(hit) = output-matches[ info_args-object_type = 'NEW_BADI' info_args-object_name = 'MB_MIGO_BADI' ].
    DATA(get) = hit-sites[ evidence_kind = 'GET_BADI' ].
    DATA(invocation) = hit-sites[ evidence_kind = 'CALL_BADI' ].
    cl_abap_unit_assert=>assert_equals( act = get-handle_name exp = 'LOCAL_BADI' ).
    cl_abap_unit_assert=>assert_true( boolc( get-declaration_line > 0 AND get-declaration_line < get-call_line ) ).
    cl_abap_unit_assert=>assert_equals( act = invocation-declaration_line exp = get-declaration_line ).
    DATA(info) = NEW zcl_ai_enhancement( )->get_enhancement_info( hit-info_args ).
    cl_abap_unit_assert=>assert_equals( act = info-status exp = 'OK' msg = info-message ).
    cl_abap_unit_assert=>assert_equals( act = info-runtime_status exp = 'UNKNOWN' ).
  ENDMETHOD.

  METHOD attachment_via_client.
    DATA(output) = discover_json( '{"anchor_type":"PROG","anchor_name":"ICL_RBP_MASS_CHANGE_PE","package_name":"","max_results":50}' ).
    DATA(sec) = output-options[ name = 'EHP_ICL_RBP_MASS_CHANGE_PE_1' ].
    cl_abap_unit_assert=>assert_equals( act = sec-kind exp = 'ENHANCEMENT-SECTION' ).
    cl_abap_unit_assert=>assert_equals( act = sec-attachment_status exp = 'ATTACHED' ).
    cl_abap_unit_assert=>assert_true( boolc( line_exists( sec-implementations[ name = 'ICL_RBP_PE_ICL_RBP_MASS_2' ] ) ) ).
    DATA(free) = output-options[ name = 'ICL_RBP_MASS_CHANGE_PE_PARAM' ].
    cl_abap_unit_assert=>assert_equals( act = free-attachment_status exp = 'NO_VISIBLE_ACTIVE_IMPLEMENTATION' ).
    cl_abap_unit_assert=>assert_true( free-attachments_complete ).
  ENDMETHOD.

  METHOD discover_via_client.
    DATA(output) = discover_json( '{"anchor_type":"INCL","anchor_name":"MM07MFS9_SEGMENT_HINZUFUEGEN","package_name":"MB","max_results":20}' ).
    DATA(row) = output-coverage[ category = 'CUSTOMER_EXIT' ].
    cl_abap_unit_assert=>assert_true( boolc( row-definition_count > 0 AND row-call_site_count >= row-definition_count ) ).
    DATA(hit) = output-matches[ info_args-object_type = 'CUSTOMER_EXIT' info_args-object_name = 'MBCF0002' ].
    cl_abap_unit_assert=>assert_true( boolc( line_exists( hit-sites[ exit_function = 'EXIT_SAPMM07M_001' ] ) ) ).
  ENDMETHOD.

  METHOD action_evidence_prompt.
    " 用正式会话初始化系统消息，再用 702 请求生成器组装出站 JSON；不会连接到模型。
    TYPES: BEGIN OF ty_message, role TYPE string, content TYPE string, END OF ty_message.
    DATA: BEGIN OF request,
            messages TYPE STANDARD TABLE OF ty_message WITH EMPTY KEY,
          END OF request.
    DATA: config TYPE zllm_clnt_config, provider TYPE zllm_providers.
    DATA(session) = NEW lcl_chat_session( ).
    cl_abap_unit_assert=>assert_initial( session->initialize( ) ).
    DATA(probe) = NEW lcl_schema_probe( client_config = config provider_config = provider ).
    DATA(json) = probe->render( it_tools = registered_tools it_messages = session->get_messages( ) ).
    zcl_llm_common=>from_json( EXPORTING json = json CHANGING data = request ).
    READ TABLE request-messages INTO DATA(message) WITH KEY role = zif_llm_client=>role_system.
    cl_abap_unit_assert=>assert_subrc( ).
    FIND FIRST OCCURRENCE OF '按按钮或业务动作查增强' IN message-content MATCH OFFSET DATA(rule_offset).
    cl_abap_unit_assert=>assert_subrc( ).
    DATA(rule) = message-content+rule_offset.
    DATA(clarify_pos) = find( val = rule sub = '本轮先澄清' ).
    DATA(command_pos) = find( val = rule sub = '功能码' ).
    DATA(branch_pos) = find( val = rule sub = '处理分支' ).
    DATA(site_pos) = find( val = rule sub = '增强调用点' ).
    DATA(impl_pos) = find( val = rule sub = '客户实现' ).
    cl_abap_unit_assert=>assert_true( boolc( clarify_pos >= 0 AND clarify_pos < command_pos AND command_pos < branch_pos
      AND branch_pos < site_pos AND site_pos < impl_pos ) ).
    cl_abap_unit_assert=>assert_true( boolc( find( val = rule sub = '不调用工具' ) > clarify_pos
      AND find( val = rule sub = '不调用工具' ) < command_pos ) ).
    cl_abap_unit_assert=>assert_true( boolc( rule CS 'IF/ELSE' AND rule CS '下一轮优先回读该分支及其转发方法' ) ).
    cl_abap_unit_assert=>assert_true( boolc( rule CS 'object_name=接口名=>方法名' AND rule CS 'object_name=实现类名=>接口名~方法名' ) ).
    cl_abap_unit_assert=>assert_true( boolc( message-content CS '调用位置和行号' ) ).
  ENDMETHOD.

  METHOD strict_request.
    TYPES: BEGIN OF ty_function,
             name TYPE string,
             strict TYPE abap_bool,
             BEGIN OF parameters,
               required TYPE string_table,
             END OF parameters,
           END OF ty_function,
           BEGIN OF ty_tool,
             function TYPE ty_function,
           END OF ty_tool.
    DATA: BEGIN OF ls_request,
            tools TYPE STANDARD TABLE OF ty_tool WITH EMPTY KEY,
          END OF ls_request,
          ls_tool TYPE ty_tool, lo_probe TYPE REF TO lcl_schema_probe,
          ls_client TYPE zllm_clnt_config, ls_provider TYPE zllm_providers,
          lv_expected TYPE string, lv_actual TYPE string, lv_json TYPE string.
    CREATE OBJECT lo_probe EXPORTING client_config = ls_client provider_config = ls_provider.
    lv_json = lo_probe->render( registered_tools ).
    zcl_llm_common=>from_json( EXPORTING json = lv_json CHANGING data = ls_request ).
    cl_abap_unit_assert=>assert_equals( act = lines( ls_request-tools ) exp = 15 ).
    " 逐个按名称校验实际出站工具声明，避免只验证解析器中的属性类型。
    DATA lt_names TYPE string_table.
    APPEND 'FIND_ENHANCEMENT' TO lt_names.
    APPEND 'GET_ENHANCEMENT_INFO' TO lt_names.
    APPEND 'GET_OBJECT_INFO' TO lt_names.
    APPEND 'FIND_REFERENCES' TO lt_names.
    APPEND 'GET_CALL_HIERARCHY' TO lt_names.
    APPEND 'ANALYZE_DEPENDENCY' TO lt_names.
    APPEND 'READ_SQL_CONTEXT' TO lt_names.
    APPEND 'CHECK_SYNTAX' TO lt_names.
    APPEND 'READ_DDIC' TO lt_names.
    APPEND 'READ_DUMP' TO lt_names.
    APPEND 'READ_APPLICATION_LOG' TO lt_names.
    APPEND 'READ_JOB' TO lt_names.
    APPEND 'READ_TRANSPORT' TO lt_names.
    APPEND 'READ_SOURCE' TO lt_names.
    APPEND 'SEARCH_SOURCE' TO lt_names.
    DATA lv_name TYPE string.
    LOOP AT lt_names INTO lv_name.
      CLEAR ls_tool.
      READ TABLE ls_request-tools WITH KEY function-name = lv_name INTO ls_tool.
      cl_abap_unit_assert=>assert_equals( act = ls_tool-function-strict exp = abap_true ).
      CASE lv_name.
        WHEN 'FIND_ENHANCEMENT'.
          lv_expected = 'anchor_name anchor_type max_results package_name'.
        WHEN 'GET_CALL_HIERARCHY'.
          lv_expected = 'depth direction max_results object_name object_type package_name'.
        WHEN 'FIND_REFERENCES' OR 'ANALYZE_DEPENDENCY'.
          lv_expected = 'max_results object_name object_type package_name'.
        WHEN 'READ_SQL_CONTEXT'.
          lv_expected = 'column line max_results mode object_name object_type package_name'.
        WHEN 'CHECK_SYNTAX'.
          lv_expected = 'main_program max_messages object_name object_type package_name'.
        WHEN 'GET_OBJECT_INFO'.
          lv_expected = 'object_name object_type package_name source_intent'.
        WHEN 'GET_ENHANCEMENT_INFO'.
          lv_expected = 'implementation_name object_name object_type'.
        WHEN 'READ_APPLICATION_LOG'.
          lv_expected = 'created_by date_from date_to external_id log_number max_logs max_messages object subobject'.
        WHEN 'READ_JOB'.
          lv_expected = 'job_count job_name max_jobs max_steps'.
        WHEN 'READ_TRANSPORT'.
          lv_expected = 'max_objects max_tasks request_id'.
        WHEN 'READ_DUMP'.
          lv_expected = 'dump_date dump_time max_results'.
        WHEN 'READ_DDIC'.
          lv_expected = 'field_name include_fixed_values object_name object_type'.
        WHEN 'READ_SOURCE'.
          lv_expected = 'end_line max_lines object_name object_type start_line'.
        WHEN 'SEARCH_SOURCE'.
          lv_expected = 'case_sensitive context_after context_before max_results object_type package_name query scope search_mode'.
      ENDCASE.
      SORT ls_tool-function-parameters-required.
      CONCATENATE LINES OF ls_tool-function-parameters-required INTO lv_actual SEPARATED BY space.
      cl_abap_unit_assert=>assert_equals( act = lv_actual exp = lv_expected ).
    ENDLOOP.
  ENDMETHOD.

  METHOD element_and_direct_type.
    DATA lr TYPE REF TO zcl_ai_tool_read_ddic=>ty_output.
    lr = run_query( '{"object_type":" dtel ","object_name":"cu_charc"}' ).
    cl_abap_unit_assert=>assert_equals( act = lr->object_kind exp = 'DATA_ELEMENT' ).
    cl_abap_unit_assert=>assert_equals( act = lr->data_element_detail-domain_name exp = 'CHAR40' ).
    cl_abap_unit_assert=>assert_initial( lr->data_element_detail-reference_kind ).
    cl_abap_unit_assert=>assert_initial( lr->data_element_detail-reference_name ).
    cl_abap_unit_assert=>assert_equals( act = lr->data_element_detail-data_type exp = 'CHAR' ).
    cl_abap_unit_assert=>assert_equals( act = lr->data_element_detail-length exp = 40 ).
    cl_abap_unit_assert=>assert_not_initial( lr->data_element_detail-label_medium ).
    lr = run_query( '{"object_type":"DTEL","object_name":"/CWM/FLAG_BMENGE"}' ).
    cl_abap_unit_assert=>assert_equals( act = lr->status exp = 'OK' ).
    cl_abap_unit_assert=>assert_initial( lr->data_element_detail-domain_name ).
    cl_abap_unit_assert=>assert_equals( act = lr->data_element_detail-data_type exp = 'CHAR' ).
    cl_abap_unit_assert=>assert_equals( act = lr->data_element_detail-length exp = 1 ).
  ENDMETHOD.

  METHOD currency_and_key.
    DATA lr TYPE REF TO zcl_ai_tool_read_ddic=>ty_output.
    DATA ls_field TYPE zcl_ai_tool_read_ddic=>ty_field.
    lr = run_query( '{"object_name":"VBAP","field_name":"NETWR"}' ).
    READ TABLE lr->fields INDEX 1 INTO ls_field.
    cl_abap_unit_assert=>assert_equals( act = ls_field-reference_table exp = 'VBAP' ).
    cl_abap_unit_assert=>assert_equals( act = ls_field-reference_field exp = 'WAERK' ).
    cl_abap_unit_assert=>assert_initial( ls_field-is_key ).
    lr = run_query( '{"object_type":"TABL","object_name":"VBAP","field_name":"POSNR"}' ).
    READ TABLE lr->fields INDEX 1 INTO ls_field.
    cl_abap_unit_assert=>assert_equals( act = ls_field-is_key exp = abap_true ).
  ENDMETHOD.

  METHOD domain_values.
    DATA lr TYPE REF TO zcl_ai_tool_read_ddic=>ty_output.
    DATA ls_value TYPE zcl_ai_repository=>ty_fixed_value.
    lr = run_query( '{"object_type":"DOMA","object_name":"BUKRS"}' ).
    cl_abap_unit_assert=>assert_equals( act = lr->domain_detail-value_table exp = 'T001' ).
    lr = run_query( '{"object_type":"DOMA","object_name":"SHKZG"}' ).
    cl_abap_unit_assert=>assert_equals( act = lr->object_kind exp = 'DOMAIN' ).
    cl_abap_unit_assert=>assert_initial( lr->domain_detail-fixed_values_requested ).
    cl_abap_unit_assert=>assert_initial( lr->domain_detail-fixed_values ).
    lr = run_query( '{"object_type":"DOMA","object_name":"SHKZG","include_fixed_values":true}' ).
    cl_abap_unit_assert=>assert_equals( act = lr->domain_detail-fixed_values_requested exp = abap_true ).
    cl_abap_unit_assert=>assert_equals( act = lines( lr->domain_detail-fixed_values ) exp = 2 ).
    READ TABLE lr->domain_detail-fixed_values INDEX 1 INTO ls_value.
    cl_abap_unit_assert=>assert_equals( act = ls_value-low exp = 'H' ).
    cl_abap_unit_assert=>assert_equals( act = ls_value-kind exp = 'SINGLE' ).
    READ TABLE lr->domain_detail-fixed_values INDEX 2 INTO ls_value.
    cl_abap_unit_assert=>assert_equals( act = ls_value-low exp = 'S' ).
    lr = run_query( '{"object_type":"DOMA","object_name":"CHAR40","include_fixed_values":true}' ).
    cl_abap_unit_assert=>assert_equals( act = lr->domain_detail-fixed_values_requested exp = abap_true ).
    cl_abap_unit_assert=>assert_initial( lr->domain_detail-fixed_values ).
    cl_abap_unit_assert=>assert_equals( act = lr->domain_detail-length exp = 40 ).
  ENDMETHOD.

  METHOD interval_and_messages.
    DATA: lo_request TYPE REF TO zcl_llm_chat_request, ls_req TYPE zllm_request,
          lr TYPE REF TO zcl_ai_tool_read_ddic=>ty_output,
          ls_out TYPE zcl_ai_tool_read_ddic=>ty_output, ls_message TYPE zllm_msg,
          ls_value TYPE zcl_ai_repository=>ty_fixed_value.
    CREATE OBJECT lo_request EXPORTING request = ls_req.
    lr = run_query( iv_json = '{"object_type":"DOMA","object_name":"XFELD","include_fixed_values":true}' iv_id = 'blank' ).
    lo_request->add_tool_result( tool ).
    lr = run_query( iv_json = '{"object_type":"DOMA","object_name":"/BCV/UIF_COLUMN","include_fixed_values":true}' iv_id = 'range' ).
    lo_request->add_tool_result( tool ).
    DATA(lt_history) = lo_request->get_messages( ).
    cl_abap_unit_assert=>assert_equals( act = lines( lt_history ) exp = 2 ).
    READ TABLE lt_history INDEX 1 INTO ls_message.
    cl_abap_unit_assert=>assert_equals( act = ls_message-tool_call_id exp = 'blank' ).
    zcl_llm_common=>from_json( EXPORTING json = ls_message-content CHANGING data = ls_out ).
    cl_abap_unit_assert=>assert_equals( act = lines( ls_out-domain_detail-fixed_values ) exp = 2 ).
    READ TABLE ls_out-domain_detail-fixed_values INDEX 1 INTO ls_value.
    cl_abap_unit_assert=>assert_equals( act = ls_value-low exp = 'X' ).
    READ TABLE ls_out-domain_detail-fixed_values INDEX 2 INTO ls_value.
    cl_abap_unit_assert=>assert_equals( act = ls_value-kind exp = 'SINGLE' ).
    cl_abap_unit_assert=>assert_equals( act = strlen( ls_value-low ) exp = 1 ).
    cl_abap_unit_assert=>assert_equals( act = ls_value-low exp = ` ` ).
    READ TABLE lt_history INDEX 2 INTO ls_message.
    cl_abap_unit_assert=>assert_equals( act = ls_message-tool_call_id exp = 'range' ).
    CLEAR ls_out.
    zcl_llm_common=>from_json( EXPORTING json = ls_message-content CHANGING data = ls_out ).
    READ TABLE ls_out-domain_detail-fixed_values INDEX 1 INTO ls_value.
    cl_abap_unit_assert=>assert_equals( act = ls_value-kind exp = 'INTERVAL' ).
    cl_abap_unit_assert=>assert_equals( act = ls_value-low exp = '01' ).
    cl_abap_unit_assert=>assert_equals( act = ls_value-high exp = '03' ).
  ENDMETHOD.

  METHOD invalid_combinations.
    DATA lr TYPE REF TO zcl_ai_tool_read_ddic=>ty_output.
    lr = run_query( '{"object_type":"DTEL","object_name":"CU_CHARC","field_name":"CHARC"}' ).
    cl_abap_unit_assert=>assert_equals( act = lr->status exp = 'ERROR' ).
    lr = run_query( '{"object_type":"TABL","object_name":"VBAP","include_fixed_values":true}' ).
    cl_abap_unit_assert=>assert_equals( act = lr->status exp = 'ERROR' ).
    lr = run_query( '{"object_type":"XYZ","object_name":"XFELD"}' ).
    cl_abap_unit_assert=>assert_equals( act = lr->status exp = 'ERROR' ).
    lr = run_query( '{"object_type":"DOMA","object_name":"Z_NO_DDIC_OBJECT_92765"}' ).
    cl_abap_unit_assert=>assert_equals( act = lr->status exp = 'ERROR' ).
  ENDMETHOD.

  METHOD advertised_schema.
    DATA lo_parser TYPE REF TO zif_llm_tool_parser.
    DATA ls_details TYPE zif_llm_tool=>tool_details.
    DATA lv_json TYPE string.
    TYPES: BEGIN OF ty_property, type TYPE string, END OF ty_property.
    DATA: BEGIN OF ls_schema,
            BEGIN OF properties,
              object_name TYPE ty_property,
              field_name TYPE ty_property,
              object_type TYPE ty_property,
              include_fixed_values TYPE ty_property,
            END OF properties,
          END OF ls_schema.
    CREATE OBJECT lo_parser TYPE zcl_llm_tool_parser.
    ls_details = tool->get_tool_details( ).
    lv_json = lo_parser->parse( data_desc = ls_details-parameters-data_desc
                                descriptions = ls_details-parameters-descriptions ).
    zcl_llm_common=>from_json( EXPORTING json = lv_json CHANGING data = ls_schema ).
    cl_abap_unit_assert=>assert_equals( act = ls_schema-properties-object_name-type exp = 'string' ).
    cl_abap_unit_assert=>assert_equals( act = ls_schema-properties-field_name-type exp = 'string' ).
    cl_abap_unit_assert=>assert_equals( act = ls_schema-properties-object_type-type exp = 'string' ).
    cl_abap_unit_assert=>assert_equals( act = ls_schema-properties-include_fixed_values-type exp = 'boolean' ).
  ENDMETHOD.
ENDCLASS.
