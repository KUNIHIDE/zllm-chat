CLASS zcl_ai_tool_read_user_auth DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES zif_llm_tool.
  PRIVATE SECTION.
    CONSTANTS gc_name TYPE string VALUE 'READ_USER_AUTH_OBJECTS'.
    DATA last_result TYPE zif_llm_tool=>tool_result.
ENDCLASS.

CLASS zcl_ai_tool_read_user_auth IMPLEMENTATION.
  METHOD zif_llm_tool~get_tool_details.
    DATA input TYPE zcl_ai_user_auth_reader=>ty_input.
    result-name = gc_name.
    result-type = zif_llm_tool=>type_function.
    result-description = 'List the SAP authorization objects of one account, or inspect the grouped fields and values of one object. '
      && 'Use the returned evidence source and page boundaries. For business organization display permissions use READ_ORG_AUTHORIZATIONS.'.
    result-parameters-data_desc ?= cl_abap_typedescr=>describe_by_data( input ).
    result-parameters-descriptions = VALUE #(
      ( fieldname = 'mode' description = 'LIST (default) for object names, DETAIL for field values of an exact object.' )
      ( fieldname = 'username' description = 'Omit for the authenticated SAP user. A permitted administrator can specify one exact account.' )
      ( fieldname = 'object_name' description = 'An exact SAP authorization object, required only for DETAIL.' )
      ( fieldname = 'page_offset' description = 'Zero-based offset. Use the next_offset from a previous page, default 0.' )
      ( fieldname = 'page_size' description = 'Number of objects or detail rows per page. Default 20, maximum 50.' ) ).
  ENDMETHOD.

  METHOD zif_llm_tool~execute.
    DATA output TYPE REF TO zcl_ai_user_auth_reader=>ty_result.
    CREATE DATA output.
    FIELD-SYMBOLS <input> TYPE zcl_ai_user_auth_reader=>ty_input.
    IF data IS BOUND. ASSIGN data->* TO <input>. ENDIF.
    IF <input> IS ASSIGNED.
      output->* = zcl_ai_user_auth_reader=>read( input = <input> request_id = CONV string( tool_call_id ) ).
    ELSE.
      output->status = 'INVALID_INPUT'.
      output->message = 'Supply structured account authorization query parameters.'.
    ENDIF.
    result-name = gc_name.
    result-tool_call_id = tool_call_id.
    result-data = output.
    last_result = result.
  ENDMETHOD.

  METHOD zif_llm_tool~get_result.
    result = last_result.
  ENDMETHOD.
ENDCLASS.
