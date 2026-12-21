CLASS zcl_ai_tool_catalog DEFINITION PUBLIC FINAL CREATE PRIVATE.
  PUBLIC SECTION.
    INTERFACES zif_llm_tool.
    CONSTANTS gc_request_tool TYPE string VALUE 'REQUEST_TOOLS'.
    TYPES: BEGIN OF ty_managed,
             name TYPE zai_reuse_appr-tool_name,
             revision TYPE zai_reuse_appr-revision,
             tool TYPE REF TO zif_llm_tool,
           END OF ty_managed,
           ty_managed_list TYPE SORTED TABLE OF ty_managed WITH UNIQUE KEY name.
    CLASS-METHODS is_admin RETURNING VALUE(result) TYPE abap_bool.
    CLASS-METHODS create RETURNING VALUE(result) TYPE zllm_tools.
    CLASS-METHODS names RETURNING VALUE(result) TYPE string_table.
    CLASS-METHODS managed RETURNING VALUE(result) TYPE ty_managed_list.
    CLASS-METHODS available IMPORTING name TYPE string RETURNING VALUE(allowed) TYPE abap_bool.
    CLASS-METHODS for_trial IMPORTING name TYPE string RETURNING VALUE(tool) TYPE REF TO zif_llm_tool.
    CLASS-METHODS create_request_tool RETURNING VALUE(result) TYPE REF TO zcl_ai_tool_catalog.
    METHODS configure_request_tool IMPORTING available TYPE zllm_tools.
    METHODS requested_tools IMPORTING call_id TYPE string RETURNING VALUE(result) TYPE string_table.
  PRIVATE SECTION.
    TYPES: BEGIN OF ty_request,
             tool_names TYPE string_table,
           END OF ty_request,
           BEGIN OF ty_response,
             status TYPE string,
             message TYPE string,
             loaded_tools TYPE string_table,
           END OF ty_response.
    DATA available_names TYPE string_table.
    DATA available_details TYPE string.
    DATA last_result TYPE zif_llm_tool=>tool_result.
ENDCLASS.

