CLASS zcl_ai_tool_read_sql_context DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES zif_llm_tool.
  PRIVATE SECTION.
    DATA last_result TYPE zif_llm_tool=>tool_result.
ENDCLASS.

CLASS zcl_ai_tool_read_sql_context IMPLEMENTATION.
  METHOD zif_llm_tool~get_tool_details.
    DATA input TYPE zcl_ai_sql_context=>ty_input.
    DATA desc TYPE zif_llm_tool_parser=>def_description.
    result-name = 'READ_SQL_CONTEXT'.
    result-type = zif_llm_tool=>type_function.
    result-description = 'Read active Open SQL SELECT statements in one source unit. '
      && 'LIST returns locations. DETAIL explains the statement at a physical position, '
      && 'including tables, fields, ABAP operands and active DDIC evidence. Check issues for source coverage '
      && 'and detail.issues for unresolved parts of the selected statement.'.
    result-parameters-data_desc ?= cl_abap_typedescr=>describe_by_data( input ).
    desc-fieldname = 'mode'.
    desc-description = 'LIST for statement locations and paging, DETAIL for the SELECT at line and optional column.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'object_type'.
    desc-description = 'PROG, INCL or METH for an exact report, physical Include or global method.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'object_name'.
    desc-description = 'Exact source object name. For METH use CLASS=>METHOD or CLASS=>INTERFACE~METHOD.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'package_name'.
    desc-description = 'Optional exact source package. Empty for any visible source package. Tables can be in other packages.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'line'.
    desc-description = 'Physical line, 1-based. LIST starts with 0 and resumes with next_line. DETAIL accepts any line in the SELECT.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'column'.
    desc-description = 'Physical column, 1-based. Use 0 when omitted. LIST resumes with next_column. For ambiguity use a candidate start.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'max_results'.
    desc-description = 'LIST page size, 1..50. Use 0 for the default of 10, or for DETAIL.'.
    APPEND desc TO result-parameters-descriptions.
  ENDMETHOD.

  METHOD zif_llm_tool~execute.
    DATA output TYPE REF TO zcl_ai_sql_context=>ty_result.
    FIELD-SYMBOLS <input> TYPE zcl_ai_sql_context=>ty_input.
    CREATE DATA output.
    IF data IS BOUND.
      ASSIGN data->* TO <input>.
    ENDIF.
    IF <input> IS ASSIGNED.
      output->* = NEW zcl_ai_sql_context( )->read_sql_context( <input> ).
    ELSE.
      output->status = 'INVALID_INPUT'.
      output->message = 'Missing SQL context arguments.'.
    ENDIF.
    result-name = 'READ_SQL_CONTEXT'.
    result-tool_call_id = tool_call_id.
    result-data = output.
    last_result = result.
  ENDMETHOD.

  METHOD zif_llm_tool~get_result.
    result = last_result.
  ENDMETHOD.
ENDCLASS.

