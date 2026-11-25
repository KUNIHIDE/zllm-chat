CLASS zcl_ai_tool_read_dump DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES zif_llm_tool.
  PRIVATE SECTION.
    DATA last_result TYPE zif_llm_tool=>tool_result.
ENDCLASS.

CLASS zcl_ai_tool_read_dump IMPLEMENTATION.
  METHOD zif_llm_tool~get_tool_details.
    DATA input TYPE zcl_ai_dump_reader=>ty_input.
    DATA desc TYPE zif_llm_tool_parser=>def_description.
    result-name = 'READ_DUMP'. result-type = zif_llm_tool=>type_function.
    result-description = 'Read ST22 error IDs and recorded ABAP termination positions for the signed-in user in this client.'.
    result-parameters-data_desc ?= cl_abap_typedescr=>describe_by_data( input ).
    desc-fieldname = 'dump_date'. desc-description = 'SAP system date, YYYYMMDD. Empty selects today.'. APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'dump_time'. desc-description = 'Optional exact SAP system time as HHMMSS. Empty searches the day.'. APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'max_results'. desc-description = 'Maximum entries, newest first. Default 10, maximum 50.'. APPEND desc TO result-parameters-descriptions.
  ENDMETHOD.
  METHOD zif_llm_tool~execute.
    DATA output TYPE REF TO zcl_ai_dump_reader=>ty_result.
    FIELD-SYMBOLS <input> TYPE zcl_ai_dump_reader=>ty_input.
    CREATE DATA output.
    IF data IS BOUND. ASSIGN data->* TO <input>. ENDIF.
    IF <input> IS ASSIGNED. output->* = NEW zcl_ai_dump_reader( )->read_dump( <input> ).
    ELSE. output->status = 'INVALID_INPUT'. output->message = 'Missing ST22 lookup arguments.'. ENDIF.
    result-name = 'READ_DUMP'. result-tool_call_id = tool_call_id. result-data = output. last_result = result.
  ENDMETHOD.
  METHOD zif_llm_tool~get_result.
    result = last_result.
  ENDMETHOD.
ENDCLASS.

