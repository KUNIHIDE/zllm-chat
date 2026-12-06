CLASS zcl_ai_tool_catalog DEFINITION PUBLIC FINAL CREATE PRIVATE.
  PUBLIC SECTION.
    CLASS-METHODS is_admin RETURNING VALUE(result) TYPE abap_bool.
    CLASS-METHODS can_use IMPORTING tool_name TYPE string RETURNING VALUE(result) TYPE abap_bool.
    CLASS-METHODS for_current_user RETURNING VALUE(result) TYPE zllm_tools.
    CLASS-METHODS create RETURNING VALUE(result) TYPE zllm_tools.
    CLASS-METHODS names RETURNING VALUE(result) TYPE string_table.
  PRIVATE SECTION.
    CLASS-DATA registered_names TYPE string_table.
ENDCLASS.

CLASS zcl_ai_tool_catalog IMPLEMENTATION.
  METHOD is_admin.
    " 身份取自当前 SAP 会话；具体对象仍由读取服务检查显示权限。
    result = boolc( sy-uname CP 'ABAP*' OR sy-uname CP 'IT*' ).
  ENDMETHOD.

  METHOD can_use.
    " 后台任务使用发起人身份。具体表、授权组、组织与对象在读取服务内再核验。
    CHECK tool_name IS NOT INITIAL.
    IF registered_names IS INITIAL. registered_names = names( ). ENDIF.
    CHECK line_exists( registered_names[ table_line = tool_name ] ).
    CALL FUNCTION 'AUTHORITY_CHECK_TCODE' EXPORTING tcode = 'ZAI'
      EXCEPTIONS ok = 0 not_ok = 1 OTHERS = 2.
    CHECK sy-subrc = 0.
    CASE tool_name.
      WHEN 'READ_JOB'.
        CALL FUNCTION 'AUTHORITY_CHECK_TCODE' EXPORTING tcode = 'SM37'
          EXCEPTIONS ok = 0 not_ok = 1 OTHERS = 2.
        CHECK sy-subrc = 0.
      WHEN 'READ_PO_IV'.
        CALL FUNCTION 'AUTHORITY_CHECK_TCODE' EXPORTING tcode = 'ME23N'
          EXCEPTIONS ok = 0 not_ok = 1 OTHERS = 2.
        CHECK sy-subrc = 0.
      WHEN 'READ_SOURCE' OR 'SEARCH_SOURCE' OR 'READ_DDIC' OR 'FIND_REFERENCES'
        OR 'GET_OBJECT_INFO' OR 'QUERY_ADT'
        OR 'GET_CALL_HIERARCHY' OR 'ANALYZE_DEPENDENCY' OR 'READ_SQL_CONTEXT'
        OR 'CHECK_SYNTAX' OR 'FIND_ENHANCEMENT' OR 'GET_ENHANCEMENT_INFO'.
        CHECK zcl_ai_tool_read_table_data=>authority_enabled(
          auth_object = 'S_DEVELOP' transaction = 'ZAI' ) = abap_true.
        AUTHORITY-CHECK OBJECT 'S_DEVELOP' ID 'ACTVT' FIELD '03' ID 'DEVCLASS' DUMMY
          ID 'OBJTYPE' DUMMY ID 'OBJNAME' DUMMY ID 'P_GROUP' DUMMY.
        CHECK sy-subrc = 0.
    ENDCASE.
    result = abap_true.
  ENDMETHOD.

  METHOD for_current_user.
    DATA(all_tools) = create( ).
    LOOP AT all_tools INTO DATA(tool).
      DATA(details) = tool->get_tool_details( ).
      IF can_use( details-name ) = abap_true. APPEND tool TO result. ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD create.
    result = VALUE #(
      ( NEW zcl_ai_tool_read_source( ) )
      ( NEW zcl_ai_tool_search_source( ) )
      ( NEW zcl_ai_tool_read_ddic( ) )
      ( NEW zcl_ai_tool_read_table_data( ) )
      ( NEW zcl_ai_tool_read_bus_text( ) )
      ( NEW zcl_ai_tool_get_enh_info( ) )
      ( NEW zcl_ai_tool_find_refs( ) )
      ( NEW zcl_ai_tool_read_dump( ) )
      ( NEW zcl_ai_tool_read_app_log( ) )
      ( NEW zcl_ai_tool_read_job( ) )
      ( NEW zcl_ai_tool_read_transport( ) )
      ( NEW zcl_ai_tool_call_hier( ) )
      ( NEW zcl_ai_tool_analyze_dep( ) )
      ( NEW zcl_ai_tool_read_sql_context( ) )
      ( NEW zcl_ai_tool_replay_sql( ) )
      ( NEW zcl_ai_tool_check_syntax( ) )
      ( NEW zcl_ai_tool_get_obj_info( ) )
      ( NEW zcl_ai_tool_query_adt( ) )
      ( NEW zcl_ai_tool_read_org_auth( ) )
      ( NEW zcl_ai_tool_read_user_auth( ) )
      ( NEW zcl_ai_tool_find_enhancement( ) )
      ( NEW zcl_ai_tool_search_sap_docs( ) )
      ( NEW zcl_ai_tool_read_po_iv( ) ) ).
  ENDMETHOD.

  METHOD names.
    DATA(tools) = create( ).
    LOOP AT tools INTO DATA(tool).
      DATA(details) = tool->get_tool_details( ).
      APPEND details-name TO result.
    ENDLOOP.
  ENDMETHOD.
ENDCLASS.
