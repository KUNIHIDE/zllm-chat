CLASS zcl_ai_tool_catalog DEFINITION PUBLIC FINAL CREATE PRIVATE.
  PUBLIC SECTION.
    CLASS-METHODS is_admin RETURNING VALUE(result) TYPE abap_bool.
    CLASS-METHODS create RETURNING VALUE(result) TYPE zllm_tools.
    CLASS-METHODS names RETURNING VALUE(result) TYPE string_table.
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
