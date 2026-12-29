CLASS zcl_ai_tool_executor DEFINITION PUBLIC FINAL CREATE PRIVATE.
  PUBLIC SECTION.
    " 一题一份，由宿主根据用户明示要求确定。与账号、技能和工具自身的限制取交集。
    TYPES: BEGIN OF ty_scope,
             mode TYPE string,
             allow TYPE string_table,
             deny TYPE string_table,
             object_type TYPE string,
             object_name TYPE string,
             package_name TYPE string,
             tables TYPE string_table,
           END OF ty_scope.
    CLASS-METHODS mentions IMPORTING text TYPE string identifier TYPE string
      RETURNING VALUE(found) TYPE abap_bool.
    CLASS-METHODS scope_valid IMPORTING scope TYPE ty_scope question TYPE string
      RETURNING VALUE(valid) TYPE abap_bool.
    CLASS-METHODS unit_input IMPORTING scope TYPE ty_scope name TYPE string args TYPE REF TO data
      RETURNING VALUE(bound) TYPE REF TO data.
    CLASS-METHODS scope_reason IMPORTING scope TYPE ty_scope name TYPE string
      args TYPE REF TO data OPTIONAL user_sql TYPE string OPTIONAL catalog TYPE abap_bool DEFAULT abap_false
      RETURNING VALUE(reason) TYPE string.
    TYPES: BEGIN OF ty_receipt,
             found TYPE abap_bool,
             message TYPE zllm_msg,
             status TYPE string,
             decision TYPE string,
           END OF ty_receipt.

    CLASS-METHODS resolve IMPORTING name TYPE string client TYPE REF TO zif_llm_client
      approved_tools TYPE zllm_tools RETURNING VALUE(tool) TYPE REF TO zif_llm_tool.
    CLASS-METHODS check_call IMPORTING call TYPE zllm_tool_call client TYPE REF TO zif_llm_client
      approved_tools TYPE zllm_tools skill_reason TYPE string OPTIONAL direct TYPE REF TO zif_llm_tool OPTIONAL
      user_sql TYPE string OPTIONAL table_tool TYPE REF TO zcl_ai_tool_read_table_data OPTIONAL
      EXPORTING approved TYPE REF TO zif_llm_tool reason TYPE string.
    CLASS-METHODS dispatch IMPORTING call TYPE zllm_tool_call client TYPE REF TO zif_llm_client
      approved TYPE REF TO zif_llm_tool direct TYPE REF TO zif_llm_tool OPTIONAL
      user_sql TYPE string OPTIONAL table_tool TYPE REF TO zcl_ai_tool_read_table_data OPTIONAL
      EXPORTING result_data TYPE REF TO data returned TYPE abap_bool.
    CLASS-METHODS inspect_receipt IMPORTING messages TYPE zllm_msgs previous_count TYPE i call TYPE zllm_tool_call
      returned TYPE abap_bool RETURNING VALUE(result) TYPE ty_receipt.
    CLASS-METHODS sql_audit_scope IMPORTING user_sql TYPE string RETURNING VALUE(scope) TYPE string.
    CLASS-METHODS record IMPORTING call TYPE zllm_tool_call decision TYPE string turn_id TYPE string
      resource TYPE string OPTIONAL RETURNING VALUE(saved) TYPE abap_bool.
  PRIVATE SECTION.
    CLASS-DATA gt_audit_names TYPE string_table.
    CLASS-METHODS route_allowed IMPORTING call TYPE zllm_tool_call approved TYPE REF TO zif_llm_tool
      direct TYPE REF TO zif_llm_tool user_sql TYPE string table_tool TYPE REF TO zcl_ai_tool_read_table_data
      RETURNING VALUE(allowed) TYPE abap_bool.
ENDCLASS.

