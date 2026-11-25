CLASS zcl_ai_tool_read_job DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES zif_llm_tool.
  PRIVATE SECTION.
    DATA last_result TYPE zif_llm_tool=>tool_result.
ENDCLASS.

CLASS zcl_ai_tool_read_job IMPLEMENTATION.
  METHOD zif_llm_tool~get_tool_details.
    DATA input TYPE zcl_ai_job_reader=>ty_input.
    result-name = 'READ_JOB'. result-type = zif_llm_tool=>type_function.
    result-description = 'Read SM37 jobs scheduled by the signed-in user in the current client. An exact run also returns step metadata.'.
    result-parameters-data_desc ?= cl_abap_typedescr=>describe_by_data( input ).
    APPEND VALUE #( fieldname = 'job_name' description = 'Exact SM37 job name.' ) TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'job_count' description = 'Exact eight-digit run number (including leading zeros), or empty for a list.' ) TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'max_jobs' description = 'Default 5 (0), maximum 20.' ) TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'max_steps' description = 'Default 20 (0), maximum 50; applies to an exact run.' ) TO result-parameters-descriptions.
  ENDMETHOD.
  METHOD zif_llm_tool~execute.
    DATA output TYPE REF TO zcl_ai_job_reader=>ty_result.
    FIELD-SYMBOLS <input> TYPE zcl_ai_job_reader=>ty_input.
    CREATE DATA output.
    IF data IS BOUND. ASSIGN data->* TO <input>. ENDIF.
    IF <input> IS ASSIGNED.
      output->* = NEW zcl_ai_job_reader( )->read( <input> ).
    ELSE.
      output->status = 'INVALID_INPUT'. output->message = 'Supply the lookup arguments.'.
    ENDIF.
    result-name = 'READ_JOB'. result-tool_call_id = tool_call_id. result-data = output. last_result = result.
  ENDMETHOD.
  METHOD zif_llm_tool~get_result.
    result = last_result.
  ENDMETHOD.
ENDCLASS.

