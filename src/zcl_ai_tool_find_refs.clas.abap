CLASS zcl_ai_tool_find_refs DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES zif_llm_tool.
  PRIVATE SECTION.
    DATA last_result TYPE zif_llm_tool=>tool_result.
ENDCLASS.

CLASS zcl_ai_tool_find_refs IMPLEMENTATION.
  METHOD zif_llm_tool~get_tool_details.
    DATA input TYPE zcl_ai_references=>ty_input.
    DATA desc TYPE zif_llm_tool_parser=>def_description.
    result-name = 'FIND_REFERENCES'.
    result-type = zif_llm_tool=>type_function.
    result-description = 'Find static references to FUNC, INCL, PROG, CLAS, INTF or METH. Interface calls bind to the declaration. '
      && 'Read verified caller ranges with references[].read_source_args. Check coverage before reporting counts.'.
    result-parameters-data_desc ?= cl_abap_typedescr=>describe_by_data( input ).
    desc-fieldname = 'object_name'. desc-description = 'Exact target name. Methods: OWNER=>METHOD or CLASS=>INTERFACE~METHOD.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'object_type'. desc-description = 'FUNC, INCL, PROG, CLAS, INTF, METH or empty for automatic resolution.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'package_name'. desc-description = 'Exact caller package, or empty for all visible callers.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'max_results'. desc-description = 'Verified site limit, 1 to 100. Use 20 by default.'.
    APPEND desc TO result-parameters-descriptions.
  ENDMETHOD.
  METHOD zif_llm_tool~execute.
    DATA output TYPE REF TO zcl_ai_references=>ty_result.
    FIELD-SYMBOLS <input> TYPE zcl_ai_references=>ty_input.
    CREATE DATA output.
    IF data IS BOUND. ASSIGN data->* TO <input>. ENDIF.
    IF <input> IS ASSIGNED.
      output->* = NEW zcl_ai_references( )->find_references( <input> ).
    ELSE.
      output->status = 'INVALID_INPUT'. output->message = 'Missing reference lookup arguments.'.
    ENDIF.
    result-name = 'FIND_REFERENCES'. result-tool_call_id = tool_call_id. result-data = output.
    last_result = result.
  ENDMETHOD.
  METHOD zif_llm_tool~get_result.
    result = last_result.
  ENDMETHOD.
ENDCLASS.

