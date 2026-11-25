CLASS zcl_ai_tool_get_obj_info DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES zif_llm_tool.
  PRIVATE SECTION.
    DATA last_result TYPE zif_llm_tool=>tool_result.
ENDCLASS.

CLASS zcl_ai_tool_get_obj_info IMPLEMENTATION.
  METHOD zif_llm_tool~get_tool_details.
    DATA input TYPE zcl_ai_repository=>ty_info_input.
    DATA desc TYPE zif_llm_tool_parser=>def_description.
    result-name = 'GET_OBJECT_INFO'.
    result-type = zif_llm_tool=>type_function.
    result-description = 'Resolve one exact active ABAP source object, its repository owner and package. '
      && 'Use objects[].source_target with READ_SOURCE when populated.'.
    result-parameters-data_desc ?= cl_abap_typedescr=>describe_by_data( input ).
    desc-fieldname = 'object_name'. desc-description = 'Exact name. Methods require CLASS=>METHOD or CLASS=>INTERFACE~METHOD.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'object_type'. desc-description = 'PROG, INCL, CLAS, INTF, METH, FUNC or empty string for automatic resolution.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'package_name'. desc-description = 'Exact package only. Use an empty string for unrestricted package scope.'.
    APPEND desc TO result-parameters-descriptions.
  ENDMETHOD.
  METHOD zif_llm_tool~execute.
    DATA output TYPE REF TO zcl_ai_repository=>ty_info_result.
    FIELD-SYMBOLS <input> TYPE zcl_ai_repository=>ty_info_input.
    CREATE DATA output.
    IF data IS BOUND. ASSIGN data->* TO <input>. ENDIF.
    IF <input> IS ASSIGNED.
      output->* = NEW zcl_ai_repository( )->get_object_info( <input> ).
    ELSE.
      output->status = 'INVALID_INPUT'. output->message = 'Missing object lookup arguments.'.
    ENDIF.
    result-name = 'GET_OBJECT_INFO'. result-tool_call_id = tool_call_id. result-data = output.
    last_result = result.
  ENDMETHOD.
  METHOD zif_llm_tool~get_result.
    result = last_result.
  ENDMETHOD.
ENDCLASS.

