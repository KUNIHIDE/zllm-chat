CLASS zcl_ai_tool_exec_path DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES zif_llm_tool.
  PRIVATE SECTION.
    DATA last_result TYPE zif_llm_tool=>tool_result.
ENDCLASS.

CLASS zcl_ai_tool_exec_path IMPLEMENTATION.
  METHOD zif_llm_tool~get_tool_details.
    DATA input TYPE zcl_ai_code_trace=>ty_input.
    result-name = 'TRACE_EXECUTION_PATH'. result-type = zif_llm_tool=>type_function.
    result-description = 'Static control flow. Anchor the target statement in its caller. Match event.path_id with paths.required and guard_sites. '
      && 'FALSE negates a whole clause. prior_exits may bypass the target. Distinguish CHECK/CONTINUE, loop EXIT and RETURN. '
      && 'For SET HANDLER, RAISE EVENT or MESSAGE RAISING see effect, source_operand and target_operand. '
      && 'Necessary conditions only, never runtime proof. Follow next_offset and READ_SOURCE for details.'.
    result-parameters-data_desc ?= cl_abap_typedescr=>describe_by_data( input ).
    result-parameters-descriptions = VALUE #(
      ( fieldname = 'object_type' description = 'PROG or INCL (physical source), METH, FUNC or FORM.' )
      ( fieldname = 'object_name' description = 'Exact active name. METH: CLASS=>METHOD or CLASS=>INTERFACE~METHOD. FORM: PHYSICAL=>FORM_NAME, physical lines, local analysis only.' )
      ( fieldname = 'package_name' description = 'Exact package if constrained, otherwise empty.' )
      ( fieldname = 'anchor_line' description = 'Physical line of target for prior_exits. Zero for overview of a single procedure.' )
      ( fieldname = 'anchor_column' description = 'One-based physical column when needed. Otherwise zero.' )
      ( fieldname = 'symbol' description = 'Leave empty. Use TRACE_DATA_FLOW to focus on a variable.' )
      ( fieldname = 'offset' description = 'Zero to start, then next_offset with the same inputs.' )
      ( fieldname = 'max_results' description = 'Events per page. Default 24, maximum 50.' ) ).
  ENDMETHOD.

  METHOD zif_llm_tool~execute.
    DATA output TYPE REF TO zcl_ai_code_trace=>ty_result.
    FIELD-SYMBOLS <input> TYPE zcl_ai_code_trace=>ty_input.
    CREATE DATA output.
    IF data IS BOUND. ASSIGN data->* TO <input>. ENDIF.
    IF <input> IS ASSIGNED.
      output->* = NEW zcl_ai_code_trace( )->trace( input = <input> flow = abap_false ).
    ELSE.
      output->status = 'INVALID_INPUT'. output->message = 'Missing trace arguments.'.
    ENDIF.
    result = VALUE #( name = 'TRACE_EXECUTION_PATH' tool_call_id = tool_call_id data = output ).
    last_result = result.
  ENDMETHOD.

  METHOD zif_llm_tool~get_result.
    result = last_result.
  ENDMETHOD.
ENDCLASS.
