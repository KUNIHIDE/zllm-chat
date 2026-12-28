CLASS zcl_ai_tool_replay_sql DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES zif_llm_tool.
    CLASS-METHODS excerpt IMPORTING sql TYPE zcl_ai_sql_replay=>ty_result
      limit TYPE i RETURNING VALUE(text) TYPE string.
  PRIVATE SECTION.
    DATA last_result TYPE zif_llm_tool=>tool_result.
ENDCLASS.

CLASS zcl_ai_tool_replay_sql IMPLEMENTATION.
  METHOD excerpt.
    CHECK limit > 0 AND sql-status IS NOT INITIAL.
    DATA nl TYPE string.
    nl = cl_abap_char_utilities=>newline.
    DATA lines_out TYPE string_table.
    DATA piece TYPE string.
    DATA(heading) = |REPLAY_SQL { sql-mode } { sql-status } { sql-outcome } { sql-evidence_kind }|.
    IF sql-line > 0.
      heading = |{ heading } { sql-source_version } { sql-physical_include }:{ sql-line }:{ sql-column }|.
      IF sql-program IS NOT INITIAL AND sql-program <> sql-physical_include. heading = heading && | 宿主 { sql-program }|. ENDIF.
    ENDIF.
    APPEND heading TO lines_out.
    piece = |读库 { sql-lookups } 次|.
    IF sql-truncated = abap_true. piece = piece && '，数据截断'. ENDIF.
    IF sql-conditions_truncated = abap_true. piece = piece && '，条件截断'. ENDIF.
    IF sql-terms_truncated = abap_true. piece = piece && '，字段说明截断'. ENDIF.
    IF sql-status = 'OK' AND sql-lookups > 0.
      piece = piece && |，样例键命中 { sql-source_matches } 行，返回 { sql-after_rows } 行。|.
      IF sql-outcome = 'KEY_NOT_FOUND'. piece = piece && '样例键无候选，尚未评估原 WHERE。'. ENDIF.
    ENDIF.
    APPEND piece TO lines_out.
    IF sql-binding_state IS NOT INITIAL.
      piece = |绑定状态 { sql-binding_state }|.
      IF sql-binding_state = 'NOT_CHECKED'. piece = piece && '，实际绑定未经核实'. ENDIF.
      IF sql-plan_complete = abap_true AND sql-binding_state = 'NONE_REQUIRED'. piece = piece && '，该语句无需宿主绑定'. ENDIF.
      APPEND piece TO lines_out.
    ENDIF.
    IF sql-source_tables IS NOT INITIAL.
      APPEND |来源 { concat_lines_of( table = sql-source_tables sep = ` / ` ) } { sql-join_kind }| TO lines_out.
    ENDIF.
    IF sql-output_name IS NOT INITIAL. APPEND |目标 { sql-output_name }| TO lines_out. ENDIF.
    IF sql-driver_name IS NOT INITIAL. APPEND |驱动 { sql-driver_name } { sql-driver_state }| TO lines_out. ENDIF.
    IF sql-missing_bindings IS NOT INITIAL.
      APPEND |缺少已确认的绑定 { concat_lines_of( table = sql-missing_bindings sep = `, ` ) }| TO lines_out.
    ENDIF.
    IF sql-required_bindings IS NOT INITIAL.
      APPEND |所需绑定 { concat_lines_of( table = sql-required_bindings sep = `, ` ) }| TO lines_out.
    ENDIF.
    IF sql-required_keys IS NOT INITIAL.
      APPEND |所需样例键 { concat_lines_of( table = sql-required_keys sep = `, ` ) }| TO lines_out.
    ENDIF.
    IF sql-followup_mode IS NOT INITIAL. APPEND |候选后处理 followup_mode={ sql-followup_mode }，需另核授权及输入| TO lines_out. ENDIF.
    IF sql-message IS NOT INITIAL. APPEND sql-message TO lines_out. ENDIF.
    IF sql-status = 'OK' AND sql-lookups > 0 AND sql-checked_at IS NOT INITIAL.
      DATA checked_date TYPE d.
      DATA checked_time TYPE t.
      CONVERT TIME STAMP sql-checked_at TIME ZONE 'UTC' INTO DATE checked_date TIME checked_time.
      IF sy-subrc = 0. APPEND |查证时间 { checked_date DATE = ISO } { checked_time TIME = ISO } UTC| TO lines_out. ENDIF.
    ENDIF.
    IF sql-sample_key IS NOT INITIAL.
      APPEND |传入样例键 { zcl_llm_common=>to_json( data = sql-sample_key compress = abap_true ) }| TO lines_out.
    ENDIF.
    IF sql-normalized_sample_key IS NOT INITIAL.
      APPEND |规范样例键 { zcl_llm_common=>to_json( data = sql-normalized_sample_key compress = abap_true ) }| TO lines_out.
    ENDIF.
    IF sql-stock_outcome IS NOT INITIAL.
      APPEND |当前单行回放 { sql-stock_path } { sql-stock_outcome }。| TO lines_out.
      DATA(finding) = zcl_ai_sql_replay=>stage_summary( sql ).
      IF finding IS NOT INITIAL. APPEND finding TO lines_out. ENDIF.
    ENDIF.
    IF sql-evidence_kind = 'SUPPLIED_OBSERVATION_COMPARISON' AND sql-observed_to IS NOT INITIAL.
      APPEND |历史差异区间 { sql-physical_include }:{ sql-observed_from-physical_line } 至 { sql-observed_to-physical_line }，尚缺相邻检查点。| TO lines_out.
    ENDIF.
    IF sql-sql_bindings IS NOT INITIAL.
      APPEND |校验阶段的 SQL 绑定 { zcl_llm_common=>to_json( data = sql-sql_bindings compress = abap_true ) }| TO lines_out.
    ENDIF.
    IF sql-screen_inputs IS NOT INITIAL.
      APPEND |传入屏幕值 { zcl_llm_common=>to_json( data = sql-screen_inputs compress = abap_true ) }| TO lines_out.
    ENDIF.
    IF sql-status = 'OK' AND sql-lookups > 0 AND sql-evidence_kind = 'CURRENT_READ_ONLY_SAMPLE'.
      LOOP AT sql-conditions INTO DATA(condition) WHERE matched = abap_false.
        APPEND |当前样例未通过的条件 { condition-stage } { condition-source_table }-{ condition-field_name } |
          && |{ condition-operator } { condition-reference }，样例值 { condition-normalized_actual }| TO lines_out.
      ENDLOOP.
    ENDIF.
    LOOP AT sql-stock_stages INTO DATA(stage).
      APPEND |{ sql-physical_include }:{ stage-line } { stage-step } { stage-state } { stage-observed } { stage-condition }| TO lines_out.
      IF stage-source_excerpt IS NOT INITIAL. APPEND stage-source_excerpt TO lines_out. ENDIF.
    ENDLOOP.
    LOOP AT sql-flow INTO DATA(flow).
      APPEND |静态候选 { flow-physical_include }:{ flow-physical_line } { flow-operation }| TO lines_out.
    ENDLOOP.
    IF sql-status = 'OK' AND sql-plan_complete = abap_true AND sql-source_sha256 IS NOT INITIAL.
      APPEND |语句指纹 { sql-source_sha256 }| TO lines_out.
      LOOP AT sql-field_terms INTO DATA(term).
        APPEND |本语句 DDIC { term }| TO lines_out.
      ENDLOOP.
    ENDIF.
    LOOP AT sql-rows INTO DATA(sql_row) TO 1.
      LOOP AT sql_row-cells INTO DATA(cell).
        APPEND |首条返回行 { cell-name } = { cell-value } ({ cell-format })| TO lines_out.
      ENDLOOP.
    ENDLOOP.
    IF lines( sql-rows ) > 1. APPEND '仅摘录第一行，不能排除其他行。' TO lines_out. ENDIF.
    " 摘要截断与原查询截断分别提示。仅保留完整行，禁止截断 JSON 后声称证据完整。
    DATA(marker) = CONV string( '摘要有省略，未展示不能据此排除。' ).
    text = concat_lines_of( table = lines_out sep = nl ).
    IF strlen( text ) <= limit. RETURN. ENDIF.
    CLEAR text.
    IF limit <= strlen( marker ). text = substring( val = marker len = limit ). RETURN. ENDIF.
    LOOP AT lines_out INTO piece.
      IF strlen( text ) + strlen( piece ) + 1 + strlen( marker ) > limit. CONTINUE. ENDIF.
      text = text && piece && nl.
    ENDLOOP.
    text = text && marker.
  ENDMETHOD.

  METHOD zif_llm_tool~get_tool_details.
    DATA input TYPE zcl_ai_sql_replay=>ty_input.
    DATA desc TYPE zif_llm_tool_parser=>def_description.
    result-name = 'REPLAY_SQL'.
    result-type = zif_llm_tool=>type_function.
    result-description = 'Read-only sample diagnostics tied to an active SELECT, never free-form SQL or report execution. '
      && 'PLAN validates its physical source and lists required bindings. REPLAY probes authorized sample keys in the current client. '
      && 'For downstream diagnostics use followup_mode from that statement if present. This hint does not grant access. '
      && 'TRACE lists static ABAP candidates. COMPARE contrasts supplied historical evidence. SIMULATE only applies typed what-if rules in memory.'.
    result-parameters-data_desc ?= cl_abap_typedescr=>describe_by_data( input ).
    desc-fieldname = 'mode'.
    desc-description = 'PLAN, REPLAY, STOCK_FLOW, TRACE, COMPARE, or SIMULATE. Default PLAN describes hosts, not actual values. Use STOCK_FLOW only for a supported current sample.'.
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
    desc-description = 'Separate selection-screen values and confirmed post-query ranges. These never supply SQL bindings automatically.'.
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
      && 'For STOCK_FLOW supply each required key separately even if its SQL range is confirmed empty. '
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
      && 'Reserved single-run observation blocks come exclusively from the user and are handled by the host. '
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
