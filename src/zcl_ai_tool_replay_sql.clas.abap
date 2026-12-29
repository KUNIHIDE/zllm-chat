CLASS zcl_ai_tool_replay_sql DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES zif_llm_tool.
    CLASS-METHODS excerpt IMPORTING sql TYPE zcl_ai_sql_replay=>ty_result
      limit TYPE i RETURNING VALUE(text) TYPE string.
  PRIVATE SECTION.
    DATA last_result TYPE zif_llm_tool=>tool_result.
    CLASS-METHODS compact_conditions IMPORTING sql TYPE zcl_ai_sql_replay=>ty_result RETURNING VALUE(text) TYPE string.
ENDCLASS.

CLASS zcl_ai_tool_replay_sql IMPLEMENTATION.
  METHOD compact_conditions.
    " 只压缩展示。保留每次使用和原有逻辑组，绝不单独抽掉某一个条件。
    DATA: clause TYPE string, grp TYPE i.
    LOOP AT sql-predicate_uses INTO DATA(u).
      IF clause <> u-clause.
        IF clause IS NOT INITIAL. text = text && ')' && cl_abap_char_utilities=>newline. ENDIF.
        text = text && u-clause && ` (`.
      ELSEIF grp <> u-group_no.
        text = text && `) AND (`.
      ELSE.
        text = text && ` OR `.
      ENDIF.
      clause = u-clause. grp = u-group_no.
      IF lines( sql-source_tables ) <> 1 OR u-source_alias <> u-source_table.
        text = text && u-source_alias && '~'.
      ENDIF.
      text = text && |{ u-field_name } { u-operator } |.
      CASE u-value_kind.
        WHEN 'LITERAL'. text = text && |常量「{ u-operand }」|.
        WHEN 'AMBIGUOUS'. text = text && |歧义「{ u-operand }」|.
        WHEN OTHERS. text = text && u-operand.
      ENDCASE.
      IF u-input_state IS NOT INITIAL AND u-input_state <> 'NOT_SUPPLIED'.
        text = text && |[{ u-input_state }]|.
      ENDIF.
    ENDLOOP.
    IF text IS NOT INITIAL. text = text && ')'. ENDIF.
  ENDMETHOD.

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
      IF sql-plan_complete = abap_true AND sql-binding_state = 'NONE_REQUIRED'.
        piece = piece && '，标量和范围条件无需宿主绑定'.
        IF sql-driver_name IS NOT INITIAL. piece = piece && '，FAE 驱动需另核'. ENDIF.
      ENDIF.
      APPEND piece TO lines_out.
    ENDIF.
    IF sql-source_tables IS NOT INITIAL.
      APPEND |来源 { concat_lines_of( table = sql-source_tables sep = ` / ` ) } { sql-join_kind }| TO lines_out.
    ENDIF.
    IF sql-output_name IS NOT INITIAL. APPEND |目标 { sql-output_name }| TO lines_out. ENDIF.
    IF sql-driver_name IS NOT INITIAL.
      APPEND |驱动 { sql-driver_name } { sql-driver_state }| TO lines_out.
      IF sql-driver_components IS NOT INITIAL.
        APPEND |每行所需分量 { concat_lines_of( table = sql-driver_components sep = `, ` ) }| TO lines_out.
      ENDIF.
      IF sql-driver_coverage = 'NAMES_PRESENT'.
        APPEND '所传各行分量名齐全，值和格式未核实。' TO lines_out.
      ELSEIF sql-driver_coverage = 'NOT_CONFIRMED'.
        APPEND '所传行未能确认分量齐全。' TO lines_out.
      ELSEIF sql-driver_coverage = 'UNKNOWN'.
        APPEND '驱动分量映射未核实。' TO lines_out.
      ENDIF.
      APPEND LINES OF sql-driver_issues TO lines_out.
    ENDIF.
    IF sql-missing_bindings IS NOT INITIAL.
      APPEND |缺少已确认的绑定 { concat_lines_of( table = sql-missing_bindings sep = `, ` ) }| TO lines_out.
    ENDIF.
    IF sql-required_bindings IS NOT INITIAL.
      APPEND |所需绑定 { concat_lines_of( table = sql-required_bindings sep = `, ` ) }| TO lines_out.
    ENDIF.
    IF sql-required_keys IS NOT INITIAL AND sql-driver_name IS INITIAL.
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
    IF sql-source_issues IS NOT INITIAL.
      APPEND |源码覆盖受限 { concat_lines_of( table = sql-source_issues sep = `,` ) }| TO lines_out.
    ENDIF.
    IF sql-plan_basis IS NOT INITIAL.
      IF sql-plan_complete = abap_false. APPEND '计划不完整，请勿按局部谓词取数。' TO lines_out. ENDIF.
      APPEND sql-plan_basis TO lines_out.
      IF sql-context_issues IS NOT INITIAL.
        APPEND |DETAIL 缺口 { concat_lines_of( table = sql-context_issues sep = `,` ) }，计划另按活动字典核对。| TO lines_out.
      ENDIF.
      IF sql-predicate_uses IS NOT INITIAL.
        DATA(start_detail) = lines( lines_out ) + 1.
        APPEND |谓词 { lines( sql-predicate_uses ) } 处，同子句组内 OR、组间 AND。坐标指向右值。| TO lines_out.
        LOOP AT sql-predicate_uses INTO DATA(used).
          DATA(display) = used-operand.
          IF used-value_kind = 'LITERAL' AND display IS INITIAL. display = '<空字面量>'. ENDIF.
          APPEND |{ used-clause }{ used-group_no } { used-line }:{ used-column } { used-source_alias }~{ used-field_name } |
            && |{ used-operator } { used-value_kind } { display } { used-ddic_type } { used-input_state }| TO lines_out.
        ENDLOOP.
        DATA(end_detail) = lines( lines_out ).
      ENDIF.
    ENDIF.
    IF sql-sample_key IS NOT INITIAL AND sql-driver_name IS INITIAL.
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
      APPEND |调用者所报变化区间 { sql-physical_include }:{ sql-observed_from-physical_line } 至 { sql-observed_to-physical_line }，尚缺相邻检查点。| TO lines_out.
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
    IF start_detail > 0.
      " 优先保证整个谓词块有空间，类型及坐标只保留在完整回执和能容纳它们的摘要中。
      DATA(conditions) = compact_conditions( sql ).
      DATA(count) = lines( sql-predicate_uses ).
      DATA(core) = |谓词 { count } 处。| && nl && conditions.
      DELETE lines_out FROM start_detail TO end_detail.
      INSERT core INTO lines_out INDEX start_detail.
      DATA(essential) = lines_out.
      DELETE essential FROM start_detail + 1.
      text = concat_lines_of( table = essential sep = nl ).
      IF strlen( text ) + strlen( marker ) + 1 > limit.
        " 极短预算不展示残缺的合取或析取片段。先交代缺口与原语句位置。
        DATA(location) = |{ sql-physical_include }:{ sql-line }:{ sql-column }|.
        text = |条件缺口，核对 { location }。{ count } 处谓词未完整展示，未核实。|.
        IF strlen( text ) > limit.
          text = '条件缺口，见原文'.
          IF strlen( text ) > limit. text = substring( val = text len = limit ). ENDIF.
          RETURN.
        ENDIF.
        LOOP AT essential INTO piece.
          IF sy-tabix = start_detail OR strlen( text ) + strlen( piece ) + 1 > limit. CONTINUE. ENDIF.
          text = text && nl && piece.
        ENDLOOP.
        RETURN.
      ENDIF.
    ENDIF.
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
