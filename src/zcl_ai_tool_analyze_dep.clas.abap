CLASS zcl_ai_tool_analyze_dep DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES zif_llm_tool.
  PRIVATE SECTION.
    DATA last_result TYPE zif_llm_tool=>tool_result.
ENDCLASS.

CLASS zcl_ai_tool_analyze_dep IMPLEMENTATION.
  METHOD zif_llm_tool~get_tool_details.
    DATA input TYPE zcl_ai_dependency=>ty_input.
    DATA desc TYPE zif_llm_tool_parser=>def_description.
    result-name = 'ANALYZE_DEPENDENCY'.
    result-type = zif_llm_tool=>type_function.
    result-description = 'List direct outgoing dependencies of one active report or global class. '
      && 'Each group gives the target, relation, and site count. Use sites[].read_source_args for evidence. '
      && 'Check coverage for unresolved uses, incomplete scans and display limits.'.
    result-parameters-data_desc ?= cl_abap_typedescr=>describe_by_data( input ).
    desc-fieldname = 'object_type'.
    desc-description = 'PROG for an executable report, CLAS for a global class.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'object_name'.
    desc-description = 'Exact repository name of the report or global class to analyze.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'package_name'.
    desc-description = 'Exact source package. Empty analyzes all visible source units of this root. Targets may belong to another package.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'max_results'.
    desc-description = 'Maximum displayed target/relation groups, 1..100. Use 0 for the default of 30.'.
    APPEND desc TO result-parameters-descriptions.
  ENDMETHOD.

  METHOD zif_llm_tool~execute.
    DATA output TYPE REF TO zcl_ai_dependency=>ty_result.
    FIELD-SYMBOLS <input> TYPE zcl_ai_dependency=>ty_input.
    CREATE DATA output.
    IF data IS BOUND.
      ASSIGN data->* TO <input>.
    ENDIF.
    IF <input> IS ASSIGNED.
      output->* = NEW zcl_ai_dependency( )->analyze_dependency( <input> ).
    ELSE.
      output->status = 'INVALID_INPUT'.
      output->message = 'Missing dependency analysis arguments.'.
    ENDIF.
    result-name = 'ANALYZE_DEPENDENCY'.
    result-tool_call_id = tool_call_id.
    result-data = output.
    last_result = result.
  ENDMETHOD.

  METHOD zif_llm_tool~get_result.
    result = last_result.
  ENDMETHOD.
ENDCLASS.

