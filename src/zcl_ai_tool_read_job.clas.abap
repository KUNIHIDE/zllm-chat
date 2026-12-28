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
    result-description = 'Read SM37 job headers and configured ABAP steps in the current client. '
      && 'Combine date, status, scheduler and step program. For current waiting states omit dates. '
      && 'Step configuration does not prove execution. Check coverage_reasons and per-job matched_steps_status for truncation.'.
    result-parameters-data_desc ?= cl_abap_typedescr=>describe_by_data( input ).
    APPEND VALUE #( fieldname = 'job_name' description = 'Exact SM37 job name, optional for lists and required with job_count.' ) TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'job_count' description = 'Exact eight-character SAP run number, which may contain letters. Keep leading zeros. Empty for a list.' )
      TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'max_jobs' description = 'Default 5 (0), maximum 20.' ) TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'max_steps' description = 'Default 20 (0), maximum 50 per exact run or matching steps per listed job.' ) TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'last_days' description = '1–366 SAP system calendar days including today, or 0. Mutually exclusive with explicit dates.' )
      TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'date_from' description = 'First inclusive day, YYYY-MM-DD or YYYYMMDD. Send both dates or neither.' )
      TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'date_to' description = 'Last inclusive day, YYYY-MM-DD or YYYYMMDD.' ) TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'time_basis' description = 'ACTUAL_START, PLANNED_START or RUN_OVERLAP. With dates, waiting states default to PLANNED_START, others to ACTUAL_START.' )
      TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'program' description = 'Full or partial ABAP step program name. Empty skips the program filter.' )
      TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'program_match' description = 'EXACT (default), PREFIX or CONTAINS. Underscores and percent signs are literal.' )
      TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'scheduler' description = 'Exact scheduling user. Empty defaults to the signed-in user unless all_visible is true.' )
      TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'all_visible' description = 'True only when the user requests all visible schedulers. Leave scheduler empty.' )
      TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'status' description = 'Current: ALL, ACTIVE, NON_ACTIVE, FINISHED, CANCELED. Waiting: SCHEDULED, RELEASED, READY, NOT_STARTED (also checks missing start). No default dates for ACTIVE or waiting.' )
      TO result-parameters-descriptions.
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