CLASS zcl_ai_tool_executor IMPLEMENTATION.
  METHOD mentions.
    " 仅作标识符逐字核对。名称中的 $、/ 等不参与正则语法。
    CHECK identifier IS NOT INITIAL.
    DATA(upper) = to_upper( text ).
    FIND ALL OCCURRENCES OF identifier IN upper RESULTS DATA(hits).
    LOOP AT hits INTO DATA(hit).
      DATA(left_pos) = hit-offset - 1.
      DATA(right_pos) = hit-offset + hit-length.
      IF left_pos >= 0 AND upper+left_pos(1) CA 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$'. CONTINUE. ENDIF.
      IF right_pos < strlen( upper ) AND upper+right_pos(1) CA 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$'. CONTINUE. ENDIF.
      found = abap_true. RETURN.
    ENDLOOP.
  ENDMETHOD.

  METHOD scope_valid.
    DATA(body) = scope.
    CLEAR body-mode.
    IF scope-mode = 'OPEN'.
      valid = boolc( body IS INITIAL ). RETURN.
    ENDIF.
    CHECK scope-mode = 'LIMIT' AND body IS NOT INITIAL.
    DATA(domains) = scope-allow.
    APPEND LINES OF scope-deny TO domains.
    LOOP AT domains INTO DATA(domain).
      CASE domain.
        WHEN 'SOURCE' OR 'DDIC' OR 'DATA' OR 'RUNTIME' OR 'AUTH' OR 'WEB' OR 'FILE'.
        WHEN OTHERS. RETURN.
      ENDCASE.
      IF line_exists( scope-allow[ table_line = domain ] ) AND line_exists( scope-deny[ table_line = domain ] ).
        RETURN.
      ENDIF.
    ENDLOOP.
    IF scope-object_type = 'FORM'.
      " 与 METH 共用复合名格式。物理单元与例程名必须分别出现在用户提供的范围中。
      SPLIT scope-object_name AT '=>' INTO TABLE DATA(parts).
      CHECK lines( parts ) = 2.
      DATA(physical) = parts[ 1 ]. DATA(routine) = parts[ 2 ].
      CHECK physical IS NOT INITIAL AND strlen( physical ) <= 40 AND physical CO 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$'
        AND routine IS NOT INITIAL AND strlen( routine ) <= 30 AND routine CO 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$%-'
        AND mentions( text = question identifier = physical ) = abap_true
        AND mentions( text = question identifier = routine ) = abap_true
        AND lines( scope-allow ) = 1 AND line_exists( scope-allow[ table_line = 'SOURCE' ] ).
    ELSEIF scope-object_type = 'METH'.
      " 分开给出类与方法时仍逐段核对原问，禁止凭模型补出类名。接口限定名保留原键。
      SPLIT scope-object_name AT '=>' INTO TABLE DATA(method_key).
      CHECK ( question NS '=>' OR mentions( text = question identifier = scope-object_name ) = abap_true )
        AND lines( method_key ) = 2 AND method_key[ 1 ] IS NOT INITIAL AND method_key[ 2 ] IS NOT INITIAL
        AND strlen( method_key[ 1 ] ) <= 30 AND strlen( method_key[ 2 ] ) <= 61
        AND method_key[ 1 ] CO 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$'
        AND method_key[ 2 ] CO 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$~'
        AND mentions( text = question identifier = method_key[ 1 ] ) = abap_true
        AND mentions( text = question identifier = method_key[ 2 ] ) = abap_true.
    ELSEIF scope-object_name IS NOT INITIAL OR scope-object_type IS NOT INITIAL.
      CHECK scope-object_type = 'FUNC' OR scope-object_type = 'PROG' OR scope-object_type = 'INCL'
        OR scope-object_type = 'CLAS' OR scope-object_type = 'INTF' OR scope-object_type = 'METH' OR scope-object_type = 'PROG_TREE'.
      IF scope-object_type = 'PROG_TREE'. CHECK strlen( scope-object_name ) <= 40. ENDIF.
      CHECK strlen( scope-object_name ) <= 92 AND scope-object_name CO 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$=>~'
        AND mentions( text = question identifier = scope-object_name ) = abap_true.
    ENDIF.
    DATA(keys) = scope-tables.
    IF scope-package_name IS NOT INITIAL. APPEND scope-package_name TO keys. ENDIF.
    LOOP AT keys INTO DATA(key).
      IF key IS INITIAL OR strlen( key ) > 30 OR key CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$'
        OR mentions( text = question identifier = key ) = abap_false. RETURN. ENDIF.
    ENDLOOP.
    valid = abap_true.
  ENDMETHOD.

  METHOD unit_input.
    " 进入分派的限制标记由 SAP 写入实参副本。原提案、历史调用和工具 schema 保持原对象键。
    bound = args.
    CHECK scope-mode = 'LIMIT' AND ( scope-object_type = 'FUNC' OR scope-object_type = 'METH' )
      AND ( name = 'GET_CALL_HIERARCHY' OR name = 'TRACE_EXECUTION_PATH' OR name = 'TRACE_DATA_FLOW' ).
    CLEAR bound.
    CHECK args IS BOUND AND cl_abap_typedescr=>describe_by_data_ref( args )->kind = cl_abap_typedescr=>kind_struct.
    ASSIGN args->* TO FIELD-SYMBOL(<raw>).
    ASSIGN COMPONENT 'OBJECT_TYPE' OF STRUCTURE <raw> TO FIELD-SYMBOL(<kind>).
    CHECK sy-subrc = 0 AND to_upper( condense( CONV string( <kind> ) ) ) = scope-object_type.
    CREATE DATA bound LIKE <raw>.
    ASSIGN bound->* TO FIELD-SYMBOL(<copy>).
    <copy> = <raw>.
    ASSIGN COMPONENT 'OBJECT_TYPE' OF STRUCTURE <copy> TO <kind>.
    <kind> = 'UNIT_' && scope-object_type.
  ENDMETHOD.

  METHOD scope_reason.
    " 目录仅作预筛。真正执行时按同一份类型化实参与直接 SQL 的全部来源复核。
    CHECK scope-mode <> 'OPEN'.
    reason = 'USER_SCOPE'.
    CHECK scope-mode = 'LIMIT'.
    IF scope-object_type = 'FORM'.
      CHECK lines( scope-allow ) = 1 AND line_exists( scope-allow[ table_line = 'SOURCE' ] ).
    ENDIF.
    DATA: BEGIN OF input,
            mode TYPE string,
            operation TYPE string,
            object_type TYPE string,
            object_name TYPE string,
            package_name TYPE string,
            table_name TYPE string,
            join_table TYPE string,
            main_program TYPE string,
            physical_include TYPE string,
            direction TYPE string,
            depth TYPE i,
            source_line TYPE i, anchor_line TYPE i, anchor_column TYPE i,
            tool_names TYPE string_table,
          END OF input.
    IF catalog = abap_false AND user_sql IS INITIAL.
      CHECK args IS BOUND AND cl_abap_typedescr=>describe_by_data_ref( args )->kind = cl_abap_typedescr=>kind_struct.
      ASSIGN args->* TO FIELD-SYMBOL(<input>).
      MOVE-CORRESPONDING <input> TO input.
      input-object_name = to_upper( condense( input-object_name ) ).
      input-object_type = to_upper( condense( input-object_type ) ).
      input-package_name = to_upper( condense( input-package_name ) ).
      input-operation = to_upper( condense( input-operation ) ).
      input-mode = to_upper( condense( input-mode ) ).
    ENDIF.
    DATA domain TYPE string.
    CASE name.
      WHEN 'REQUEST_TOOLS'.
        LOOP AT input-tool_names INTO DATA(tool).
          IF tool = name OR scope_reason( scope = scope name = tool catalog = abap_true ) IS NOT INITIAL. RETURN. ENDIF.
        ENDLOOP.
        CLEAR reason. RETURN.
      WHEN 'RESTORE_RECEIPT'.
        " 原文还须由会话按本题唯一且成功的调用编号复核。
        CLEAR reason. RETURN.
      WHEN 'READ_SOURCE' OR 'SEARCH_SOURCE' OR 'FIND_REFERENCES' OR 'GET_CALL_HIERARCHY'
        OR 'ANALYZE_DEPENDENCY' OR 'CHECK_SYNTAX' OR 'GET_ENHANCEMENT_INFO' OR 'FIND_ENHANCEMENT'
        OR 'TRACE_EXECUTION_PATH' OR 'TRACE_DATA_FLOW' OR 'READ_SQL_CONTEXT'.
        domain = 'SOURCE'.
      WHEN 'GET_OBJECT_INFO' OR 'QUERY_ADT'.
        domain = 'SOURCE'.
        IF catalog = abap_true AND scope-object_name IS INITIAL
          AND NOT line_exists( scope-deny[ table_line = 'DDIC' ] )
          AND ( scope-allow IS INITIAL OR line_exists( scope-allow[ table_line = 'DDIC' ] ) ).
          CLEAR reason. RETURN.
        ENDIF.
        IF input-object_type = 'TABL' OR input-object_type = 'DOMA' OR input-object_type = 'DTEL'.
          domain = 'DDIC'.
        ENDIF.
        IF catalog = abap_false AND ( input-object_type IS INITIAL OR input-object_name CS '*' )
            AND ( name = 'GET_OBJECT_INFO' OR input-operation = 'OBJECT_INFO' OR input-operation = 'OBJECT_SEARCH' ).
          " 自动推断类型或模糊检索可能返回源码和字典两类对象。
          CHECK NOT line_exists( scope-deny[ table_line = 'DDIC' ] )
            AND ( scope-allow IS INITIAL OR line_exists( scope-allow[ table_line = 'DDIC' ] ) ).
        ENDIF.
        IF name = 'QUERY_ADT' AND catalog = abap_false.
          CASE input-operation.
            WHEN 'OBJECT_INFO' OR 'OBJECT_STRUCTURE' OR 'INCLUDE_CONTEXT' OR 'ACTIVE_SOURCE' OR 'CAPABILITIES'.
            WHEN 'OBJECT_SEARCH' OR 'PACKAGE_CONTENTS' OR 'MESSAGE_TEXT' OR 'PROGRAM_TEXT' OR 'SCREEN_DETAILS' OR 'GUI_STATUS'.
              IF scope-allow IS NOT INITIAL AND NOT line_exists( scope-allow[ table_line = 'DDIC' ] ). RETURN. ENDIF.
              IF line_exists( scope-deny[ table_line = 'DDIC' ] ). RETURN. ENDIF.
            WHEN OTHERS. RETURN.
          ENDCASE.
        ENDIF.
      WHEN 'READ_DDIC'. domain = 'DDIC'.
      WHEN 'REPLAY_SQL'.
        IF catalog = abap_true OR input-mode IS INITIAL OR input-mode = 'PLAN' OR input-mode = 'TRACE'.
          domain = 'SOURCE'.
        ELSE.
          domain = 'DATA'.
        ENDIF.
      WHEN 'READ_TABLE_DATA' OR 'READ_PO_IV'. domain = 'DATA'.
      WHEN 'READ_BUSINESS_TEXT'.
        domain = 'DATA'.
        IF catalog = abap_false.
          ASSIGN COMPONENT 'SOURCE' OF STRUCTURE <input> TO FIELD-SYMBOL(<origin>).
          CHECK sy-subrc = 0.
          CASE to_upper( condense( CONV string( <origin> ) ) ).
            WHEN 'SALES_ORDER' OR 'PURCHASE_ORDER' OR 'PRODUCTION_ORDER' OR 'SAP_TEXT'.
            WHEN OTHERS.
              CHECK NOT line_exists( scope-deny[ table_line = 'RUNTIME' ] )
                AND ( scope-allow IS INITIAL OR line_exists( scope-allow[ table_line = 'RUNTIME' ] ) ).
          ENDCASE.
        ENDIF.
      WHEN 'READ_JOB' OR 'READ_DUMP' OR 'READ_TRANSPORT' OR 'READ_APPLICATION_LOG'. domain = 'RUNTIME'.
      WHEN 'READ_USER_AUTH_OBJECTS' OR 'READ_ORG_AUTHORIZATIONS'. domain = 'AUTH'.
      WHEN 'SEARCH_SAP_DOCS' OR 'READ_FENGINFO'. domain = 'WEB'.
      WHEN 'GENERATE_FILE'. domain = 'FILE'.
      WHEN OTHERS. RETURN.
    ENDCASE.
    CHECK NOT line_exists( scope-deny[ table_line = domain ] )
      AND ( scope-allow IS INITIAL OR line_exists( scope-allow[ table_line = domain ] ) ).
    " SQL 计划及回放均会解析活动字典，语句位置清单只需源码。按实际返回的资料核对范围。
    IF name = 'REPLAY_SQL' OR ( name = 'READ_SQL_CONTEXT' AND input-mode = 'DETAIL' ).
      CHECK NOT line_exists( scope-deny[ table_line = 'DDIC' ] )
        AND ( scope-allow IS INITIAL OR line_exists( scope-allow[ table_line = 'DDIC' ] ) ).
    ENDIF.
    IF domain = 'DATA' AND ( name = 'REPLAY_SQL' OR ( name = 'READ_TABLE_DATA' AND input-mode = 'SOURCE_SELECT' ) ).
      " 根据程序取数还要看源码，不能经查询入口绕过限定的源码范围。
      CHECK NOT line_exists( scope-deny[ table_line = 'SOURCE' ] )
        AND ( scope-allow IS INITIAL OR line_exists( scope-allow[ table_line = 'SOURCE' ] ) )
        AND scope-object_name IS INITIAL AND scope-package_name IS INITIAL.
    ENDIF.
    IF domain = 'DDIC' AND catalog = abap_false AND scope-package_name IS NOT INITIAL.
      reason = 'USER_SCOPE_PACKAGE'.
      CHECK input-package_name = scope-package_name.
    ENDIF.
    IF domain = 'DATA' AND scope-tables IS NOT INITIAL.
      reason = 'USER_SCOPE_TABLE'.
      CHECK name = 'READ_TABLE_DATA'.
      IF user_sql IS NOT INITIAL.
        DATA(plan) = zcl_ai_table_select=>parse( user_sql ).
        CHECK plan-status = 'OK' AND plan-sources IS NOT INITIAL.
        IF plan-filters IS INITIAL AND plan-ordering IS INITIAL.
          DATA(unfiltered) = CONV string( plan-sources[ 1 ]-table_name ).
        ENDIF.
        LOOP AT plan-sources INTO DATA(source).
          IF NOT line_exists( scope-tables[ table_line = source-table_name ] ). RETURN. ENDIF.
        ENDLOOP.
        LOOP AT plan-subqueries INTO DATA(subquery).
          IF NOT line_exists( scope-tables[ table_line = subquery-table_name ] ). RETURN. ENDIF.
        ENDLOOP.
      ELSEIF catalog = abap_false.
        DATA(primary_name) = to_upper( condense( input-table_name ) ).
        DATA(join_name) = to_upper( condense( input-join_table ) ).
        CHECK input-mode IS INITIAL OR input-mode = 'PREVIEW' OR input-mode = 'FILTERED_READ'.
        ASSIGN COMPONENT 'FILTERS' OF STRUCTURE <input> TO FIELD-SYMBOL(<filters>).
        IF sy-subrc <> 0 OR <filters> IS INITIAL. unfiltered = primary_name. ENDIF.
        CHECK line_exists( scope-tables[ table_line = primary_name ] )
          AND ( join_name IS INITIAL OR line_exists( scope-tables[ table_line = join_name ] ) ).
      ENDIF.
      IF unfiltered IS NOT INITIAL.
        " 簇表无条件预览可能借另一张表取驱动键。限表时只接受能独立完成的读法。
        DATA db_kind TYPE dd02l-tabclass.
        SELECT SINGLE tabclass FROM dd02l INTO db_kind
          WHERE tabname = unfiltered AND as4local = 'A' AND as4vers = '0000'.
        CHECK sy-subrc = 0 AND db_kind <> 'CLUSTER' AND db_kind <> 'POOL'.
      ENDIF.
    ENDIF.
    IF domain = 'SOURCE' AND scope-object_name IS NOT INITIAL.
      reason = 'USER_SCOPE_OBJECT'.
      IF scope-object_type = 'FORM'.
        " 只有显式支持单例程窗口的实现可用。入口参数不允许切换到普通宿主或其他绑定。
        CHECK name = 'READ_SOURCE' OR name = 'TRACE_DATA_FLOW' OR name = 'TRACE_EXECUTION_PATH' OR name = 'GET_CALL_HIERARCHY'.
        CHECK scope-object_name CS '=>'.
        IF catalog = abap_false.
          CHECK input-object_type = 'FORM' AND input-object_name = scope-object_name.
          IF name = 'GET_CALL_HIERARCHY'.
            CHECK ( input-direction IS INITIAL OR to_upper( condense( input-direction ) ) = 'OUTGOING' )
              AND input-depth BETWEEN 0 AND 1 AND input-main_program IS INITIAL AND input-physical_include IS INITIAL
              AND input-package_name IS INITIAL AND input-source_line = 0.
          ENDIF.
          IF scope-package_name IS NOT INITIAL.
            reason = 'USER_SCOPE_PACKAGE'.
            SPLIT scope-object_name AT '=>' INTO DATA(unit_name) DATA(routine_name).
            DATA unit_kind TYPE trdir-subc.
            SELECT SINGLE subc FROM trdir INTO unit_kind WHERE name = unit_name.
            CHECK sy-subrc = 0.
            DATA(owner) = NEW zcl_ai_repository( )->get_object_info( VALUE #(
              object_name = unit_name object_type = COND #( WHEN unit_kind = 'I' THEN 'INCL' ELSE 'PROG' )
              package_name = scope-package_name ) ).
            CHECK owner-status = 'OK' AND lines( owner-objects ) = 1 AND owner-objects[ 1 ]-package_name = scope-package_name.
          ENDIF.
        ENDIF.
        CLEAR reason. RETURN.
      ENDIF.
      IF ( scope-object_type = 'FUNC' OR scope-object_type = 'METH' ) AND
         ( name = 'GET_CALL_HIERARCHY' OR name = 'TRACE_EXECUTION_PATH' OR name = 'TRACE_DATA_FLOW' ).
        " 只允许同一准确逻辑键，不接受替换为宿主、邻接例程、反查或多层展开。
        IF catalog = abap_false.
          DATA(unit_type) = 'UNIT_' && scope-object_type.
          CHECK input-object_type = unit_type AND input-object_name = scope-object_name
            AND input-main_program IS INITIAL AND input-physical_include IS INITIAL AND input-source_line = 0.
          IF name = 'GET_CALL_HIERARCHY'.
            CHECK ( input-direction IS INITIAL OR to_upper( condense( input-direction ) ) = 'OUTGOING' )
              AND input-depth BETWEEN 0 AND 1.
          ENDIF.
          IF scope-package_name IS NOT INITIAL.
            reason = 'USER_SCOPE_PACKAGE'.
            CHECK input-package_name = scope-package_name.
          ENDIF.
          reason = 'USER_SCOPE_OBJECT'.
          CHECK input-anchor_line >= 0 AND input-anchor_column >= 0 AND ( input-anchor_line > 0 OR input-anchor_column = 0 ).
          DATA(window) = zcl_ai_call_hierarchy=>procedure_window( kind = scope-object_type
            name = scope-object_name package_name = input-package_name ).
          CHECK window-first > 0 AND ( input-anchor_line = 0 OR input-anchor_line BETWEEN window-first AND window-last ).
          IF input-anchor_column > 0.
            DATA(local_row) = input-anchor_line - window-page-physical_start_line + 1.
            CHECK local_row BETWEEN 1 AND lines( window-doc-source )
              AND strlen( window-doc-source[ local_row ] ) >= input-anchor_column.
          ENDIF.
        ENDIF.
        CLEAR reason. RETURN.
      ENDIF.
      " 按指定源码单元或明确的主程序树核对，不能扩展到调用方或其他宿主。
      " 单个物理源码单元允许静态 SQL 结构和计划。跟踪下游、回放取数、跨对象都不在这里放行。
      IF ( name = 'READ_SQL_CONTEXT' OR name = 'REPLAY_SQL' ) AND scope-package_name IS INITIAL.
        CHECK scope-object_type = 'PROG' OR scope-object_type = 'INCL' OR scope-object_type = 'METH'.
        IF catalog = abap_false.
          CHECK input-object_name = scope-object_name AND input-object_type = scope-object_type.
          CHECK name = 'READ_SQL_CONTEXT' OR input-mode IS INITIAL OR input-mode = 'PLAN'.
        ENDIF.
        CLEAR reason. RETURN.
      ENDIF.
      IF name = 'SEARCH_SOURCE'.
        " 主程序锚点默认展开 Include。只有用户允许整棵树才能这样做。
        CHECK scope-object_type = 'INCL' OR scope-object_type = 'PROG' OR scope-object_type = 'PROG_TREE'.
        IF catalog = abap_false.
          DATA(main) = to_upper( condense( input-main_program ) ).
          DATA(physical) = to_upper( condense( input-physical_include ) ).
          CASE scope-object_type.
            WHEN 'INCL'.
              " 仓储层按物理 Include 精确取一个对象，同时提供宿主时还会校验归属。
              CHECK physical = scope-object_name.
            WHEN 'PROG'.
              CHECK main = scope-object_name AND physical IS INITIAL AND input-object_type = 'PROG'.
            WHEN 'PROG_TREE'.
              CHECK main = scope-object_name.
          ENDCASE.
        ENDIF.
      ELSE.
        CHECK name = 'READ_SOURCE' OR name = 'GET_OBJECT_INFO' OR name = 'QUERY_ADT'.
        IF catalog = abap_false.
          IF scope-object_type = 'PROG_TREE'.
            IF input-object_type = 'INCL' AND name = 'READ_SOURCE'.
              CHECK input-object_name IS NOT INITIAL AND strlen( input-object_name ) <= 40 AND strlen( scope-object_name ) <= 40.
              CHECK zcl_ai_repository=>may_read_program( CONV #( scope-object_name ) ) = abap_true.
              " 同仓储层限定物理包含关系，正文仍由 READ_SOURCE 核对实际对象和包。
              DATA member TYPE progname.
              SELECT SINGLE p~name INTO member FROM d010inc AS d INNER JOIN trdir AS p ON p~name = d~include
                WHERE d~master = scope-object_name AND d~include = input-object_name AND p~subc = 'I'.
              CHECK sy-subrc = 0.
            ELSE.
              CHECK input-object_type = 'PROG' AND input-object_name = scope-object_name.
            ENDIF.
          ELSE.
            CHECK input-object_name = scope-object_name AND input-object_type = scope-object_type.
          ENDIF.
          CHECK name <> 'QUERY_ADT' OR input-operation = 'ACTIVE_SOURCE' OR input-operation = 'OBJECT_INFO'.
        ENDIF.
      ENDIF.
    ENDIF.
    IF domain = 'SOURCE' AND scope-package_name IS NOT INITIAL.
      reason = 'USER_SCOPE_PACKAGE'.
      CHECK name = 'READ_SOURCE' OR name = 'GET_OBJECT_INFO' OR name = 'QUERY_ADT'
        OR name = 'SEARCH_SOURCE' OR name = 'FIND_ENHANCEMENT' OR name = 'GET_ENHANCEMENT_INFO'.
      IF catalog = abap_false.
        IF name = 'READ_SOURCE'.
          DATA(repo) = NEW zcl_ai_repository( ).
          DATA(info) = repo->get_object_info( VALUE #( object_type = input-object_type
            object_name = input-object_name package_name = scope-package_name ) ).
          CHECK info-status = 'OK' AND lines( info-objects ) = 1 AND info-objects[ 1 ]-package_name = scope-package_name.
        ELSE.
          CHECK input-package_name = scope-package_name.
          CHECK name <> 'GET_ENHANCEMENT_INFO' OR input-object_type = 'USER_EXIT'.
          CHECK name <> 'QUERY_ADT' OR input-operation = 'OBJECT_INFO' OR input-operation = 'PACKAGE_CONTENTS'.
        ENDIF.
      ENDIF.
    ENDIF.
    CLEAR reason.
  ENDMETHOD.

  METHOD resolve.
    CHECK client IS BOUND.
    DATA(registered) = client->get_tools( ).
    LOOP AT registered INTO DATA(candidate).
      IF candidate IS NOT BOUND. CONTINUE. ENDIF.
      DATA(details) = candidate->get_tool_details( ).
      IF details-name = name.
        IF tool IS BOUND OR NOT line_exists( approved_tools[ table_line = candidate ] ).
          CLEAR tool.
          RETURN.
        ENDIF.
        tool = candidate.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD check_call.
    CLEAR approved.
    reason = skill_reason.
    CHECK reason IS INITIAL.
    approved = resolve( name = call-function-name client = client approved_tools = approved_tools ).
    IF route_allowed( call = call approved = approved direct = direct user_sql = user_sql table_tool = table_tool ) = abap_false.
      CLEAR approved.
      reason = 'TOOL_POLICY'.
    ENDIF.
  ENDMETHOD.

  METHOD route_allowed.
    CHECK approved IS BOUND AND ( direct IS NOT BOUND OR direct = approved ).
    CHECK zcl_ai_tool_catalog=>available( CONV string( call-function-name ) ) = abap_true.
    IF user_sql IS NOT INITIAL.
      CHECK call-function-name = zcl_ai_tool_read_table_data=>gc_name AND table_tool IS BOUND AND direct = table_tool.
    ENDIF.
    allowed = abap_true.
  ENDMETHOD.

  METHOD dispatch.
    CLEAR: result_data, returned.
    CHECK client IS BOUND.
    CHECK route_allowed( call = call approved = approved direct = direct user_sql = user_sql table_tool = table_tool ) = abap_true.
    TRY.
        IF direct IS BOUND.
          DATA tool_result TYPE zif_llm_tool=>tool_result.
          IF user_sql IS NOT INITIAL.
            " 只有宿主原样提交的用户 SQL 才使用显式 SQL 入口。
            tool_result = table_tool->execute_user_select( sql = user_sql tool_call_id = call-id ).
          ELSE.
            tool_result = direct->execute( data = call-function-arguments tool_call_id = call-id ).
          ENDIF.
          CHECK tool_result-tool_call_id = call-id AND tool_result-name = call-function-name AND tool_result-data IS BOUND.
          client->add_tool_result( direct ).
          result_data = tool_result-data.
        ELSE.
          " 模型路径通过同一客户端执行，保留客户端的待处理调用和回执顺序。
          client->execute_tool( call-id ).
        ENDIF.
        returned = abap_true.
      CATCH cx_root.
        CLEAR: result_data, returned.
    ENDTRY.
  ENDMETHOD.

  METHOD inspect_receipt.
    result-status = 'EXECUTION_ERROR'.
    IF returned = abap_true.
      result-status = 'RETURNED'.
      READ TABLE messages INDEX lines( messages ) INTO result-message.
      result-found = boolc( sy-subrc = 0 AND lines( messages ) > previous_count
        AND result-message-role = zif_llm_client=>role_tool AND result-message-tool_call_id = call-id
        AND ( result-message-name IS INITIAL OR result-message-name = call-function-name ) ).
      IF result-found = abap_true.
        DATA: BEGIN OF receipt, status TYPE string, END OF receipt.
        TRY.
            zcl_llm_common=>from_json( EXPORTING json = result-message-content CHANGING data = receipt ).
            IF receipt-status IS NOT INITIAL. result-status = receipt-status. ENDIF.
          CATCH cx_root.
            " 工具回执不一定采用带状态字段的结构。
        ENDTRY.
      ENDIF.
    ENDIF.
    result-decision = CONV string( 'CALL_RETURNED' ).
    CASE result-status.
      WHEN 'OK'. result-decision = 'CALL_OK'.
      WHEN 'NO_AUTHORITY' OR 'AUTHORIZATION_DENIED'. result-decision = 'CALL_RESOURCE_DENIED'.
      WHEN 'PROTECTED_TABLE' OR 'ROW_SCOPE_UNSUPPORTED'. result-decision = 'CALL_POLICY_DENIED'.
      WHEN 'PARTIAL_CONFIGURATION'. result-decision = 'CALL_PARTIAL'.
      WHEN 'NOT_FOUND_OR_NOT_VISIBLE'. result-decision = 'CALL_NOT_FOUND_OR_NOT_VISIBLE'.
      WHEN 'NOT_FOUND' OR 'NO_ROWS' OR 'NO_ASSIGNED_OBJECT'. result-decision = 'CALL_NO_MATCH'.
      WHEN 'AUTH_CHECK_UNAVAILABLE' OR 'AUTH_NOT_CONFIGURED'. result-decision = 'CALL_AUTH_UNAVAILABLE'.
      WHEN 'EXECUTION_ERROR'. result-decision = 'CALL_ERROR'.
      WHEN 'AUDIT_UNAVAILABLE'. result-decision = 'CALL_AUDIT_UNAVAILABLE'.
    ENDCASE.
    IF result-status = 'RETURNED' AND result-found <> abap_true. result-decision = 'CALL_RECEIPT_MISSING'. ENDIF.
  ENDMETHOD.

  METHOD sql_audit_scope.
    CHECK user_sql IS NOT INITIAL.
    " 只审计解析成功的语句数据源，原 SQL 和绑定值不落审计。
    DATA(plan) = zcl_ai_table_select=>parse( user_sql ).
    CHECK plan-status = 'OK'.
    LOOP AT plan-sources INTO DATA(source). scope = scope && |FROM={ source-table_name }/|. ENDLOOP.
    LOOP AT plan-subqueries INTO DATA(subquery). scope = scope && |SUB={ subquery-table_name }/|. ENDLOOP.
  ENDMETHOD.

  METHOD record.
    TRY.
        IF gt_audit_names IS INITIAL. gt_audit_names = zcl_ai_tool_catalog=>names( ). ENDIF.
        DATA(name) = CONV string( call-function-name ).
        DATA(outcome) = decision.
        IF name <> zcl_ai_tool_catalog=>gc_request_tool AND name <> 'RESTORE_RECEIPT' AND NOT line_exists( gt_audit_names[ table_line = name ] ).
          name = 'UNREGISTERED_TOOL'.
        ENDIF.
        IF strlen( outcome ) > 40. outcome = outcome(40). ENDIF.
        DATA(scope) = resource.
        IF scope IS INITIAL AND call-function-arguments IS BOUND AND name <> 'UNREGISTERED_TOOL'
           AND cl_abap_typedescr=>describe_by_data_ref( call-function-arguments )->kind = cl_abap_typedescr=>kind_struct.
          " 只从类型化参数提取资源键，不序列化或保存筛选值、提示词、回执与 SQL 正文。
          DATA keys TYPE string_table.
          IF name = 'READ_USER_AUTH_OBJECTS'.
            keys = VALUE #( ( `OBJECT_NAME` ) ).
          ELSE.
            keys = VALUE #( ( `OBJECT_NAME` ) ( `ANCHOR_NAME` ) ( `PACKAGE_NAME` )
              ( `TABLE_NAME` ) ( `JOIN_TABLE` ) ( `DOCUMENT_NUMBER` ) ( `ITEM_NUMBER` )
              ( `TEXT_OBJECT` ) ( `TEXT_NAME` ) ( `JOB_NAME` ) ( `JOB_COUNT` ) ( `LOG_NUMBER` ) ).
          ENDIF.
          ASSIGN call-function-arguments->* TO FIELD-SYMBOL(<args>).
          DATA part_type TYPE c LENGTH 1.
          LOOP AT keys INTO DATA(key).
            ASSIGN COMPONENT key OF STRUCTURE <args> TO FIELD-SYMBOL(<part>).
            IF sy-subrc <> 0 OR <part> IS INITIAL. CONTINUE. ENDIF.
            DESCRIBE FIELD <part> TYPE part_type.
            IF part_type <> 'C' AND part_type <> 'g' AND part_type <> 'N'. CONTINUE. ENDIF.
            DATA(value) = to_upper( condense( CONV string( <part> ) ) ).
            FIND REGEX '^[A-Z0-9_./~=>-]{1,80}$' IN value.
            IF sy-subrc <> 0. CONTINUE. ENDIF.
            IF name = 'READ_USER_AUTH_OBJECTS'.
              IF strlen( value ) <= 10 AND value CO 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/'.
                scope = value.
              ENDIF.
            ELSE.
              scope = scope && |{ key }={ value }/|.
            ENDIF.
          ENDLOOP.
        ENDIF.
        saved = zcl_ai_access_audit=>record( tool_name = name resource = scope decision = outcome
          request_id = CONV string( call-id ) turn_id = turn_id ).
      CATCH cx_root.
        CLEAR saved.
    ENDTRY.
  ENDMETHOD.
ENDCLASS.
