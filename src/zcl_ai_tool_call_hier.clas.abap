CLASS zcl_ai_tool_call_hier DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES zif_llm_tool.
  PRIVATE SECTION.
    DATA last_result TYPE zif_llm_tool=>tool_result.
ENDCLASS.

CLASS zcl_ai_tool_call_hier IMPLEMENTATION.
  METHOD zif_llm_tool~get_tool_details.
    DATA input TYPE zcl_ai_call_hierarchy=>ty_input.
    DATA desc TYPE zif_llm_tool_parser=>def_description.
    result-name = 'GET_CALL_HIERARCHY'. result-type = zif_llm_tool=>type_function.
    result-description = 'Trace static calls. Edges point caller to callee. Each site has active source coordinates and read_source_args. '
      && 'For local methods use LOCAL_METH with the main program, physical source, and either the exact method name or a source line inside it.'.
    result-parameters-data_desc ?= cl_abap_typedescr=>describe_by_data( input ).
    desc-fieldname = 'object_type'. desc-description = 'METH, LOCAL_METH, FUNC, or PROG for incoming static SUBMIT only.'. APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'object_name'.
    desc-description = 'Exact name. Method format: OWNER=>METHOD or CLASS=>INTERFACE~METHOD. Empty for LOCAL_METH located by source_line.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'main_program'.
    desc-description = 'Exact active main program for LOCAL_METH only. Otherwise empty.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'physical_include'.
    desc-description = 'Exact physical source containing the LOCAL_METH implementation. Use the main program if it contains the method. Otherwise empty.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'source_line'.
    desc-description = 'For LOCAL_METH, a physical source line inside the method. Useful with a search hit or READ_SOURCE line. Otherwise zero.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'direction'. desc-description = 'INCOMING for callers, OUTGOING for callees.'. APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'package_name'. desc-description = 'Exact package of the physical calling statement in either direction. Empty means all visible.'. APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'depth'. desc-description = 'Levels in a single request: 1 by default, 2 maximum.'. APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'max_results'. desc-description = 'Shared limit of verified call sites, 1 to 100, default 20.'. APPEND desc TO result-parameters-descriptions.
  ENDMETHOD.
  METHOD zif_llm_tool~execute.
    DATA output TYPE REF TO zcl_ai_call_hierarchy=>ty_result.
    FIELD-SYMBOLS <input> TYPE zcl_ai_call_hierarchy=>ty_input.
    CREATE DATA output.
    IF data IS BOUND. ASSIGN data->* TO <input>. ENDIF.
    IF <input> IS ASSIGNED. output->* = NEW zcl_ai_call_hierarchy( )->get_call_hierarchy( <input> ).
    ELSE. output->status = 'INVALID_INPUT'. output->message = 'Missing hierarchy arguments.'. ENDIF.
    result-name = 'GET_CALL_HIERARCHY'. result-tool_call_id = tool_call_id. result-data = output. last_result = result.
  ENDMETHOD.
  METHOD zif_llm_tool~get_result.
    result = last_result.
  ENDMETHOD.
ENDCLASS.

