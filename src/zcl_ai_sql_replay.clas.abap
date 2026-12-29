CLASS zcl_ai_sql_replay DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    CONSTANTS stock_observation_scope TYPE string VALUE 'ZMM020_SINGLE_RUN'.
    CONSTANTS observation_begin TYPE string VALUE 'BEGIN_ZMM020_OBSERVATION'.
    CONSTANTS observation_end TYPE string VALUE 'END_ZMM020_OBSERVATION'.
    TYPES: BEGIN OF ty_value,
             name TYPE string, value TYPE string, format TYPE string,
           END OF ty_value,
           ty_values TYPE STANDARD TABLE OF ty_value WITH EMPTY KEY,
           BEGIN OF ty_range,
             sign TYPE string, option TYPE string,
             low TYPE string, high TYPE string,
           END OF ty_range,
           ty_ranges TYPE STANDARD TABLE OF ty_range WITH EMPTY KEY,
           BEGIN OF ty_binding,
             name TYPE string, format TYPE string, ranges TYPE ty_ranges,
             empty_range_supplied TYPE abap_bool,
           END OF ty_binding,
           ty_bindings TYPE STANDARD TABLE OF ty_binding WITH EMPTY KEY,
           BEGIN OF ty_row,
             key TYPE string, cells TYPE ty_values,
           END OF ty_row,
           ty_rows TYPE STANDARD TABLE OF ty_row WITH EMPTY KEY,
           BEGIN OF ty_runtime_event,
             physical_line TYPE i, event TYPE string, row_count TYPE i, quantity TYPE string,
             run_id TYPE string, stock_value TYPE string, stock_presence TYPE string,
           END OF ty_runtime_event,
           ty_runtime_events TYPE STANDARD TABLE OF ty_runtime_event WITH EMPTY KEY,
           BEGIN OF ty_observed,
             run_id TYPE string, system_id TYPE string, client TYPE string, actor TYPE string,
             captured_utc TYPE string, source_sha256 TYPE string,
             input_sha256 TYPE string, row_count TYPE i, truncated TYPE abap_bool,
             quantity_field TYPE string,
             scope TYPE string, origin TYPE string,
             events TYPE ty_runtime_events,
           END OF ty_observed,
           ty_observations TYPE STANDARD TABLE OF ty_observed WITH EMPTY KEY,
           BEGIN OF ty_rule,
             operation TYPE string, field TYPE string, comparison TYPE string,
             value TYPE string, factor TYPE string, group_by TYPE string,
           END OF ty_rule,
           ty_rules TYPE STANDARD TABLE OF ty_rule WITH EMPTY KEY,
           BEGIN OF ty_input,
             mode TYPE string, object_type TYPE string, object_name TYPE string, package_name TYPE string,
             line TYPE i, column TYPE i, max_rows TYPE i,
             screen_inputs TYPE ty_bindings, sql_bindings TYPE ty_bindings,
             sample_key TYPE ty_values, driver_rows TYPE ty_rows, driver_supplied TYPE abap_bool,
             observations TYPE ty_observations, simulation_rows TYPE ty_rows, rules TYPE ty_rules,
             stock_other_filters_empty TYPE abap_bool,
           END OF ty_input,
           BEGIN OF ty_stock_stage,
             step TYPE string, state TYPE string, line TYPE i, action_line TYPE i,
             before_rows TYPE i, after_rows TYPE i,
             observed TYPE string, condition TYPE string, source_excerpt TYPE string,
           END OF ty_stock_stage,
           ty_stock_stages TYPE STANDARD TABLE OF ty_stock_stage WITH EMPTY KEY,
           BEGIN OF ty_condition,
             stage TYPE string, source_table TYPE string, field_name TYPE string, operator TYPE string,
             value_kind TYPE string, reference TYPE string, normalized_actual TYPE string, matched TYPE abap_bool,
           END OF ty_condition,
           ty_conditions TYPE STANDARD TABLE OF ty_condition WITH EMPTY KEY,
           BEGIN OF ty_flow,
             physical_include TYPE string, physical_line TYPE i, operation TYPE string, source_text TYPE string,
           END OF ty_flow,
           ty_flows TYPE STANDARD TABLE OF ty_flow WITH EMPTY KEY,
           BEGIN OF ty_use,
             clause TYPE string, group_no TYPE i, line TYPE i, column TYPE i,
             source_table TYPE string, source_alias TYPE string, field_name TYPE string, operator TYPE string,
             ddic_type TYPE string, value_kind TYPE string, operand TYPE string, input_state TYPE string,
           END OF ty_use,
           ty_uses TYPE STANDARD TABLE OF ty_use WITH EMPTY KEY,
           BEGIN OF ty_result,
             status TYPE string, outcome TYPE string, message TYPE string, version TYPE string,
             program TYPE string, physical_include TYPE string, line TYPE i, column TYPE i,
             source_version TYPE string, source_sha256 TYPE string, input_sha256 TYPE string,
             system_id TYPE syst-sysid, client TYPE mandt, actor TYPE syuname, checked_at TYPE timestampl,
             evidence_kind TYPE string, driver_name TYPE string, output_name TYPE string, join_kind TYPE string,
             source_tables TYPE string_table,
             required_bindings TYPE string_table, missing_bindings TYPE string_table, required_keys TYPE string_table,
             screen_inputs TYPE ty_bindings, sql_bindings TYPE ty_bindings, sample_key TYPE ty_values,
             normalized_sample_key TYPE ty_values,
             conditions TYPE ty_conditions, rows TYPE ty_rows, flow TYPE ty_flows,
             source_matches TYPE i, duplicate_rows TYPE i, lookups TYPE i, truncated TYPE abap_bool,
             conditions_truncated TYPE abap_bool,
             observed_rows TYPE i, delta_rows TYPE i, before_rows TYPE i, after_rows TYPE i,
             quantity_field TYPE string, observed_quantity TYPE string, current_quantity TYPE string,
             delta_quantity TYPE string,
             first_reported_row_change TYPE ty_runtime_event,
             first_reported_qty_change TYPE ty_runtime_event,
             reported_events TYPE ty_runtime_events,
             observed_from TYPE ty_runtime_event, observed_to TYPE ty_runtime_event,
             observed_action_line TYPE i, observed_missing TYPE string_table, observed_source TYPE string,
             observed_run_id TYPE string, observed_origin TYPE string, observed_captured_utc TYPE string,
             stock_outcome TYPE string, stock_stages TYPE ty_stock_stages,
             first_stock_loss TYPE ty_stock_stage, stock_quantity TYPE string, stock_unit TYPE meins,
             stock_path TYPE string,
             mode TYPE string, plan_complete TYPE abap_bool, binding_state TYPE string,
             driver_state TYPE string, followup_mode TYPE string,
             driver_components TYPE string_table, driver_coverage TYPE string, driver_issues TYPE string_table,
             field_terms TYPE string_table, terms_truncated TYPE abap_bool,
             predicate_uses TYPE ty_uses, context_issues TYPE string_table, source_issues TYPE string_table, plan_basis TYPE string,
             notes TYPE string_table,
           END OF ty_result.
    METHODS execute IMPORTING input TYPE ty_input RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS effective_mode IMPORTING supplied TYPE string RETURNING VALUE(mode) TYPE string.
    CLASS-METHODS sample_matches IMPORTING keys TYPE ty_values question TYPE string
      required TYPE string_table OPTIONAL RETURNING VALUE(ok) TYPE abap_bool.
    CLASS-METHODS observation_summary IMPORTING result TYPE ty_result
      EXPORTING summary TYPE string details TYPE string_table.
    CLASS-METHODS stage_summary IMPORTING result TYPE ty_result RETURNING VALUE(finding) TYPE string.
  PRIVATE SECTION.
    CLASS-METHODS observation_point IMPORTING name TYPE string RETURNING VALUE(label) TYPE string.
    METHODS describe_plan.
    METHODS describe_driver.
    CONSTANTS max_driver TYPE i VALUE 8.
    CONSTANTS max_output TYPE i VALUE 20.
    CONSTANTS max_where TYPE i VALUE 24.
    CONSTANTS zmm020_source_hash TYPE string VALUE
      '0e4445c76ff04eee43c0bcdc6765432eb9cc2e1e310bd5d03c8b8be231cbf51e'.
    TYPES: BEGIN OF ty_binding_fingerprint,
             name TYPE string, format TYPE string, ranges TYPE ty_ranges,
           END OF ty_binding_fingerprint,
           ty_fields TYPE STANDARD TABLE OF dfies WITH EMPTY KEY,
           BEGIN OF ty_sum, bucket TYPE string, quantity TYPE decfloat34, END OF ty_sum,
           BEGIN OF ty_source, name TYPE tabname, alias TYPE string, fields TYPE ty_fields, END OF ty_source,
           ty_sources TYPE STANDARD TABLE OF ty_source WITH EMPTY KEY,
           BEGIN OF ty_column, source_index TYPE i, field TYPE string, output_name TYPE string, END OF ty_column,
           ty_columns TYPE STANDARD TABLE OF ty_column WITH EMPTY KEY,
           BEGIN OF ty_atom,
             left TYPE ty_column, operator TYPE string, kind TYPE string,
             right TYPE string, reference TYPE ty_column, group_no TYPE i,
           END OF ty_atom,
           ty_atoms TYPE STANDARD TABLE OF ty_atom WITH EMPTY KEY,
           ty_data_rows TYPE STANDARD TABLE OF REF TO data WITH EMPTY KEY,
           BEGIN OF ty_read_key,
             matnr TYPE matnr, werks TYPE werks_d, lgort TYPE lgort_d, charg TYPE charg_d,
           END OF ty_read_key,
           BEGIN OF ty_prepared,
             status TYPE string, source_index TYPE i, fields TYPE ty_read_key,
           END OF ty_prepared,
           BEGIN OF ty_lookup,
             status TYPE string, rows TYPE ty_data_rows, truncated TYPE abap_bool,
           END OF ty_lookup,
           BEGIN OF ty_range_data,
             value TYPE REF TO data, high TYPE REF TO data,
             sign TYPE c LENGTH 1, option TYPE c LENGTH 2,
           END OF ty_range_data,
           ty_range_data_tab TYPE STANDARD TABLE OF ty_range_data WITH EMPTY KEY.
    TYPES: BEGIN OF ty_site, line TYPE i, column TYPE i, END OF ty_site.
    DATA sites TYPE STANDARD TABLE OF ty_site WITH EMPTY KEY.
    METHODS describe_use IMPORTING atom TYPE ty_atom site TYPE ty_site is_join TYPE abap_bool.
    DATA words TYPE string_table.
    DATA pos TYPE i.
    DATA issue TYPE string.
    DATA sources TYPE ty_sources.
    DATA columns TYPE ty_columns.
    DATA where_atoms TYPE ty_atoms.
    DATA join_atoms TYPE ty_atoms.
    DATA request TYPE ty_input.
    DATA answer TYPE ty_result.
    DATA wildcard TYPE abap_bool.
    DATA stock_source TYPE string_table.
    DATA fingerprint_rows TYPE SORTED TABLE OF string WITH UNIQUE KEY table_line.
    METHODS parse IMPORTING source_text TYPE string.
    METHODS load_source.
    METHODS parse_projection IMPORTING last TYPE i.
    METHODS parse_target.
    METHODS parse_predicates IMPORTING is_join TYPE abap_bool CHANGING atoms TYPE ty_atoms.
    METHODS read_atom IMPORTING is_join TYPE abap_bool group_no TYPE i RETURNING VALUE(atom) TYPE ty_atom.
    METHODS field IMPORTING token TYPE string RETURNING VALUE(column) TYPE ty_column.
    METHODS valid_name IMPORTING name TYPE string RETURNING VALUE(ok) TYPE abap_bool.
    METHODS peek RETURNING VALUE(word) TYPE string.
    METHODS take RETURNING VALUE(word) TYPE string.
    METHODS require IMPORTING word TYPE string.
    METHODS verify_bindings.
    METHODS typed_value IMPORTING column TYPE ty_column value TYPE string format TYPE string RETURNING VALUE(ref) TYPE REF TO data.
    METHODS bound_values IMPORTING atom TYPE ty_atom RETURNING VALUE(values) TYPE ty_range_data_tab.
    METHODS compare IMPORTING actual TYPE any expected TYPE any operation TYPE clike RETURNING VALUE(ok) TYPE abap_bool.
    METHODS hash IMPORTING value TYPE string RETURNING VALUE(digest) TYPE string.
    METHODS replay.
    METHODS replay_join IMPORTING left TYPE REF TO data driver TYPE ty_read_key.
    METHODS evaluate IMPORTING left TYPE REF TO data right TYPE REF TO data driver TYPE ty_read_key
      RETURNING VALUE(matches) TYPE abap_bool.
    METHODS evaluate_atom IMPORTING atom TYPE ty_atom left TYPE REF TO data right TYPE REF TO data driver TYPE ty_read_key
      RETURNING VALUE(matches) TYPE abap_bool.
    METHODS prepare_read IMPORTING source_index TYPE i keys TYPE ty_values RETURNING VALUE(result) TYPE ty_prepared.
    METHODS exact_read IMPORTING prepared TYPE ty_prepared RETURNING VALUE(result) TYPE ty_lookup.
    METHODS value_at IMPORTING column TYPE ty_column left TYPE REF TO data right TYPE REF TO data
      RETURNING VALUE(ref) TYPE REF TO data.
    METHODS key_profile IMPORTING tab TYPE tabname RETURNING VALUE(keys) TYPE string_table.
    METHODS source_permitted RETURNING VALUE(ok) TYPE abap_bool.
    METHODS table_visible IMPORTING name TYPE tabname RETURNING VALUE(ok) TYPE abap_bool.
    METHODS stock_replay.
    METHODS batch_stock_replay.
    METHODS batch_filter_names RETURNING VALUE(names) TYPE string_table.
    METHODS stock_inputs CHANGING stock TYPE any.
    METHODS stock_range_empty IMPORTING name TYPE string RETURNING VALUE(empty) TYPE abap_bool.
    METHODS compare_stock_observation.
    METHODS stock_stage IMPORTING step TYPE string state TYPE string line TYPE i action_line TYPE i DEFAULT 0
      before_rows TYPE i DEFAULT 1 after_rows TYPE i DEFAULT 1 observed TYPE string condition TYPE string OPTIONAL.
    METHODS stock_filter IMPORTING name TYPE string actual TYPE string line TYPE i delete_line TYPE i DEFAULT 0
      RETURNING VALUE(passed) TYPE abap_bool.
    METHODS add_row IMPORTING left TYPE REF TO data right TYPE REF TO data.
    METHODS trace_flow IMPORTING root TYPE zcl_ai_repository=>ty_object_info end_line TYPE i.
    METHODS valid_utc IMPORTING value TYPE string RETURNING VALUE(ok) TYPE abap_bool.
    METHODS validate_observation.
    METHODS compare_observed.
    METHODS simulate.
    METHODS sum_rows IMPORTING rule TYPE ty_rule CHANGING rows TYPE ty_rows.
    METHODS is_decimal IMPORTING value TYPE string RETURNING VALUE(ok) TYPE abap_bool.
ENDCLASS.

