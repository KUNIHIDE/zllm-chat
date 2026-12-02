CLASS zcl_ai_tool_find_enhancement DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES zif_llm_tool.
  PRIVATE SECTION.
    DATA last_result TYPE zif_llm_tool=>tool_result.
ENDCLASS.

CLASS zcl_ai_tool_find_enhancement IMPLEMENTATION.
  METHOD zif_llm_tool~get_tool_details.
    DATA input TYPE zcl_ai_enhancement=>ty_find_input.
    DATA desc TYPE zif_llm_tool_parser=>def_description.
    result-name = 'FIND_ENHANCEMENT'.
    result-type = zif_llm_tool=>type_function.
    result-description = 'Find New BAdI definitions in a spot (ENHS), or BAdI/SMOD calls, ENHO and USEREXIT_ FORMs in source. '
      && 'Use matches[].info_args for details. options lists explicit declarations, original read ranges and attached blocks. Check coverage, complete and stop_reason.'.
    result-parameters-data_desc ?= cl_abap_typedescr=>describe_by_data( input ).
    desc-fieldname = 'anchor_type'.
    desc-description = 'TCODE_ENTRY resolves only the direct transaction entry without scanning. TCODE also searches enhancements. PROG is a main program, INCL a physical include, ENHS a BAdI spot.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'anchor_name'.
    desc-description = 'Exact enhancement spot, SAP transaction, main program or physical Include name.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'package_name'.
    desc-description = 'Exact package of the anchor, or "" to use its owning package. No subpackages.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'max_results'.
    desc-description = 'Limit for matches and separately for explicit declarations, 1 to 50. Default 20.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'source_line'.
    desc-description = 'For PROG or INCL, an already located physical line inside the exact FORM, FUNCTION, METHOD or MODULE to investigate. Use 0 for all other requests or to retain unscoped discovery.'.
    APPEND desc TO result-parameters-descriptions.
  ENDMETHOD.

  METHOD zif_llm_tool~execute.
    DATA output TYPE REF TO zcl_ai_enhancement=>ty_find_result.
    FIELD-SYMBOLS <input> TYPE zcl_ai_enhancement=>ty_find_input.
    CREATE DATA output.
    IF data IS BOUND.
      ASSIGN data->* TO <input>.
    ENDIF.
    IF <input> IS ASSIGNED.
      DATA(service) = NEW zcl_ai_enhancement( ).
      output->* = service->find_enhancement( <input> ).
    ELSE.
      output->status = 'ERROR'.
      output->message = 'Invalid enhancement discovery input.'.
    ENDIF.
    " 同轮多个调用各自保留独立的结果对象。
    result-name = 'FIND_ENHANCEMENT'.
    result-tool_call_id = tool_call_id.
    result-data = output.
    last_result = result.
  ENDMETHOD.

  METHOD zif_llm_tool~get_result.
    result = last_result.
  ENDMETHOD.
ENDCLASS.

