CLASS zcl_ai_tool_get_enh_info DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES zif_llm_tool.
  PRIVATE SECTION.
    DATA last_result TYPE zif_llm_tool=>tool_result.
ENDCLASS.

CLASS zcl_ai_tool_get_enh_info IMPLEMENTATION.
  METHOD zif_llm_tool~get_tool_details.
    DATA input TYPE zcl_ai_enhancement=>ty_input.
    DATA desc TYPE zif_llm_tool_parser=>def_description.
    result-name = 'GET_ENHANCEMENT_INFO'.
    result-type = zif_llm_tool=>type_function.
    result-description = 'Inspect a classic or new BAdI, SMOD exit, source ENHO or named USEREXIT_ FORM. '
      && 'Use source_targets[].read_source_args with READ_SOURCE. Runtime execution is unknown.'.
    result-parameters-data_desc ?= cl_abap_typedescr=>describe_by_data( input ).
    desc-fieldname = 'object_type'.
    desc-description = 'CLASSIC_BADI, NEW_BADI, CUSTOMER_EXIT, SOURCE_ENHANCEMENT or USER_EXIT.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'object_name'.
    desc-description = 'Exact repository name. For USER_EXIT prefer the verified FORM definition source. An exact main program or Include with a static local PERFORM can also resolve the definition.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'implementation_name'.
    desc-description = 'For USER_EXIT supply the exact USEREXIT_ FORM name. For NEW_BADI or CLASSIC_BADI supply the implementation name or "" for overview. Otherwise use "".'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'package_name'.
    desc-description = 'For USER_EXIT, use the exact package if the user restricted the query to it. Otherwise leave empty.'.
    APPEND desc TO result-parameters-descriptions.
  ENDMETHOD.

  METHOD zif_llm_tool~execute.
    DATA output TYPE REF TO zcl_ai_enhancement=>ty_result.
    FIELD-SYMBOLS <input> TYPE zcl_ai_enhancement=>ty_input.
    CREATE DATA output.
    IF data IS BOUND.
      ASSIGN data->* TO <input>.
    ENDIF.
    IF <input> IS ASSIGNED.
      DATA(service) = NEW zcl_ai_enhancement( ).
      output->* = service->get_enhancement_info( <input> ).
    ELSE.
      output->status = 'ERROR'.
      output->message = 'Invalid enhancement tool input.'.
    ENDIF.
    " 同轮多个请求保留各自结果和调用 ID。
    result-name = 'GET_ENHANCEMENT_INFO'.
    result-tool_call_id = tool_call_id.
    result-data = output.
    last_result = result.
  ENDMETHOD.

  METHOD zif_llm_tool~get_result.
    result = last_result.
  ENDMETHOD.
ENDCLASS.