CLASS zcl_ai_sql_replay IMPLEMENTATION.
  METHOD effective_mode.
    mode = to_upper( condense( supplied ) ).
    IF mode IS INITIAL. mode = 'PLAN'. ENDIF.
  ENDMETHOD.

  METHOD describe_driver.
    " 只核对活动谓词要求的右侧分量名，不推断分支、值有效性或运行时行集。
    answer-plan_basis = '仅静态结构，未核取数准入，绑定及来源未经现场核实。FAE 不另传 sample_key。外层守卫、实际运行及驱动全集均未知。'.
    IF request-sample_key IS NOT INITIAL. APPEND '已另传 sample_key，输入冲突。' TO answer-driver_issues. ENDIF.
    LOOP AT where_atoms INTO DATA(atom) WHERE kind = 'DRIVER'.
      IF NOT line_exists( answer-driver_components[ table_line = atom-right ] ).
        APPEND atom-right TO answer-driver_components.
      ENDIF.
    ENDLOOP.
    IF answer-driver_components IS INITIAL. answer-driver_coverage = 'UNKNOWN'. RETURN. ENDIF.
    IF request-driver_rows IS INITIAL. answer-driver_coverage = 'NO_ROWS'. RETURN. ENDIF.
    answer-driver_coverage = 'NAMES_PRESENT'.
    LOOP AT request-driver_rows ASSIGNING FIELD-SYMBOL(<row>).
      DATA(idx) = sy-tabix.
      IF lines( <row>-cells ) > 16.
        APPEND |第{ idx }行超过16项，未核分量。| TO answer-driver_issues.
        answer-driver_coverage = 'NOT_CONFIRMED'. CONTINUE.
      ENDIF.
      DATA names TYPE string_table.
      CLEAR names.
      LOOP AT <row>-cells ASSIGNING FIELD-SYMBOL(<cell>).
        APPEND to_upper( condense( <cell>-name ) ) TO names.
      ENDLOOP.
      DATA gaps TYPE string_table.
      CLEAR gaps.
      LOOP AT answer-driver_components INTO DATA(required).
        DATA(hits) = 0.
        LOOP AT names TRANSPORTING NO FIELDS WHERE table_line = required. ADD 1 TO hits. ENDLOOP.
        IF hits = 0. APPEND |缺 { required }| TO gaps.
        ELSEIF hits > 1. APPEND |重复 { required }| TO gaps. ENDIF.
      ENDLOOP.
      IF gaps IS NOT INITIAL.
        APPEND |第{ idx }行{ concat_lines_of( table = gaps sep = `、` ) }| TO answer-driver_issues.
        answer-driver_coverage = 'NOT_CONFIRMED'.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD describe_plan.
    " 解析成功才有完整结构。PLAN / TRACE 不验证实际绑定，未知驱动不作空表处理。
    answer-plan_complete = abap_true.
    IF answer-required_bindings IS INITIAL. answer-binding_state = 'NONE_REQUIRED'. ENDIF.
    IF answer-driver_name IS NOT INITIAL.
      answer-driver_state = COND #( WHEN request-driver_rows IS NOT INITIAL THEN 'ROWS_PROVIDED'
        WHEN request-driver_supplied = abap_true THEN 'EXPLICIT_EMPTY' ELSE 'NOT_PROVIDED' ).
      IF request-mode = 'PLAN' OR request-mode = 'TRACE'. describe_driver( ). ENDIF.
    ENDIF.
    " 只使用本条语句已加载的 DDIC。保留来源、别名和谓词关系，避免按裸字段名联想另一张表。
    DATA atoms TYPE ty_atoms.
    atoms = where_atoms.
    APPEND LINES OF join_atoms TO atoms.
    LOOP AT columns INTO DATA(projected).
      APPEND VALUE #( left = projected kind = 'OUTPUT' right = projected-output_name ) TO atoms.
    ENDLOOP.
    LOOP AT atoms INTO DATA(item).
      DO 2 TIMES.
        DATA(field_ref) = item-left.
        DATA(relation) = item-kind.
        IF sy-index = 2.
          field_ref = item-reference.
          relation = 'JOIN'.
        ELSEIF item-kind = 'SCALAR' OR item-kind = 'RANGE' OR item-kind = 'OUTPUT' OR item-kind = 'DRIVER'.
          relation = |{ item-kind } { item-right }|.
        ENDIF.
        IF field_ref-source_index <= 0 OR field_ref-field IS INITIAL. CONTINUE. ENDIF.
        READ TABLE sources INDEX field_ref-source_index ASSIGNING FIELD-SYMBOL(<src>).
        IF sy-subrc <> 0. CONTINUE. ENDIF.
        READ TABLE <src>-fields WITH KEY fieldname = field_ref-field ASSIGNING FIELD-SYMBOL(<def>).
        IF sy-subrc <> 0. CONTINUE. ENDIF.
        DATA(term) = |{ <src>-name }-{ field_ref-field }|.
        IF <src>-alias <> <src>-name AND <src>-alias IS NOT INITIAL. term = term && | ({ <src>-alias })|. ENDIF.
        term = term && | { relation }|.
        IF <def>-fieldtext IS NOT INITIAL. term = term && | { <def>-fieldtext } [{ <def>-langu }]|. ENDIF.
        IF line_exists( answer-field_terms[ table_line = term ] ). CONTINUE. ENDIF.
        IF lines( answer-field_terms ) >= 16. answer-terms_truncated = abap_true. RETURN. ENDIF.
        APPEND term TO answer-field_terms.
      ENDDO.
    ENDLOOP.
  ENDMETHOD.

  METHOD sample_matches.
    " 仅确认本题有样例值。字段和活动 SQL 的对应、实际绑定及读权限仍在服务中独立检查。
    CHECK keys IS NOT INITIAL AND lines( keys ) <= 8.
    IF required IS SUPPLIED AND lines( required ) <> lines( keys ). RETURN. ENDIF.
    DATA names TYPE SORTED TABLE OF string WITH UNIQUE KEY table_line.
    LOOP AT keys INTO DATA(key).
      DATA(name) = to_upper( condense( key-name ) ).
      DATA(value) = to_upper( condense( key-value ) ).
      IF name IS INITIAL OR strlen( name ) > 30 OR name CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_'. RETURN. ENDIF.
      IF value IS INITIAL OR strlen( value ) > 30 OR value CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/-'. RETURN. ENDIF.
      IF required IS SUPPLIED AND NOT line_exists( required[ table_line = name ] ). RETURN. ENDIF.
      INSERT name INTO TABLE names.
      IF sy-subrc <> 0. RETURN. ENDIF.
      DATA(display) = value.
      IF name = 'MATNR' AND value CO '0123456789'.
        DATA material TYPE matnr.
        DATA external TYPE matnr.
        DATA length TYPE i.
        DESCRIBE FIELD material LENGTH length IN CHARACTER MODE.
        IF strlen( value ) = length.
          material = value.
          CALL FUNCTION 'CONVERSION_EXIT_MATN1_OUTPUT'
            EXPORTING input = material IMPORTING output = external EXCEPTIONS OTHERS = 1.
          IF sy-subrc = 0 AND external IS NOT INITIAL AND external CO ' 0123456789'.
            display = condense( external ).
          ENDIF.
        ENDIF.
      ENDIF.
      " 用户明确给出技术字段时优先核对该字段，防止把同句中另一字段的值贴过来。
      DATA(label) = |(^\|[^A-Z0-9_]){ name }[[:space:]]*[=:：][[:space:]]*['"]?|.
      FIND REGEX label IN question IGNORING CASE.
      IF sy-subrc = 0.
        FIND REGEX |{ label }({ value }\|{ display })($\|[^A-Z0-9_/-])| IN question IGNORING CASE.
      ELSE.
        FIND REGEX |(^\|[^A-Z0-9_/-])({ value }\|{ display })($\|[^A-Z0-9_/-])| IN question IGNORING CASE.
      ENDIF.
      IF sy-subrc <> 0. RETURN. ENDIF.
    ENDLOOP.
    ok = abap_true.
  ENDMETHOD.

  METHOD observation_point.
    CASE name.
      WHEN 'SELECT_RESULT'. label = 'SQL 取数结果'.
      WHEN 'XCHAR_BEFORE'. label = 'XCHAR 判断前'.
      WHEN 'XCHAR_RESULT'. label = 'XCHAR 分支的处理结果'.
      WHEN 'XCHAR_VALUE'. label = '同一次运行的 L_XCHAR 实际值'.
      WHEN 'OUTPUT'. label = '输出内表记录点'.
    ENDCASE.
  ENDMETHOD.

  METHOD observation_summary.
    CLEAR: summary, details.
    CHECK result-status = 'OK' AND result-evidence_kind = 'SUPPLIED_SINGLE_RUN_OBSERVATION' AND result-lookups = 0.
    DATA(from) = result-observed_from.
    DATA(to) = result-observed_to.
    DATA(text) = CONV string( '' ).
    CASE result-outcome.
      WHEN 'OBSERVATION_EXACT'.
        text = |记录内首个可证实掉行在 { result-physical_include }:{ from-physical_line } 的 XCHAR 判断，|
          && |第 { result-observed_action_line } 行 CONTINUE。L_XCHAR=X，同一行从 { from-row_count } 行变为 { to-row_count } 行。|.
      WHEN 'OBSERVATION_INTERVAL'.
        text = |差异区间为 { result-physical_include }:{ from-physical_line }（{ observation_point( from-event ) }，仍有 { from-row_count } 行）|
          && |至 { result-physical_include }:{ to-physical_line }（{ observation_point( to-event ) }，已为 { to-row_count } 行）。|.
      WHEN 'OBSERVATION_NO_LOSS'.
        text = '现有完整检查点中，未观测到这一条记录由有变无。'.
      WHEN OTHERS.
        text = '现有记录不足以建立同一行由有变无的相邻观测。'.
        IF result-message IS NOT INITIAL. text = text && result-message. ENDIF.
    ENDCASE.
    IF result-outcome = 'OBSERVATION_INTERVAL' OR result-outcome = 'OBSERVATION_INCOMPLETE'.
      DATA(missing) = VALUE string_table( ).
      LOOP AT result-observed_missing INTO DATA(point).
        APPEND observation_point( point ) TO missing.
      ENDLOOP.
      IF missing IS NOT INITIAL.
        text = text && |请补取同次运行、同一键的{ concat_lines_of( table = missing sep = '、' ) }。|.
      ELSEIF result-outcome = 'OBSERVATION_INTERVAL'.
        text = text && '请在这两个观测点之间补取同一行的逐阶段处理记录。'.
      ENDIF.
    ENDIF.
    summary = text && '结论限所提供的同次记录，内表追加点不能证明最终清单内容。'.
    LOOP AT result-normalized_sample_key INTO DATA(key).
      APPEND |{ key-name }={ key-value }| TO details.
    ENDLOOP.
    LOOP AT result-reported_events INTO DATA(event).
      APPEND |{ result-physical_include }:{ event-physical_line } { observation_point( event-event ) }，{ event-row_count } 行，MENGE={ event-quantity }| TO details.
    ENDLOOP.
    IF result-outcome = 'OBSERVATION_EXACT'.
      APPEND result-observed_source TO details.
    ENDIF.
  ENDMETHOD.

  METHOD stage_summary.
    CHECK result-status = 'OK' AND result-stock_outcome IS NOT INITIAL AND result-lookups > 0
      AND result-evidence_kind = 'CURRENT_READ_ONLY_SAMPLE' AND result-source_tables IS NOT INITIAL.
    TRY.
        DATA(sources_text) = concat_lines_of( table = result-source_tables sep = '/' ).
        DATA(location) = result-physical_include.
        DATA(text) = CONV string( '' ).
        CASE result-stock_outcome.
          WHEN 'DROPPED'.
            DATA(loss) = result-first_stock_loss.
            CHECK loss-state = 'DROPPED' AND loss-before_rows = 1 AND loss-after_rows = 0 AND loss-line > 0.
            text = |首个可证实的掉行点是 { location }:{ loss-line }。|.
            IF loss-action_line > 0.
              text = text && |动作在第 { loss-action_line } 行。|.
            ENDIF.
            text = text && |{ loss-observed }（1 行 → 0 行）|.
          WHEN 'RETAINED_IN_OUTPUT'.
            DATA(append_step) = result-stock_stages[ step = 'IT_OUTPUT_APPEND' ].
            DATA(final_step) = result-stock_stages[ step = 'IT_OUTPUT_FINAL' ].
            CHECK result-stock_path = 'BATCH' AND append_step-state = 'KEPT' AND final_step-state = 'KEPT'
              AND append_step-line > 0 AND final_step-line > append_step-line
              AND append_step-after_rows = 1 AND final_step-before_rows = 1 AND final_step-after_rows = 1
              AND result-after_rows = 1 AND result-first_stock_loss IS INITIAL.
            text = |{ sources_text } 命中 1 行，数量 { result-stock_quantity } { result-stock_unit }。|
              && |回放在 { location }:{ append_step-line } 追加到 IT_OUTPUT，|
              && |末尾检查在第 { final_step-line } 行结束，仍保留 1 行。该批次没有掉行点。|.
          WHEN 'REACHES_OUTPUT_APPEND'.
            DATA(reached) = result-stock_stages[ step = 'IT_OUTPUT_APPEND' ].
            CHECK reached-state = 'KEPT' AND reached-line > 0 AND result-first_stock_loss IS INITIAL.
            text = |{ sources_text } 命中 1 行，数量 { result-stock_quantity } { result-stock_unit }，|
              && |已核验的条件未排除此行，可到达 { location }:{ reached-line } 的输出内表追加动作。|.
          WHEN 'KEY_NOT_FOUND'.
            DATA(source_table) = result-source_tables[ 1 ].
            text = |当前在 { location }:{ result-line } 对应 { source_table } 读取中没有候选行，尚无可核实的下游掉行步骤。|.
          WHEN 'INCOMPLETE'.
            DATA(last) = result-stock_stages[ lines( result-stock_stages ) ].
            text = |已核验到 { location }:{ last-line }，在此处缺少继续判断的证据。{ last-observed }|.
        ENDCASE.
        finding = text.
      CATCH cx_sy_itab_line_not_found.
        CLEAR finding.
    ENDTRY.
  ENDMETHOD.

  METHOD execute.
    CLEAR: words, sites, pos, issue, sources, columns, where_atoms, join_atoms,
           answer, wildcard, fingerprint_rows, stock_source.
    request = input.
    request-mode = effective_mode( request-mode ).
    answer-mode = request-mode.
    answer-binding_state = 'NOT_CHECKED'.
    answer-version = '2.1'.
    answer-system_id = sy-sysid.
    answer-client = sy-mandt.
    answer-actor = sy-uname.
    GET TIME STAMP FIELD answer-checked_at.
    TRY.
        IF request-mode = 'SIMULATE'.
          simulate( ).
          result = answer.
          RETURN.
        ENDIF.
        IF request-mode <> 'PLAN' AND request-mode <> 'REPLAY'
            AND request-mode <> 'TRACE' AND request-mode <> 'COMPARE' AND request-mode <> 'STOCK_FLOW'.
          answer-status = 'INVALID_INPUT'.
          answer-message = 'Use PLAN, REPLAY, TRACE, COMPARE, SIMULATE or STOCK_FLOW.'.
          result = answer. RETURN.
        ENDIF.
        IF request-mode = 'COMPARE' AND lines( request-observations ) <> 1.
          answer-status = 'INVALID_OBSERVATION'.
          answer-message = 'COMPARE 需要提供一条待对照的运行观测。'.
          result = answer. RETURN.
        ENDIF.
        IF request-mode = 'COMPARE' AND request-observations[ 1 ]-scope IS NOT INITIAL
            AND request-observations[ 1 ]-scope <> stock_observation_scope.
          answer-status = 'INVALID_OBSERVATION'.
          answer-message = '不支持该现场观测范围。'.
          result = answer. RETURN.
        ENDIF.
        DATA single_run TYPE abap_bool.
        single_run = boolc( request-mode = 'COMPARE' AND
          line_exists( request-observations[ scope = stock_observation_scope ] ) ).
        IF request-line <= 0 OR request-column < 0 OR request-max_rows < 0 OR request-max_rows > max_output
            OR lines( request-sql_bindings ) > max_where OR lines( request-screen_inputs ) > max_where
            OR lines( request-sample_key ) > 8 OR lines( request-driver_rows ) > max_driver.
          answer-status = 'INVALID_INPUT'.
          answer-message = '定位需要物理行号。每题最多 8 个驱动样例，结果上限 20。'.
          result = answer. RETURN.
        ENDIF.
        DATA(context) = NEW zcl_ai_sql_context( )->read_sql_context( VALUE #(
          mode = 'DETAIL' object_type = request-object_type object_name = request-object_name
          package_name = request-package_name line = request-line column = request-column ) ).
        answer-program = context-root-object_name.
        IF context-root-owner_type = 'PROG' AND context-root-owner_name IS NOT INITIAL.
          answer-program = context-root-owner_name.
        ENDIF.
        answer-source_issues = context-issues.
        answer-status = context-status.
        answer-message = context-message.
        IF context-status <> 'OK' OR context-detail-source_text IS INITIAL.
          IF context-status = 'OK'. answer-status = 'SOURCE_UNAVAILABLE'. ENDIF.
          result = answer. RETURN.
        ENDIF.
        DATA(location) = context-detail-statement.
        answer-physical_include = location-physical_include.
        answer-line = location-start_line.
        answer-column = location-start_column.
        answer-source_version = 'ACTIVE'.
        answer-source_sha256 = hash( context-detail-source_text ).
        IF answer-source_sha256 IS INITIAL.
          answer-status = 'SOURCE_FINGERPRINT_UNAVAILABLE'.
          result = answer. RETURN.
        ENDIF.
        answer-context_issues = context-detail-issues.
        IF request-mode = 'PLAN' OR request-mode = 'TRACE'.
          answer-plan_basis = '仅描述语句结构，未核取数准入。样例键仅限定样例，屏幕输入不等于派生后的宿主值。'
            && '传入绑定及来源声明未经现场核实，驱动行不保证完整。'.
        ENDIF.
        parse( context-detail-source_text ).
        " 字典覆盖缺口可由本次独立的活动字典和逐列解析补证，不能静默越过未支持的语法。
        LOOP AT answer-context_issues INTO DATA(gap).
          IF issue IS NOT INITIAL. EXIT. ENDIF.
          CASE gap.
            WHEN 'DDIC_SOURCE_UNVERIFIED' OR 'FIELD_UNRESOLVED'.
              CONTINUE.
            WHEN OTHERS.
              issue = |Unresolved SELECT context: { gap }.|.
          ENDCASE.
        ENDLOOP.
        IF issue IS NOT INITIAL.
          answer-status = 'UNSUPPORTED_SQL'.
          answer-message = issue.
          result = answer. RETURN.
        ENDIF.
        CLEAR answer-message.
        answer-status = 'OK'.
        answer-evidence_kind = 'STATIC_SOURCE'.
        answer-screen_inputs = request-screen_inputs.
        answer-sample_key = request-sample_key.
        LOOP AT sources INTO DATA(source).
          APPEND CONV string( source-name ) TO answer-source_tables.
        ENDLOOP.
        IF sources IS NOT INITIAL. answer-required_keys = key_profile( sources[ 1 ]-name ). ENDIF.
        describe_plan( ).
        DATA: mard_flow TYPE abap_bool, batch_flow TYPE abap_bool.
        mard_flow = boolc( answer-line = 903 AND lines( sources ) = 1
          AND line_exists( answer-source_tables[ table_line = 'MARD' ] ) ).
        batch_flow = boolc( answer-line = 752 AND answer-join_kind = 'INNER'
          AND lines( sources ) = 2 AND line_exists( answer-source_tables[ table_line = 'MCHB' ] )
          AND line_exists( answer-source_tables[ table_line = 'ZCHB' ] ) ).
        " 计划和实际处理共用原专项范围。执行仍需核对完整指纹、身份和数据权限。
        DATA(supported_flow) = boolc( answer-program = 'ZMMR020N' AND answer-physical_include = answer-program
          AND ( mard_flow = abap_true OR ( single_run = abap_false AND batch_flow = abap_true ) ) ).
        IF ( request-mode = 'PLAN' OR request-mode = 'TRACE' OR request-mode = 'REPLAY' )
          AND supported_flow = abap_true.
          answer-followup_mode = 'STOCK_FLOW'.
        ENDIF.
        IF ( request-mode = 'STOCK_FLOW' OR single_run = abap_true ) AND supported_flow <> abap_true.
          answer-status = 'UNSUPPORTED_STOCK_FLOW'.
          answer-message = '当前库存回放仅支持已核验的 MCHB/ZCHB 普通批次及 MARD 非批次路径。同次现场记录对照仅支持 MARD。'.
        ELSEIF request-mode = 'TRACE'.
          trace_flow( root = context-root end_line = location-end_line ).
        ELSEIF request-mode <> 'PLAN'.
          IF source_permitted( ) = abap_false.
            answer-status = 'AUTHORIZATION_DENIED'.
            answer-message = '该活动源码和数据范围没有可验证的准入策略。'.
          ELSE.
            verify_bindings( ).
            IF answer-status = 'MISSING_BINDING'.
              answer-binding_state = 'MISSING'.
            ELSEIF answer-status = 'INVALID_BINDING'.
              answer-binding_state = 'INVALID'.
            ELSEIF answer-status = 'OK' AND answer-required_bindings IS NOT INITIAL.
              answer-binding_state = 'CHECKED'.
            ENDIF.
            IF answer-status = 'OK'.
              IF request-mode = 'STOCK_FLOW'.
                IF batch_flow = abap_true.
                  batch_stock_replay( ).
                ELSE.
                  stock_replay( ).
                ENDIF.
              ELSEIF single_run = abap_true.
                compare_stock_observation( ).
              ELSE.
                replay( ).
              ENDIF.
              " 只做语义诊断的空驱动没有当前数据，不能当作当前读取参与对照。
              IF request-mode = 'COMPARE' AND single_run = abap_false AND answer-status = 'OK' AND answer-lookups > 0.
                compare_observed( ).
              ENDIF.
              IF answer-status = 'OK' AND answer-lookups > 0 AND answer-evidence_kind = 'STATIC_SOURCE'.
                answer-evidence_kind = 'CURRENT_READ_ONLY_SAMPLE'.
              ENDIF.
            ENDIF.
          ENDIF.
        ENDIF.
      CATCH cx_root.
        CLEAR: answer-rows, answer-conditions.
        answer-status = 'DIAGNOSTIC_ERROR'.
        answer-message = '复演未完成，无法确认数据结果。'.
    ENDTRY.
    IF answer-status = 'INVALID_BINDING'. answer-binding_state = 'INVALID'. ENDIF.
    IF answer-status <> 'OK'.
      CLEAR answer-followup_mode.
      IF request-mode = 'REPLAY' OR request-mode = 'COMPARE' OR request-mode = 'STOCK_FLOW'.
        " 失败不能带入局部结果或未成立的业务判断。保留已发生的读取次数、指纹和输入诊断。
        CLEAR: answer-outcome, answer-rows, answer-conditions, answer-source_matches, answer-duplicate_rows,
          answer-truncated, answer-conditions_truncated, answer-notes, answer-before_rows, answer-after_rows,
          answer-observed_rows, answer-delta_rows, answer-quantity_field, answer-observed_quantity,
          answer-current_quantity, answer-delta_quantity, answer-first_reported_row_change, answer-first_reported_qty_change,
          answer-reported_events, answer-observed_from, answer-observed_to, answer-observed_action_line,
          answer-observed_missing, answer-observed_source, answer-observed_run_id, answer-observed_origin,
          answer-observed_captured_utc, answer-stock_outcome, answer-stock_stages, answer-first_stock_loss,
          answer-stock_quantity, answer-stock_unit, answer-stock_path.
        answer-evidence_kind = COND #( WHEN answer-plan_complete = abap_true THEN 'STATIC_SOURCE' ELSE '' ).
      ENDIF.
    ENDIF.
    result = answer.
  ENDMETHOD.

  METHOD hash.
    TRY.
        cl_abap_message_digest=>calculate_hash_for_char(
          EXPORTING if_algorithm = 'SHA256' if_data = value
          IMPORTING ef_hashstring = digest ).
        digest = to_lower( digest ).
      CATCH cx_root.
        CLEAR digest.
    ENDTRY.
  ENDMETHOD.

  METHOD valid_name.
    FIND REGEX '^[A-Z][A-Z0-9_]{0,29}$' IN name.
    ok = boolc( sy-subrc = 0 ).
  ENDMETHOD.

  METHOD peek.
    IF pos > 0 AND pos <= lines( words ). word = words[ pos ]. ENDIF.
  ENDMETHOD.

  METHOD take.
    word = peek( ).
    ADD 1 TO pos.
  ENDMETHOD.

  METHOD require.
    IF take( ) <> word AND issue IS INITIAL.
      issue = |Expected { word } in the supported static SELECT grammar.|.
    ENDIF.
  ENDMETHOD.

  METHOD parse.
    DATA input_lines TYPE string_table.
    DATA tokens TYPE STANDARD TABLE OF stokesx WITH EMPTY KEY.
    DATA statements TYPE STANDARD TABLE OF sstmnt WITH EMPTY KEY.
    SPLIT source_text AT cl_abap_char_utilities=>newline INTO TABLE input_lines.
    SCAN ABAP-SOURCE input_lines TOKENS INTO tokens STATEMENTS INTO statements WITH ANALYSIS.
    IF sy-subrc <> 0 OR lines( statements ) <> 1 OR lines( tokens ) > 240.
      issue = 'Only one short, static SELECT statement is eligible.'. RETURN.
    ENDIF.
    LOOP AT tokens INTO DATA(token).
      " SCAN 相对于语句片段，只有首行需要加回语句起始列偏移。
      DATA(site) = VALUE ty_site( line = answer-line + token-row - 1 column = token-col + 1 ).
      IF token-row = 1. site-column = site-column + answer-column - 1. ENDIF.
      DATA(word) = token-str.
      IF word CP '''*'.
        APPEND word TO words. APPEND site TO sites.
      ELSE.
        REPLACE ALL OCCURRENCES OF '(' IN word WITH ' ( '.
        REPLACE ALL OCCURRENCES OF ')' IN word WITH ' ) '.
        REPLACE ALL OCCURRENCES OF ',' IN word WITH ' , '.
        DATA(parts) = VALUE string_table( ).
        SPLIT condense( word ) AT space INTO TABLE parts.
        DATA(offset) = 0.
        LOOP AT parts INTO DATA(part) WHERE table_line IS NOT INITIAL.
          FIND FIRST OCCURRENCE OF part IN SECTION OFFSET offset OF token-str MATCH OFFSET DATA(at_col).
          IF sy-subrc <> 0. issue = 'Unresolved SQL token position.'. RETURN. ENDIF.
          APPEND VALUE #( line = site-line column = site-column + at_col ) TO sites.
          offset = at_col + strlen( part ).
          APPEND to_upper( part ) TO words.
        ENDLOOP.
      ENDIF.
    ENDLOOP.
    pos = 1.
    require( 'SELECT' ).
    READ TABLE words TRANSPORTING NO FIELDS WITH KEY table_line = 'FROM'.
    IF sy-subrc <> 0. issue = 'SELECT without a static FROM is unsupported.'. RETURN. ENDIF.
    DATA(from_pos) = sy-tabix.
    DATA(target_pos) = 0.
    LOOP AT words INTO DATA(leading) FROM 2 TO from_pos.
      IF leading = 'INTO' OR leading = 'APPENDING'. target_pos = sy-tabix. EXIT. ENDIF.
    ENDLOOP.
    pos = from_pos + 1.
    load_source( ).
    IF peek( ) = 'INNER' OR peek( ) = 'LEFT' OR peek( ) = 'JOIN'.
      answer-join_kind = 'INNER'.
      IF peek( ) = 'INNER'. take( ).
      ELSEIF peek( ) = 'LEFT'. take( ). require( 'OUTER' ). answer-join_kind = 'LEFT'.
      ENDIF.
      require( 'JOIN' ).
      load_source( ).
      require( 'ON' ).
      parse_predicates( EXPORTING is_join = abap_true CHANGING atoms = join_atoms ).
    ENDIF.
    IF issue IS NOT INITIAL. RETURN. ENDIF.
    DATA(after_sources) = pos.
    pos = 2.
    DATA(projection_end) = from_pos - 1.
    IF target_pos > 0. projection_end = target_pos - 1. ENDIF.
    parse_projection( projection_end ).
    IF issue IS NOT INITIAL. RETURN. ENDIF.
    IF ( columns IS INITIAL AND wildcard = abap_false ) OR ( wildcard = abap_true AND lines( sources ) > 1 ).
      issue = 'Only explicit projection or a single-table star is supported.'. RETURN.
    ENDIF.
    IF target_pos > 0.
      pos = target_pos.
      parse_target( ).
      IF pos <> from_pos. issue = 'Unsupported content before FROM.'. RETURN. ENDIF.
    ENDIF.
    pos = after_sources.
    IF target_pos = 0. parse_target( ). ENDIF.
    IF issue IS NOT INITIAL. RETURN. ENDIF.
    IF peek( ) = 'FOR'.
      take( ). require( 'ALL' ). require( 'ENTRIES' ). require( 'IN' ).
      answer-driver_name = take( ).
      IF valid_name( answer-driver_name ) = abap_false OR lines( sources ) <> 1.
        issue = 'Unsupported FOR ALL ENTRIES driver or source.'. RETURN.
      ENDIF.
    ENDIF.
    require( 'WHERE' ).
    parse_predicates( EXPORTING is_join = abap_false CHANGING atoms = where_atoms ).
    IF peek( ) = '.'. take( ). ENDIF.
    IF issue IS INITIAL AND ( peek( ) IS NOT INITIAL OR where_atoms IS INITIAL ).
      issue = 'Unsupported syntax follows WHERE.'.
    ENDIF.
  ENDMETHOD.

  METHOD parse_target.
    IF peek( ) = 'APPENDING'. take( ).
    ELSE. require( 'INTO' ).
    ENDIF.
    IF peek( ) = 'CORRESPONDING'.
      take( ). require( 'FIELDS' ). require( 'OF' ).
    ENDIF.
    require( 'TABLE' ).
    answer-output_name = take( ).
    IF valid_name( answer-output_name ) = abap_false. issue = 'Unsupported SELECT target.'. ENDIF.
  ENDMETHOD.

  METHOD load_source.
    DATA(name) = take( ).
    IF valid_name( name ) = abap_false. issue = 'Dynamic or invalid SQL source.'. RETURN. ENDIF.
    DATA(item) = VALUE ty_source( name = name alias = name ).
    IF peek( ) = 'AS'. take( ). item-alias = take( ). ENDIF.
    IF valid_name( item-alias ) = abap_false OR line_exists( sources[ alias = item-alias ] ).
      issue = 'Unresolved or ambiguous alias.'. RETURN.
    ENDIF.
    DATA table_kind TYPE dd02l-tabclass.
    DATA client_dependent TYPE dd02l-clidep.
    SELECT SINGLE tabclass clidep INTO (table_kind, client_dependent) FROM dd02l
      WHERE tabname = item-name AND as4local = 'A' AND as4vers = '0000'.
    IF key_profile( item-name ) IS NOT INITIAL AND client_dependent <> abap_true.
      issue = |当前系统缺少可按客户端读取的活动库存来源 { item-name }，未执行重查。|. RETURN.
    ENDIF.
    IF item-name = 'ZMCHA'.
      IF table_kind <> 'VIEW'. issue = '库存来源与已核验的数据库视图类型不符。'. RETURN. ENDIF.
      DATA view_kind TYPE dd25l-viewclass.
      SELECT SINGLE viewclass INTO view_kind FROM dd25l
        WHERE viewname = item-name AND as4local = 'A' AND as4vers = '0000'.
      IF view_kind <> 'D'. issue = 'The permitted database view is inactive or changed.'. RETURN. ENDIF.
    ELSEIF table_kind <> 'TRANSP'.
      issue = 'A transparent table or the verified ZMCHA database view is required.'. RETURN.
    ENDIF.
    DATA table_package TYPE devclass.
    DATA repository_type TYPE tadir-object.
    SELECT SINGLE devclass object INTO (table_package, repository_type) FROM tadir
      WHERE pgmid = 'R3TR' AND ( object = 'TABL' OR object = 'VIEW' )
        AND obj_name = item-name AND delflag = space.
    IF sy-subrc <> 0. issue = 'Active table package is unavailable.'. RETURN. ENDIF.
    AUTHORITY-CHECK OBJECT 'S_DEVELOP'
      ID 'ACTVT' FIELD '03' ID 'DEVCLASS' FIELD table_package
      ID 'OBJTYPE' FIELD repository_type ID 'OBJNAME' FIELD item-name ID 'P_GROUP' DUMMY.
    IF sy-subrc <> 0. issue = 'Active DDIC definition is outside the current display entitlement.'. RETURN. ENDIF.
    CALL FUNCTION 'DDIF_FIELDINFO_GET'
      EXPORTING tabname = item-name
      TABLES dfies_tab = item-fields EXCEPTIONS OTHERS = 1.
    IF sy-subrc <> 0 OR item-fields IS INITIAL. issue = 'Active DDIC schema is unavailable.'. RETURN. ENDIF.
    APPEND item TO sources.
  ENDMETHOD.

  METHOD field.
    DATA alias TYPE string.
    DATA name TYPE string.
    IF token CS '~'. SPLIT token AT '~' INTO alias name. ELSE. name = token. ENDIF.
    IF valid_name( name ) = abap_false OR name = 'MANDT'. RETURN. ENDIF.
    LOOP AT sources INTO DATA(tab).
      DATA(index) = sy-tabix.
      IF alias IS NOT INITIAL AND alias <> tab-alias. CONTINUE. ENDIF.
      IF line_exists( tab-fields[ fieldname = name ] ).
        IF column-source_index > 0. CLEAR column. RETURN. ENDIF.
        column = VALUE #( source_index = index field = name output_name = name ).
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD parse_projection.
    IF last = pos AND peek( ) = '*'.
      wildcard = abap_true.
      RETURN.
    ENDIF.
    WHILE pos <= last.
      DATA(word) = take( ).
      IF word = ','. CONTINUE. ENDIF.
      DATA(col) = field( word ).
      IF col-source_index = 0. issue = 'Only unambiguous active DDIC columns are supported in SELECT.'. RETURN. ENDIF.
      IF peek( ) = 'AS'. take( ). col-output_name = take( ). ENDIF.
      IF valid_name( col-output_name ) = abap_false OR line_exists( columns[ output_name = col-output_name ] ).
        issue = 'Unsupported or ambiguous output field.'. RETURN.
      ENDIF.
      APPEND col TO columns.
      IF lines( columns ) > 24. issue = 'Projection exceeds 24 fields.'. RETURN. ENDIF.
    ENDWHILE.
  ENDMETHOD.

  METHOD parse_predicates.
    DATA(group) = 1.
    WHILE issue IS INITIAL.
      " 组内允许 OR。无括号时只接受独立的纯 OR，避免改变 AND/OR 优先级。
      DATA: has_or TYPE abap_bool, flat_or TYPE abap_bool.
      has_or = boolc( peek( ) = '(' AND is_join = abap_false ).
      IF has_or = abap_true AND answer-driver_name IS NOT INITIAL.
        issue = 'Boolean groups in a FOR ALL ENTRIES predicate are outside the bounded replay grammar.'.
        RETURN.
      ENDIF.
      IF has_or = abap_true. take( ). ENDIF.
      WHILE issue IS INITIAL.
        DATA(atom) = read_atom( is_join = is_join group_no = group ).
        IF issue IS NOT INITIAL. RETURN. ENDIF.
        APPEND atom TO atoms.
        IF lines( atoms ) > max_where. issue = 'Too many SQL predicates.'. RETURN. ENDIF.
        IF peek( ) <> 'OR'. EXIT. ENDIF.
        IF has_or = abap_false.
          IF is_join = abap_true OR group <> 1 OR answer-driver_name IS NOT INITIAL.
            issue = 'Unsupported OR outside an explicit WHERE group.'. RETURN.
          ENDIF.
          flat_or = abap_true.
        ENDIF.
        take( ).
      ENDWHILE.
      IF has_or = abap_true. require( ')' ). ENDIF.
      IF peek( ) <> 'AND'. EXIT. ENDIF.
      IF flat_or = abap_true. issue = 'Mixed AND/OR without explicit grouping.'. RETURN. ENDIF.
      take( ).
      ADD 1 TO group.
    ENDWHILE.
  ENDMETHOD.

  METHOD read_atom.
    atom-left = field( take( ) ).
    atom-operator = take( ).
    atom-group_no = group_no.
    CASE atom-operator.
      WHEN 'EQ'. atom-operator = '='.
      WHEN 'NE'. atom-operator = '<>'.
      WHEN 'LT'. atom-operator = '<'.
      WHEN 'LE'. atom-operator = '<='.
      WHEN 'GT'. atom-operator = '>'.
      WHEN 'GE'. atom-operator = '>='.
    ENDCASE.
    DATA(rhs_index) = pos.
    DATA(rhs) = take( ).
    IF atom-left-source_index = 0 OR rhs IS INITIAL.
      issue = 'SQL predicate field or operand cannot be resolved.'. RETURN.
    ENDIF.
    IF is_join = abap_true.
      atom-reference = field( rhs ).
      IF atom-operator <> '=' OR atom-reference-source_index = 0 OR atom-left-source_index = atom-reference-source_index.
        issue = 'JOIN accepts only equality between columns of two sources.'. RETURN.
      ENDIF.
      atom-kind = 'FIELD'.
    ELSEIF atom-operator = 'IN'.
      atom-kind = 'RANGE'.
      atom-right = rhs.
    ELSEIF atom-operator = '=' OR atom-operator = '<>' OR atom-operator = '<' OR atom-operator = '>'
        OR atom-operator = '<=' OR atom-operator = '>='.
      IF rhs CP '''*'''.
        atom-kind = 'LITERAL'.
        atom-right = substring( val = rhs off = 1 len = strlen( rhs ) - 2 ).
        REPLACE ALL OCCURRENCES OF '''''' IN atom-right WITH ''''.
      ELSEIF rhs CO '0123456789' AND rhs IS NOT INITIAL.
        atom-kind = 'LITERAL'. atom-right = rhs.
      ELSEIF answer-driver_name IS NOT INITIAL AND rhs CS '-'.
        DATA(driver) = CONV string( '' ).
        SPLIT rhs AT '-' INTO driver atom-right.
        IF driver <> answer-driver_name OR valid_name( atom-right ) = abap_false OR atom-operator <> '='.
          issue = 'The FAE driver operand must be an exact same-table field.'. RETURN.
        ENDIF.
        atom-kind = 'DRIVER'.
      ELSE.
        atom-kind = 'SCALAR'. atom-right = rhs.
      ENDIF.
    ELSE.
      issue = |Unsupported predicate operator { atom-operator }|. RETURN.
    ENDIF.
    IF atom-kind = 'RANGE' OR atom-kind = 'SCALAR'.
      REPLACE REGEX '^@' IN atom-right WITH ''.
      FIND REGEX '^[A-Z][A-Z0-9_]{0,29}(-[A-Z][A-Z0-9_]{0,29})?$' IN atom-right.
      IF sy-subrc <> 0. issue = 'Unsupported SQL host operand.'. RETURN. ENDIF.
      " 旧式裸名在任何来源中有同名列时，单凭词法不能确认为宿主。显式宿主和结构分量不受此限制。
      IF rhs(1) <> '@' AND rhs NS '-'.
        LOOP AT sources ASSIGNING FIELD-SYMBOL(<origin>).
          IF line_exists( <origin>-fields[ fieldname = atom-right ] ).
            atom-kind = 'AMBIGUOUS'.
            issue = |Ambiguous column or host { rhs } at { sites[ rhs_index ]-line }:{ sites[ rhs_index ]-column }.|.
            EXIT.
          ENDIF.
        ENDLOOP.
      ENDIF.
      IF issue IS INITIAL AND NOT line_exists( answer-required_bindings[ table_line = atom-right ] ).
        APPEND atom-right TO answer-required_bindings.
      ENDIF.
    ENDIF.
    describe_use( atom = atom site = sites[ rhs_index ] is_join = is_join ).
  ENDMETHOD.

  METHOD describe_use.
    " 按谓词右值的物理使用点记录，不按宿主名去重，也不占用字段释义的限额。
    CHECK request-mode = 'PLAN' OR request-mode = 'TRACE'.
    ASSIGN sources[ atom-left-source_index ] TO FIELD-SYMBOL(<src>).
    ASSIGN <src>-fields[ fieldname = atom-left-field ] TO FIELD-SYMBOL(<dd>).
    DATA(item) = VALUE ty_use( clause = COND #( WHEN is_join = abap_true THEN 'ON' ELSE 'WHERE' )
      group_no = atom-group_no line = site-line column = site-column source_table = <src>-name
      source_alias = <src>-alias field_name = atom-left-field operator = atom-operator
      ddic_type = |{ <dd>-rollname } { <dd>-datatype }({ CONV i( <dd>-leng ) },{ CONV i( <dd>-decimals ) })|
      value_kind = atom-kind operand = atom-right ).
    CASE atom-kind.
      WHEN 'FIELD'.
        item-operand = |{ sources[ atom-reference-source_index ]-alias }~{ atom-reference-field }|.
      WHEN 'DRIVER'.
        item-operand = |{ answer-driver_name }-{ atom-right }|.
      WHEN 'SCALAR' OR 'RANGE'.
        " PLAN 不校验值，也不接受模型自行声明的运行现场身份。
        item-input_state = 'NOT_SUPPLIED'.
        LOOP AT request-sql_bindings ASSIGNING FIELD-SYMBOL(<input>).
          CHECK to_upper( condense( <input>-name ) ) = atom-right.
          IF item-input_state <> 'NOT_SUPPLIED' OR ( <input>-empty_range_supplied = abap_true
            AND ( atom-kind <> 'RANGE' OR <input>-ranges IS NOT INITIAL ) ).
            item-input_state = 'CONFLICT'. EXIT.
          ENDIF.
          item-input_state = COND #( WHEN <input>-empty_range_supplied = abap_true THEN 'EMPTY_CLAIM'
            WHEN <input>-ranges IS INITIAL THEN 'NO_VALUES' ELSE 'UNVERIFIED' ).
        ENDLOOP.
        IF item-input_state = 'NOT_SUPPLIED'.
          LOOP AT request-screen_inputs ASSIGNING FIELD-SYMBOL(<screen>).
            IF to_upper( condense( <screen>-name ) ) = atom-right.
              item-input_state = 'SCREEN_ONLY'. EXIT.
            ENDIF.
          ENDLOOP.
        ENDIF.
    ENDCASE.
    APPEND item TO answer-predicate_uses.
  ENDMETHOD.

  METHOD typed_value.
    DATA(tab) = sources[ column-source_index ].
    DATA(metadata) = tab-fields[ fieldname = column-field ].
    DATA(normalized) = value.
    IF strlen( value ) > 120 OR ( format <> 'INTERNAL' AND format <> 'EXTERNAL' ).
      issue = 'A bound value must declare INTERNAL or EXTERNAL format and be at most 120 characters.'.
      RETURN.
    ENDIF.
    TRY.
        DATA structure TYPE REF TO data.
        CREATE DATA structure TYPE (tab-name).
        ASSIGN structure->* TO FIELD-SYMBOL(<structure>).
        ASSIGN COMPONENT metadata-fieldname OF STRUCTURE <structure> TO FIELD-SYMBOL(<prototype>).
        CREATE DATA ref LIKE <prototype>.
        ASSIGN ref->* TO FIELD-SYMBOL(<typed>).
        IF metadata-inttype = 'C' OR metadata-inttype = 'N' OR metadata-inttype = 'D' OR metadata-inttype = 'T'.
          IF strlen( value ) > metadata-leng.
            CLEAR ref. issue = |Value exceeds DDIC length for { column-field }.|. RETURN.
          ENDIF.
          IF metadata-inttype = 'N' AND ( value IS INITIAL OR value CN '0123456789' ).
            CLEAR ref. issue = |Invalid numeric text for { column-field }.|. RETURN.
          ENDIF.
          IF metadata-inttype = 'D' AND ( strlen( value ) <> 8 OR value CN '0123456789' ).
            CLEAR ref. issue = |Use YYYYMMDD for { column-field }.|. RETURN.
          ENDIF.
          IF metadata-inttype = 'T' AND ( strlen( value ) <> 6 OR value CN '0123456789' ).
            CLEAR ref. issue = |Use HHMMSS for { column-field }.|. RETURN.
          ENDIF.
          IF format = 'EXTERNAL' OR metadata-convexit = 'MATN1' OR metadata-convexit = 'ALPHA'.
            CASE metadata-convexit.
              WHEN 'MATN1'.
                CALL FUNCTION 'CONVERSION_EXIT_MATN1_INPUT'
                  EXPORTING input = value IMPORTING output = <typed> EXCEPTIONS OTHERS = 1.
              WHEN 'ALPHA'.
                CALL FUNCTION 'CONVERSION_EXIT_ALPHA_INPUT'
                  EXPORTING input = value IMPORTING output = <typed> EXCEPTIONS OTHERS = 1.
              WHEN space. <typed> = normalized. RETURN.
              WHEN OTHERS.
                CLEAR ref. issue = |Unverified DDIC conversion for { column-field }.|. RETURN.
            ENDCASE.
            IF sy-subrc <> 0.
              CLEAR ref. issue = |DDIC conversion failed for { column-field }.|. RETURN.
            ENDIF.
            IF format = 'INTERNAL' AND CONV string( <typed> ) <> value.
              CLEAR ref.
              issue = |{ column-field } is not canonical in INTERNAL format. Pass the original input as EXTERNAL.|.
            ENDIF.
            RETURN.
          ENDIF.
        ELSEIF metadata-inttype = 'P' OR metadata-inttype = 'I' OR metadata-inttype = 'S' OR metadata-inttype = 'B'.
          FIND REGEX '^[+-]?[0-9]+(\.[0-9]+)?$' IN value.
          IF sy-subrc <> 0.
            CLEAR ref. issue = |Invalid decimal value for { column-field }.|. RETURN.
          ENDIF.
          DATA integer_part TYPE string.
          DATA fraction TYPE string.
          SPLIT value AT '.' INTO integer_part fraction.
          IF strlen( fraction ) > metadata-decimals.
            CLEAR ref. issue = |Value exceeds DDIC decimal precision for { column-field }.|. RETURN.
          ENDIF.
        ELSE.
          CLEAR ref. issue = |Unsupported DDIC value type for { column-field }.|. RETURN.
        ENDIF.
        <typed> = normalized.
      CATCH cx_root.
        CLEAR ref.
        issue = |Value cannot be bound to the DDIC type of { column-field }.|.
    ENDTRY.
  ENDMETHOD.

  METHOD verify_bindings.
    DATA seen TYPE SORTED TABLE OF string WITH UNIQUE KEY table_line.
    LOOP AT request-sql_bindings ASSIGNING FIELD-SYMBOL(<binding>).
      <binding>-name = to_upper( condense( <binding>-name ) ).
      <binding>-format = to_upper( condense( <binding>-format ) ).
      IF NOT line_exists( answer-required_bindings[ table_line = <binding>-name ] )
          OR lines( <binding>-ranges ) > 20.
        answer-status = 'INVALID_BINDING'.
        answer-message = 'Only listed SQL host bindings with at most 20 range entries are allowed.'.
        RETURN.
      ENDIF.
      IF <binding>-empty_range_supplied IS NOT INITIAL AND <binding>-empty_range_supplied <> abap_true.
        answer-status = 'INVALID_BINDING'.
        answer-message = |Invalid empty range flag for { <binding>-name }.|.
        RETURN.
      ENDIF.
      IF <binding>-empty_range_supplied = abap_true AND <binding>-ranges IS NOT INITIAL.
        answer-status = 'INVALID_BINDING'.
        answer-message = |{ <binding>-name } cannot supply both range entries and an empty range flag.|.
        RETURN.
      ENDIF.
      IF ( <binding>-ranges IS NOT INITIAL OR <binding>-empty_range_supplied = abap_true )
          AND <binding>-format <> 'INTERNAL' AND <binding>-format <> 'EXTERNAL'.
        answer-status = 'INVALID_BINDING'.
        answer-message = |SQL binding { <binding>-name } requires INTERNAL or EXTERNAL format.|.
        RETURN.
      ENDIF.
      INSERT <binding>-name INTO TABLE seen.
      IF sy-subrc <> 0.
        answer-status = 'INVALID_BINDING'. answer-message = 'A SQL binding name was supplied more than once.'. RETURN.
      ENDIF.
    ENDLOOP.
    LOOP AT answer-required_bindings INTO DATA(name).
      READ TABLE request-sql_bindings ASSIGNING <binding> WITH KEY name = name.
      IF sy-subrc <> 0 OR ( <binding>-ranges IS INITIAL AND <binding>-empty_range_supplied <> abap_true ).
        APPEND name TO answer-missing_bindings.
      ENDIF.
    ENDLOOP.
    IF answer-missing_bindings IS NOT INITIAL.
      answer-status = 'MISSING_BINDING'.
      DATA(missing) = concat_lines_of( table = answer-missing_bindings sep = ', ' ).
      answer-message = |Missing SQL bindings { missing }. Selection-screen inputs do not supply SQL values automatically.|.
      RETURN.
    ENDIF.
    LOOP AT where_atoms INTO DATA(atom).
      IF atom-kind = 'RANGE' OR atom-kind = 'SCALAR' OR atom-kind = 'LITERAL'.
        DATA(typed_entries) = bound_values( atom ).
        IF issue IS NOT INITIAL.
          answer-status = 'INVALID_BINDING'. answer-message = issue. RETURN.
        ENDIF.
      ENDIF.
    ENDLOOP.
    answer-sql_bindings = request-sql_bindings.
  ENDMETHOD.

  METHOD bound_values.
    IF atom-kind = 'LITERAL'.
      DATA(literal) = typed_value( column = atom-left value = atom-right format = 'INTERNAL' ).
      IF literal IS BOUND. APPEND VALUE #( value = literal sign = 'I' option = 'EQ' ) TO values. ENDIF.
      RETURN.
    ENDIF.
    DATA(binding) = request-sql_bindings[ name = atom-right ].
    IF atom-kind = 'SCALAR'.
      IF lines( binding-ranges ) <> 1 OR binding-ranges[ 1 ]-sign <> 'I' OR binding-ranges[ 1 ]-option <> 'EQ'.
        issue = |Scalar binding { atom-right } requires a single I/EQ value.|. RETURN.
      ENDIF.
    ENDIF.
    LOOP AT binding-ranges INTO DATA(entry).
      IF ( entry-sign <> 'I' AND entry-sign <> 'E' ) OR
           ( entry-option <> 'EQ' AND entry-option <> 'BT' AND entry-option <> 'GE' AND entry-option <> 'LE'
             AND entry-option <> 'NE' AND entry-option <> 'GT' AND entry-option <> 'LT' ).
        issue = |Unsupported range entry for { atom-right }.|. RETURN.
      ENDIF.
      IF entry-option = 'BT' AND entry-high IS INITIAL.
        issue = |Range { atom-right } requires a high value for BT.|. RETURN.
      ENDIF.
      DATA(typed) = VALUE ty_range_data( sign = entry-sign option = entry-option
        value = typed_value( column = atom-left value = entry-low format = binding-format ) ).
      IF typed-value IS NOT BOUND. RETURN. ENDIF.
      IF entry-option = 'BT'.
        typed-high = typed_value( column = atom-left value = entry-high format = binding-format ).
        IF typed-high IS NOT BOUND. RETURN. ENDIF.
        ASSIGN typed-value->* TO FIELD-SYMBOL(<low>).
        ASSIGN typed-high->* TO FIELD-SYMBOL(<high>).
        IF <low> > <high>. issue = |Range { atom-right } has reversed bounds.|. RETURN. ENDIF.
      ENDIF.
      APPEND typed TO values.
    ENDLOOP.
  ENDMETHOD.

  METHOD compare.
    CASE operation.
      WHEN '=' OR 'EQ'. ok = boolc( actual = expected ).
      WHEN '<>' OR 'NE'. ok = boolc( actual <> expected ).
      WHEN '>' OR 'GT'. ok = boolc( actual > expected ).
      WHEN '>=' OR 'GE'. ok = boolc( actual >= expected ).
      WHEN '<' OR 'LT'. ok = boolc( actual < expected ).
      WHEN '<=' OR 'LE'. ok = boolc( actual <= expected ).
    ENDCASE.
  ENDMETHOD.

  METHOD value_at.
    DATA(row) = left.
    IF column-source_index = 2. row = right. ENDIF.
    CHECK row IS BOUND.
    ASSIGN row->* TO FIELD-SYMBOL(<line>).
    ASSIGN COMPONENT column-field OF STRUCTURE <line> TO FIELD-SYMBOL(<field>).
    IF sy-subrc = 0. GET REFERENCE OF <field> INTO ref. ENDIF.
  ENDMETHOD.

  METHOD evaluate_atom.
    DATA(found) = value_at( column = atom-left left = left right = right ).
    DATA(actual_text) = CONV string( '' ).
    IF found IS BOUND.
      ASSIGN found->* TO FIELD-SYMBOL(<actual>).
      actual_text = |{ <actual> }|.
      CASE atom-kind.
        WHEN 'FIELD'.
          DATA(other) = value_at( column = atom-reference left = left right = right ).
          IF other IS BOUND.
            ASSIGN other->* TO FIELD-SYMBOL(<other>).
            matches = compare( actual = <actual> expected = <other> operation = atom-operator ).
          ENDIF.
        WHEN 'DRIVER'.
          " 右侧分量已逐行映射到左侧键并按其字典类型转换，求值不再读取原始输入。
          ASSIGN COMPONENT atom-left-field OF STRUCTURE driver TO <other>.
          IF sy-subrc <> 0.
            issue = |Missing prepared key { atom-left-field }.|.
          ELSE.
            matches = compare( actual = <actual> expected = <other> operation = atom-operator ).
          ENDIF.
        WHEN 'RANGE' OR 'LITERAL' OR 'SCALAR'.
          DATA(entries) = bound_values( atom ).
          IF issue IS NOT INITIAL. RETURN. ENDIF.
          IF atom-kind = 'RANGE'.
            DATA(has_inclusion) = abap_false.
            DATA(included) = abap_false.
            DATA(excluded) = abap_false.
            LOOP AT entries INTO DATA(bound).
              ASSIGN bound-value->* TO FIELD-SYMBOL(<expected>).
              DATA(hit) = compare( actual = <actual> expected = <expected> operation = bound-option ).
              IF bound-option = 'BT'.
                ASSIGN bound-high->* TO FIELD-SYMBOL(<end>).
                hit = boolc( <actual> >= <expected> AND <actual> <= <end> ).
              ENDIF.
              IF bound-sign = 'I'.
                has_inclusion = abap_true.
                IF hit = abap_true. included = abap_true. ENDIF.
              ELSEIF hit = abap_true.
                excluded = abap_true.
              ENDIF.
            ENDLOOP.
            matches = boolc( excluded = abap_false AND ( has_inclusion = abap_false OR included = abap_true ) ).
          ELSE.
            bound = entries[ 1 ].
            ASSIGN bound-value->* TO <expected>.
            matches = compare( actual = <actual> expected = <expected> operation = atom-operator ).
          ENDIF.
      ENDCASE.
    ELSEIF atom-kind = 'RANGE'.
      matches = boolc( request-sql_bindings[ name = atom-right ]-ranges IS INITIAL ).
    ENDIF.
    IF lines( answer-conditions ) < 48.
      APPEND VALUE #( stage = COND #( WHEN atom-kind = 'FIELD' THEN 'JOIN_ON' ELSE 'WHERE' )
        source_table = sources[ atom-left-source_index ]-name field_name = atom-left-field operator = atom-operator
        value_kind = atom-kind reference = COND #( WHEN atom-kind = 'FIELD' THEN atom-reference-field ELSE atom-right )
        normalized_actual = actual_text matched = matches ) TO answer-conditions.
    ELSE.
      answer-conditions_truncated = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD evaluate.
    matches = abap_true.
    DATA(group_no) = 0.
    DATA(any_match) = abap_false.
    LOOP AT where_atoms INTO DATA(atom).
      IF atom-group_no <> group_no.
        IF group_no > 0 AND any_match = abap_false. matches = abap_false. ENDIF.
        group_no = atom-group_no.
        any_match = abap_false.
      ENDIF.
      IF evaluate_atom( atom = atom left = left right = right driver = driver ) = abap_true.
        any_match = abap_true.
      ENDIF.
    ENDLOOP.
    IF any_match = abap_false. matches = abap_false. ENDIF.
  ENDMETHOD.

  METHOD key_profile.
    " 授权策略使用业务键前缀。通用语法分析不依赖此目录。
    CASE tab.
      WHEN 'MARD'. keys = VALUE #( ( `MATNR` ) ( `WERKS` ) ( `LGORT` ) ).
      WHEN 'MCHB' OR 'ZCHB'. keys = VALUE #( ( `MATNR` ) ( `WERKS` ) ( `LGORT` ) ( `CHARG` ) ).
      WHEN 'ZMCHA'. keys = VALUE #( ( `MATNR` ) ( `WERKS` ) ( `CHARG` ) ).
    ENDCASE.
  ENDMETHOD.

  METHOD source_permitted.
    " 当前已验证的数据策略适用于 ZMM020 的当前库存范围。新增报表需提供自己的业务数据授权。
    CHECK answer-program = 'ZMMR020N' AND answer-physical_include = 'ZMMR020N'.
    CHECK answer-line = 752 OR answer-line = 903 OR answer-line = 1017.
    AUTHORITY-CHECK OBJECT 'S_TCODE' ID 'TCD' FIELD 'ZMM020'.
    CHECK sy-subrc = 0.
    DATA active_source TYPE string_table.
    READ REPORT 'ZMMR020N' INTO active_source STATE 'A'.
    CHECK sy-subrc = 0.
    CHECK hash( concat_lines_of( table = active_source sep = cl_abap_char_utilities=>newline ) ) = zmm020_source_hash.
    LOOP AT sources INTO DATA(source).
      IF key_profile( source-name ) IS INITIAL OR table_visible( source-name ) = abap_false. RETURN. ENDIF.
    ENDLOOP.
    IF request-mode = 'STOCK_FLOW' OR request-mode = 'COMPARE'.
      stock_source = active_source.
    ENDIF.
    ok = abap_true.
  ENDMETHOD.

  METHOD table_visible.
    " 无法落实表的行级组织限制时停止取数。
    DATA line_auth TYPE vimty_oc_type.
    CALL FUNCTION 'VIEW_AUTHORITY_CHECK'
      EXPORTING view_action = 'S' view_name = name
      CHANGING org_crit_inst = line_auth
      EXCEPTIONS OTHERS = 1.
    ok = boolc( sy-subrc = 0 AND line_auth IS NOT BOUND ).
  ENDMETHOD.

  METHOD stock_stage.
    DATA(stage) = VALUE ty_stock_stage( step = step state = state line = line action_line = action_line
      observed = observed condition = condition before_rows = before_rows
      after_rows = COND #( WHEN state = 'UNKNOWN' THEN -1 ELSE after_rows ) ).
    " 摘录必须来自同一次已核验指纹的活动报表。
    IF state = 'DROPPED' OR step = 'INTO_IT_KUCUN_N' OR step = 'IT_OUTPUT_APPEND' OR step = 'IT_OUTPUT_FINAL'.
      DATA(first_line) = COND i( WHEN step = 'INTO_IT_KUCUN_N' THEN 903 WHEN step = 'IT_OUTPUT_FINAL' THEN line - 4
        ELSE nmax( val1 = 1 val2 = line - 1 ) ).
      DATA(last_line) = COND i( WHEN step = 'INTO_IT_KUCUN_N' THEN 908 WHEN step = 'IT_OUTPUT_FINAL' THEN line
        ELSE nmax( val1 = line val2 = action_line ) + 1 ).
      DATA(excerpt) = VALUE string_table( ).
      LOOP AT stock_source INTO DATA(code) FROM first_line TO last_line.
        APPEND |{ sy-tabix } \| { code }| TO excerpt.
      ENDLOOP.
      stage-source_excerpt = concat_lines_of( table = excerpt sep = cl_abap_char_utilities=>newline ).
    ENDIF.
    APPEND stage TO answer-stock_stages.
    CASE state.
      WHEN 'DROPPED'.
        IF answer-first_stock_loss IS INITIAL. answer-first_stock_loss = stage. ENDIF.
        answer-stock_outcome = 'DROPPED'.
      WHEN 'UNKNOWN'. answer-stock_outcome = 'INCOMPLETE'.
    ENDCASE.
  ENDMETHOD.

  METHOD stock_range_empty.
    READ TABLE request-screen_inputs WITH KEY name = name INTO DATA(filter).
    IF sy-subrc = 0.
      empty = boolc( filter-empty_range_supplied = abap_true AND filter-ranges IS INITIAL ).
    ELSE.
      empty = request-stock_other_filters_empty.
    ENDIF.
  ENDMETHOD.

  METHOD stock_filter.
    READ TABLE request-screen_inputs WITH KEY name = name INTO DATA(filter).
    IF sy-subrc <> 0.
      IF request-stock_other_filters_empty = abap_true.
        filter-empty_range_supplied = abap_true.
      ELSE.
        stock_stage( step = name line = line state = 'UNKNOWN'
          observed = |需确认本次的 { name } 范围和值；空范围需要明确提供。| ).
        RETURN.
      ENDIF.
    ENDIF.
    IF filter-empty_range_supplied = abap_true AND filter-ranges IS INITIAL.
      stock_stage( step = name line = line state = 'KEPT' observed = |值 [{ actual }]；范围为空| condition = name ).
      passed = abap_true.
      RETURN.
    ENDIF.
    IF ( name <> 'S_MATKL' AND name <> 'S_MTART' ) OR lines( filter-ranges ) <> 1
      OR filter-empty_range_supplied = abap_true.
      stock_stage( step = name line = line state = 'UNKNOWN'
        observed = |该后处理范围暂不能回放。需取得 { name } 及该行通过此检查后的内表观测。| ).
      RETURN.
    ENDIF.
    DATA(entry) = filter-ranges[ 1 ].
    DATA(expected) = to_upper( entry-low ).
    DATA(width) = COND i( WHEN name = 'S_MATKL' THEN 9 ELSE 4 ).
    IF entry-sign <> 'I' OR entry-option <> 'EQ' OR entry-high IS NOT INITIAL
      OR expected IS INITIAL OR strlen( expected ) > width OR expected CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-/'.
      stock_stage( step = name line = line state = 'UNKNOWN'
        observed = |{ name } 当前仅支持确认的空范围或单个 I/EQ 条件。| ).
      RETURN.
    ENDIF.
    passed = boolc( actual = expected ).
    stock_stage( step = name line = line action_line = COND #( WHEN passed = abap_false THEN delete_line ELSE 0 )
      state = COND #( WHEN passed = abap_true THEN 'KEPT' ELSE 'DROPPED' )
      after_rows = COND #( WHEN passed = abap_true THEN 1 ELSE 0 )
      observed = |主数据值 [{ actual }]，筛选值 [{ expected }]| condition = |{ name } I/EQ| ).
  ENDMETHOD.

  METHOD stock_inputs.
    DATA(profile) = answer-required_keys.
    DATA(batch_characteristic_filters) = batch_filter_names( ).
    IF lines( request-sample_key ) <> lines( profile ) OR request-driver_rows IS NOT INITIAL OR request-driver_supplied = abap_true
      OR ( request-stock_other_filters_empty IS NOT INITIAL AND request-stock_other_filters_empty <> abap_true ).
      answer-status = 'INVALID_SAMPLE'.
      answer-message = '请按 required_keys 提供当前库存的单笔样例键。批次样例必须提供 CHARG。'.
      RETURN.
    ENDIF.
    DATA names TYPE SORTED TABLE OF string WITH UNIQUE KEY table_line.
    LOOP AT request-sample_key INTO DATA(key).
      DATA(name) = to_upper( condense( key-name ) ).
      IF NOT line_exists( profile[ table_line = name ] ). answer-status = 'INVALID_SAMPLE'. RETURN. ENDIF.
      INSERT name INTO TABLE names.
      IF sy-subrc <> 0. answer-status = 'INVALID_SAMPLE'. RETURN. ENDIF.
      DATA(field) = VALUE ty_column( source_index = 1 field = name ).
      DATA(key_value) = typed_value( column = field value = key-value format = to_upper( condense( key-format ) ) ).
      IF key_value IS NOT BOUND. answer-status = 'INVALID_SAMPLE'. answer-message = issue. RETURN. ENDIF.
      ASSIGN key_value->* TO FIELD-SYMBOL(<key_value>).
      IF <key_value> IS INITIAL. answer-status = 'INVALID_SAMPLE'. RETURN. ENDIF.
      DATA(binding) = request-sql_bindings[ name = |S_{ name }| ].
      IF name <> 'CHARG' OR binding-empty_range_supplied <> abap_true.
        DATA(values) = bound_values( VALUE #( kind = 'RANGE' left = field right = binding-name ) ).
        IF lines( values ) <> 1 OR values[ 1 ]-sign <> 'I' OR values[ 1 ]-option <> 'EQ'
          OR binding-ranges[ 1 ]-high IS NOT INITIAL.
          answer-status = 'INVALID_BINDING'. answer-message = '键绑定须各为一个无高值的 I/EQ；批次范围可以明确为空。'. RETURN.
        ENDIF.
        DATA(checked_value) = values[ 1 ]-value.
        ASSIGN checked_value->* TO FIELD-SYMBOL(<binding_value>).
        IF <key_value> <> <binding_value>.
          answer-status = 'INVALID_BINDING'. answer-message = '样例键与 SQL 中已填写的单值范围必须一致。'. RETURN.
        ENDIF.
      ENDIF.
      ASSIGN COMPONENT name OF STRUCTURE stock TO FIELD-SYMBOL(<target>).
      <target> = <key_value>.
      APPEND VALUE #( name = name value = CONV string( <key_value> ) format = 'INTERNAL' ) TO answer-normalized_sample_key.
    ENDLOOP.
    CLEAR names.
    LOOP AT request-screen_inputs ASSIGNING FIELD-SYMBOL(<filter>).
      <filter>-name = to_upper( condense( <filter>-name ) ).
      INSERT <filter>-name INTO TABLE names.
      IF sy-subrc <> 0.
        answer-status = 'INVALID_INPUT'. answer-message = '选择屏幕条件重复。'. RETURN.
      ENDIF.
      IF ( <filter>-empty_range_supplied IS NOT INITIAL AND <filter>-empty_range_supplied <> abap_true )
         OR ( <filter>-empty_range_supplied = abap_true AND <filter>-ranges IS NOT INITIAL ).
        answer-status = 'INVALID_INPUT'. answer-message = '空范围标志与已提供的选择条件不一致。'. RETURN.
      ENDIF.
      DATA screen_field TYPE string.
      CLEAR screen_field.
      IF <filter>-name CP 'S_*'. screen_field = <filter>-name+2. ENDIF.
      IF line_exists( profile[ table_line = screen_field ] ).
        IF screen_field = 'CHARG'.
          DATA(sql_batch) = request-sql_bindings[ name = 'S_CHARG' ].
          IF sql_batch-empty_range_supplied <> <filter>-empty_range_supplied.
            answer-status = 'INVALID_BINDING'. answer-message = '屏幕批次与 SQL 批次范围不一致。'. RETURN.
          ENDIF.
          IF sql_batch-empty_range_supplied = abap_true. CONTINUE. ENDIF.
        ENDIF.
        IF lines( <filter>-ranges ) <> 1 OR <filter>-empty_range_supplied = abap_true.
          answer-status = 'INVALID_BINDING'. answer-message = '选择屏幕主键只支持对应的单值。'. RETURN.
        ENDIF.
        DATA(screen_entry) = <filter>-ranges[ 1 ].
        DATA(screen_value) = typed_value( column = VALUE #( source_index = 1 field = screen_field ) value = screen_entry-low
          format = to_upper( condense( <filter>-format ) ) ).
        ASSIGN COMPONENT screen_field OF STRUCTURE stock TO FIELD-SYMBOL(<screen_target>).
        IF screen_value IS NOT BOUND OR screen_entry-sign <> 'I' OR screen_entry-option <> 'EQ' OR screen_entry-high IS NOT INITIAL.
          answer-status = 'INVALID_BINDING'. answer-message = '选择屏幕主键必须是有效的单个 I/EQ。'. RETURN.
        ENDIF.
        ASSIGN screen_value->* TO FIELD-SYMBOL(<screen_value>).
        IF <screen_value> <> <screen_target>.
          answer-status = 'INVALID_BINDING'. answer-message = '选择屏幕主键与样例键或活动 SQL 绑定不一致。'. RETURN.
        ENDIF.
        CONTINUE.
      ENDIF.
      CASE <filter>-name.
        WHEN 'S_CHARG'.
          IF <filter>-empty_range_supplied <> abap_true.
            answer-status = 'INVALID_INPUT'. answer-message = '非批次 MARD 路径要求批次范围为空。'. RETURN.
          ENDIF.
        WHEN 'S_MATKL' OR 'S_MTART' OR 'S_VBELN' OR 'S_LIFNR' OR 'S_KUNNR' OR 'S_UMWRK'.
          " 这些范围在后处理时按源码顺序应用。
        WHEN OTHERS.
          IF answer-line <> 752 OR NOT line_exists( batch_characteristic_filters[ table_line = <filter>-name ] ).
            answer-status = 'INVALID_INPUT'. answer-message = '选择屏幕条件不在此单笔库存回放范围。'. RETURN.
          ENDIF.
      ENDCASE.
    ENDLOOP.
    answer-screen_inputs = request-screen_inputs.
    DATA(plant) = CONV werks_d( answer-normalized_sample_key[ name = 'WERKS' ]-value ).
    AUTHORITY-CHECK OBJECT 'ZMM0' ID 'WERKS' FIELD plant.
    IF sy-subrc <> 0. answer-status = 'AUTHORIZATION_DENIED'. RETURN. ENDIF.
    DATA: BEGIN OF scope_inputs,
            scope TYPE string, keys TYPE ty_values, filters TYPE ty_bindings, others_empty TYPE abap_bool,
          END OF scope_inputs.
    scope_inputs-scope = stock_observation_scope.
    IF answer-line = 752. scope_inputs-scope = 'ZMM020_BATCH_STOCK'. ENDIF.
    scope_inputs-keys = answer-normalized_sample_key.
    SORT scope_inputs-keys BY name.
    scope_inputs-filters = request-screen_inputs.
    DELETE scope_inputs-filters WHERE name = 'S_MATNR' OR name = 'S_WERKS' OR name = 'S_LGORT'.
    SORT scope_inputs-filters BY name.
    scope_inputs-others_empty = request-stock_other_filters_empty.
    answer-input_sha256 = hash( zcl_llm_common=>to_json( data = scope_inputs compress = abap_true ) ).
    IF answer-input_sha256 IS INITIAL. answer-status = 'INPUT_FINGERPRINT_UNAVAILABLE'. ENDIF.
  ENDMETHOD.

  METHOD stock_replay.
    answer-stock_path = 'NON_BATCH'.
    APPEND '当前非批次分支样例回放，采用活动源码 703、747、897–900 的分支前提。未运行 ZMM020；不证明当次历史执行、其他库存来源或 ALV 显示。' TO answer-notes.
    IF request-observations IS NOT INITIAL.
      answer-status = 'INVALID_SAMPLE'. answer-message = '当前回放不接收历史观测。'. RETURN.
    ENDIF.
    DATA stock TYPE mard.
    stock_inputs( CHANGING stock = stock ).
    CHECK answer-status = 'OK'.
    IF table_visible( 'MARC' ) = abap_false OR table_visible( 'MARA' ) = abap_false.
      answer-status = 'AUTHORIZATION_DENIED'.
      answer-message = '未能验证当前账号可读取该诊断所需的物料主数据。'.
      RETURN.
    ENDIF.

    " 单次按同一业务键取库位数量、物料和工厂视图证据。不提交原报表。
    DATA marc_material TYPE matnr.
    DATA mara_material TYPE matnr.
    DATA xchar TYPE marc-xchar.
    DATA matkl TYPE mara-matkl.
    DATA mtart TYPE mara-mtart.
    answer-lookups = 1.
    SELECT SINGLE s~labst p~matnr p~xchar m~matnr m~matkl m~mtart m~meins
      INTO (stock-labst,marc_material,xchar,mara_material,matkl,mtart,answer-stock_unit)
      FROM mard AS s LEFT OUTER JOIN marc AS p ON p~matnr = s~matnr AND p~werks = s~werks
                     LEFT OUTER JOIN mara AS m ON m~matnr = s~matnr
      WHERE s~matnr = stock-matnr AND s~werks = stock-werks AND s~lgort = stock-lgort.
    DATA found TYPE abap_bool.
    found = boolc( sy-subrc = 0 ).
    answer-evidence_kind = 'CURRENT_READ_ONLY_SAMPLE'.
    IF found = abap_false.
      answer-outcome = 'KEY_NOT_FOUND'.
      answer-stock_outcome = 'KEY_NOT_FOUND'.
      stock_stage( step = 'MARD_KEY' state = 'NO_CANDIDATE' line = 903 before_rows = 0 after_rows = 0
        observed = '当前 MARD 未命中此键。没有候选行可以检查 WHERE 和后处理。' ).
      RETURN.
    ENDIF.
    answer-source_matches = 1.
    answer-stock_quantity = |{ stock-labst STYLE = SIMPLE }|.
    stock_stage( step = 'MARD_KEY' state = 'FOUND' line = 903
      observed = |MARD-LABST={ answer-stock_quantity } { answer-stock_unit }| ).
    DATA(row) = REF #( stock ).
    IF evaluate( left = row right = VALUE #( ) driver = VALUE #( ) ) = abap_false.
      answer-outcome = 'WHERE_MISMATCH'.
      IF issue IS NOT INITIAL OR stock-labst <> 0.
        stock_stage( step = 'MARD_WHERE' state = 'UNKNOWN' line = 905
          observed = '未能将样例差异归到受支持的条件。' ).
      ELSE.
        stock_stage( step = 'MARD_WHERE' state = 'DROPPED' line = 908 after_rows = 0
          observed = 'MARD-LABST=0' condition = 'MARD-LABST <> 0' ).
      ENDIF.
      RETURN.
    ENDIF.
    add_row( left = row right = VALUE #( ) ).
    answer-after_rows = lines( answer-rows ).
    answer-outcome = 'MATCH'.
    stock_stage( step = 'INTO_IT_KUCUN_N' state = 'KEPT' line = 904
      observed = |样例行通过 WHERE；MENGE={ answer-stock_quantity }| ).
    IF marc_material IS INITIAL.
      stock_stage( step = 'MARC_XCHAR' state = 'UNKNOWN' line = 1645
        observed = '此物料和工厂未找到 MARC 视图。需要当次的主数据或程序变量值。' ).
      RETURN.
    ENDIF.
    IF xchar = 'X'.
      stock_stage( step = 'MARC_XCHAR' state = 'DROPPED' line = 1646 action_line = 1647 after_rows = 0
        observed = 'MARC-XCHAR=X；当前行跳过，未进入添加到 IT_OUTPUT 的动作。' condition = 'L_XCHAR = X' ).
      RETURN.
    ENDIF.
    stock_stage( step = 'MARC_XCHAR' state = 'KEPT' line = 1646 observed = |MARC-XCHAR=[{ xchar }]| ).
    IF mara_material IS INITIAL.
      stock_stage( step = 'MARA' state = 'UNKNOWN' line = 1642
        observed = '当前未找到 MARA，无法确认报表工作区中的物料组、类型和单位。' ).
      RETURN.
    ENDIF.
    CHECK stock_filter( name = 'S_MATKL' actual = CONV #( matkl ) line = 1655 delete_line = 1659 ) = abap_true.
    CHECK stock_filter( name = 'S_MTART' actual = CONV #( mtart ) line = 1662 delete_line = 1664 ) = abap_true.
    CHECK stock_filter( name = 'S_VBELN' actual = '' line = 1667 ) = abap_true.
    CHECK stock_filter( name = 'S_LIFNR' actual = '' line = 1672 ) = abap_true.
    CHECK stock_filter( name = 'S_KUNNR' actual = '' line = 1677 ) = abap_true.
    CHECK stock_filter( name = 'S_UMWRK' actual = '' line = 1687 ) = abap_true.
    stock_stage( step = 'IT_OUTPUT_APPEND' state = 'KEPT' line = 1827
      observed = |该非批次样例可到达 IT_OUTPUT 追加位置；MENGE={ answer-stock_quantity } { answer-stock_unit }。| ).
    answer-stock_outcome = 'REACHES_OUTPUT_APPEND'.
  ENDMETHOD.

  METHOD batch_filter_names.
    names = VALUE #( ( `S_SJWJ` ) ( `S_SJBH` ) ( `S_WJ` ) ( `S_BH` ) ( `S_KD` ) ( `S_CD` ) ( `S_DZ` )
      ( `S_CDI` ) ( `S_LH` ) ( `S_PHDL` ) ( `S_JTPH` ) ( `S_JHDH` ) ( `S_NI` ) ( `S_P` ) ( `S_C` ) ( `S_MO` ) ).
  ENDMETHOD.

  METHOD batch_stock_replay.
    answer-stock_path = 'BATCH'.
    APPEND '当前普通批次单行回放。采用 A_FLAG1/C_FLAG1 已开启的口径；范围为活动 752 行及此候选的后处理。' TO answer-notes.
    APPEND '回放验证该行的筛选、数量和输出内表保留。未运行原报表、屏幕或附加描述与估价等赋值。' TO answer-notes.
    IF request-observations IS NOT INITIAL.
      answer-status = 'INVALID_SAMPLE'. answer-message = '当前回放不接收历史观测。'. RETURN.
    ENDIF.
    DATA stock TYPE mchb.
    stock_inputs( CHANGING stock = stock ).
    CHECK answer-status = 'OK'.
    IF stock_range_empty( 'S_VBELN' ) <> abap_true.
      stock_stage( step = 'BATCH_ENTRY' line = 750 before_rows = 0 state = 'UNKNOWN'
        observed = '普通批次 SELECT 要求 S_VBELN 为空。范围未确认或不为空，当前入口不能用于这题。' ).
      RETURN.
    ENDIF.

    " 复用活动 SELECT 的类型校验、JOIN 语义和精确授权键查询。
    DATA(scope_digest) = answer-input_sha256.
    CLEAR answer-normalized_sample_key.
    replay( ).
    CHECK answer-status = 'OK'.
    answer-input_sha256 = hash( scope_digest && `:` && answer-input_sha256 ).
    IF answer-input_sha256 IS INITIAL. answer-status = 'INPUT_FINGERPRINT_UNAVAILABLE'. RETURN. ENDIF.
    IF answer-truncated = abap_true OR answer-source_matches > 1 OR answer-after_rows > 1.
      stock_stage( step = 'BATCH_SELECT' line = 752 state = 'UNKNOWN'
        observed = '此键未得到唯一可完整复核的候选，不能用单行回放归因。' ).
      RETURN.
    ENDIF.
    IF answer-after_rows = 0.
      CASE answer-outcome.
        WHEN 'KEY_NOT_FOUND'.
          answer-stock_outcome = 'KEY_NOT_FOUND'.
          stock_stage( step = 'BATCH_SELECT' line = 752 state = 'NO_CANDIDATE' before_rows = 0 after_rows = 0
            observed = '当前 MCHB 未命中此业务键，尚无候选行进入批次后处理。' ).
        WHEN 'JOIN_NO_MATCH'.
          stock_stage( step = 'BATCH_JOIN' line = 754 state = 'DROPPED' after_rows = 0
            observed = '当前 MCHB 有该键，未找到满足 MCHB/ZCHB 内连接的记录。' ).
        WHEN 'WHERE_MISMATCH'.
          stock_stage( step = 'BATCH_WHERE' line = 764 state = 'DROPPED' after_rows = 0
            observed = '当前联接行不满足 CLABS 或 CSPEM 非零的取数条件。' ).
        WHEN OTHERS.
          stock_stage( step = 'BATCH_SELECT' line = 752 state = 'UNKNOWN'
            observed = '未收齐确认候选去向的取数回执。' ).
      ENDCASE.
      RETURN.
    ENDIF.

    DATA(batch_row) = answer-rows[ 1 ].
    DATA(quantity) = batch_row-cells[ name = 'MENGE' ]-value.
    DATA(blocked) = batch_row-cells[ name = 'ZDJSL' ]-value.
    " 只投影单行去留所需的字段。数量沿用已核验报表 TY_KUCUN 的类型，不依赖客户 ALV 结构。
    TYPES: BEGIN OF ty_batch_output,
             matnr TYPE mchb-matnr, werks TYPE mchb-werks, lgort TYPE mchb-lgort, charg TYPE mchb-charg,
             menge TYPE mseg-menge, zdjsl TYPE mchb-cspem, meins TYPE mara-meins, sobkz TYPE mslb-sobkz,
           END OF ty_batch_output.
    DATA output_row TYPE ty_batch_output.
    output_row-matnr = stock-matnr. output_row-werks = stock-werks.
    output_row-lgort = stock-lgort. output_row-charg = stock-charg.
    output_row-menge = quantity. output_row-zdjsl = blocked.
    answer-stock_quantity = |{ output_row-menge STYLE = SIMPLE }|.
    stock_stage( step = 'BATCH_SELECT' line = 759 state = 'KEPT'
      observed = |MCHB/ZCHB 命中 1 行并进入 IT_KUCUN；MENGE={ answer-stock_quantity }，ZDJSL={ blocked }| ).

    IF table_visible( 'MARA' ) = abap_false.
      stock_stage( step = 'MARA' line = 1268 state = 'UNKNOWN' observed = '无法核实读取物料主数据的权限。' ).
      RETURN.
    ENDIF.
    DATA: matkl TYPE mara-matkl, mtart TYPE mara-mtart.
    ADD 1 TO answer-lookups.
    SELECT SINGLE matkl mtart meins FROM mara INTO (matkl,mtart,output_row-meins) WHERE matnr = stock-matnr.
    IF sy-subrc <> 0.
      stock_stage( step = 'MARA' line = 1268 state = 'UNKNOWN' observed = '物料主数据未命中，不能确认其组、类型与单位。' ).
      RETURN.
    ENDIF.
    answer-stock_unit = output_row-meins.
    CHECK stock_filter( name = 'S_MATKL' actual = CONV #( matkl ) line = 1270 delete_line = 1274 ) = abap_true.
    CHECK stock_filter( name = 'S_MTART' actual = CONV #( mtart ) line = 1277 delete_line = 1279 ) = abap_true.
    CHECK stock_filter( name = 'S_VBELN' actual = '' line = 1282 ) = abap_true.
    CHECK stock_filter( name = 'S_LIFNR' actual = '' line = 1287 ) = abap_true.
    CHECK stock_filter( name = 'S_KUNNR' actual = '' line = 1292 ) = abap_true.

    " 按已校验的源码，配置过程 2112 清空标志；其设标及追加前的特性检查均依赖已设范围。
    " 空范围时无需读取分类明细。存在非空或未知范围时保守停止，避免用猜测代替特性比较。
    DATA(characteristic_filters) = batch_filter_names( ).
    LOOP AT characteristic_filters INTO DATA(filter).
      IF stock_range_empty( filter ) = abap_false.
        stock_stage( step = 'BATCH_CONFIGURATION' line = 1303 state = 'UNKNOWN'
          observed = |{ filter } 未确认空范围，需核实特性实际值与 FRM_GET_CONFIG 的筛选结果。| ).
        RETURN.
      ENDIF.
    ENDLOOP.
    stock_stage( step = 'BATCH_CONFIGURATION' line = 1304 state = 'KEPT'
      observed = '按已确认的空特性范围演算；2112 清空 L_FLAG_C，特性条件不触发跳过。' ).
    CHECK stock_filter( name = 'S_UMWRK' actual = '' line = 1345 ) = abap_true.

    " 原投影未提供 SOBKZ，普通批次行初始化为空；下面只模拟与行保留有关的输出字段。
    DATA output TYPE STANDARD TABLE OF ty_batch_output WITH EMPTY KEY.
    APPEND output_row TO output.
    stock_stage( step = 'IT_OUTPUT_APPEND' line = 1636 state = 'KEPT' before_rows = 0 after_rows = lines( output )
      observed = |追加到 IT_OUTPUT，数量 { answer-stock_quantity } { answer-stock_unit }。| ).
    IF output_row-sobkz = 'B' AND ( output_row-werks = '2701' OR output_row-werks = '2702' ) AND output_row-menge = 0.
      DELETE output INDEX 1.
      stock_stage( step = 'IT_OUTPUT_FINAL' line = 1832 action_line = 1833 state = 'DROPPED' after_rows = 0
        observed = '尾部的客供料零数量条件删除了样例。' ).
      RETURN.
    ENDIF.
    stock_stage( step = 'IT_OUTPUT_FINAL' line = 1835 state = 'KEPT' after_rows = lines( output )
      observed = |末尾 1831–1835 检查后仍保留 1 行；SOBKZ=[{ output_row-sobkz }]，WERKS={ output_row-werks }。| ).
    answer-stock_outcome = 'RETAINED_IN_OUTPUT'.
  ENDMETHOD.

  METHOD prepare_read.
    " 仅处理键、类型和授权，不访问业务数据。准备结果只在本次调用内传递。
    result-source_index = source_index.
    DATA(source) = sources[ source_index ].
    DATA(profile) = key_profile( source-name ).
    result-status = 'INVALID_SAMPLE'.
    IF profile IS INITIAL OR lines( keys ) <> lines( profile ).
      issue = 'Provide exactly the DDIC sample keys listed in required_keys.'.
      RETURN.
    ENDIF.
    LOOP AT profile INTO DATA(name).
      READ TABLE keys INTO DATA(cell) WITH KEY name = name.
      IF sy-subrc <> 0.
        issue = |Missing DDIC sample key { name }. SQL host names belong in sql_bindings.|.
        RETURN.
      ENDIF.
      DATA(column) = VALUE ty_column( source_index = source_index field = name ).
      DATA(bound) = typed_value( column = column value = cell-value format = cell-format ).
      IF bound IS NOT BOUND. RETURN. ENDIF.
      ASSIGN bound->* TO FIELD-SYMBOL(<key>).
      IF source_index = 1 AND answer-driver_name IS INITIAL.
        APPEND VALUE #( name = name value = CONV string( <key> ) format = 'INTERNAL' ) TO answer-normalized_sample_key.
      ENDIF.
      ASSIGN COMPONENT name OF STRUCTURE result-fields TO FIELD-SYMBOL(<field>).
      IF sy-subrc <> 0. RETURN. ENDIF.
      <field> = <key>.
    ENDLOOP.
    DATA(plant) = result-fields-werks.
    IF plant IS INITIAL OR result-fields-matnr IS INITIAL. RETURN. ENDIF.
    AUTHORITY-CHECK OBJECT 'ZMM0' ID 'WERKS' FIELD plant.
    IF sy-subrc <> 0. result-status = 'AUTHORIZATION_DENIED'. RETURN. ENDIF.
    result-status = 'OK'.
  ENDMETHOD.

  METHOD exact_read.
    IF prepared-status <> 'OK'. result-status = 'INVALID_SAMPLE'. RETURN. ENDIF.
    DATA(source) = sources[ prepared-source_index ].
    DATA(profile) = key_profile( source-name ).
    DATA(material) = prepared-fields-matnr.
    DATA(plant) = prepared-fields-werks.
    DATA(storage) = prepared-fields-lgort.
    DATA(batch) = prepared-fields-charg.
    DATA(limit) = request-max_rows.
    IF limit = 0. limit = 5. ENDIF.
    limit = limit + 1.
    FIELD-SYMBOLS <rows> TYPE STANDARD TABLE.
    " 来源必须在已核验的业务键目录内。通用读取按键形状选择固定条件，不根据模型输入拼装 SQL。
    DATA(shape) = concat_lines_of( table = profile sep = ',' ).
    DATA rows_ref TYPE REF TO data.
    TRY.
        CREATE DATA rows_ref TYPE STANDARD TABLE OF (source-name).
        ASSIGN rows_ref->* TO <rows>.
        CASE shape.
          WHEN 'MATNR,WERKS,LGORT'.
            ADD 1 TO answer-lookups.
            SELECT * FROM (source-name) INTO TABLE <rows> UP TO limit ROWS
              WHERE matnr = material AND werks = plant AND lgort = storage.
          WHEN 'MATNR,WERKS,LGORT,CHARG'.
            ADD 1 TO answer-lookups.
            SELECT * FROM (source-name) INTO TABLE <rows> UP TO limit ROWS
              WHERE matnr = material AND werks = plant AND lgort = storage AND charg = batch.
          WHEN 'MATNR,WERKS,CHARG'.
            ADD 1 TO answer-lookups.
            SELECT * FROM (source-name) INTO TABLE <rows> UP TO limit ROWS
              WHERE matnr = material AND werks = plant AND charg = batch.
          WHEN OTHERS.
            result-status = 'AUTHORIZATION_DENIED'. RETURN.
        ENDCASE.
      CATCH cx_sy_create_data_error cx_sy_dynamic_osql_error cx_sy_open_sql_db.
        result-status = 'SOURCE_UNAVAILABLE'.
        issue = |库存来源 { source-name } 的活动结构或查询不可用，不能判定为零行。|.
        RETURN.
    ENDTRY.
    result-status = 'OK'.
    LOOP AT <rows> ASSIGNING FIELD-SYMBOL(<data_row>).
      IF sy-tabix >= limit. result-truncated = abap_true. EXIT. ENDIF.
      DATA copy_ref TYPE REF TO data.
      CREATE DATA copy_ref LIKE <data_row>.
      ASSIGN copy_ref->* TO FIELD-SYMBOL(<copy>).
      <copy> = <data_row>.
      APPEND copy_ref TO result-rows.
    ENDLOOP.
  ENDMETHOD.

  METHOD replay.
    APPEND '按提供的 SQL 绑定重查当前数据。样例键只用于缩小诊断，不代表原 SQL 条件或报表运行结果。' TO answer-notes.
    IF answer-driver_name IS NOT INITIAL AND request-driver_rows IS INITIAL.
      IF request-driver_supplied = abap_true.
        answer-outcome = 'EMPTY_DRIVER'.
        answer-evidence_kind = 'SQL_SEMANTICS_ONLY'.
        APPEND '若 SQL 实际执行，空 FOR ALL ENTRIES 驱动会忽略 WHERE。复演不读取全表。是否进入该 SELECT 仍需核查 ABAP 守卫。' TO answer-notes.
      ELSE.
        answer-status = 'MISSING_DRIVER'.
        answer-message = '未提供本次使用的内表样例。未知内表不能视为空表。'.
      ENDIF.
      RETURN.
    ENDIF.
    IF answer-driver_name IS INITIAL AND ( request-driver_rows IS NOT INITIAL OR request-driver_supplied = abap_true ).
      answer-status = 'INVALID_INPUT'. answer-message = 'This SELECT does not have a FOR ALL ENTRIES driver.'. RETURN.
    ENDIF.
    IF answer-driver_name IS NOT INITIAL AND request-sample_key IS NOT INITIAL.
      answer-status = 'INVALID_INPUT'. answer-message = 'FAE 样例键由每条驱动行的等式生成，不能同时传单表样例键。'. RETURN.
    ENDIF.
    LOOP AT request-sample_key ASSIGNING FIELD-SYMBOL(<cell>).
      <cell>-name = to_upper( condense( <cell>-name ) ).
      <cell>-format = to_upper( condense( <cell>-format ) ).
    ENDLOOP.
    SORT request-sample_key BY name.
    SORT request-sql_bindings BY name.
    LOOP AT request-driver_rows ASSIGNING FIELD-SYMBOL(<driver>).
      IF lines( <driver>-cells ) > 16.
        answer-status = 'INVALID_DRIVER'. answer-message = 'Each driver row can have at most 16 fields.'. RETURN.
      ENDIF.
      LOOP AT <driver>-cells ASSIGNING <cell>.
        <cell>-name = to_upper( condense( <cell>-name ) ).
        <cell>-format = to_upper( condense( <cell>-format ) ).
      ENDLOOP.
      SORT <driver>-cells BY name.
      DATA(cell_total) = lines( <driver>-cells ).
      DELETE ADJACENT DUPLICATES FROM <driver>-cells COMPARING name.
      IF lines( <driver>-cells ) <> cell_total.
        answer-status = 'INVALID_DRIVER'. answer-message = 'Duplicate driver component.'. RETURN.
      ENDIF.
    ENDLOOP.
    answer-sample_key = request-sample_key.
    DATA: BEGIN OF binding_snapshot,
            bindings TYPE STANDARD TABLE OF ty_binding_fingerprint WITH EMPTY KEY,
            sample TYPE ty_values,
            drivers TYPE ty_rows,
          END OF binding_snapshot.
    " 指纹保持旧快照结构。空范围声明表示已知，SQL 实际绑定内容不变。
    LOOP AT request-sql_bindings INTO DATA(binding).
      APPEND VALUE #( name = binding-name format = binding-format ranges = binding-ranges ) TO binding_snapshot-bindings.
    ENDLOOP.
    binding_snapshot-sample = request-sample_key.
    binding_snapshot-drivers = request-driver_rows.
    answer-input_sha256 = hash( zcl_llm_common=>to_json( data = binding_snapshot compress = abap_true ) ).
    IF answer-input_sha256 IS INITIAL.
      answer-status = 'INPUT_FINGERPRINT_UNAVAILABLE'. RETURN.
    ENDIF.
    DATA(driver_rows) = request-driver_rows.
    IF answer-driver_name IS INITIAL. APPEND INITIAL LINE TO driver_rows. ENDIF.
    IF answer-driver_name IS NOT INITIAL.
      APPEND '驱动行由调用者提供，结果去重只覆盖给定样例。' TO answer-notes.
    ENDIF.
    IF answer-join_kind IS NOT INITIAL.
      APPEND '两侧按授权键分别重查，显示样例内匹配结果，未覆盖其它连接键或历史运行。' TO answer-notes.
    ENDIF.
    IF wildcard = abap_true.
      APPEND '原投影含星号。按完整记录去重，展示字段限于业务键。' TO answer-notes.
    ENDIF.
    " 整批先完成分量映射、类型转换和权限检查。任何一行不成立都不能进入读取循环。
    DATA batch TYPE STANDARD TABLE OF ty_prepared WITH EMPTY KEY.
    LOOP AT driver_rows INTO DATA(driver).
      DATA(keys) = request-sample_key.
      IF answer-driver_name IS NOT INITIAL.
        CLEAR keys.
        LOOP AT where_atoms INTO DATA(atom) WHERE kind = 'DRIVER'.
          IF atom-left-source_index <> 1 OR atom-group_no <= 0 OR atom-operator <> '='
              OR NOT line_exists( answer-required_keys[ table_line = atom-left-field ] )
              OR line_exists( keys[ name = atom-left-field ] ).
            answer-status = 'INVALID_DRIVER'. answer-message = 'Invalid driver key mapping.'. RETURN.
          ENDIF.
          READ TABLE driver-cells INTO DATA(driver_cell) WITH KEY name = atom-right.
          IF sy-subrc <> 0.
            answer-status = 'INVALID_DRIVER'. answer-message = |Missing driver field { atom-right }.|. RETURN.
          ENDIF.
          driver_cell-name = atom-left-field.
          APPEND driver_cell TO keys.
        ENDLOOP.
        IF lines( keys ) <> lines( answer-required_keys ).
          answer-status = 'INVALID_DRIVER'. answer-message = 'Incomplete driver key mapping.'. RETURN.
        ENDIF.
      ENDIF.
      DATA(prepared) = prepare_read( source_index = 1 keys = keys ).
      IF prepared-status <> 'OK'.
        answer-status = prepared-status. answer-message = issue. RETURN.
      ENDIF.
      APPEND prepared TO batch.
    ENDLOOP.

    " 可由观测自身、活动投影和绑定指纹核实的前提须在首次样例读取前成立。
    IF request-mode = 'COMPARE'.
      validate_observation( ).
      IF answer-status <> 'OK'. RETURN. ENDIF.
    ENDIF.
    LOOP AT batch INTO prepared.
      DATA(left_found) = exact_read( prepared ).
      IF left_found-status <> 'OK'.
        answer-status = left_found-status.
        answer-message = issue.
        CLEAR: answer-outcome, answer-rows, answer-conditions.
        RETURN.
      ENDIF.
      IF left_found-truncated = abap_true. answer-truncated = abap_true. ENDIF.
      answer-source_matches = answer-source_matches + lines( left_found-rows ).
      LOOP AT left_found-rows INTO DATA(left).
        IF answer-join_kind IS NOT INITIAL.
          replay_join( left = left driver = prepared-fields ).
        ELSEIF evaluate( left = left right = VALUE #( ) driver = prepared-fields ) = abap_true.
          add_row( left = left right = VALUE #( ) ).
        ELSEIF answer-rows IS INITIAL.
          answer-outcome = 'WHERE_MISMATCH'.
        ENDIF.
        IF issue IS NOT INITIAL AND answer-status = 'OK'.
          answer-status = 'INVALID_BINDING'. answer-message = issue.
        ENDIF.
        IF answer-status <> 'OK'.
          CLEAR: answer-rows, answer-conditions.
          RETURN.
        ENDIF.
      ENDLOOP.
    ENDLOOP.
    IF answer-rows IS NOT INITIAL.
      answer-outcome = 'MATCH'.
    ELSEIF answer-lookups > 0 AND answer-source_matches = 0 AND answer-truncated IS INITIAL.
      answer-outcome = 'KEY_NOT_FOUND'.
    ENDIF.
    IF answer-truncated = abap_true.
      APPEND '结果存在截断，已展示数量为下界，不能用未见记录证明不存在。' TO answer-notes.
      IF answer-rows IS INITIAL. answer-outcome = 'INCONCLUSIVE_TRUNCATED'. ENDIF.
    ENDIF.
    IF answer-conditions_truncated = abap_true.
      APPEND '条件明细最多展示 48 条。样例结果的截断状态单独记录。' TO answer-notes.
    ENDIF.
    CASE answer-outcome.
      WHEN 'KEY_NOT_FOUND'.
        APPEND '样例键读取阶段未找到候选记录，WHERE 尚未对样例记录求值。' TO answer-notes.
      WHEN 'WHERE_MISMATCH'.
        APPEND '样例键命中记录，所选语句的 WHERE 条件排除了该样例。' TO answer-notes.
    ENDCASE.
    answer-after_rows = lines( answer-rows ).
  ENDMETHOD.

  METHOD replay_join.
    DATA(right_profile) = key_profile( sources[ 2 ]-name ).
    DATA(keys) = VALUE ty_values( ).
    LOOP AT right_profile INTO DATA(needed).
      DATA(found) = 0.
      LOOP AT join_atoms INTO DATA(atom).
        DATA(right_column) = atom-left.
        DATA(left_column) = atom-reference.
        IF right_column-source_index = 1.
          right_column = atom-reference. left_column = atom-left.
        ENDIF.
        CHECK right_column-field = needed AND right_column-source_index = 2.
        ADD 1 TO found.
        DATA(value) = value_at( column = left_column left = left right = VALUE #( ) ).
        IF value IS NOT BOUND. CONTINUE. ENDIF.
        ASSIGN value->* TO FIELD-SYMBOL(<value>).
        APPEND VALUE #( name = needed value = |{ <value> }| format = 'INTERNAL' ) TO keys.
      ENDLOOP.
      IF found <> 1.
        answer-status = 'UNSUPPORTED_JOIN_KEYS'.
        answer-message = |JOIN does not bind authorized right key { needed }.|.
        RETURN.
      ENDIF.
    ENDLOOP.
    DATA(prepared) = prepare_read( source_index = 2 keys = keys ).
    IF prepared-status <> 'OK'.
      answer-status = prepared-status. answer-message = issue. RETURN.
    ENDIF.
    DATA(right_found) = exact_read( prepared ).
    IF right_found-status <> 'OK'.
      answer-status = right_found-status. answer-message = issue. RETURN.
    ENDIF.
    IF right_found-truncated = abap_true. answer-truncated = abap_true. ENDIF.
    DATA(had_match) = abap_false.
    LOOP AT right_found-rows INTO DATA(right).
      DATA(joined) = abap_true.
      LOOP AT join_atoms INTO atom.
        IF evaluate_atom( atom = atom left = left right = right driver = driver ) = abap_false.
          joined = abap_false.
        ENDIF.
      ENDLOOP.
      CHECK joined = abap_true.
      had_match = abap_true.
      IF evaluate( left = left right = right driver = driver ) = abap_true.
        add_row( left = left right = right ).
      ELSEIF answer-rows IS INITIAL.
        answer-outcome = 'WHERE_MISMATCH'.
      ENDIF.
    ENDLOOP.
    IF had_match = abap_false AND right_found-truncated = abap_false.
      IF answer-join_kind = 'LEFT' AND evaluate( left = left right = VALUE #( ) driver = driver ) = abap_true.
        add_row( left = left right = VALUE #( ) ).
      ELSEIF answer-rows IS INITIAL.
        answer-outcome = 'JOIN_NO_MATCH'.
      ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD add_row.
    DATA(item) = VALUE ty_row( ).
    DATA(projected) = columns.
    IF wildcard = abap_true.
      LOOP AT answer-required_keys INTO DATA(key_name).
        APPEND VALUE #( source_index = 1 field = key_name output_name = key_name ) TO projected.
      ENDLOOP.
    ENDIF.
    LOOP AT projected INTO DATA(col).
      DATA(data) = value_at( column = col left = left right = right ).
      DATA(cell) = VALUE ty_value( name = col-output_name format = 'NULL' ).
      IF data IS BOUND.
        ASSIGN data->* TO FIELD-SYMBOL(<v>).
        cell-value = |{ <v> }|.
        cell-format = 'INTERNAL'.
      ENDIF.
      APPEND cell TO item-cells.
    ENDLOOP.
    DATA signature TYPE string.
    IF wildcard = abap_true.
      ASSIGN left->* TO FIELD-SYMBOL(<record>).
      signature = zcl_llm_common=>to_json( data = <record> compress = abap_true ).
    ELSE.
      signature = zcl_llm_common=>to_json( data = item-cells compress = abap_true ).
    ENDIF.
    item-key = hash( signature ).
    IF item-key IS INITIAL. issue = 'Unable to fingerprint a projected row.'. RETURN. ENDIF.
    IF answer-driver_name IS NOT INITIAL.
      INSERT item-key INTO TABLE fingerprint_rows.
      IF sy-subrc <> 0. ADD 1 TO answer-duplicate_rows. RETURN. ENDIF.
    ENDIF.
    DATA(maximum) = request-max_rows.
    IF maximum = 0. maximum = 5. ENDIF.
    IF lines( answer-rows ) >= maximum.
      answer-truncated = abap_true.
      RETURN.
    ENDIF.
    APPEND item TO answer-rows.
  ENDMETHOD.

  METHOD trace_flow.
    answer-evidence_kind = 'STATIC_ABAP_CANDIDATES'.
    DATA(kind) = COND string( WHEN root-object_type = 'PROG' THEN 'PROG' ELSE 'INCL' ).
    DATA(repository) = NEW zcl_ai_repository( ).
    DATA(start) = end_line + 1.
    DATA(last) = end_line + 1100.
    DATA(tracked) = VALUE string_table( ( answer-output_name ) ).
    DATA(pattern) = `(^|[^A-Z0-9_])(` && answer-output_name && `)([^A-Z0-9_]|$)`.
    WHILE start > 0 AND start <= last.
      DATA(scan) = repository->read_object(
        iv_object_type = kind iv_object_name = answer-physical_include
        iv_start_line = start iv_end_line = last iv_max_lines = 400 ).
      IF scan-success <> abap_true.
        answer-status = 'SOURCE_UNAVAILABLE'. answer-message = scan-message. RETURN.
      ENDIF.
      DATA source_lines TYPE string_table.
      SPLIT scan-source AT cl_abap_char_utilities=>newline INTO TABLE source_lines.
      LOOP AT source_lines INTO DATA(line).
        DATA(physical_line) = scan-start_line + sy-tabix - 1.
        DATA(separator) = 0.
        FIND FIRST OCCURRENCE OF '|' IN line MATCH OFFSET separator.
        CHECK sy-subrc = 0.
        ADD 1 TO separator.
        DATA(statement) = CONV string( '' ).
        statement = line+separator.
        SHIFT statement LEFT DELETING LEADING space.
        DATA(code) = to_upper( statement ).
        FIND REGEX pattern IN code.
        CHECK sy-subrc = 0.
        DATA(action) = CONV string( '' ).
        FIND REGEX '^(DELETE|MODIFY|LOOP|SORT|COLLECT|APPEND|READ|MOVE-CORRESPONDING|ASSIGN|INSERT|SUM)[[:space:]]'
          IN code SUBMATCHES action.
        CHECK sy-subrc = 0.
        DATA(from_name) = CONV string( '' ).
        DATA(to_name) = CONV string( '' ).
        CASE action.
          WHEN 'LOOP'.
            FIND REGEX '^LOOP[ ]+AT[ ]+([A-Z0-9_]+)[ ]+INTO[ ]+([A-Z0-9_]+)' IN code SUBMATCHES from_name to_name.
          WHEN 'MOVE-CORRESPONDING' OR 'APPEND' OR 'COLLECT'.
            FIND REGEX '^[A-Z-]+[ ]+([A-Z0-9_]+)[ ]+(TO|INTO)[ ]+([A-Z0-9_]+)'
              IN code SUBMATCHES from_name DATA(connect_word) to_name.
        ENDCASE.
        IF lines( tracked ) < 8 AND valid_name( to_name ) = abap_true
            AND line_exists( tracked[ table_line = from_name ] )
            AND NOT line_exists( tracked[ table_line = to_name ] ).
          APPEND to_name TO tracked.
          pattern = `(^|[^A-Z0-9_])(` && concat_lines_of( table = tracked sep = '|' ) && `)([^A-Z0-9_]|$)`.
        ENDIF.
        APPEND VALUE #( physical_include = answer-physical_include physical_line = physical_line
                        operation = action source_text = statement ) TO answer-flow.
        IF lines( answer-flow ) >= 20. answer-truncated = abap_true. EXIT. ENDIF.
      ENDLOOP.
      IF answer-truncated = abap_true. EXIT. ENDIF.
      start = scan-next_start_line.
    ENDWHILE.
    IF scan-end_line < scan-total_lines. answer-truncated = abap_true. ENDIF.
    APPEND '仅列所选 SELECT 之后本物理源码范围内对目标内表的静态引用，需结合控制流和运行证据判断顺序、过滤或赋值。' TO answer-notes.
  ENDMETHOD.

  METHOD compare_stock_observation.
    DATA stock TYPE mard.
    stock_inputs( CHANGING stock = stock ).
    CHECK answer-status = 'OK'.
    DATA(observation) = request-observations[ 1 ].
    answer-status = 'OBSERVATION_CONTEXT_MISMATCH'.
    answer-message = '现场证据需与当前系统、客户端、账号、活动 SQL 指纹及样例绑定指纹一致。'.
    IF observation-system_id <> sy-sysid OR observation-client <> sy-mandt OR observation-actor <> sy-uname
      OR observation-source_sha256 <> answer-source_sha256 OR observation-input_sha256 <> answer-input_sha256.
      RETURN.
    ENDIF.
    answer-status = 'INVALID_OBSERVATION'.
    answer-message = '现场记录需带同一运行编号、UTC 时间、来源及按顺序记录的单行检查点。'.
    FIND REGEX '^[A-Za-z0-9_/-]{1,80}$' IN observation-run_id.
    CHECK sy-subrc = 0.
    CHECK valid_utc( observation-captured_utc ) = abap_true
      AND ( observation-truncated = abap_true OR observation-truncated = abap_false )
      AND ( observation-origin = 'FIELD_CAPTURE' OR observation-origin = 'CONTROLLED_REPRODUCTION' )
      AND observation-row_count >= 0 AND observation-row_count <= 1 AND lines( observation-events ) <= 4
      AND observation-events IS NOT INITIAL AND observation-quantity_field = 'MENGE'.
    TYPES: BEGIN OF ty_marker, name TYPE string, line TYPE i, END OF ty_marker.
    DATA checkpoints TYPE STANDARD TABLE OF ty_marker WITH EMPTY KEY.
    checkpoints = VALUE #( ( name = 'SELECT_RESULT' line = 908 ) ( name = 'XCHAR_BEFORE' line = 1646 )
      ( name = 'XCHAR_RESULT' line = 1648 ) ( name = 'OUTPUT' line = 1827 ) ).
    DATA(previous) = VALUE ty_runtime_event( ).
    DATA(previous_index) = 0.
    DATA(from_index) = 0.
    DATA(to_index) = 0.
    DATA(from_event) = VALUE ty_runtime_event( ).
    DATA(to_event) = VALUE ty_runtime_event( ).
    LOOP AT observation-events INTO DATA(event).
      READ TABLE checkpoints INTO DATA(point) WITH KEY name = event-event.
      IF sy-subrc <> 0. RETURN. ENDIF.
      DATA(index) = sy-tabix.
      IF event-run_id <> observation-run_id OR event-physical_line <> point-line
        OR index <= previous_index OR event-row_count < 0 OR event-row_count > 1
        OR ( event-row_count = 1 AND event-stock_presence <> 'PRESENT' )
        OR ( event-row_count = 0 AND ( event-stock_presence <> 'ABSENT' OR event-quantity IS NOT INITIAL ) )
        OR ( event-quantity IS NOT INITIAL AND is_decimal( event-quantity ) = abap_false )
        OR ( event-stock_value IS NOT INITIAL AND ( index <> 2 OR event-row_count <> 1
          OR ( event-stock_value <> 'X' AND event-stock_value <> 'SPACE' ) ) ).
        RETURN.
      ENDIF.
      IF index = 1 AND event-row_count <> observation-row_count. RETURN. ENDIF.
      IF previous_index <> 0 AND previous-row_count < event-row_count. RETURN. ENDIF.
      IF previous_index = 2 AND index = 3 AND previous-stock_value IS NOT INITIAL
        AND ( ( previous-stock_value = 'X' AND event-row_count <> 0 )
           OR ( previous-stock_value = 'SPACE' AND event-row_count <> 1 ) ).
        answer-message = 'XCHAR 的观测值与紧邻的分支结果矛盾。请核对运行编号和样例行。'.
        RETURN.
      ENDIF.
      IF to_index = 0 AND previous_index > 0 AND previous-row_count > event-row_count.
        from_index = previous_index. to_index = index.
        from_event = previous. to_event = event.
      ENDIF.
      previous_index = index. previous = event.
    ENDLOOP.
    CLEAR answer-message.
    answer-status = 'OK'.
    answer-evidence_kind = 'SUPPLIED_SINGLE_RUN_OBSERVATION'.
    answer-observed_run_id = observation-run_id.
    answer-observed_origin = observation-origin.
    answer-observed_captured_utc = observation-captured_utc.
    answer-reported_events = observation-events.
    IF observation-truncated = abap_true.
      answer-outcome = 'OBSERVATION_INCOMPLETE'.
      answer-message = '输入记录有截断，未定位首处掉行。'.
      RETURN.
    ENDIF.
    LOOP AT checkpoints INTO point.
      IF NOT line_exists( observation-events[ event = point-name ] ).
        APPEND point-name TO answer-observed_missing.
      ENDIF.
    ENDLOOP.
    IF to_index = 0.
      answer-outcome = 'OBSERVATION_NO_LOSS'.
      IF answer-observed_missing IS NOT INITIAL. answer-outcome = 'OBSERVATION_INCOMPLETE'. ENDIF.
      RETURN.
    ENDIF.
    answer-observed_from = from_event.
    answer-observed_to = to_event.
    answer-outcome = 'OBSERVATION_INTERVAL'.
    IF from_index = 2 AND to_index = 3 AND from_event-stock_value = 'X'
        AND line_exists( observation-events[ event = 'SELECT_RESULT' row_count = 1 ] ).
      answer-outcome = 'OBSERVATION_EXACT'.
      answer-observed_action_line = 1647.
      DATA excerpt TYPE string_table.
      LOOP AT stock_source INTO DATA(code) FROM 1644 TO 1648.
        APPEND |{ sy-tabix } \| { code }| TO excerpt.
      ENDLOOP.
      answer-observed_source = concat_lines_of( table = excerpt sep = cl_abap_char_utilities=>newline ).
    ELSEIF from_index = 2 AND to_index = 3 AND from_event-stock_value IS INITIAL.
      APPEND 'XCHAR_VALUE' TO answer-observed_missing.
    ENDIF.
  ENDMETHOD.

  METHOD valid_utc.
    " 输入契约只接收秒精度的 UTC。先查日历，再以本次 SAP 查证时刻为上界。
    CHECK strlen( value ) = 20.
    FIND REGEX '^[0-9]{4}-[0-9]{2}-[0-9]{2}T([01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9]Z$' IN value.
    CHECK sy-subrc = 0.
    DATA day TYPE d.
    day = value(4) && value+5(2) && value+8(2).
    CALL FUNCTION 'DATE_CHECK_PLAUSIBILITY' EXPORTING date = day EXCEPTIONS OTHERS = 1.
    CHECK sy-subrc = 0.
    DATA stamp TYPE timestamp.
    stamp = day && value+11(2) && value+14(2) && value+17(2).
    IF stamp <= answer-checked_at. ok = abap_true. ENDIF.
  ENDMETHOD.

  METHOD validate_observation.
    DATA(observation) = request-observations[ 1 ].
    IF observation-run_id IS INITIAL OR observation-captured_utc IS INITIAL
       OR observation-system_id <> sy-sysid OR observation-client <> sy-mandt OR observation-actor <> sy-uname
       OR observation-source_sha256 <> answer-source_sha256
       OR observation-input_sha256 <> answer-input_sha256 OR observation-row_count < 0.
      answer-status = 'OBSERVATION_CONTEXT_MISMATCH'.
      answer-message = '观测需有运行标识、时间，与当前系统、客户端、用户、活动 SQL 指纹及样例绑定指纹一致。'.
      RETURN.
    ENDIF.
    IF valid_utc( observation-captured_utc ) = abap_false OR strlen( observation-run_id ) > 120
       OR condense( observation-run_id ) = '' OR lines( observation-events ) > 20
       OR ( observation-truncated <> abap_true AND observation-truncated <> abap_false ).
      answer-status = 'INVALID_OBSERVATION'.
      answer-message = '请核查运行标识、实际 UTC 观测时间、截断标记及事件数量。'.
      RETURN.
    ENDIF.
    DATA(event_line) = 0.
    DATA(observed_quantity) = CONV string( '' ).
    DATA(previous) = VALUE ty_runtime_event( ).
    DATA(first_row_change) = VALUE ty_runtime_event( ).
    DATA(first_row_from) = VALUE ty_runtime_event( ).
    DATA(first_qty_change) = VALUE ty_runtime_event( ).
    DATA(first_qty_from) = VALUE ty_runtime_event( ).
    LOOP AT observation-events INTO DATA(event).
      IF event-run_id IS NOT INITIAL AND event-run_id <> observation-run_id.
        answer-status = 'OBSERVATION_CONTEXT_MISMATCH'. RETURN.
      ENDIF.
      IF previous-event = 'OUTPUT' OR event-physical_line <= 0 OR event-physical_line > lines( stock_source )
          OR event-row_count < 0 OR event-stock_presence IS NOT INITIAL OR event-stock_value IS NOT INITIAL
          OR ( event-quantity IS NOT INITIAL AND is_decimal( event-quantity ) = abap_false ).
        answer-status = 'INVALID_OBSERVATION'. RETURN.
      ENDIF.
      IF event-event = 'SELECT_RESULT'.
        IF previous-event IS NOT INITIAL OR event-physical_line <> answer-line OR event-row_count <> observation-row_count.
          answer-status = 'OBSERVATION_CONTEXT_MISMATCH'. RETURN.
        ENDIF.
        event_line = event-physical_line.
        observed_quantity = event-quantity.
      ELSE.
        IF event_line = 0 OR ( event-event <> 'FILTER' AND event-event <> 'TRANSFORM'
            AND event-event <> 'AGGREGATE' AND event-event <> 'OUTPUT' ).
          answer-status = 'INVALID_OBSERVATION'. RETURN.
        ENDIF.
        IF first_row_change-event IS INITIAL AND previous-row_count <> event-row_count.
          first_row_from = previous.
          first_row_change = event.
        ENDIF.
        IF first_qty_change-event IS INITIAL AND previous-quantity IS NOT INITIAL
            AND event-quantity IS NOT INITIAL
            AND CONV decfloat34( previous-quantity ) <> CONV decfloat34( event-quantity ).
          first_qty_from = previous.
          first_qty_change = event.
        ENDIF.
      ENDIF.
      previous = event.
    ENDLOOP.
    IF observation-quantity_field IS NOT INITIAL.
      DATA(quantity_field) = to_upper( observation-quantity_field ).
      IF event_line = 0 OR observation-row_count <> 1 OR is_decimal( observed_quantity ) = abap_false.
        answer-status = 'INVALID_OBSERVATION'.
        answer-message = '数量比较需要唯一匹配行和 SELECT_RESULT 事件中的十进制观测值。'.
        RETURN.
      ENDIF.
      READ TABLE columns INTO DATA(quantity_column) WITH KEY output_name = quantity_field.
      IF sy-subrc <> 0. answer-status = 'INVALID_OBSERVATION'. RETURN. ENDIF.
      DATA(schema) = sources[ quantity_column-source_index ]-fields[ fieldname = quantity_column-field ].
      IF schema-inttype NA 'PISB'.
        answer-status = 'INVALID_OBSERVATION'.
        answer-message = '数量字段需要是活动 DDIC 中的数值类型。'.
        RETURN.
      ENDIF.
    ENDIF.
    answer-first_reported_row_change = first_row_change.
    answer-first_reported_qty_change = first_qty_change.
    IF first_row_change IS NOT INITIAL.
      answer-observed_from = first_row_from. answer-observed_to = first_row_change.
    ELSEIF first_qty_change IS NOT INITIAL.
      answer-observed_from = first_qty_from. answer-observed_to = first_qty_change.
    ENDIF.
  ENDMETHOD.

  METHOD compare_observed.
    " 只有当前集合、截断和实际单元格依赖读取结果。历史观测本身不含完整行集。
    DATA(observation) = request-observations[ 1 ].
    answer-reported_events = observation-events.
    answer-observed_rows = observation-row_count.
    answer-evidence_kind = 'SUPPLIED_OBSERVATION_COMPARISON'.
    answer-message = |调用者录入 { observation-row_count } 行，当前样例 { answer-after_rows } 行。未核实历史现场及完整行集。|.
    APPEND |调用者观测 { observation-run_id }（{ observation-captured_utc }），与当前样例分属不同证据。| TO answer-notes.
    IF observation-truncated = abap_true OR answer-truncated = abap_true.
      CLEAR: answer-first_reported_row_change, answer-first_reported_qty_change, answer-observed_from, answer-observed_to.
      answer-message = '调用者观测或当前样例截断，证据不足，不能判断完整结果是否一致。'.
      answer-outcome = 'INCONCLUSIVE_TRUNCATED'.
      RETURN.
    ENDIF.
    IF answer-observed_to IS NOT INITIAL.
      APPEND '录入事件仅指出变化区间，后一个检查点不能单独证明发生变化的原因。' TO answer-notes.
    ENDIF.
    answer-delta_rows = answer-after_rows - observation-row_count.
    IF answer-delta_rows <> 0.
      answer-outcome = 'ROW_COUNT_CHANGED'. RETURN.
    ENDIF.
    answer-outcome = 'ROW_COUNT_MATCH'.
    IF observation-quantity_field IS INITIAL. RETURN. ENDIF.
    DATA(quantity_field) = to_upper( observation-quantity_field ).
    DATA(observed_quantity) = observation-events[ 1 ]-quantity.
    DATA(row) = answer-rows[ 1 ].
    READ TABLE row-cells INTO DATA(cell) WITH KEY name = quantity_field.
    IF sy-subrc <> 0 OR cell-format <> 'INTERNAL' OR is_decimal( cell-value ) = abap_false.
      answer-status = 'INVALID_OBSERVATION'.
      answer-message = '当前投影缺少可比较的数量字段。'.
      RETURN.
    ENDIF.
    DATA(delta) = CONV decfloat34( cell-value ) - CONV decfloat34( observed_quantity ).
    answer-message = answer-message && | 仅比较 { quantity_field } 的内部数值 { observed_quantity } 与 { cell-value }，未核实单位或币种。|.
    answer-quantity_field = quantity_field.
    answer-observed_quantity = observed_quantity.
    answer-current_quantity = cell-value.
    answer-delta_quantity = |{ delta STYLE = SIMPLE }|.
    answer-outcome = COND #( WHEN delta = 0 THEN 'QUANTITY_MATCH' ELSE 'QUANTITY_CHANGED' ).
  ENDMETHOD.

  METHOD is_decimal.
    CHECK strlen( value ) <= 34.
    FIND REGEX '^[+-]?[0-9]+(\.[0-9]+)?$' IN value.
    ok = boolc( sy-subrc = 0 ).
  ENDMETHOD.

  METHOD simulate.
    answer-evidence_kind = 'IN_MEMORY_WHAT_IF'.
    answer-status = 'INVALID_SIMULATION'.
    answer-message = '提供至多 20 条样例和 8 条规则，字段必须存在。支持 KEEP、SET、SCALE、SUM，数值使用十进制。'.
    IF lines( request-simulation_rows ) > max_output OR lines( request-rules ) > 8 OR request-rules IS INITIAL.
      RETURN.
    ENDIF.
    DATA(working) = request-simulation_rows.
    answer-before_rows = lines( working ).
    LOOP AT working INTO DATA(row).
      IF lines( row-cells ) > 24 OR strlen( row-key ) > 120. RETURN. ENDIF.
      DATA seen TYPE SORTED TABLE OF string WITH UNIQUE KEY table_line.
      CLEAR seen.
      LOOP AT row-cells INTO DATA(input_cell).
        IF valid_name( input_cell-name ) = abap_false OR strlen( input_cell-value ) > 120. RETURN. ENDIF.
        INSERT input_cell-name INTO TABLE seen.
        IF sy-subrc <> 0. RETURN. ENDIF.
      ENDLOOP.
    ENDLOOP.
    LOOP AT request-rules INTO DATA(rule).
      IF valid_name( rule-field ) = abap_false
         OR ( rule-operation <> 'KEEP' AND rule-operation <> 'SET'
              AND rule-operation <> 'SCALE' AND rule-operation <> 'SUM' )
         OR strlen( rule-value ) > 120 OR strlen( rule-factor ) > 30.
        RETURN.
      ENDIF.
      IF rule-operation = 'SUM'.
        sum_rows( EXPORTING rule = rule CHANGING rows = working ).
        IF issue IS NOT INITIAL. answer-message = issue. RETURN. ENDIF.
        CONTINUE.
      ENDIF.
      IF rule-operation = 'KEEP'.
        IF rule-comparison = '!='. rule-comparison = '<>'. ENDIF.
        IF rule-comparison <> 'EQ' AND rule-comparison <> 'NE'
           AND rule-comparison <> '=' AND rule-comparison <> '<>'.
          answer-message = 'KEEP accepts EQ or = for equality and NE, <> or != for inequality.'.
          RETURN.
        ENDIF.
      ENDIF.
      IF rule-operation = 'SCALE' AND is_decimal( rule-factor ) = abap_false. RETURN. ENDIF.
      DATA(next) = VALUE ty_rows( ).
      LOOP AT working INTO row.
        READ TABLE row-cells ASSIGNING FIELD-SYMBOL(<cell>) WITH KEY name = rule-field.
        IF sy-subrc <> 0. RETURN. ENDIF.
        CASE rule-operation.
          WHEN 'KEEP'.
            CHECK compare( actual = <cell>-value expected = rule-value operation = rule-comparison ) = abap_true.
          WHEN 'SET'.
            <cell>-value = rule-value.
            <cell>-format = 'SIMULATED'.
          WHEN 'SCALE'.
            IF is_decimal( <cell>-value ) = abap_false. RETURN. ENDIF.
            DATA(quantity) = CONV decfloat34( <cell>-value ).
            DATA(factor) = CONV decfloat34( rule-factor ).
            <cell>-value = |{ quantity * factor STYLE = SIMPLE }|.
            <cell>-format = 'SIMULATED'.
        ENDCASE.
        APPEND row TO next.
      ENDLOOP.
      working = next.
    ENDLOOP.
    answer-status = 'OK'.
    answer-outcome = 'WHAT_IF'.
    CLEAR answer-message.
    answer-rows = working.
    answer-after_rows = lines( working ).
    APPEND '仅在内存中执行调用者提供的假设规则。数据库、报表与业务状态没有参与计算。' TO answer-notes.
  ENDMETHOD.

  METHOD sum_rows.
    IF rule-group_by IS NOT INITIAL AND
       ( valid_name( rule-group_by ) = abap_false OR rule-group_by = rule-field ).
      issue = 'SUM requires a distinct group field or an empty group field for the total.'.
      RETURN.
    ENDIF.
    DATA totals TYPE SORTED TABLE OF ty_sum WITH UNIQUE KEY bucket.
    LOOP AT rows INTO DATA(row).
      READ TABLE row-cells INTO DATA(measure) WITH KEY name = rule-field.
      IF sy-subrc <> 0 OR measure-format = 'NULL' OR is_decimal( measure-value ) = abap_false.
        issue = 'SUM requires a decimal field on every input row.'. RETURN.
      ENDIF.
      DATA(bucket) = CONV string( '' ).
      IF rule-group_by IS NOT INITIAL.
        READ TABLE row-cells INTO DATA(group) WITH KEY name = rule-group_by.
        IF sy-subrc <> 0 OR group-format = 'NULL'.
          issue = 'SUM requires a group value on every input row.'. RETURN.
        ENDIF.
        bucket = group-value.
      ENDIF.
      READ TABLE totals ASSIGNING FIELD-SYMBOL(<total>) WITH TABLE KEY bucket = bucket.
      IF sy-subrc <> 0.
        INSERT VALUE #( bucket = bucket ) INTO TABLE totals ASSIGNING <total>.
      ENDIF.
      <total>-quantity = <total>-quantity + CONV decfloat34( measure-value ).
    ENDLOOP.
    CLEAR rows.
    LOOP AT totals INTO DATA(total).
      CLEAR row.
      row-key = total-bucket.
      IF rule-group_by IS NOT INITIAL.
        APPEND VALUE #( name = rule-group_by value = total-bucket format = 'SIMULATED' ) TO row-cells.
      ENDIF.
      APPEND VALUE #( name = rule-field value = |{ total-quantity STYLE = SIMPLE }| format = 'SIMULATED' ) TO row-cells.
      APPEND row TO rows.
    ENDLOOP.
  ENDMETHOD.
ENDCLASS.
