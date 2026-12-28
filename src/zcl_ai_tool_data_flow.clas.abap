CLASS zcl_ai_tool_data_flow DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES zif_llm_tool.
  PRIVATE SECTION.
    DATA last_result TYPE zif_llm_tool=>tool_result.
ENDCLASS.

CLASS zcl_ai_tool_data_flow IMPLEMENTATION.
  METHOD zif_llm_tool~get_tool_details.
    DATA input TYPE zcl_ai_code_trace=>ty_input.
    result-name = 'TRACE_DATA_FLOW'. result-type = zif_llm_tool=>type_function.
    result-description = 'Track one ABAP value at a use or test. states.incoming/outgoing point to origins (0 unknown entry), including overwrites and SY-SUBRC. '
      && 'See hops for one level of static calls and PERFORM, candidate writes, guards and later use. Read the source before concluding. Incomplete facts are not execution proof.'.
    result-parameters-data_desc ?= cl_abap_typedescr=>describe_by_data( input ).
    result-parameters-descriptions = VALUE #(
      ( fieldname = 'object_type' description = 'PROG or INCL (physical source), METH, FUNC or FORM.' )
      ( fieldname = 'object_name' description = 'Exact active name. METH: CLASS=>METHOD or CLASS=>INTERFACE~METHOD. FORM: PHYSICAL=>FORM_NAME, physical lines, local analysis only.' )
      ( fieldname = 'package_name' description = 'Exact package if constrained, otherwise empty.' )
      ( fieldname = 'anchor_line' description = 'Physical use, check or call line. Receives the pre-statement state. Zero for one procedure.' )
      ( fieldname = 'anchor_column' description = 'One-based physical column when needed. Otherwise zero.' )
      ( fieldname = 'symbol' description = 'Required exact ABAP name, e.g. work area, field symbol or component.' )
      ( fieldname = 'offset' description = 'Zero to start, then next_offset with the same inputs.' )
      ( fieldname = 'max_results' description = 'Events per page. Default 24, maximum 50.' ) ).
  ENDMETHOD.

  METHOD zif_llm_tool~execute.
    DATA output TYPE REF TO zcl_ai_code_trace=>ty_result.
    FIELD-SYMBOLS <input> TYPE zcl_ai_code_trace=>ty_input.
    CREATE DATA output.
    IF data IS BOUND. ASSIGN data->* TO <input>. ENDIF.
    IF <input> IS ASSIGNED.
      output->* = NEW zcl_ai_code_trace( )->trace( input = <input> flow = abap_true ).
    ELSE.
      output->status = 'INVALID_INPUT'. output->message = 'Missing trace arguments.'.
    ENDIF.
    result = VALUE #( name = 'TRACE_DATA_FLOW' tool_call_id = tool_call_id data = output ).
    last_result = result.
  ENDMETHOD.

  METHOD zif_llm_tool~get_result.
    result = last_result.
  ENDMETHOD.
ENDCLASS.