CLASS zcl_ai_tool_catalog IMPLEMENTATION.
  METHOD is_admin.
    " 供技能管理和账号权限查询识别助手管理员。
    result = boolc( sy-uname CP 'ABAP*' OR sy-uname CP 'IT*' ).
  ENDMETHOD.

  METHOD create.
    result = VALUE #(
      ( NEW zcl_ai_tool_read_source( ) )
      ( NEW zcl_ai_tool_search_source( ) )
      ( NEW zcl_ai_tool_read_ddic( ) )
      ( NEW zcl_ai_tool_read_table_data( ) )
      ( NEW zcl_ai_tool_generate_file( ) )
      ( NEW zcl_ai_tool_read_bus_text( ) )
      ( NEW zcl_ai_tool_get_enh_info( ) )
      ( NEW zcl_ai_tool_find_refs( ) )
      ( NEW zcl_ai_tool_read_dump( ) )
      ( NEW zcl_ai_tool_read_app_log( ) )
      ( NEW zcl_ai_tool_read_job( ) )
      ( NEW zcl_ai_tool_read_transport( ) )
      ( NEW zcl_ai_tool_call_hier( ) )
      ( NEW zcl_ai_tool_data_flow( ) )
      ( NEW zcl_ai_tool_exec_path( ) )
      ( NEW zcl_ai_tool_analyze_dep( ) )
      ( NEW zcl_ai_tool_read_sql_context( ) )
      ( NEW zcl_ai_tool_replay_sql( ) )
      ( NEW zcl_ai_tool_check_syntax( ) )
      ( NEW zcl_ai_tool_get_obj_info( ) )
      ( NEW zcl_ai_tool_query_adt( ) )
      ( NEW zcl_ai_tool_read_org_auth( ) )
      ( NEW zcl_ai_tool_read_user_auth( ) )
      ( NEW zcl_ai_tool_find_enhancement( ) )
      ( NEW zcl_ai_tool_fenginfo( ) )
      ( NEW zcl_ai_tool_sap_help( ) )
      ( NEW zcl_ai_tool_read_po_iv( ) ) ).
    LOOP AT managed( ) INTO DATA(candidate).
      IF available( CONV string( candidate-name ) ) = abap_true.
        APPEND candidate-tool TO result.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD managed.
    " 新业务工具由 ABAP 开发者在这里登记实际实例和已交付修订号。
    " 现有标准工具继续走 create。审批表不能引入类名或实例。
  ENDMETHOD.

  METHOD available.
    DATA(candidates) = managed( ).
    READ TABLE candidates WITH TABLE KEY name = CONV zai_reuse_appr-tool_name( name ) INTO DATA(candidate).
    IF sy-subrc <> 0. allowed = abap_true. RETURN. ENDIF.
    CHECK candidate-tool IS BOUND AND candidate-revision IS NOT INITIAL.
    DATA(details) = candidate-tool->get_tool_details( ).
    CHECK details-name = name.
    DATA phase TYPE zai_reuse_appr-phase.
    SELECT SINGLE phase FROM zai_reuse_appr INTO phase
      WHERE tool_name = candidate-name AND revision = candidate-revision AND phase = 'PUBLISHED'.
    allowed = boolc( sy-subrc = 0 ).
  ENDMETHOD.

  METHOD for_trial.
    DATA(candidates) = managed( ).
    READ TABLE candidates WITH TABLE KEY name = CONV zai_reuse_appr-tool_name( name ) INTO DATA(candidate).
    CHECK sy-subrc = 0 AND candidate-tool IS BOUND AND candidate-revision IS NOT INITIAL.
    DATA(details) = candidate-tool->get_tool_details( ).
    CHECK details-name = name.
    DATA phase TYPE zai_reuse_appr-phase.
    SELECT SINGLE phase FROM zai_reuse_appr INTO phase
      WHERE tool_name = candidate-name AND revision = candidate-revision AND phase = 'TEST'
        AND test_user = sy-uname.
    IF sy-subrc = 0. tool = candidate-tool. ENDIF.
  ENDMETHOD.

  METHOD names.
    DATA(tools) = create( ).
    LOOP AT tools INTO DATA(tool).
      DATA(details) = tool->get_tool_details( ).
      APPEND details-name TO result.
    ENDLOOP.
  ENDMETHOD.

  METHOD create_request_tool.
    result = NEW #( ).
  ENDMETHOD.

  METHOD configure_request_tool.
    CLEAR: available_names, available_details, last_result.
    LOOP AT available INTO DATA(tool).
      DATA(details) = tool->get_tool_details( ).
      APPEND details-name TO available_names.
      DATA(description) = condense( details-description ).
      IF strlen( description ) > 105. description = description(105). ENDIF.
      available_details = available_details && | { details-name } ({ description });|.
    ENDLOOP.
  ENDMETHOD.

  METHOD zif_llm_tool~get_tool_details.
    DATA input TYPE ty_request.
    result-name = gc_request_tool.
    result-type = zif_llm_tool=>type_function.
    result-description = 'Make one to four relevant SAP read-only tools available for the current question. '
      && 'Request tools alone and wait for the result before calling them. This call does not execute the selected tools. '
      && 'Catalog:' && available_details.
    result-parameters-data_desc ?= cl_abap_typedescr=>describe_by_data( input ).
    APPEND VALUE #( fieldname = 'tool_names' description = 'One to four exact names from the current catalog.' )
      TO result-parameters-descriptions.
  ENDMETHOD.

  METHOD zif_llm_tool~execute.
    DATA output TYPE REF TO ty_response.
    CREATE DATA output.
    result = VALUE #( name = gc_request_tool tool_call_id = tool_call_id data = output ).
    last_result = result.
    FIELD-SYMBOLS <request> TYPE ty_request.
    IF data IS BOUND. ASSIGN data->* TO <request>. ENDIF.
    IF <request> IS NOT ASSIGNED OR lines( <request>-tool_names ) NOT BETWEEN 1 AND 4.
      output->status = 'INVALID_INPUT'.
      output->message = 'Request one to four tools by exact catalog name.'. RETURN.
    ENDIF.
    DATA selected TYPE string_table.
    LOOP AT <request>-tool_names INTO DATA(name).
      IF NOT line_exists( available_names[ table_line = name ] ).
        output->status = 'NOT_AVAILABLE'.
        output->message = 'A requested tool is absent from the current catalog. No tools loaded.'. RETURN.
      ENDIF.
      IF NOT line_exists( selected[ table_line = name ] ). APPEND name TO selected. ENDIF.
    ENDLOOP.
    output->status = 'OK'. output->loaded_tools = selected.
    output->message = 'Use the new tool definitions in the next model request.'.
  ENDMETHOD.

  METHOD zif_llm_tool~get_result.
    result = last_result.
  ENDMETHOD.

  METHOD requested_tools.
    CHECK last_result-tool_call_id = call_id AND last_result-data IS BOUND.
    FIELD-SYMBOLS <result> TYPE ty_response.
    ASSIGN last_result-data->* TO <result>.
    CHECK sy-subrc = 0 AND <result>-status = 'OK'.
    result = <result>-loaded_tools.
  ENDMETHOD.
ENDCLASS.
