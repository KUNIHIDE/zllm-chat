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
    result-description = 'Trace static callers or callees in one request. Edges always point caller to callee. '
      && 'Each site has active source coordinates and read_source_args. Report coverage issues and declaration-only leaves.'.
    result-parameters-data_desc ?= cl_abap_typedescr=>describe_by_data( input ).
    desc-fieldname = 'object_type'. desc-description = 'METH, FUNC, or PROG for incoming static SUBMIT only.'. APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'object_name'. desc-description = 'Exact global name. Method format: OWNER=>METHOD or CLASS=>INTERFACE~METHOD.'. APPEND desc TO result-parameters-descriptions.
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

