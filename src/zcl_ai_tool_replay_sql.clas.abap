CLASS zcl_ai_tool_replay_sql DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES zif_llm_tool.
  PRIVATE SECTION.
    DATA last_result TYPE zif_llm_tool=>tool_result.
ENDCLASS.

CLASS zcl_ai_tool_replay_sql IMPLEMENTATION.
  METHOD zif_llm_tool~get_tool_details.
    DATA input TYPE zcl_ai_sql_replay=>ty_input.
    DATA desc TYPE zif_llm_tool_parser=>def_description.
    result-name = 'REPLAY_SQL'.
    result-type = zif_llm_tool=>type_function.
    result-description = 'Read-only sample diagnostics tied to an active SELECT, never free-form SQL or report execution. '
      && 'PLAN validates its physical source and lists required bindings. REPLAY probes authorized sample keys in the current client. '
      && 'STOCK_FLOW diagnoses one current ZMM020 MCHB/ZCHB batch or MARD non-batch row, including downstream filters and the output table. '
      && 'TRACE lists static ABAP candidates. COMPARE contrasts supplied historical evidence. SIMULATE only applies typed what-if rules in memory.'.
    result-parameters-data_desc ?= cl_abap_typedescr=>describe_by_data( input ).
    desc-fieldname = 'mode'.
    desc-description = 'PLAN, REPLAY, STOCK_FLOW, TRACE, COMPARE, or SIMULATE. For current ZMM020 output diagnostics use STOCK_FLOW. Use PLAN if bindings are uncertain.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'object_type'.
    desc-description = 'Exact physical PROG, INCL, or qualified METH. SIMULATE has no source requirement.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'object_name'.
    desc-description = 'Name of the active object returned by source lookup.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'package_name'.
    desc-description = 'Exact source package when specified, otherwise empty. This is not data authorization.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'line'.
    desc-description = 'Physical line of the active SELECT. Supply 0 only for SIMULATE.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'column'.
    desc-description = 'Physical column of the SELECT. Supply 0 if the line identifies a single SELECT.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'max_rows'.
    desc-description = 'Maximum returned sample rows, 1 to 20. 0 selects 5. Truncated evidence is incomplete.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'screen_inputs'.
    desc-description = 'For STOCK_FLOW, matching screen keys and confirmed post-query ranges. Material group and type support one I/EQ. '
      && 'Unconfirmed or unsupported batch characteristic ranges stop the downstream replay. Never sets SQL bindings.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'stock_other_filters_empty'.
    desc-description = 'STOCK_FLOW only. True only if the user explicitly confirmed all other post-query filters empty for this current sample. Unconfirmed filters stop evaluation.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'sql_bindings'.
    desc-description = 'Exact host names, format INTERNAL or EXTERNAL, and typed range entries with sign, option, low, high. '
      && 'Pass user display values unchanged with EXTERNAL, even for numeric-looking IDs. SAP performs the conversion. '
      && 'For a known empty IN range, set empty_range_supplied=true and provide no range entries. '
      && 'Leave this flag false for nonempty ranges. An absent or unconfirmed host value blocks replay. '
      && 'A scalar host value requires one I/EQ entry, and CP/NP ranges are unsupported.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'sample_key'.
    desc-description = 'Separate bounded sample key. Use the DDIC column names from required_keys, not SQL host names. '
      && 'For batch STOCK_FLOW include MATNR, WERKS, LGORT and CHARG even when the actual S_CHARG range is confirmed empty. '
      && 'Forward display values as EXTERNAL without padding. Leave empty for FAE.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'driver_supplied'.
    desc-description = 'True only when FAE driver content is supplied. True plus empty driver_rows diagnoses an empty driver without scanning.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'driver_rows'.
    desc-description = 'At most eight explicitly supplied FAE rows. Each has a key label and cells with name, value, format.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'observations'.
    desc-description = 'A single observation for COMPARE, empty otherwise. Supply run ID, UTC ISO 8601 time, fingerprints, system_id, client, actor, row count and events. '
      && 'ZMM020_SINGLE_RUN requires an explicit user observation block. It compares recorded checkpoints without querying current inventory. '
      && 'Never infer observation fields from source or replay results.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'simulation_rows'.
    desc-description = 'SIMULATE uses only these supplied local rows. Up to 20 rows with cells.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'rules'.
    desc-description = 'SIMULATE applies KEEP, SET, SCALE and SUM to existing sample fields. SUM uses optional group_by. These are what-if rules.'.
    APPEND desc TO result-parameters-descriptions.
  ENDMETHOD.

  METHOD zif_llm_tool~execute.
    DATA output TYPE REF TO zcl_ai_sql_replay=>ty_result.
    FIELD-SYMBOLS <input> TYPE zcl_ai_sql_replay=>ty_input.
    CREATE DATA output.
    IF data IS BOUND. ASSIGN data->* TO <input>. ENDIF.
    IF <input> IS ASSIGNED.
      output->* = NEW zcl_ai_sql_replay( )->execute( <input> ).
    ELSE.
      output->status = 'INVALID_INPUT'.
      output->message = 'Missing source and replay input.'.
    ENDIF.
    result-name = 'REPLAY_SQL'.
    result-tool_call_id = tool_call_id.
    result-data = output.
    last_result = result.
  ENDMETHOD.

  METHOD zif_llm_tool~get_result.
    result = last_result.
  ENDMETHOD.
ENDCLASS.
