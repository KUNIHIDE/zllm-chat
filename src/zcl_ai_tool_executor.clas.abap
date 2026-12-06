CLASS zcl_ai_tool_executor DEFINITION PUBLIC FINAL CREATE PRIVATE.
  PUBLIC SECTION.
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
  METHOD resolve.
    CHECK client IS BOUND.
    CHECK zcl_ai_tool_catalog=>can_use( name ) = abap_true.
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
        IF NOT line_exists( gt_audit_names[ table_line = name ] ).
          name = 'UNREGISTERED_TOOL'.
        ELSEIF outcome = 'BLOCK_TOOL_POLICY' AND zcl_ai_tool_catalog=>can_use( name ) = abap_false.
          outcome = 'BLOCK_ACCOUNT_PERMISSION'.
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
