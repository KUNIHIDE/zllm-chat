CLASS zcl_ai_tool_read_app_log DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES zif_llm_tool.
  PRIVATE SECTION.
    DATA last_result TYPE zif_llm_tool=>tool_result.
ENDCLASS.

CLASS zcl_ai_tool_read_app_log IMPLEMENTATION.
  METHOD zif_llm_tool~get_tool_details.
    DATA input TYPE zcl_ai_app_log_reader=>ty_input.
    result-name = 'READ_APPLICATION_LOG'. result-type = zif_llm_tool=>type_function.
    result-description = 'Read authorized SLG1 logs and ordered short messages for an exact object/subobject and up to seven days.'.
    result-parameters-data_desc ?= cl_abap_typedescr=>describe_by_data( input ).
    APPEND VALUE #( fieldname = 'object' description = 'Exact SLG1 object.' ) TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'subobject' description = 'Exact SLG1 subobject.' ) TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'date_from' description = 'Inclusive SAP date YYYYMMDD.' ) TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'date_to' description = 'Inclusive SAP date YYYYMMDD, up to seven days.' ) TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'external_id' description = 'Exact external number or empty.' ) TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'created_by' description = 'Exact creator or empty; background users are supported.' ) TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'log_number' description = 'Exact 20-digit log number including leading zeros, or empty.' ) TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'max_logs' description = 'Default 5 (0), maximum 20.' ) TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'max_messages' description = 'Per log, default 20 (0), maximum 50. Combined maximum 100.' ) TO result-parameters-descriptions.
  ENDMETHOD.
  METHOD zif_llm_tool~execute.
    DATA output TYPE REF TO zcl_ai_app_log_reader=>ty_result.
    FIELD-SYMBOLS <input> TYPE zcl_ai_app_log_reader=>ty_input.
    CREATE DATA output.
    IF data IS BOUND. ASSIGN data->* TO <input>. ENDIF.
    IF <input> IS ASSIGNED.
      output->* = NEW zcl_ai_app_log_reader( )->read( <input> ).
    ELSE.
      output->status = 'INVALID_INPUT'. output->message = 'Supply the lookup arguments.'.
    ENDIF.
    result-name = 'READ_APPLICATION_LOG'. result-tool_call_id = tool_call_id. result-data = output. last_result = result.
  ENDMETHOD.
  METHOD zif_llm_tool~get_result.
    result = last_result.
  ENDMETHOD.
ENDCLASS.

