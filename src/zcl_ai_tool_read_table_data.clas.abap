CLASS zcl_ai_tool_read_table_data DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES zif_llm_tool.
    CONSTANTS gc_name TYPE string VALUE 'READ_TABLE_DATA'.
    TYPES: BEGIN OF ty_filter,
             field TYPE string,
             op TYPE string,
             value TYPE string,
             values TYPE string_table,
           END OF ty_filter,
           ty_filters TYPE STANDARD TABLE OF ty_filter WITH EMPTY KEY,
           BEGIN OF ty_join_field,
             left_field TYPE string,
             right_field TYPE string,
           END OF ty_join_field,
           ty_join_fields TYPE STANDARD TABLE OF ty_join_field WITH EMPTY KEY,
           BEGIN OF ty_input,
             mode TYPE string,
             table_name TYPE string,
             max_rows TYPE i,
             columns TYPE string_table,
             filters TYPE ty_filters,
             sort_field TYPE string,
             sort_direction TYPE string,
             aggregate TYPE string,
             aggregate_field TYPE string,
             join_table TYPE string,
             join_fields TYPE ty_join_fields,
             object_type TYPE string,
             object_name TYPE string,
             package_name TYPE string,
             line TYPE i,
             column TYPE i,
           END OF ty_input,
           BEGIN OF ty_result_column,
             label TYPE string,
             source_table TYPE tabname,
             source_field TYPE fieldname,
             source_alias TYPE string,
             data_type TYPE dfies-datatype,
             decimals TYPE i,
             reference_table TYPE tabname,
             reference_field TYPE fieldname,
             reference_position TYPE i,
           END OF ty_result_column,
           ty_result_columns TYPE STANDARD TABLE OF ty_result_column WITH EMPTY KEY,
           BEGIN OF ty_cell,
             value TYPE string,
             is_null TYPE abap_bool,
           END OF ty_cell,
           ty_cells TYPE STANDARD TABLE OF ty_cell WITH EMPTY KEY,
           BEGIN OF ty_row,
             cells TYPE ty_cells,
           END OF ty_row,
           ty_rows TYPE STANDARD TABLE OF ty_row WITH EMPTY KEY,
           BEGIN OF ty_amount,
             row_index TYPE i,
             column_index TYPE i,
             stored_value TYPE string,
             currency TYPE string,
             currency_decimals TYPE i,
             status TYPE string,
           END OF ty_amount,
           ty_amounts TYPE STANDARD TABLE OF ty_amount WITH EMPTY KEY,
           BEGIN OF ty_result,
             status TYPE string,
             message TYPE string,
             mode TYPE string,
             client TYPE mandt,
             max_rows TYPE i,
             columns TYPE ty_result_columns,
             rows TYPE ty_rows,
             more_rows TYPE abap_bool,
             evidence_basis TYPE string,
             ordered TYPE abap_bool,
             physical_include TYPE string,
             line TYPE i,
             column TYPE i,
             projection_limited TYPE abap_bool,
             projection_note TYPE string,
             amounts TYPE ty_amounts,
           END OF ty_result.
    METHODS execute_user_select IMPORTING sql TYPE string tool_call_id TYPE string
      RETURNING VALUE(result) TYPE zif_llm_tool=>tool_result.
    TYPES: BEGIN OF ty_lookup,
             table_name TYPE string,
             filters TYPE ty_filters,
           END OF ty_lookup,
           ty_lookups TYPE STANDARD TABLE OF ty_lookup WITH EMPTY KEY.
    CLASS-METHODS bind_lookups IMPORTING requested TYPE ty_lookups question TYPE string RETURNING VALUE(result) TYPE ty_lookups.
    CLASS-METHODS guard_read IMPORTING input TYPE ty_input EXPORTING denied TYPE abap_bool missing TYPE string CHANGING limits TYPE ty_lookups.
  PRIVATE SECTION.
    CONSTANTS gc_default_rows TYPE i VALUE 50.
    CONSTANTS gc_max_rows TYPE i VALUE 100.
    CONSTANTS gc_default_columns TYPE i VALUE 16.
    CONSTANTS gc_star_columns_per_table TYPE i VALUE 48.
    CONSTANTS gc_structured_filters TYPE i VALUE 12.
    CONSTANTS gc_structured_in_values TYPE i VALUE 50.
    CONSTANTS gc_identifier_chars TYPE string VALUE 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_'.
    TYPES ty_definitions TYPE STANDARD TABLE OF dfies WITH EMPTY KEY.
    TYPES: BEGIN OF ty_policy,
             fields TYPE string_table,
             preview_fields TYPE string_table,
             keys TYPE string_table,
           END OF ty_policy,
           BEGIN OF ty_source,
             name TYPE tabname,
             alias TYPE string,
             sql_alias TYPE string,
             table_class TYPE dd02l-tabclass,
             client_column TYPE fieldname,
             fields TYPE ty_definitions,
             aggregate_fields TYPE ty_definitions,
             field_names TYPE HASHED TABLE OF fieldname WITH UNIQUE KEY table_line,
             definition_count TYPE i,
             preview_fields TYPE string_table,
             keys TYPE string_table,
             status TYPE string,
             message TYPE string,
           END OF ty_source,
           ty_sources TYPE STANDARD TABLE OF ty_source WITH EMPTY KEY,
           BEGIN OF ty_field,
             expression TYPE string,
             source_index TYPE i,
             table_name TYPE tabname,
             field_name TYPE fieldname,
             length TYPE i,
             data_type TYPE dfies-datatype,
             decimals TYPE i,
             packed_result TYPE abap_bool,
           END OF ty_field,
           ty_fields TYPE STANDARD TABLE OF ty_field WITH EMPTY KEY,
           ty_bindings TYPE STANDARD TABLE OF REF TO data WITH EMPTY KEY.
    DATA last_result TYPE zif_llm_tool=>tool_result.
    CLASS-METHODS policy_for IMPORTING name TYPE tabname RETURNING VALUE(result) TYPE ty_policy.
    CLASS-METHODS table_access IMPORTING name TYPE tabname RETURNING VALUE(result) TYPE string.
    CLASS-METHODS authority_enabled IMPORTING auth_object TYPE xuobject RETURNING VALUE(result) TYPE abap_bool.
    CLASS-METHODS resolve_user_field IMPORTING label TYPE string source TYPE ty_source
      EXPORTING field_name TYPE fieldname error TYPE string match_status TYPE string.
    CLASS-METHODS describe_source IMPORTING name TYPE tabname RETURNING VALUE(result) TYPE ty_source.
    CLASS-METHODS expand_wildcards IMPORTING requested TYPE zcl_ai_table_select=>ty_columns sources TYPE ty_sources
      EXPORTING selections TYPE zcl_ai_table_select=>ty_columns limited TYPE abap_bool error TYPE string.
    CLASS-METHODS resolve_field IMPORTING reference TYPE zcl_ai_table_select=>ty_ref sources TYPE ty_sources
      allow_numeric TYPE abap_bool DEFAULT abap_false
      RETURNING VALUE(field) TYPE ty_field.
    CLASS-METHODS resolve_projection IMPORTING selection TYPE zcl_ai_table_select=>ty_column sources TYPE ty_sources
      allow_numeric TYPE abap_bool DEFAULT abap_false
      EXPORTING field TYPE ty_field label TYPE string error TYPE string.
    CLASS-METHODS bind_c IMPORTING value TYPE string length TYPE i CHANGING bindings TYPE ty_bindings.
    CLASS-METHODS bind_text_literal IMPORTING value TYPE string max_length TYPE i
      open_sql TYPE abap_bool DEFAULT abap_false
      EXPORTING expression TYPE string CHANGING bindings TYPE ty_bindings.
    CLASS-METHODS bind_literal IMPORTING literal TYPE zcl_ai_table_select=>ty_literal field TYPE ty_field
      open_sql TYPE abap_bool DEFAULT abap_false
      EXPORTING expression TYPE string CHANGING bindings TYPE ty_bindings.
    CLASS-METHODS build_predicates IMPORTING predicates TYPE zcl_ai_table_select=>ty_predicates sources TYPE ty_sources
      join_source TYPE i DEFAULT 0 subqueries TYPE zcl_ai_table_select=>ty_subqueries OPTIONAL
      allow_numeric TYPE abap_bool DEFAULT abap_false open_sql TYPE abap_bool DEFAULT abap_false
      EXPORTING expression TYPE string status TYPE string error TYPE string CHANGING bindings TYPE ty_bindings.
    CLASS-METHODS subquery_sql IMPORTING query TYPE zcl_ai_table_select=>ty_subquery query_no TYPE i
      EXPORTING expression TYPE string status TYPE string error TYPE string CHANGING bindings TYPE ty_bindings.
    CLASS-METHODS predicate_sql IMPORTING predicate TYPE zcl_ai_table_select=>ty_predicate
      sources TYPE ty_sources subqueries TYPE zcl_ai_table_select=>ty_subqueries OPTIONAL
      allow_numeric TYPE abap_bool DEFAULT abap_false open_sql TYPE abap_bool DEFAULT abap_false
      EXPORTING expression TYPE string status TYPE string error TYPE string CHANGING bindings TYPE ty_bindings.
    CLASS-METHODS execute_plan IMPORTING plan TYPE zcl_ai_table_select=>ty_plan mode TYPE string max_rows TYPE i
      verified_sources TYPE ty_sources OPTIONAL
      RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS read_open_sql IMPORTING plan TYPE zcl_ai_table_select=>ty_plan source TYPE ty_source
      selections TYPE zcl_ai_table_select=>ty_columns ordering TYPE zcl_ai_table_select=>ty_ordering
      CHANGING result TYPE ty_result.
    CLASS-METHODS read_bseg_preview IMPORTING fetch TYPE i CHANGING rows TYPE STANDARD TABLE.
    CLASS-METHODS read_rows IMPORTING statement TYPE string fields TYPE ty_fields bindings TYPE ty_bindings max_rows TYPE i
      CHANGING result TYPE ty_result RAISING cx_sql_exception cx_sy_struct_creation cx_sy_table_creation.
    CLASS-METHODS preview IMPORTING input TYPE ty_input RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS filtered_read IMPORTING input TYPE ty_input RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS lookup_source IMPORTING name TYPE string alias TYPE string RETURNING VALUE(result) TYPE ty_source.
    CLASS-METHODS normalize_filter IMPORTING filter TYPE ty_filter sources TYPE ty_sources EXPORTING result TYPE ty_filter table_name TYPE string.
    CLASS-METHODS covers_filters IMPORTING needed TYPE ty_filters actual TYPE ty_filters RETURNING VALUE(yes) TYPE abap_bool.
    CLASS-METHODS contains_members IMPORTING allowed TYPE string_table item TYPE ty_filter RETURNING VALUE(yes) TYPE abap_bool.
    CLASS-METHODS covered_union IMPORTING rules TYPE ty_lookups actual TYPE ty_lookup RETURNING VALUE(yes) TYPE abap_bool.
    CLASS-METHODS stated_member IMPORTING question TYPE string member TYPE string source TYPE ty_source
      field TYPE string RETURNING VALUE(found) TYPE abap_bool.
    CLASS-METHODS structured_ref IMPORTING name TYPE string sources TYPE ty_sources
      allow_related_label TYPE abap_bool DEFAULT abap_false
      EXPORTING reference TYPE zcl_ai_table_select=>ty_ref error TYPE string.
    CLASS-METHODS numeric_shape IMPORTING value TYPE string
      EXPORTING whole_digits TYPE i scale TYPE i valid TYPE abap_bool.
    CLASS-METHODS numeric_filter IMPORTING value TYPE string field TYPE dfies
      EXPORTING error TYPE string.
    CLASS-METHODS literal_for_filter IMPORTING value TYPE string field TYPE dfies numeric TYPE abap_bool
      EXPORTING literal TYPE zcl_ai_table_select=>ty_literal error TYPE string.
    CLASS-METHODS currency_ref IMPORTING sources TYPE ty_sources joins TYPE zcl_ai_table_select=>ty_sources
      source_alias TYPE string field TYPE dfies RETURNING VALUE(reference) TYPE zcl_ai_table_select=>ty_ref.
    CLASS-METHODS fixed_value IMPORTING filters TYPE zcl_ai_table_select=>ty_predicates
      reference TYPE zcl_ai_table_select=>ty_ref RETURNING VALUE(code) TYPE string.
    CLASS-METHODS currency_scale IMPORTING code TYPE string RETURNING VALUE(places) TYPE i.
    CLASS-METHODS shift_amount IMPORTING value TYPE decfloat34 from_places TYPE i to_places TYPE i
      RETURNING VALUE(number) TYPE decfloat34.
    CLASS-METHODS amount_filters IMPORTING sources TYPE ty_sources
      EXPORTING error TYPE string status TYPE string note TYPE string CHANGING plan TYPE zcl_ai_table_select=>ty_plan.
    CLASS-METHODS plan_statistics IMPORTING input TYPE ty_input sources TYPE ty_sources
      EXPORTING error TYPE string status TYPE string CHANGING plan TYPE zcl_ai_table_select=>ty_plan.
    CLASS-METHODS check_amount_basis IMPORTING sources TYPE ty_sources plan TYPE zcl_ai_table_select=>ty_plan
      ref TYPE zcl_ai_table_select=>ty_ref allow_group TYPE abap_bool
      EXPORTING error TYPE string status TYPE string.
    CLASS-METHODS display_amounts IMPORTING position TYPE i ref_position TYPE i field TYPE dfies bound_currency TYPE string
      EXPORTING unverified TYPE abap_bool CHANGING result TYPE ty_result.
    CLASS-METHODS numeric_context IMPORTING sources TYPE ty_sources selections TYPE zcl_ai_table_select=>ty_columns
      plan TYPE zcl_ai_table_select=>ty_plan CHANGING result TYPE ty_result.
    CLASS-METHODS cell_text IMPORTING value TYPE any RETURNING VALUE(result) TYPE string.
    CLASS-METHODS structured_literal IMPORTING value TYPE string field TYPE dfies
      EXPORTING literal TYPE string error TYPE string.
    CLASS-METHODS structured_join IMPORTING pairs TYPE ty_join_fields base TYPE ty_source related TYPE ty_source
      EXPORTING predicates TYPE zcl_ai_table_select=>ty_predicates error TYPE string.
    CLASS-METHODS checked_source IMPORTING name TYPE tabname RETURNING VALUE(result) TYPE ty_source.
    CLASS-METHODS source_select IMPORTING input TYPE ty_input RETURNING VALUE(result) TYPE ty_result.
    METHODS receipt IMPORTING data TYPE ty_result tool_call_id TYPE string RETURNING VALUE(result) TYPE zif_llm_tool=>tool_result.
ENDCLASS.

CLASS zcl_ai_tool_read_table_data IMPLEMENTATION.
  METHOD zif_llm_tool~get_tool_details.
    DATA input TYPE ty_input.
    DATA description TYPE zif_llm_tool_parser=>def_description.
    result-name = gc_name.
    result-type = zif_llm_tool=>type_function.
    result-description = `Read authorized data only. FILTERED_READ selects fields and applies bound conditions, resolving DDIC labels. ` &&
      `PREVIEW shows rows of an active transparent, pooled or cluster table in the current client. ` &&
      `SOURCE_SELECT reads rows for one previously located active single-table SELECT with literal conditions. ` &&
      `Use READ_DDIC for DDIC definitions and REPLAY_SQL for bound sample diagnostics. The application renders the returned rows.`.
    result-parameters-data_desc ?= cl_abap_typedescr=>describe_by_data( input ).
    description-fieldname = 'mode'.
    description-description = `FILTERED_READ for WHERE conditions or selected columns, PREVIEW for general rows, SOURCE_SELECT for a verified active SELECT at a physical line.`.
    APPEND description TO result-parameters-descriptions.
    description-fieldname = 'table_name'.
    description-description = `For PREVIEW give the exact SAP table name. For SOURCE_SELECT leave empty or give the expected table; the actual source controls the query.`.
    APPEND description TO result-parameters-descriptions.
    description-fieldname = 'max_rows'.
    description-description = `Number of rows requested, from 1 to 100. Use 0 for the default of 50.`.
    APPEND description TO result-parameters-descriptions.
    description-fieldname = 'columns'.
    description-description = `FILTERED_READ projection, or grouping columns when aggregate is set. Technical names or exact DDIC labels. A~field means base table, B~field means joined table. ` &&
      `An unqualified label can use the joined table only when the base table has no match. Select the DDIC unit or currency field with quantity or amount. Empty uses default columns for a single table.`.
    APPEND description TO result-parameters-descriptions.
    description-fieldname = 'filters'.
    description-description = `FILTERED_READ AND conditions. op is EQ, NE, LT, LE, GT, GE, IN, CONTAINS, LIKE or NOT_LIKE. Use values for IN. Other values are strings. ` &&
      `Use plain decimal strings. CURR compares business amounts. Nonzero amounts require an exact DDIC currency condition supplied by the user. ` &&
      `Do not infer a currency or remove a predicate. Other numbers are DDIC values. CONTAINS takes plain text. LIKE takes a SQL pattern.`.
    APPEND description TO result-parameters-descriptions.
    description-fieldname = 'aggregate'.
    description-description = `Optional filtered statistics on transparent tables. COUNT counts rows. SUM, MIN, MAX use aggregate_field. ` &&
      `columns are grouping keys, empty for one total. Group by the currency or unit, or filter one exact value.`.
    APPEND description TO result-parameters-descriptions.
    description-fieldname = 'aggregate_field'.
    description-description = `Field for SUM, MIN or MAX. Leave empty for COUNT. Results follow the grouping columns. Use only a field the user wants to summarize.`.
    APPEND description TO result-parameters-descriptions.
    description-fieldname = 'sort_field'.
    description-description = `Optional field to order filtered transparent-table results before max_rows. Use aggregate_field for aggregated ranks, or COUNT for counts. Ranking amounts or quantities requires one currency or unit.`.
    APPEND description TO result-parameters-descriptions.
    description-fieldname = 'sort_direction'.
    description-description = `Leave empty without sort_field. With a sort field, ASC is the default and DESC reverses it. Ties use the remaining business keys or group keys.`.
    APPEND description TO result-parameters-descriptions.
    description-fieldname = 'join_table'.
    description-description = `Optional exact right-hand SAP table for FILTERED_READ. Requires explicit projected columns, WHERE conditions and equality on the complete right-hand business key.`.
    APPEND description TO result-parameters-descriptions.
    description-fieldname = 'join_fields'.
    description-description = `FILTERED_READ INNER JOIN pairs with left_field and right_field as technical DDIC field names. Use matching DDIC data elements. Current client is applied automatically.`.
    APPEND description TO result-parameters-descriptions.
    description-fieldname = 'object_type'.
    description-description = `For SOURCE_SELECT choose PROG, INCL or METH. Otherwise leave empty.`.
    APPEND description TO result-parameters-descriptions.
    description-fieldname = 'object_name'.
    description-description = `For SOURCE_SELECT use the exact physical object named by the user or found during investigation. The tool verifies active source. Otherwise leave empty.`.
    APPEND description TO result-parameters-descriptions.
    description-fieldname = 'package_name'.
    description-description = `Exact source package if specified. Otherwise leave empty.`.
    APPEND description TO result-parameters-descriptions.
    description-fieldname = 'line'.
    description-description = `Physical line of the active SELECT for SOURCE_SELECT. If object and line are already given, call this tool directly. Otherwise use 0.`.
    APPEND description TO result-parameters-descriptions.
    description-fieldname = 'column'.
    description-description = `For SOURCE_SELECT use the physical column if needed to distinguish statements. Otherwise use 0.`.
    APPEND description TO result-parameters-descriptions.
  ENDMETHOD.

  METHOD zif_llm_tool~execute.
    DATA output TYPE ty_result.
    DATA input TYPE ty_input.
    FIELD-SYMBOLS <input> TYPE any.
    IF data IS BOUND. ASSIGN data->* TO <input>. ENDIF.
    IF <input> IS ASSIGNED AND cl_abap_typedescr=>describe_by_data( <input> )->kind = cl_abap_typedescr=>kind_struct.
      MOVE-CORRESPONDING <input> TO input.
      " 调用端可能补齐默认升序。没有排序列时沿用原查询顺序，不能让空模式仅凭方向进入预览。
      IF input-sort_field IS INITIAL AND to_upper( condense( input-sort_direction ) ) = 'ASC'
        AND ( input-mode IS NOT INITIAL OR input-filters IS NOT INITIAL OR input-columns IS NOT INITIAL ).
        CLEAR input-sort_direction.
      ENDIF.
      DATA(structured) = boolc( input-columns IS NOT INITIAL OR input-filters IS NOT INITIAL
                             OR input-sort_field IS NOT INITIAL OR input-sort_direction IS NOT INITIAL
                             OR input-aggregate IS NOT INITIAL OR input-aggregate_field IS NOT INITIAL
                             OR input-join_table IS NOT INITIAL OR input-join_fields IS NOT INITIAL ).
      CASE to_upper( condense( input-mode ) ).
        WHEN '' OR 'PREVIEW'.
          IF structured = abap_true. output = filtered_read( input ). ELSE. output = preview( input ). ENDIF.
        WHEN 'FILTERED_READ'. output = filtered_read( input ).
        WHEN 'SOURCE_SELECT'.
          IF structured = abap_true.
            output-status = 'INVALID_INPUT'. output-message = '活动源码查询以源码中的字段和条件为准。'.
          ELSE.
            output = source_select( input ).
          ENDIF.
        WHEN OTHERS. output-status = 'INVALID_INPUT'. output-message = '请选择表预览、条件查询或活动源码查询。'.
      ENDCASE.
    ELSE.
      output-status = 'INVALID_INPUT'. output-message = '请提供精确表名和行数。'.
    ENDIF.
    result = receipt( data = output tool_call_id = tool_call_id ).
  ENDMETHOD.

  METHOD execute_user_select.
    DATA(plan) = zcl_ai_table_select=>parse( sql ).
    DATA output TYPE ty_result.
    IF plan-status <> 'OK'.
      output-mode = 'SELECT'. output-status = plan-status. output-message = plan-error.
    ELSE.
      DATA(max_rows) = COND i( WHEN plan-row_limit > 0 THEN plan-row_limit ELSE gc_default_rows ).
      output = execute_plan( plan = plan mode = 'SELECT' max_rows = max_rows ).
    ENDIF.
    result = receipt( data = output tool_call_id = tool_call_id ).
  ENDMETHOD.

  METHOD receipt.
    result-name = gc_name.
    result-tool_call_id = tool_call_id.
    result-data = NEW ty_result( data ).
    last_result = result.
  ENDMETHOD.

  METHOD zif_llm_tool~get_result.
    result = last_result.
  ENDMETHOD.

  METHOD policy_for.
    " 保留既有表的展示字段与排序。这些设置不控制表是否开放。
    CASE name.
      WHEN 'ZTINTERFACE'.
        result-preview_fields = VALUE #( ( `LOGSYS` ) ( `MESTYP` ) ( `DIRECTION` ) ( `MESTYP_TEXT` ) ).
        result-fields = result-preview_fields.
        APPEND `MANDT` TO result-fields.
        result-keys = VALUE #( ( `LOGSYS` ) ( `MESTYP` ) ).
      WHEN 'T000'.
        " T000 在 DDIC 不是客户端依赖表，查询时同样显式限定为当前 MANDT。
        result-fields = VALUE #( ( `MANDT` ) ( `MTEXT` ) ).
        result-preview_fields = result-fields.
        result-keys = VALUE #( ( `MANDT` ) ).
    ENDCASE.
  ENDMETHOD.

  METHOD preview.
    DATA(name) = to_upper( condense( input-table_name ) ).
    DATA(max_rows) = COND i( WHEN input-max_rows = 0 THEN gc_default_rows ELSE input-max_rows ).
    result-mode = 'PREVIEW'.
    IF input-object_type IS NOT INITIAL OR input-object_name IS NOT INITIAL OR input-package_name IS NOT INITIAL
      OR input-line <> 0 OR input-column <> 0.
      result-status = 'INVALID_INPUT'. result-message = '按源码位置查询时请选择 SOURCE_SELECT。'. RETURN.
    ENDIF.
    IF name IS INITIAL OR strlen( name ) > 30 OR name CN gc_identifier_chars.
      result-status = 'INVALID_INPUT'. result-message = '请提供精确的 SAP 表名。'. RETURN.
    ENDIF.
    IF max_rows < 1 OR max_rows > gc_max_rows.
      result-status = 'LIMIT_EXCEEDED'. result-message = '单次表预览允许 1 至 100 行。'. RETURN.
    ENDIF.
    DATA(plan) = VALUE zcl_ai_table_select=>ty_plan( status = 'OK'
      sources = VALUE #( ( table_name = name alias = name join_type = 'BASE' ) ) ).
    result = execute_plan( plan = plan mode = 'PREVIEW' max_rows = max_rows ).
  ENDMETHOD.

  METHOD source_select.
    DATA(max_rows) = COND i( WHEN input-max_rows = 0 THEN gc_default_rows ELSE input-max_rows ).
    DATA(kind) = to_upper( condense( input-object_type ) ).
    result-mode = 'SOURCE_SELECT'.
    IF ( kind <> 'PROG' AND kind <> 'INCL' AND kind <> 'METH' ) OR input-object_name IS INITIAL
      OR input-line <= 0 OR input-column < 0.
      result-status = 'INVALID_INPUT'. result-message = '请输入活动 SELECT 的对象类型、对象名和物理行，表名以源码为准。'. RETURN.
    ENDIF.
    IF max_rows < 1 OR max_rows > gc_max_rows.
      result-status = 'LIMIT_EXCEEDED'. result-message = '单次源码查询允许 1 至 100 行。'. RETURN.
    ENDIF.
    DATA(context) = NEW zcl_ai_sql_context( )->read_sql_context( VALUE #(
      mode = 'DETAIL' object_type = kind object_name = input-object_name package_name = input-package_name
      line = input-line column = input-column ) ).
    IF context-status <> 'OK'.
      result-status = context-status. result-message = context-message. RETURN.
    ENDIF.
    DATA(location) = context-detail-statement.
    DATA(plan) = zcl_ai_table_select=>parse_source_select( context-detail-source_text ).
    IF plan-status <> 'OK'.
      result-status = plan-status. result-message = plan-error. RETURN.
    ENDIF.
    IF lines( plan-sources ) <> 1 OR plan-filters IS INITIAL.
      result-status = 'UNSUPPORTED_SQL'. result-message = '源码查询要求一条带静态字面量条件的单表 SELECT。'. RETURN.
    ENDIF.
    DATA(source) = plan-sources[ 1 ].
    IF input-table_name IS NOT INITIAL AND to_upper( condense( input-table_name ) ) <> source-table_name.
      result-status = 'INVALID_INPUT'. result-message = '所填表名与活动 SELECT 的实际来源表不一致。'. RETURN.
    ENDIF.
    result = execute_plan( plan = plan mode = 'SOURCE_SELECT' max_rows = max_rows ).
    result-physical_include = location-physical_include.
    result-line = location-start_line.
    result-column = location-start_column.
  ENDMETHOD.

  METHOD filtered_read.
    DATA(max_rows) = COND i( WHEN input-max_rows = 0 THEN gc_default_rows ELSE input-max_rows ).
    result = VALUE #( mode = 'FILTERED_READ' client = sy-mandt max_rows = max_rows
                      status = 'INVALID_INPUT' message = '请传入表名、需要的字段或结构化筛选条件。' ).
    CHECK input-object_type IS INITIAL AND input-object_name IS INITIAL AND input-package_name IS INITIAL
      AND input-line = 0 AND input-column = 0.
    CHECK input-columns IS NOT INITIAL OR input-filters IS NOT INITIAL.
    IF lines( input-columns ) > gc_default_columns OR lines( input-filters ) > gc_structured_filters
      OR ( input-aggregate IS NOT INITIAL AND lines( input-columns ) >= gc_default_columns )
      OR max_rows < 1 OR max_rows > gc_max_rows.
      result-status = 'LIMIT_EXCEEDED'. result-message = '列数、筛选条件或最大行数超过单次查询限制。'. RETURN.
    ENDIF.
    DATA(base_name) = to_upper( condense( input-table_name ) ).
    DATA(join_name) = to_upper( condense( input-join_table ) ).
    CHECK base_name IS NOT INITIAL AND strlen( base_name ) <= 30 AND base_name CO gc_identifier_chars.
    CHECK join_name IS NOT INITIAL OR input-join_fields IS INITIAL.
    IF join_name IS NOT INITIAL AND ( strlen( join_name ) > 30 OR join_name CN gc_identifier_chars
        OR join_name = base_name OR ( input-columns IS INITIAL AND input-aggregate IS INITIAL ) OR input-filters IS INITIAL ).
      result-message = '关联查询需要另一个明确的表、指定列和至少一个筛选条件。'. RETURN.
    ENDIF.

    DATA(base) = checked_source( CONV #( base_name ) ).
    IF base-status <> 'OK'.
      result-status = base-status. result-message = base-message. RETURN.
    ENDIF.
    base-alias = 'A'.
    DATA(sources) = VALUE ty_sources( ( base ) ).
    DATA(plan) = VALUE zcl_ai_table_select=>ty_plan( status = 'OK'
      sources = VALUE #( ( table_name = base-name alias = 'A' join_type = 'BASE' ) ) ).
    IF join_name IS NOT INITIAL.
      DATA(related) = checked_source( CONV #( join_name ) ).
      IF related-status <> 'OK'.
        result-status = related-status. result-message = related-message. RETURN.
      ENDIF.
      related-alias = 'B'. APPEND related TO sources.
      structured_join( EXPORTING pairs = input-join_fields base = base related = related
        IMPORTING predicates = DATA(join_conditions) error = DATA(join_error) ).
      IF join_error IS NOT INITIAL.
        result-status = 'INVALID_JOIN'. result-message = join_error. RETURN.
      ENDIF.
      APPEND VALUE #( table_name = related-name alias = 'B' join_type = 'INNER' on_predicates = join_conditions )
        TO plan-sources.
    ENDIF.

    LOOP AT input-columns INTO DATA(requested).
      structured_ref( EXPORTING name = requested sources = sources allow_related_label = abap_true
                      IMPORTING reference = DATA(column) error = DATA(issue) ).
      IF issue IS NOT INITIAL. result-status = 'FIELD_UNRESOLVED'. result-message = issue. RETURN. ENDIF.
      IF NOT line_exists( plan-columns[ ref = column ] ).
        APPEND VALUE #( ref = column ) TO plan-columns.
      ENDIF.
    ENDLOOP.
    DATA(total_values) = 0.
    LOOP AT input-filters INTO DATA(filter).
      structured_ref( EXPORTING name = filter-field sources = sources IMPORTING reference = column error = issue ).
      IF issue IS NOT INITIAL. result-status = 'FIELD_UNRESOLVED'. result-message = issue. RETURN. ENDIF.
      DATA(source) = sources[ alias = column-qualifier ].
      READ TABLE source-aggregate_fields WITH KEY fieldname = column-field_name INTO DATA(field).
      DATA(numeric) = CONV abap_bool( boolc( sy-subrc = 0 ) ).
      IF numeric = abap_false. field = source-fields[ fieldname = column-field_name ]. ENDIF.
      IF field-fieldname = source-client_column.
        result-message = '查询自动使用当前 SAP 客户端，请以业务字段筛选。'. RETURN.
      ENDIF.
      DATA(op) = to_upper( condense( filter-op ) ).
      DATA(predicate) = VALUE zcl_ai_table_select=>ty_predicate( lhs = column rhs_kind = 'LITERAL' ).
      predicate-operator = SWITCH #( op WHEN '' THEN '=' WHEN 'EQ' THEN '=' WHEN 'NE' THEN '<>'
                            WHEN 'LT' THEN '<' WHEN 'LE' THEN '<=' WHEN 'GT' THEN '>'
                            WHEN 'GE' THEN '>=' WHEN 'IN' THEN 'IN'
                            WHEN 'CONTAINS' THEN 'LIKE' WHEN 'LIKE' THEN 'LIKE' WHEN 'NOT_LIKE' THEN 'NOT_LIKE' ELSE '' ).
      IF predicate-operator IS INITIAL.
        result-message = '筛选操作支持 EQ、NE、LT、LE、GT、GE、IN、CONTAINS、LIKE 和 NOT_LIKE。'. RETURN.
      ENDIF.
      IF numeric = abap_true AND ( predicate-operator = 'LIKE' OR predicate-operator = 'NOT_LIKE' ).
        result-status = 'INVALID_FILTER_VALUE'. result-message = '数值字段请用数值比较或 IN，不能按文本匹配。'. RETURN.
      ENDIF.
      IF op = 'IN'.
        IF filter-value IS NOT INITIAL OR filter-values IS INITIAL.
          result-message = 'IN 条件请使用非空的 values 字符串数组。'. RETURN.
        ENDIF.
        total_values = total_values + lines( filter-values ).
        IF total_values > gc_structured_in_values.
          result-status = 'LIMIT_EXCEEDED'. result-message = '筛选值总数超过查询上限。'. RETURN.
        ENDIF.
        LOOP AT filter-values INTO DATA(value).
          literal_for_filter( EXPORTING value = value field = field numeric = numeric
            IMPORTING literal = DATA(item) error = issue ).
          IF issue IS NOT INITIAL. result-status = 'INVALID_FILTER_VALUE'. result-message = issue. RETURN. ENDIF.
          APPEND item TO predicate-list_literals.
        ENDLOOP.
      ELSE.
        IF filter-values IS NOT INITIAL.
          result-message = '单值筛选请使用 value 字符串。'. RETURN.
        ENDIF.
        ADD 1 TO total_values.
        IF total_values > gc_structured_in_values.
          result-status = 'LIMIT_EXCEEDED'. result-message = '筛选值总数超过查询上限。'. RETURN.
        ENDIF.
        IF predicate-operator = 'LIKE' OR predicate-operator = 'NOT_LIKE'.
          DATA(literal) = filter-value.
          FIND REGEX '[[:cntrl:]]' IN literal.
          IF sy-subrc = 0 OR literal IS INITIAL OR strlen( literal ) > 254 OR literal CO space.
            result-status = 'INVALID_FILTER_VALUE'. result-message = '名称匹配需要非空且不含控制字符的短文本。'. RETURN.
          ENDIF.
          IF op = 'CONTAINS'.
            REPLACE ALL OCCURRENCES OF '!' IN literal WITH '!!'.
            REPLACE ALL OCCURRENCES OF '%' IN literal WITH '!%'.
            REPLACE ALL OCCURRENCES OF '_' IN literal WITH '!_'.
            literal = |%{ literal }%|.
            predicate-escape = '!'.
          ENDIF.
          predicate-literal = VALUE #( kind = 'STRING' value = literal ).
        ELSE.
          literal_for_filter( EXPORTING value = filter-value field = field numeric = numeric
            IMPORTING literal = predicate-literal error = issue ).
          IF issue IS NOT INITIAL. result-status = 'INVALID_FILTER_VALUE'. result-message = issue. RETURN. ENDIF.
        ENDIF.
      ENDIF.
      APPEND predicate TO plan-filters.
      IF input-columns IS INITIAL AND input-aggregate IS INITIAL AND NOT line_exists( plan-columns[ ref = column ] ).
        APPEND VALUE #( ref = column ) TO plan-columns.
      ENDIF.
    ENDLOOP.

    IF input-columns IS INITIAL AND input-aggregate IS INITIAL.
      LOOP AT base-preview_fields INTO DATA(default_field).
        IF lines( plan-columns ) >= gc_default_columns. EXIT. ENDIF.
        column = VALUE #( qualifier = 'A' field_name = default_field ).
        IF NOT line_exists( plan-columns[ ref = column ] ).
          APPEND VALUE #( ref = column ) TO plan-columns.
        ENDIF.
      ENDLOOP.
    ENDIF.
    " 全部条件解析后再换算金额，避免依赖条件先后顺序或先查数据猜币种。
    amount_filters( EXPORTING sources = sources IMPORTING error = issue status = DATA(amount_status) note = DATA(amount_note)
      CHANGING plan = plan ).
    IF issue IS NOT INITIAL. result-status = amount_status. result-message = issue. RETURN. ENDIF.
    plan_statistics( EXPORTING input = input sources = sources IMPORTING error = issue status = amount_status
      CHANGING plan = plan ).
    IF issue IS NOT INITIAL. result-status = amount_status. result-message = issue. RETURN. ENDIF.
    result = execute_plan( plan = plan mode = 'FILTERED_READ' max_rows = max_rows verified_sources = sources ).
    IF result-status = 'OK' OR result-status = 'NO_ROWS'. result-message = result-message && amount_note. ENDIF.
  ENDMETHOD.

  METHOD lookup_source.
    DATA(base) = to_upper( condense( name ) ).
    CHECK base IS NOT INITIAL AND strlen( base ) <= 30 AND base CO gc_identifier_chars.
    result = checked_source( CONV #( base ) ).
    result-alias = alias.
  ENDMETHOD.

  METHOD normalize_filter.
    result = filter.
    result-op = to_upper( condense( filter-op ) ).
    IF result-op IS INITIAL. result-op = 'EQ'. ENDIF.
    structured_ref( EXPORTING name = filter-field sources = sources IMPORTING reference = DATA(ref) error = DATA(issue) ).
    CLEAR result-field.
    IF issue IS INITIAL.
      result-field = ref-field_name.
      DATA(origin) = sources[ alias = ref-qualifier ].
      table_name = origin-name.
      DATA(members) = result-values.
      IF result-op <> 'IN'. members = VALUE #( ( result-value ) ). ENDIF.
      IF result-op <> 'LIKE' AND result-op <> 'NOT_LIKE' AND result-op <> 'CONTAINS'.
        LOOP AT members ASSIGNING FIELD-SYMBOL(<value>).
          IF line_exists( origin-aggregate_fields[ fieldname = ref-field_name ] ).
            numeric_shape( EXPORTING value = <value> IMPORTING valid = DATA(ok) ).
            IF ok = abap_true. <value> = |{ CONV decfloat34( <value> ) NUMBER = RAW }|. ENDIF.
          ELSEIF line_exists( origin-fields[ fieldname = ref-field_name ] ).
            structured_literal( EXPORTING field = origin-fields[ fieldname = ref-field_name ] value = <value>
              IMPORTING literal = DATA(internal) error = DATA(error) ).
            IF error IS INITIAL. <value> = internal. ENDIF.
          ENDIF.
        ENDLOOP.
      ENDIF.
      IF result-op = 'IN'.
        SORT members.
        DELETE ADJACENT DUPLICATES FROM members.
        IF lines( members ) = 1.
          result-op = 'EQ'. result-value = members[ 1 ]. CLEAR result-values.
        ELSE.
          result-values = members.
        ENDIF.
      ELSE.
        result-value = members[ 1 ].
      ENDIF.
    ELSE.
      " 未知名称不能固定为字段。重试仍须保留值与比较符。
      table_name = sources[ 1 ]-name.
      IF lines( sources ) = 2 AND ( to_upper( filter-field ) CP 'B~*' OR to_upper( filter-field ) CP 'B.*' ).
        table_name = sources[ 2 ]-name.
      ENDIF.
    ENDIF.
  ENDMETHOD.

METHOD contains_members.
    " 已按执行路径规范化。只接受原集合内的非空子集，保持比较条件的方向与边界。
    CHECK allowed IS NOT INITIAL.
    DATA(wanted) = item-values.
    IF item-op = 'EQ' AND wanted IS INITIAL.
      APPEND item-value TO wanted.
    ELSEIF item-op <> 'IN' OR item-value IS NOT INITIAL OR wanted IS INITIAL.
      RETURN.
    ENDIF.
    LOOP AT wanted INTO DATA(val).
      READ TABLE allowed INTO DATA(existing) WITH KEY table_line = val.
      IF sy-subrc <> 0 OR strlen( val ) <> strlen( existing ). RETURN. ENDIF.
    ENDLOOP.
    yes = abap_true.
  ENDMETHOD.

  METHOD covered_union.
    " 逐个替换一个集合维度，其余全部条件保持不动。每一项都必须有完整的原始目标覆盖。
    LOOP AT actual-filters INTO DATA(field) WHERE op = 'IN'.
      DATA(idx) = sy-tabix.
      CHECK field-field IS NOT INITIAL AND field-value IS INITIAL AND field-values IS NOT INITIAL.
      DATA(subset) = actual-filters.
      DATA(ok) = abap_true.
      LOOP AT field-values INTO DATA(val).
        MODIFY subset FROM VALUE ty_filter( field = field-field op = 'EQ' value = val ) INDEX idx.
        DATA(covered) = abap_false.
        LOOP AT rules INTO DATA(rule) WHERE table_name = actual-table_name.
          IF covers_filters( needed = rule-filters actual = subset ) = abap_true.
            covered = abap_true. EXIT.
          ENDIF.
        ENDLOOP.
        IF covered = abap_false. ok = abap_false. EXIT. ENDIF.
      ENDLOOP.
      IF ok = abap_true. yes = abap_true. RETURN. ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD stated_member.
    " 字面量只能来自原问题。对带前导零的键先按同一字段转换回读，不把相近编号当作同一值。
    CHECK member IS NOT INITIAL AND strlen( member ) <= 512.
    found = zcl_ai_tool_executor=>mentions( text = question identifier = to_upper( member ) ).
    CHECK found = abap_false AND member CO '0123456789' AND member(1) = '0'.
    READ TABLE source-fields INTO DATA(meta) WITH KEY fieldname = field.
    CHECK sy-subrc = 0.
    DATA(short) = member.
    SHIFT short LEFT DELETING LEADING '0'.
    IF short IS INITIAL. short = '0'. ENDIF.
    CHECK zcl_ai_tool_executor=>mentions( text = question identifier = short ) = abap_true.
    structured_literal( EXPORTING field = meta value = short IMPORTING literal = DATA(norm) error = DATA(err) ).
    found = boolc( err IS INITIAL AND norm = member ).
  ENDMETHOD.

  METHOD covers_filters.
    DATA(rest) = actual.
    " 先核对已经解析的字段，防止一个条件同时匹配两个要求。
    DATA(terms) = needed.
    SORT terms STABLE BY field DESCENDING.
    LOOP AT terms INTO DATA(term).
      DATA(match) = 0.
      LOOP AT rest INTO DATA(item).
        IF term-field IS NOT INITIAL AND item-field <> term-field. CONTINUE. ENDIF.
        IF term-op = 'IN' AND term-field IS NOT INITIAL AND term-value IS INITIAL.
          DATA(candidate_index) = sy-tabix.
          IF contains_members( allowed = term-values item = item ) = abap_true.
            match = candidate_index. EXIT.
          ENDIF.
          CONTINUE.
        ENDIF.
        IF term-op <> item-op OR term-value <> item-value OR strlen( term-value ) <> strlen( item-value )
            OR term-values <> item-values. CONTINUE. ENDIF.
        DATA(idx) = sy-tabix.
        DATA(same) = abap_true.
        LOOP AT term-values INTO DATA(val).
          IF strlen( item-values[ sy-tabix ] ) <> strlen( val ). same = abap_false. EXIT. ENDIF.
        ENDLOOP.
        IF same = abap_true. match = idx. EXIT. ENDIF.
      ENDLOOP.
      IF match = 0. RETURN. ENDIF.
      DELETE rest INDEX match.
    ENDLOOP.
    yes = abap_true.
  ENDMETHOD.

  METHOD bind_lookups.
    " 路由只表达用户明确给出的独立子查询。允许同表多个目标，不能借路由新增表权限。
LOOP AT requested INTO DATA(group).
      group-table_name = to_upper( condense( group-table_name ) ).
      CHECK group-table_name IS NOT INITIAL AND strlen( group-table_name ) <= 30 AND group-table_name CO gc_identifier_chars.
      CHECK group-filters IS NOT INITIAL AND lines( group-filters ) <= gc_structured_filters.
      DATA(named) = boolc( to_upper( question ) CS group-table_name ).
      DATA(groups) = 0.
      LOOP AT requested INTO DATA(other).
        IF to_upper( condense( other-table_name ) ) = group-table_name. ADD 1 TO groups. ENDIF.
      ENDLOOP.
      " 中文业务名称不含物理表名。只补入可核对的多目标约束，单次无表名请求沿用原路径。
      DATA(multi) = boolc( groups > 1 ).
      LOOP AT group-filters INTO DATA(check_filter).
        IF to_upper( condense( check_filter-op ) ) = 'IN'. multi = abap_true. ENDIF.
      ENDLOOP.
      CHECK named = abap_true OR multi = abap_true.
      DATA(source) = lookup_source( name = group-table_name alias = 'A' ).
      CHECK source-status = 'OK'.
      DATA(sources) = VALUE ty_sources( ( source ) ).
      DATA(rule) = VALUE ty_lookup( table_name = group-table_name ).
      DATA(valid) = abap_true.
      LOOP AT group-filters INTO DATA(filter).
        IF lines( filter-values ) > gc_structured_in_values OR strlen( filter-value ) > 512.
          valid = abap_false. EXIT.
        ENDIF.
        normalize_filter( EXPORTING filter = filter sources = sources IMPORTING result = DATA(term) table_name = DATA(owner) ).
        IF to_upper( condense( filter-op ) ) = 'IN'.
          IF filter-values IS INITIAL OR filter-value IS NOT INITIAL. valid = abap_false. EXIT. ENDIF.
          LOOP AT filter-values INTO DATA(member).
            IF stated_member( question = question member = member source = source field = term-field ) = abap_false.
              valid = abap_false. EXIT.
            ENDIF.
          ENDLOOP.
        ELSEIF named <> abap_true AND groups > 1.
          " 各组共有的标量约束与一组 IN 的公用条件同样保留。只在目标维度核实备选值。
          DATA(shared) = abap_true.
          LOOP AT requested INTO other.
            CHECK to_upper( condense( other-table_name ) ) = group-table_name.
            IF NOT line_exists( other-filters[ table_line = filter ] ).
              shared = abap_false. EXIT.
            ENDIF.
          ENDLOOP.
          IF shared = abap_false AND stated_member( question = question member = filter-value source = source field = term-field ) = abap_false.
            valid = abap_false. EXIT.
          ENDIF.
        ENDIF.
        APPEND term TO rule-filters.
      ENDLOOP.
      IF valid = abap_false.
        " 不把解析不完整的组丢成无限制，也不授予扩大的备选范围。
        rule-filters = VALUE #( ( op = 'IN' ) ).
      ENDIF.
      IF NOT line_exists( result[ table_name = rule-table_name filters = rule-filters ] ).
        APPEND rule TO result.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD guard_read.
    " 只核对实际执行的类型化参数。先构造整条请求的候选状态，任一来源拒绝时不更新状态。
    CLEAR: denied, missing.
    IF to_upper( condense( input-mode ) ) = 'SOURCE_SELECT'.
      IF limits IS NOT INITIAL. denied = abap_true. ENDIF.
      RETURN.
    ENDIF.
    DATA(base) = lookup_source( name = input-table_name alias = 'A' ).
    IF base-status <> 'OK'. RETURN. ENDIF.
    DATA(sources) = VALUE ty_sources( ( base ) ).
    IF input-join_table IS NOT INITIAL.
      DATA(other) = lookup_source( name = input-join_table alias = 'B' ).
      IF other-status <> 'OK'. RETURN. ENDIF.
      APPEND other TO sources.
    ENDIF.
    IF lines( input-filters ) > gc_structured_filters. denied = abap_true. RETURN. ENDIF.
    DATA(proposed) = limits.
    DATA observed TYPE ty_lookups.
    LOOP AT sources INTO DATA(source).
      APPEND VALUE #( table_name = source-name ) TO observed.
    ENDLOOP.
    LOOP AT input-filters INTO DATA(filter).
      IF strlen( filter-value ) > 512 OR lines( filter-values ) > gc_structured_in_values.
        denied = abap_true. RETURN.
      ENDIF.
      LOOP AT filter-values INTO DATA(part).
        IF strlen( part ) > 512. denied = abap_true. RETURN. ENDIF.
      ENDLOOP.
      normalize_filter( EXPORTING filter = filter sources = sources IMPORTING result = DATA(term) table_name = DATA(owner) ).
      READ TABLE observed WITH KEY table_name = owner ASSIGNING FIELD-SYMBOL(<observed>).
      IF sy-subrc <> 0. denied = abap_true. RETURN. ENDIF.
      APPEND term TO <observed>-filters.
    ENDLOOP.
    LOOP AT observed INTO DATA(actual).
      DATA(accepted) = abap_false.
      DATA(candidates) = 0.
      LOOP AT proposed ASSIGNING FIELD-SYMBOL(<rule>) WHERE table_name = actual-table_name.
        ADD 1 TO candidates.
        IF covers_filters( needed = <rule>-filters actual = actual-filters ) = abap_true.
          accepted = abap_true. EXIT.
        ENDIF.
      ENDLOOP.
      IF candidates > 0 AND accepted = abap_false.
        " 多组完整条件可以合成一次 IN，但分组间不得拼成未提出的键组合。
        IF candidates > 1 AND covered_union( rules = proposed actual = actual ) = abap_true. CONTINUE. ENDIF.
        denied = abap_true. missing = actual-table_name. RETURN.
      ENDIF.
      IF actual-filters IS INITIAL. CONTINUE. ENDIF.
      IF candidates = 0.
        APPEND actual TO proposed.
      ELSEIF line_exists( <rule>-filters[ field = '' ] ).
        " 只补足未知名称，不把额外的探索性条件永久提升为用户要求。
        LOOP AT <rule>-filters ASSIGNING FIELD-SYMBOL(<unbound>) WHERE field IS INITIAL.
          LOOP AT actual-filters INTO DATA(resolved) WHERE op = <unbound>-op AND value = <unbound>-value AND values = <unbound>-values.
            IF resolved-field IS NOT INITIAL AND NOT line_exists( <rule>-filters[ field = resolved-field op = resolved-op value = resolved-value ] ).
              <unbound>-field = resolved-field. EXIT.
            ENDIF.
          ENDLOOP.
        ENDLOOP.
      ENDIF.
    ENDLOOP.
    limits = proposed.
  ENDMETHOD.

  METHOD structured_ref.
    CLEAR: reference, error.
    DATA(label) = name.
    DATA qualifier TYPE string VALUE 'A'.
    DATA(explicit) = abap_false.
    DATA supplied_prefix TYPE string.
    DATA supplied_label TYPE string.
    FIND REGEX '^([A-Za-z0-9_]+)[~.-](.+)$' IN name SUBMATCHES supplied_prefix supplied_label.
    IF sy-subrc = 0.
      supplied_prefix = to_upper( supplied_prefix ).
      LOOP AT sources INTO DATA(candidate).
        IF supplied_prefix = candidate-alias OR supplied_prefix = candidate-name.
          qualifier = candidate-alias. label = supplied_label. explicit = abap_true. EXIT.
        ENDIF.
      ENDLOOP.
    ENDIF.
    READ TABLE sources WITH KEY alias = qualifier INTO DATA(source).
    IF sy-subrc <> 0 OR label CS '~' OR strlen( label ) > 100.
      error = '字段归属无效，请用 A~字段或 B~字段指定对应表。'. RETURN.
    ENDIF.
    resolve_user_field( EXPORTING label = label source = source
      IMPORTING field_name = reference-field_name error = error match_status = DATA(match_status) ).
    IF explicit = abap_false AND match_status = 'NO_MATCH' AND lines( sources ) = 2.
      DATA(related) = sources[ 2 ].
      DATA(technical) = to_upper( condense( label ) ).
      " 筛选仅沿用原有的技术字段回退；只有返回列可按已关联表的描述匹配。
      IF strlen( technical ) <= 30 AND technical CO gc_identifier_chars
        AND ( line_exists( related-fields[ fieldname = technical ] )
           OR line_exists( related-aggregate_fields[ fieldname = technical ] ) ).
        reference-field_name = technical.
        qualifier = related-alias.
        CLEAR error.
      ELSEIF allow_related_label = abap_true.
        resolve_user_field( EXPORTING label = label source = related
          IMPORTING field_name = reference-field_name error = error match_status = DATA(related_status) ).
        qualifier = related-alias.
        IF related_status = 'NO_MATCH'.
          error = |表 { source-name } 和 { related-name } 中没有匹配的可查询字段。请指定技术字段名。|.
        ENDIF.
      ENDIF.
    ENDIF.
    reference-qualifier = qualifier.
  ENDMETHOD.

  METHOD numeric_shape.
    " SQL 参数采用可无损表示的 packed 数，保留输入小数位，拒绝指数、千位符和尾随符号。
    CLEAR: valid, whole_digits, scale.
    CHECK value IS NOT INITIAL AND strlen( value ) <= 40 AND value CO '+-0123456789.'.
    FIND REGEX '^[+-]?([0-9]+)([.][0-9]+)?$' IN value
      SUBMATCHES DATA(whole) DATA(fraction).
    CHECK sy-subrc = 0.
    SHIFT whole LEFT DELETING LEADING '0'.
    whole_digits = strlen( whole ).
    IF fraction IS NOT INITIAL. scale = strlen( fraction ) - 1. ENDIF.
    CHECK scale <= 14 AND whole_digits + scale <= 31.
    valid = abap_true.
  ENDMETHOD.

  METHOD numeric_filter.
    error = |字段 { field-fieldname } 需要有效十进制数，不支持分组符、单位或指数。|.
    numeric_shape( EXPORTING value = value IMPORTING whole_digits = DATA(whole) scale = DATA(scale) valid = DATA(valid) ).
    CHECK valid = abap_true.
    error = |字段 { field-fieldname } 的值越界或小数位过多。请按 DDIC 存储精度提供。|.
    CHECK scale <= field-decimals AND whole <= field-leng - field-decimals.
    CASE field-datatype.
      WHEN 'INT1' OR 'INT2' OR 'INT4' OR 'INT8'.
        CHECK scale = 0.
        DATA(number) = CONV decfloat34( value ).
        CASE field-datatype.
          WHEN 'INT1'. CHECK number BETWEEN 0 AND 255.
          WHEN 'INT2'. CHECK number BETWEEN -32768 AND 32767.
          WHEN 'INT4'. CHECK number BETWEEN CONV decfloat34( '-2147483648' ) AND 2147483647.
          WHEN 'INT8'. CHECK number BETWEEN CONV decfloat34( '-9223372036854775808' ) AND CONV decfloat34( '9223372036854775807' ).
        ENDCASE.
    ENDCASE.
    CLEAR error.
  ENDMETHOD.

  METHOD literal_for_filter.
    CLEAR: literal, error.
    IF numeric = abap_true.
      IF field-datatype = 'CURR'.
        " 先校验十进制格式，按币种换算后才能判断存储精度。
        numeric_shape( EXPORTING value = value IMPORTING valid = DATA(valid) ).
        IF valid = abap_false. error = |字段 { field-fieldname } 需要有效十进制金额。|. ENDIF.
      ELSE.
        numeric_filter( EXPORTING value = value field = field IMPORTING error = error ).
      ENDIF.
      IF error IS INITIAL. literal = VALUE #( kind = 'NUMBER' value = value ). ENDIF.
    ELSE.
      literal-kind = 'STRING'.
      structured_literal( EXPORTING value = value field = field IMPORTING literal = literal-value error = error ).
    ENDIF.
  ENDMETHOD.

  METHOD cell_text.
    " 字符类字段（含 NUMC）原样保留。数字统一使用前置符号和原始小数精度。
    DATA kind TYPE c LENGTH 1.
    DATA digits TYPE i.
    DESCRIBE FIELD value TYPE kind DECIMALS digits.
    IF kind = 'P' OR kind = 'I' OR kind = 'b' OR kind = 's' OR kind = '8'.
      DATA(amount) = CONV decfloat34( value ).
      result = |{ amount NUMBER = RAW DECIMALS = digits }|.
    ELSE.
      result = CONV string( value ).
    ENDIF.
  ENDMETHOD.

  METHOD check_amount_basis.
    CLEAR: status, error.
    READ TABLE sources WITH KEY alias = ref-qualifier ASSIGNING FIELD-SYMBOL(<src>).
    CHECK sy-subrc = 0.
    READ TABLE <src>-aggregate_fields WITH KEY fieldname = ref-field_name INTO DATA(field).
    CHECK sy-subrc = 0.
    IF field-datatype = 'QUAN'.
      " 数量须有相同单位，禁止把不同单位直接相加或排名。
      DATA(unit) = VALUE zcl_ai_table_select=>ty_ref( qualifier = ref-qualifier field_name = field-reffield ).
      IF field-reftable = <src>-name AND line_exists( <src>-fields[ fieldname = field-reffield datatype = 'UNIT' ] )
        AND ( ( allow_group = abap_true AND line_exists( plan-grouping[ table_line = unit ] ) )
          OR fixed_value( filters = plan-filters reference = unit ) IS NOT INITIAL ).
        RETURN.
      ENDIF.
      status = 'UNIT_REQUIRED'.
      error = '数量统计需要按参考单位分组或限定唯一单位，排名需要限定唯一单位。'.
      RETURN.
    ENDIF.
    CHECK field-datatype = 'CURR'.
    IF field-decimals <> 2.
      status = 'UNSUPPORTED_CURRENCY_SCALE'.
      error = '该金额字段的存储精度未获支持，无法按业务金额排序或统计。'.
      RETURN.
    ENDIF.
    DATA(currency) = currency_ref( sources = sources joins = plan-sources source_alias = ref-qualifier field = field ).
    IF currency-field_name IS NOT INITIAL AND allow_group = abap_true
      AND line_exists( plan-grouping[ table_line = currency ] ).
      RETURN.
    ENDIF.
    DATA(code) = fixed_value( filters = plan-filters reference = currency ).
    IF currency_scale( code ) < 0.
      status = 'CURRENCY_REQUIRED'.
      error = |{ ref-qualifier }~{ field-fieldname } 需要限定唯一有效的参考币种。金额汇总也可按参考币种分组。禁止跨币种排名。|.
    ENDIF.
  ENDMETHOD.

  METHOD plan_statistics.
    CLEAR: status, error.
    DATA(base) = sources[ 1 ].
    DATA(operation) = to_upper( condense( input-aggregate ) ).
    DATA(direction) = to_upper( condense( input-sort_direction ) ).
    DATA(target) = VALUE zcl_ai_table_select=>ty_ref( ).
    DATA(sort) = VALUE zcl_ai_table_select=>ty_ref( ).
    status = 'INVALID_INPUT'.
    IF operation IS INITIAL AND input-aggregate_field IS NOT INITIAL.
      error = '指定统计字段时需同时提供统计操作。'. RETURN.
    ENDIF.
    IF ( direction IS NOT INITIAL AND input-sort_field IS INITIAL )
      OR ( direction IS NOT INITIAL AND direction <> 'ASC' AND direction <> 'DESC' ).
      error = '请指定排序字段，排序方向仅支持 ASC 或 DESC。'. RETURN.
    ENDIF.
    IF operation IS NOT INITIAL OR input-sort_field IS NOT INITIAL.
      IF base-table_class <> 'TRANSP' OR input-filters IS INITIAL.
        error = '结构化排序和统计仅支持带筛选条件的透明表查询。'. RETURN.
      ENDIF.
    ENDIF.
    IF operation IS NOT INITIAL.
      LOOP AT plan-columns INTO DATA(key_column).
        APPEND key_column-ref TO plan-grouping.
      ENDLOOP.
      " 即使只计数，按金额或数量分组也需要区分币种或单位。
      LOOP AT plan-grouping INTO DATA(group_ref).
        check_amount_basis( EXPORTING sources = sources plan = plan ref = group_ref allow_group = abap_true
          IMPORTING error = error status = status ).
        IF error IS NOT INITIAL. RETURN. ENDIF.
      ENDLOOP.
      status = 'INVALID_INPUT'.
      CASE operation.
        WHEN 'COUNT'.
          IF input-aggregate_field IS NOT INITIAL.
            error = 'COUNT 按行计数，请将统计字段留空。'. RETURN.
          ENDIF.
          target-field_name = '*'.
        WHEN 'SUM' OR 'MIN' OR 'MAX'.
          structured_ref( EXPORTING name = input-aggregate_field sources = sources allow_related_label = abap_true
            IMPORTING reference = target error = error ).
          IF error IS NOT INITIAL. status = 'FIELD_UNRESOLVED'. RETURN. ENDIF.
          IF line_exists( plan-grouping[ table_line = target ] ).
            error = '统计字段已在分组列中。请在 columns 中只指定分组字段。'. RETURN.
          ENDIF.
          check_amount_basis( EXPORTING sources = sources plan = plan ref = target allow_group = abap_true
            IMPORTING error = error status = status ).
          IF error IS NOT INITIAL. RETURN. ENDIF.
        WHEN OTHERS.
          error = '仅支持 COUNT、SUM、MIN 和 MAX。'. RETURN.
      ENDCASE.
      APPEND VALUE #( ref = target aggregate = operation ) TO plan-columns.
    ENDIF.
    IF input-sort_field IS NOT INITIAL.
      IF operation IS INITIAL AND base-keys IS INITIAL.
        status = 'UNSTABLE_ORDER'.
        error = '缺少可用于稳定排序的完整业务主键，无法确定并列时的取数次序。'. RETURN.
      ENDIF.
      IF operation = 'COUNT' AND to_upper( condense( input-sort_field ) ) = 'COUNT'.
        sort = target.
      ELSE.
        structured_ref( EXPORTING name = input-sort_field sources = sources allow_related_label = abap_true
          IMPORTING reference = sort error = error ).
        IF error IS NOT INITIAL. status = 'FIELD_UNRESOLVED'. RETURN. ENDIF.
        check_amount_basis( EXPORTING sources = sources plan = plan ref = sort allow_group = abap_false
          IMPORTING error = error status = status ).
        IF error IS NOT INITIAL. RETURN. ENDIF.
      ENDIF.
      IF operation IS NOT INITIAL AND sort <> target AND NOT line_exists( plan-grouping[ table_line = sort ] ).
        status = 'INVALID_INPUT'. error = '统计结果只能按分组列或统计值排序。'. RETURN.
      ENDIF.
      APPEND VALUE #( ref = sort descending = boolc( direction = 'DESC' ) ) TO plan-ordering.
    ENDIF.
    " 同一币种的金额按同一正比例缩放。数据库先执行分组和排序，再按完整业务键打破平局并取前 N 行。
    DATA(ties) = plan-grouping.
    IF operation IS INITIAL.
      LOOP AT base-keys INTO DATA(key_name).
        APPEND VALUE #( qualifier = 'A' field_name = key_name ) TO ties.
      ENDLOOP.
    ENDIF.
    LOOP AT ties INTO DATA(tie) WHERE table_line <> sort.
      APPEND VALUE #( ref = tie ) TO plan-ordering.
    ENDLOOP.
    CLEAR status.
  ENDMETHOD.

  METHOD currency_ref.
    " 只认活动字典定义的币种来源，同名字段不能单独证明关联。
    CHECK field-reftable IS NOT INITIAL AND field-reffield IS NOT INITIAL.
    READ TABLE sources WITH KEY alias = source_alias ASSIGNING FIELD-SYMBOL(<owner>).
    CHECK sy-subrc = 0.
    DATA(owner_index) = sy-tabix.
    DATA(ref_index) = owner_index.
    IF field-reftable <> <owner>-name.
      CLEAR ref_index.
      LOOP AT sources ASSIGNING FIELD-SYMBOL(<source>) WHERE name = field-reftable.
        IF ref_index > 0. RETURN. ENDIF.
        ref_index = sy-tabix.
      ENDLOOP.
      CHECK ref_index > 0.
    ENDIF.
    READ TABLE sources INDEX ref_index ASSIGNING FIELD-SYMBOL(<ref>).
    CHECK sy-subrc = 0 AND line_exists( <ref>-fields[ fieldname = field-reffield datatype = 'CUKY' ] ).
    IF owner_index <> ref_index.
      " 外表币种必须通过完整业务主键逐列等值关联。
      CHECK <ref>-keys IS NOT INITIAL.
      DATA(join_index) = nmax( val1 = owner_index val2 = ref_index ).
      READ TABLE joins INDEX join_index ASSIGNING FIELD-SYMBOL(<join>).
      CHECK sy-subrc = 0.
      LOOP AT <join>-on_predicates ASSIGNING FIELD-SYMBOL(<on>).
        IF <on>-connector = 'OR' OR <on>-negated = abap_true OR <on>-open_groups IS NOT INITIAL. RETURN. ENDIF.
      ENDLOOP.
      LOOP AT <ref>-keys INTO DATA(key_name).
        READ TABLE <ref>-fields WITH KEY fieldname = key_name ASSIGNING FIELD-SYMBOL(<target>).
        IF sy-subrc <> 0. RETURN. ENDIF.
        READ TABLE <owner>-fields WITH KEY fieldname = key_name ASSIGNING FIELD-SYMBOL(<from>).
        IF sy-subrc <> 0 OR <from>-rollname IS INITIAL OR <target>-rollname <> <from>-rollname
          OR <target>-datatype <> <from>-datatype OR <target>-leng <> <from>-leng.
          RETURN.
        ENDIF.
        DATA(src) = VALUE zcl_ai_table_select=>ty_ref( qualifier = source_alias field_name = key_name ).
        DATA(dst) = VALUE zcl_ai_table_select=>ty_ref( qualifier = <ref>-alias field_name = key_name ).
        IF NOT line_exists( <join>-on_predicates[ lhs = src operator = '=' rhs_kind = 'COLUMN' rhs = dst ] )
          AND NOT line_exists( <join>-on_predicates[ lhs = dst operator = '=' rhs_kind = 'COLUMN' rhs = src ] ).
          RETURN.
        ENDIF.
      ENDLOOP.
    ENDIF.
    reference = VALUE #( qualifier = <ref>-alias field_name = field-reffield ).
  ENDMETHOD.

  METHOD fixed_value.
    " 仅用于结构化 AND 条件，允许唯一等值或单值 IN 限定币种和单位。
    CHECK reference-field_name IS NOT INITIAL.
    LOOP AT filters ASSIGNING FIELD-SYMBOL(<p>) WHERE lhs = reference AND rhs_kind = 'LITERAL'.
      DATA selected TYPE string.
      CLEAR selected.
      IF <p>-operator = '='.
        selected = <p>-literal-value.
      ELSEIF <p>-operator = 'IN' AND lines( <p>-list_literals ) = 1.
        selected = <p>-list_literals[ 1 ]-value.
      ELSE.
        CONTINUE.
      ENDIF.
      IF selected IS INITIAL OR ( code IS NOT INITIAL AND code <> selected ).
        CLEAR code. RETURN.
      ENDIF.
      code = selected.
    ENDLOOP.
  ENDMETHOD.

  METHOD currency_scale.
    " 只有已定义的币种在 TCURX 缺行时才使用默认两位小数。
    places = -1.
    CHECK code IS NOT INITIAL AND strlen( code ) <= 5.
    DATA lv_key TYPE tcurc-waers.
    lv_key = code.
    SELECT SINGLE waers FROM tcurc INTO lv_key WHERE waers = lv_key.
    CHECK sy-subrc = 0.
    DATA digits TYPE tcurx-currdec.
    SELECT SINGLE currdec FROM tcurx INTO digits WHERE currkey = lv_key.
    IF sy-subrc = 4.
      places = 2.
    ELSEIF sy-subrc = 0 AND digits BETWEEN 0 AND 14.
      places = digits.
    ENDIF.
  ENDMETHOD.

  METHOD shift_amount.
    " 只移动十进制小数点，全程避免二进制浮点舍入。
    number = value.
    DATA(steps) = abs( to_places - from_places ).
    DO steps TIMES.
      IF to_places > from_places.
        number = number / 10.
      ELSE.
        number = number * 10.
      ENDIF.
    ENDDO.
  ENDMETHOD.

  METHOD amount_filters.
    CLEAR: error, status, note.
    LOOP AT plan-filters ASSIGNING FIELD-SYMBOL(<p>).
      READ TABLE sources WITH KEY alias = <p>-lhs-qualifier ASSIGNING FIELD-SYMBOL(<src>).
      IF sy-subrc <> 0. status = 'FIELD_UNRESOLVED'. error = '筛选字段来源不明确。'. RETURN. ENDIF.
      READ TABLE <src>-aggregate_fields WITH KEY fieldname = <p>-lhs-field_name datatype = 'CURR' INTO DATA(field).
      CHECK sy-subrc = 0.
      DATA(ref) = currency_ref( sources = sources joins = plan-sources source_alias = <src>-alias field = field ).
      DATA(code) = fixed_value( filters = plan-filters reference = ref ).
      DATA(places) = currency_scale( code ).
      DATA(label) = |{ <src>-alias }~{ field-fieldname }|.
      DATA(values) = <p>-list_literals.
      IF <p>-operator <> 'IN'. APPEND <p>-literal TO values. ENDIF.
      DATA only_zero TYPE abap_bool.
      only_zero = abap_true.
      LOOP AT values ASSIGNING FIELD-SYMBOL(<item>).
        DATA(external) = CONV decfloat34( <item>-value ).
        IF external = 0.
          " 零值及符号比较与货币小数位无关。
          <item>-value = '0'.
          CONTINUE.
        ENDIF.
        only_zero = abap_false.
        IF field-decimals <> 2.
          status = 'UNSUPPORTED_CURRENCY_SCALE'.
          error = |{ label } 非标准两位金额存储，无法确认显示金额的比较口径，未执行查询。|. RETURN.
        ENDIF.
        IF places < 0.
          status = 'CURRENCY_REQUIRED'.
          error = |{ label } 的非零金额筛选需要唯一、有效的参考币种。|.
          IF ref-field_name IS NOT INITIAL.
            error = error && |请核实并指定 { ref-qualifier }~{ ref-field_name } 的等值条件。|.
          ELSE.
            error = error && |请核实 DDIC 参考 { field-reftable }-{ field-reffield } 和完整关联键。|.
          ENDIF.
          error = error && '未执行查询，不可去掉原条件或猜测币种。'. RETURN.
        ENDIF.
        DATA(internal) = shift_amount( value = external from_places = places to_places = 2 ).
        DATA(literal) = |{ internal NUMBER = RAW DECIMALS = 2 }|.
        IF CONV decfloat34( literal ) <> internal.
          status = 'INVALID_FILTER_VALUE'.
          error = |{ label } 的 { code } 金额最多支持 { places } 位小数，不能无损比较。|. RETURN.
        ENDIF.
        numeric_filter( EXPORTING value = literal field = field IMPORTING error = error ).
        IF error IS NOT INITIAL. status = 'INVALID_FILTER_VALUE'. RETURN. ENDIF.
        <item>-value = literal.
      ENDLOOP.
      IF <p>-operator = 'IN'.
        <p>-list_literals = values.
      ELSE.
        <p>-literal = values[ 1 ].
      ENDIF.
      IF only_zero = abap_true.
        note = note && |{ label } 按零值条件比较，结果与币种小数位无关。|.
      ELSE.
        note = note && |{ label } 按 { code } 显示金额筛选（{ places } 位小数）。|.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD display_amounts.
    DATA code TYPE string.
    TYPES: BEGIN OF ty_scale,
            code TYPE string,
            places TYPE i,
          END OF ty_scale.
    DATA scale TYPE ty_scale.
    DATA scales TYPE HASHED TABLE OF ty_scale WITH UNIQUE KEY code.
    CLEAR unverified.
    LOOP AT result-rows ASSIGNING FIELD-SYMBOL(<row>).
      DATA(row_index) = sy-tabix.
      READ TABLE <row>-cells INDEX position ASSIGNING FIELD-SYMBOL(<value>).
      CHECK sy-subrc = 0 AND <value>-is_null = abap_false.
      code = bound_currency.
      IF ref_position > 0.
        CLEAR code.
        READ TABLE <row>-cells INDEX ref_position ASSIGNING FIELD-SYMBOL(<reference>).
        IF sy-subrc = 0 AND <reference>-is_null = abap_false.
          code = <reference>-value.
          IF bound_currency IS NOT INITIAL AND code <> bound_currency. CLEAR code. ENDIF.
        ENDIF.
      ENDIF.
      READ TABLE scales WITH TABLE KEY code = code INTO scale.
      IF sy-subrc <> 0.
        scale-code = code.
        scale-places = currency_scale( code ).
        INSERT scale INTO TABLE scales.
      ENDIF.
      DATA(evidence) = VALUE ty_amount( row_index = row_index column_index = position
        stored_value = <value>-value currency = code currency_decimals = scale-places ).
      IF scale-places < 0 OR field-decimals <> 2.
        unverified = abap_true.
        evidence-status = COND #( WHEN field-decimals <> 2 THEN 'UNSUPPORTED_CURRENCY_SCALE' ELSE 'CURRENCY_UNVERIFIED' ).
        <value>-value = |{ evidence-stored_value }（存储值，显示金额未核实）|.
      ELSE.
        DATA(external) = shift_amount( value = CONV decfloat34( evidence-stored_value )
          from_places = 2 to_places = scale-places ).
        <value>-value = |{ external NUMBER = RAW DECIMALS = scale-places }|.
        evidence-status = 'DISPLAY'.
      ENDIF.
      APPEND evidence TO result-amounts.
    ENDLOOP.
  ENDMETHOD.

  METHOD numeric_context.
    CHECK result-mode = 'FILTERED_READ' OR result-mode = 'SELECT'.
    DATA: has_quantity TYPE abap_bool, has_amount TYPE abap_bool, missing TYPE abap_bool.
    LOOP AT result-columns ASSIGNING FIELD-SYMBOL(<column>).
      DATA(pos) = sy-tabix.
      READ TABLE selections INDEX pos ASSIGNING FIELD-SYMBOL(<selection>).
      CHECK sy-subrc = 0.
      READ TABLE sources WITH KEY alias = <column>-source_alias ASSIGNING FIELD-SYMBOL(<src>).
      CHECK sy-subrc = 0.
      READ TABLE <src>-aggregate_fields WITH KEY fieldname = <column>-source_field INTO DATA(field).
      CHECK sy-subrc = 0.
      IF <selection>-aggregate = 'COUNT'. CONTINUE. ENDIF.
      IF <selection>-aggregate IS NOT INITIAL AND result-mode = 'SELECT'.
        IF field-datatype = 'CURR'. has_amount = abap_true. ENDIF.
        CONTINUE.
      ENDIF.
      <column>-data_type = field-datatype.
      <column>-decimals = field-decimals.
      CHECK field-datatype = 'QUAN' OR field-datatype = 'CURR'.
      <column>-reference_table = field-reftable.
      <column>-reference_field = field-reffield.
      DATA ref TYPE zcl_ai_table_select=>ty_ref.
      CLEAR ref.
      IF field-datatype = 'QUAN'.
        has_quantity = abap_true.
        IF field-reftable = <src>-name AND line_exists( <src>-fields[ fieldname = field-reffield datatype = 'UNIT' ] ).
          ref = VALUE #( qualifier = <src>-alias field_name = field-reffield ).
        ENDIF.
      ELSE.
        has_amount = abap_true.
        ref = currency_ref( sources = sources joins = plan-sources source_alias = <src>-alias field = field ).
      ENDIF.
      IF ref-field_name IS NOT INITIAL.
        LOOP AT result-columns ASSIGNING FIELD-SYMBOL(<other>) WHERE source_alias = ref-qualifier AND source_field = ref-field_name.
          DATA(idx) = sy-tabix.
          CHECK selections[ idx ]-aggregate IS INITIAL.
          <column>-reference_position = idx. EXIT.
        ENDLOOP.
      ENDIF.
      IF field-datatype = 'CURR' AND result-mode = 'FILTERED_READ'.
        DATA(code) = fixed_value( filters = plan-filters reference = ref ).
        DATA(currency_position) = <column>-reference_position.
        display_amounts( EXPORTING position = pos ref_position = currency_position field = field bound_currency = code
          IMPORTING unverified = DATA(unknown) CHANGING result = result ).
        IF unknown = abap_true OR ( currency_position = 0 AND code IS INITIAL ). missing = abap_true. ENDIF.
        IF unknown = abap_false AND currency_position = 0 AND code IS NOT INITIAL AND result-rows IS NOT INITIAL.
          result-message = result-message && |第 { pos } 列的筛选币种为 { code }。|.
        ENDIF.
      ELSEIF <column>-reference_position = 0.
        missing = abap_true.
      ELSEIF field-datatype = 'CURR'.
        " 左关联投影了币种列，当前行仍可能未命中。
        LOOP AT result-rows ASSIGNING FIELD-SYMBOL(<row>).
          READ TABLE <row>-cells INDEX <column>-reference_position ASSIGNING FIELD-SYMBOL(<ccy>).
          IF sy-subrc <> 0 OR <ccy>-is_null = abap_true OR <ccy>-value IS INITIAL.
            missing = abap_true. EXIT.
          ENDIF.
        ENDLOOP.
      ENDIF.
    ENDLOOP.
    CHECK has_quantity = abap_true OR has_amount = abap_true.
    DATA note TYPE string.
    IF has_quantity = abap_true. note = '数量为 DDIC 存储值，未做单位换算。'. ENDIF.
    IF has_amount = abap_true.
      IF result-mode = 'FILTERED_READ'.
        note = note && '已核实币种的金额按业务小数位显示。回执另存数据库原值，未做汇率换算。'.
      ELSE.
        note = note && 'SQL 金额及其比较、汇总均为存储值，未按币种调整小数位，不能直接视为业务金额。'.
      ENDIF.
    ENDIF.
    IF missing = abap_true. note = note && '部分单位或显示金额未核实。'. ENDIF.
    IF result-mode = 'FILTERED_READ'.
      result-message = result-message && note.
    ELSE.
      result-projection_note = result-projection_note && note.
    ENDIF.
  ENDMETHOD.

  METHOD structured_literal.
    CLEAR: literal, error.
    DATA(length) = strlen( value ).
    IF length = 0 OR length > field-leng OR value CO space.
      error = |字段 { field-fieldname } 的筛选值为空或超过 DDIC 长度 { field-leng }。|. RETURN.
    ENDIF.
    FIND REGEX '[[:cntrl:]]' IN value.
    IF sy-subrc = 0.
      error = |字段 { field-fieldname } 的筛选值包含控制字符。|. RETURN.
    ENDIF.
    IF field-datatype = 'NUMC' AND value CN '0123456789'.
      error = |字段 { field-fieldname } 需要数字字符串。|. RETURN.
    ENDIF.
    IF field-convexit = 'MATN1'.
      " 结构化条件和范围核对共用 DDIC 转换。直接 SQL 及模式匹配仍保留原字面量。
      DATA material TYPE matnr.
      DATA width TYPE i.
      DESCRIBE FIELD material LENGTH width IN CHARACTER MODE.
      IF field-datatype <> 'CHAR' OR length > width.
        error = |字段 { field-fieldname } 无法按物料号格式转换。|. RETURN.
      ENDIF.
      CALL FUNCTION 'CONVERSION_EXIT_MATN1_INPUT'
        EXPORTING input = value IMPORTING output = material
        EXCEPTIONS error_message = 1 OTHERS = 2.
      IF sy-subrc <> 0 OR material IS INITIAL OR strlen( material ) > field-leng.
        error = |字段 { field-fieldname } 无法按当前系统物料号格式转换，未执行查询。|. RETURN.
      ENDIF.
      literal = material. RETURN.
    ENDIF.
    literal = value.
    IF ( field-convexit = 'ALPHA' OR field-datatype = 'NUMC' ) AND value CO '0123456789' AND length < field-leng.
      literal = repeat( val = '0' occ = CONV i( field-leng ) - length ) && value.
    ENDIF.
  ENDMETHOD.

  METHOD structured_join.
    error = '关联必须使用右表的完整业务主键，每个字段仅一次，两侧须为相同 DDIC 数据元素。'.
    CHECK related-keys IS NOT INITIAL AND lines( pairs ) = lines( related-keys )
      AND lines( pairs ) <= gc_structured_filters.
    DATA left_used TYPE string_table.
    DATA right_used TYPE string_table.
    LOOP AT pairs INTO DATA(pair).
      DATA(left_name) = to_upper( condense( pair-left_field ) ).
      DATA(right_name) = to_upper( condense( pair-right_field ) ).
      REPLACE FIRST OCCURRENCE OF REGEX |^(A\|{ base-name })[~.-]| IN left_name WITH ''.
      REPLACE FIRST OCCURRENCE OF REGEX |^(B\|{ related-name })[~.-]| IN right_name WITH ''.
      CHECK left_name IS NOT INITIAL AND right_name IS NOT INITIAL.
      IF left_name = base-client_column OR NOT line_exists( related-keys[ table_line = right_name ] )
        OR line_exists( right_used[ table_line = right_name ] ) OR line_exists( left_used[ table_line = left_name ] ).
        RETURN.
      ENDIF.
      READ TABLE base-fields WITH KEY fieldname = left_name INTO DATA(left).
      IF sy-subrc <> 0 OR CONV string( left-fieldname ) <> left_name. RETURN. ENDIF.
      READ TABLE related-fields WITH KEY fieldname = right_name INTO DATA(right).
      IF sy-subrc <> 0 OR left-rollname IS INITIAL OR left-rollname <> right-rollname
        OR left-datatype <> right-datatype OR left-leng <> right-leng. RETURN. ENDIF.
      APPEND left_name TO left_used. APPEND right_name TO right_used.
      APPEND VALUE #( lhs-qualifier = 'A' lhs-field_name = left-fieldname operator = '='
        rhs_kind = 'COLUMN' rhs-qualifier = 'B' rhs-field_name = right-fieldname ) TO predicates.
    ENDLOOP.
    IF lines( predicates ) = lines( related-keys ). CLEAR error. ENDIF.
  ENDMETHOD.

  METHOD authority_enabled.
    DATA flag TYPE usobx_c-okflag.
    DATA found TYPE xuobject.
    SELECT SINGLE objct FROM tobj INTO found WHERE objct = auth_object.
    CHECK sy-subrc = 0.
    SELECT SINGLE objct FROM tobj_off INTO found WHERE objct = auth_object.
    CHECK sy-subrc <> 0.
    DATA(app_tcode) = zcl_ai_chat_async_pipe=>effective_tcode( ).
    IF app_tcode IS NOT INITIAL.
      SELECT SINGLE okflag FROM usobx_c INTO flag WHERE name = app_tcode AND type = 'TR' AND object = auth_object.
      IF sy-subrc <> 0 OR flag IS INITIAL OR flag = 'U'.
        SELECT SINGLE okflag FROM usobx INTO flag WHERE name = app_tcode AND type = 'TR' AND object = auth_object.
      ENDIF.
      CHECK flag <> 'N'.
    ENDIF.
    result = abap_true.
  ENDMETHOD.

  METHOD table_access.
    result = 'AUTH_CHECK_UNAVAILABLE'.
    CHECK authority_enabled( 'S_TABU_DIS' ) = abap_true AND authority_enabled( 'S_TABU_NAM' ) = abap_true
      AND authority_enabled( 'S_TABU_LIN' ) = abap_true.
    DATA line_auth TYPE vimty_oc_type.
    " 请求行授权实例，确保标准检查考虑本表的组织条件。尚不能在数据库中安全下推者拒绝查询。
    CALL FUNCTION 'VIEW_AUTHORITY_CHECK'
      EXPORTING view_action = 'S' view_name = name
      CHANGING org_crit_inst = line_auth
      EXCEPTIONS no_authority = 1 no_clientindependent_authority = 1 no_linedependent_authority = 1 OTHERS = 2.
    CASE sy-subrc.
      WHEN 1. result = 'NO_AUTHORITY'.
      WHEN 0.
        IF line_auth IS BOUND. result = 'ROW_SCOPE_UNSUPPORTED'.
        ELSE. result = 'OK'. ENDIF.
    ENDCASE.
  ENDMETHOD.

  METHOD checked_source.
    result = describe_source( name ).
    CHECK result-status = 'OK'.
    result-status = table_access( name ).
    CASE result-status.
      WHEN 'OK'.
      WHEN 'NO_AUTHORITY'.
        result-message = '当前 SAP 账号没有查询所需的表数据显示权限。'.
      WHEN 'ROW_SCOPE_UNSUPPORTED'.
        result-message = '查询涉及按组织条件限制的表，当前无法在 SQL 中安全应用该限制。'.
      WHEN OTHERS.
        result-message = '无法确认全部表的数据授权检查处于有效状态。'.
    ENDCASE.
  ENDMETHOD.

  METHOD describe_source.
    result-name = name.
    result-status = 'UNSUPPORTED_TABLE'.
    result-message = |表 { name } 不符合当前客户端活动数据表的查询要求。|.
    DATA(identifier) = CONV string( name ).
    CHECK identifier IS NOT INITIAL AND identifier CO gc_identifier_chars.
    IF name = 'ZLLM_CHAT_HIST'.
      result-status = 'PROTECTED_TABLE'. result-message = '会话存档只通过本人会话目录访问。'. RETURN.
    ENDIF.
    IF name = 'ZAI_SKILL' OR name = 'ZAI_SKILL_PERSON'.
      result-status = 'PROTECTED_TABLE'. result-message = '技能配置只通过技能管理和会话技能入口访问。'. RETURN.
    ENDIF.
    IF name = 'ZAI_REUSE_REQ' OR name = 'ZAI_REUSE_EVT' OR name = 'ZAI_REUSE_APPR'.
      result-status = 'PROTECTED_TABLE'. result-message = '复用需求及投递记录只通过需求管理访问。'. RETURN.
    ENDIF.
    IF name = 'ZAI_TOOL_AUDIT' OR name = 'USREFUS' OR name = 'UST04' OR name = 'USR04' OR name = 'USH04'
        OR name = 'USR10' OR name = 'UST10C' OR name = 'UST10S' OR name = 'UST12'
        OR name = 'AGR_USERS' OR name = 'AGR_PROF' OR name = 'AGR_1251' OR name = 'AGR_1252'.
      result-status = 'PROTECTED_TABLE'. result-message = '权限资料和审计记录通过专用入口访问。'. RETURN.
    ENDIF.
    IF name = 'ZAI_USER_PREF'.
      result-status = 'PROTECTED_TABLE'. result-message = '个人界面设置只通过当前账号的界面访问。'. RETURN.
    ENDIF.
    DATA auth_group TYPE tddat-cclass.
    SELECT SINGLE cclass FROM tddat INTO auth_group WHERE tabname = name.
    IF auth_group = 'SPWD' OR name = 'USR02' OR name = 'USH02'
      OR name = 'USRPWDHISTORY' OR name = 'RFCDES'.
      result-status = 'PROTECTED_TABLE'. result-message = '模型查询不开放认证凭据或连接配置表。'. RETURN.
    ENDIF.
    DATA class TYPE dd02l-tabclass.
    DATA client_dependent TYPE dd02l-clidep.
    SELECT SINGLE tabclass clidep FROM dd02l INTO (class, client_dependent)
      WHERE tabname = name AND as4local = 'A' AND as4vers = '0000'.
    IF sy-subrc <> 0.
      result-status = 'TABLE_NOT_FOUND'. result-message = |找不到活动 DDIC 表 { name }。|. RETURN.
    ENDIF.
    CHECK ( class = 'TRANSP' OR class = 'CLUSTER' OR class = 'POOL' )
      AND ( client_dependent = abap_true OR name = 'T000' ).
    result-table_class = class.
    DATA(policy) = policy_for( name ).
    DATA definitions TYPE ty_definitions.
    CALL FUNCTION 'DDIF_FIELDINFO_GET' EXPORTING tabname = name
      TABLES dfies_tab = definitions EXCEPTIONS OTHERS = 1.
    CHECK sy-subrc = 0.
    READ TABLE definitions WITH KEY position = 1 INTO DATA(client_field).
    CHECK sy-subrc = 0 AND client_field-keyflag = abap_true AND client_field-datatype = 'CLNT'
      AND client_field-leng = 3 AND ( name <> 'T000' OR client_field-fieldname = 'MANDT' ).
    result-client_column = client_field-fieldname.
    DATA(all_keys_supported) = abap_true.
    SORT definitions BY position.
    LOOP AT definitions INTO DATA(field).
      DATA(field_name) = CONV string( field-fieldname ).
      IF field-position > 0 AND field_name IS NOT INITIAL AND field_name NP '.*'.
        ADD 1 TO result-definition_count.
        INSERT field-fieldname INTO TABLE result-field_names.
      ENDIF.
      " 数值列可按名称查询或聚合，仍走同一表授权与字段策略，不加入预览列目录。
      IF field_name IS NOT INITIAL AND field_name CO gc_identifier_chars AND field-leng BETWEEN 1 AND 31
        AND field-decimals <= 14 AND ( field-datatype = 'INT1' OR field-datatype = 'INT2'
          OR field-datatype = 'INT4' OR field-datatype = 'INT8' OR field-datatype = 'DEC'
          OR field-datatype = 'CURR' OR field-datatype = 'QUAN' )
         AND ( name <> 'T000'
          OR line_exists( policy-fields[ table_line = field_name ] ) ).
        APPEND field TO result-aggregate_fields.
      ENDIF.
      IF field_name IS INITIAL OR field_name CN gc_identifier_chars OR field-leng < 1 OR field-leng > 256
        OR ( field-datatype <> 'CHAR' AND field-datatype <> 'NUMC' AND field-datatype <> 'DATS'
          AND field-datatype <> 'TIMS' AND field-datatype <> 'LANG' AND field-datatype <> 'CUKY'
          AND field-datatype <> 'UNIT' AND field_name <> result-client_column ).
        IF field-keyflag = abap_true. all_keys_supported = abap_false. ENDIF.
        CONTINUE.
      ENDIF.
      CHECK name <> 'T000'
        OR line_exists( policy-fields[ table_line = field_name ] ).
      APPEND field TO result-fields.
      IF field_name = result-client_column. CONTINUE. ENDIF.
      IF field-keyflag = abap_true. APPEND field_name TO result-keys. ENDIF.
      IF lines( result-preview_fields ) < gc_default_columns. APPEND field_name TO result-preview_fields. ENDIF.
    ENDLOOP.
    CHECK line_exists( result-fields[ fieldname = result-client_column ] ).
    IF all_keys_supported = abap_false. CLEAR result-keys. ENDIF.
    IF policy-fields IS NOT INITIAL.
      LOOP AT policy-fields INTO field_name.
        IF NOT line_exists( result-fields[ fieldname = field_name ] ). RETURN. ENDIF.
      ENDLOOP.
      result-preview_fields = policy-preview_fields.
      result-keys = policy-keys.
    ELSEIF result-preview_fields IS INITIAL.
      APPEND CONV string( result-client_column ) TO result-preview_fields.
    ENDIF.
    result-status = 'OK'. CLEAR result-message.
  ENDMETHOD.

  METHOD expand_wildcards.
    DATA seen TYPE HASHED TABLE OF string WITH UNIQUE KEY table_line.
    LOOP AT requested INTO DATA(selection).
      IF selection-ref-field_name <> '*' OR selection-aggregate IS NOT INITIAL.
        APPEND selection TO selections.
        CONTINUE.
      ENDIF.
      READ TABLE sources WITH KEY alias = selection-ref-qualifier ASSIGNING FIELD-SYMBOL(<source>).
      IF sy-subrc <> 0.
        error = |星号引用的表或别名 { selection-ref-qualifier } 不在 FROM 或 JOIN 中。|. RETURN.
      ENDIF.
      INSERT <source>-alias INTO TABLE seen.
      IF sy-subrc <> 0.
        error = |表或别名 { <source>-alias } 的星号投影重复。|. RETURN.
      ENDIF.
      " 只展开已通过授权和字段类型检查的列，按各表的活动 DDIC 字段顺序输出。
      DATA(amount) = nmin( val1 = lines( <source>-fields ) val2 = gc_star_columns_per_table ).
      IF amount < <source>-definition_count. limited = abap_true. ENDIF.
      LOOP AT <source>-fields INTO DATA(definition) TO amount.
        APPEND VALUE #( ref-qualifier = <source>-alias ref-field_name = definition-fieldname
          alias = COND #( WHEN lines( sources ) > 1 THEN |{ <source>-alias }~{ definition-fieldname }| ) ) TO selections.
      ENDLOOP.
    ENDLOOP.
  ENDMETHOD.

  METHOD resolve_user_field.
    CLEAR: field_name, error.
    match_status = 'NO_MATCH'.
    error = |表 { source-name } 中没有匹配的可查询字段。请指定技术字段名。|.
    CHECK source-status = 'OK' AND source-fields IS NOT INITIAL.

    DATA(eligible) = source-fields.
    APPEND LINES OF source-aggregate_fields TO eligible.
    DATA(match) = zcl_ai_field_matcher=>match_ddic(
      object_name = source-name label = label eligible = eligible ).
    match_status = match-status.
    CASE match_status.
      WHEN 'EXACT' OR 'UNIQUE'.
        field_name = match-candidates[ 1 ]-field_name.
        CLEAR error.
      WHEN 'AMBIGUOUS'.
        DATA choices TYPE STANDARD TABLE OF string WITH EMPTY KEY.
        LOOP AT match-candidates INTO DATA(candidate).
          APPEND |{ candidate-field_name }（{ candidate-label }）| TO choices.
        ENDLOOP.
        error = |表 { source-name } 有多个字段与该描述匹配：{ concat_lines_of( table = choices sep = '、' ) }。请选择字段。|.
    ENDCASE.
  ENDMETHOD.

  METHOD resolve_field.
    LOOP AT sources INTO DATA(source).
      DATA(index) = sy-tabix.
      CHECK reference-qualifier IS INITIAL OR reference-qualifier = source-alias.
      READ TABLE source-fields WITH KEY fieldname = reference-field_name INTO DATA(definition).
      IF sy-subrc <> 0 AND allow_numeric = abap_true.
        READ TABLE source-aggregate_fields WITH KEY fieldname = reference-field_name INTO definition.
      ENDIF.
      CHECK sy-subrc = 0.
      IF field-source_index > 0. CLEAR field. RETURN. ENDIF.
      field = VALUE #( expression = COND #( WHEN source-sql_alias IS INITIAL THEN definition-fieldname
                                            ELSE |{ source-sql_alias }."{ definition-fieldname }"| ) source_index = index
        table_name = source-name field_name = definition-fieldname length = definition-leng
        data_type = definition-datatype decimals = definition-decimals ).
    ENDLOOP.
  ENDMETHOD.

  METHOD resolve_projection.
    CLEAR: field, label, error.
    error = '选择列不存在、有歧义或超出当前可查询的数据类型范围。'.
    IF selection-aggregate IS INITIAL.
      field = resolve_field( reference = selection-ref sources = sources allow_numeric = allow_numeric ).
      CHECK field-source_index > 0 AND selection-aggregate_distinct = abap_false.
      label = CONV #( field-field_name ).
    ELSE.
      DATA(argument) = CONV string( '*' ).
      IF selection-ref-field_name = '*'.
        CHECK selection-aggregate = 'COUNT' AND selection-aggregate_distinct = abap_false
          AND selection-ref-qualifier IS INITIAL.
        field-source_index = 1.
      ELSE.
        field = resolve_field( reference = selection-ref sources = sources allow_numeric = abap_true ).
        CHECK field-source_index > 0.
        argument = field-expression.
      ENDIF.
      DATA(display_ref) = CONV string( selection-ref-field_name ).
      IF selection-ref-qualifier IS NOT INITIAL.
        display_ref = |{ selection-ref-qualifier }~{ display_ref }|.
      ENDIF.
      DATA(distinct_arg) = COND string( WHEN selection-aggregate_distinct = abap_true THEN `DISTINCT ` ).
      label = |{ selection-aggregate }({ distinct_arg }{ display_ref })|.
      CASE selection-aggregate.
        WHEN 'COUNT'.
          field-decimals = 0.
          field-packed_result = abap_true.
        WHEN 'MIN' OR 'MAX'.
          " 极值仍用字段原 DDIC 类型读取。
        WHEN 'SUM' OR 'AVG'.
          error = |{ selection-aggregate } 需要受支持的精确数值字段。|.
          CHECK field-data_type = 'INT1' OR field-data_type = 'INT2' OR field-data_type = 'INT4'
            OR field-data_type = 'INT8' OR field-data_type = 'DEC' OR field-data_type = 'CURR' OR field-data_type = 'QUAN'.
          field-packed_result = abap_true.
          IF selection-aggregate = 'AVG'. field-decimals = nmax( val1 = 6 val2 = field-decimals ). ENDIF.
        WHEN OTHERS.
          error = '不支持该聚合函数。'. RETURN.
      ENDCASE.
      " 数据库以完整精度计算比较、排序和去重，结果目标才按 DDIC 精度读取。
      field-expression = |{ selection-aggregate }({ distinct_arg }{ argument })|.
      IF field-packed_result = abap_true AND selection-aggregate <> 'AVG'.
        field-expression = |CAST({ field-expression } AS DECIMAL(31,{ field-decimals }))|.
      ENDIF.
    ENDIF.
    IF selection-alias IS NOT INITIAL. label = selection-alias. ENDIF.
    CLEAR error.
  ENDMETHOD.

  METHOD bind_c.
    DATA parameter TYPE REF TO data.
    CREATE DATA parameter TYPE c LENGTH length.
    ASSIGN parameter->* TO FIELD-SYMBOL(<parameter>).
    <parameter> = value.
    APPEND parameter TO bindings.
  ENDMETHOD.

  METHOD bind_text_literal.
    CLEAR expression.
    DATA(literal_length) = strlen( value ).
    CHECK literal_length <= max_length.
    IF open_sql = abap_true.
      expression = cl_abap_dyn_prg=>quote( value ).
      RETURN.
    ENDIF.
    IF literal_length = 0.
      expression = COND string(
        WHEN sy-dbsys = 'HDB' THEN `CAST('' AS NVARCHAR(1))`
        ELSE `NULL` ).
      RETURN.
    ENDIF.

    bind_c( EXPORTING value = value length = literal_length
            CHANGING bindings = bindings ).
    IF sy-dbsys = 'HDB'.
      expression = |CAST(? AS NVARCHAR({ literal_length }))|.
    ELSE.
      " Oracle 按字面量的实际字符长度比较。
      expression = |CAST(? AS CHAR({ literal_length } CHAR))|.
    ENDIF.
  ENDMETHOD.

  METHOD bind_literal.
    CLEAR expression.
    IF field-packed_result = abap_true OR field-data_type = 'INT1' OR field-data_type = 'INT2'
      OR field-data_type = 'INT4' OR field-data_type = 'INT8' OR field-data_type = 'DEC'
      OR field-data_type = 'CURR' OR field-data_type = 'QUAN'.
      CHECK literal-kind = 'NUMBER'.
      DATA parameter TYPE REF TO data.
      IF open_sql = abap_true.
        " 动态 Open SQL 不接受裸小数。先核对 DDIC 精度，避免比较前舍入或溢出。
        numeric_filter( EXPORTING value = literal-value
          field = VALUE #( fieldname = field-field_name datatype = field-data_type leng = field-length decimals = field-decimals )
          IMPORTING error = DATA(issue) ).
        CHECK issue IS INITIAL.
        DATA(type_name) = |{ field-table_name }-{ field-field_name }|.
        CREATE DATA parameter TYPE (type_name).
        expression = |<NUMBERS>-N{ lines( bindings ) + 1 }|.
      ELSE.
        numeric_shape( EXPORTING value = literal-value IMPORTING valid = DATA(valid) scale = DATA(scale) ).
        CHECK valid = abap_true.
        CREATE DATA parameter TYPE p LENGTH 16 DECIMALS scale.
        expression = '?'.
      ENDIF.
      ASSIGN parameter->* TO FIELD-SYMBOL(<number>).
      <number> = literal-value.
      APPEND parameter TO bindings.
    ELSEIF literal-kind = 'STRING'.
      bind_text_literal( EXPORTING value = literal-value max_length = field-length open_sql = open_sql
        IMPORTING expression = expression CHANGING bindings = bindings ).
    ENDIF.
  ENDMETHOD.

  METHOD build_predicates.
    CLEAR: expression, status, error.
    DATA sql TYPE string.
    DATA connected TYPE abap_bool.
    LOOP AT predicates INTO DATA(predicate).
      IF join_source > 0.
        IF predicate-operator <> '='
          OR predicate-connector = 'OR' OR predicate-negated = abap_true OR predicate-open_groups IS NOT INITIAL. RETURN. ENDIF.
        IF predicate-rhs_kind = 'COLUMN'.
          DATA(lhs) = resolve_field( reference = predicate-lhs sources = sources allow_numeric = allow_numeric ).
          DATA(rhs) = resolve_field( reference = predicate-rhs sources = sources allow_numeric = allow_numeric ).
          IF lhs-source_index = 0 OR rhs-source_index = 0. RETURN. ENDIF.
          IF lhs-source_index <> rhs-source_index
            AND ( lhs-source_index = join_source OR rhs-source_index = join_source ). connected = abap_true. ENDIF.
        ENDIF.
      ENDIF.
      predicate_sql( EXPORTING predicate = predicate sources = sources subqueries = subqueries
        allow_numeric = allow_numeric open_sql = open_sql
        IMPORTING expression = DATA(atom) status = status error = error CHANGING bindings = bindings ).
      IF atom IS INITIAL. RETURN. ENDIF.
      IF sql IS NOT INITIAL.
        sql = |{ sql } { COND string( WHEN predicate-connector = 'OR' THEN 'OR' ELSE 'AND' ) } |.
      ENDIF.
      LOOP AT predicate-open_groups INTO DATA(negated_group).
        sql = sql && COND string( WHEN negated_group = abap_true THEN `NOT ( ` ELSE `( ` ).
      ENDLOOP.
      sql = sql && COND string( WHEN predicate-negated = abap_true THEN |NOT ( { atom } )| ELSE atom ).
      IF predicate-close_groups > 0.
        sql = sql && repeat( val = ` )` occ = predicate-close_groups ).
      ENDIF.
    ENDLOOP.
    IF join_source > 0 AND connected = abap_false. RETURN. ENDIF.
    expression = sql.
  ENDMETHOD.

  METHOD predicate_sql.
    CLEAR: expression, status, error.
    DATA lhs TYPE ty_field.
    IF predicate-lhs_aggregate IS INITIAL.
      lhs = resolve_field( reference = predicate-lhs sources = sources allow_numeric = allow_numeric ).
    ELSE.
      DATA(projection) = VALUE zcl_ai_table_select=>ty_column( ref = predicate-lhs
        aggregate = predicate-lhs_aggregate aggregate_distinct = predicate-lhs_aggregate_distinct ).
      resolve_projection( EXPORTING selection = projection sources = sources allow_numeric = allow_numeric
        IMPORTING field = lhs error = error ).
      IF error IS NOT INITIAL. status = 'UNSUPPORTED_SQL'. RETURN. ENDIF.
    ENDIF.
    CHECK lhs-source_index > 0.
    DATA(operation) = predicate-operator.
    DATA rhs_sql TYPE string.
    CASE operation.
      WHEN 'IS_NULL' OR 'IS_NOT_NULL'.
        CHECK predicate-rhs_kind IS INITIAL.
        expression = lhs-expression && COND string( WHEN operation = 'IS_NULL' THEN ` IS NULL` ELSE ` IS NOT NULL` ).
        RETURN.
      WHEN 'IN' OR 'NOT_IN'.
        DATA(values_sql) = VALUE string_table( ).
        IF predicate-rhs_kind = 'SUBQUERY'.
          READ TABLE subqueries INDEX predicate-subquery_index INTO DATA(query).
          CHECK sy-subrc = 0.
          subquery_sql( EXPORTING query = query query_no = predicate-subquery_index
            IMPORTING expression = rhs_sql status = status error = error CHANGING bindings = bindings ).
          CHECK rhs_sql IS NOT INITIAL.
        ELSE.
          DATA(literals) = predicate-list_literals.
          IF literals IS INITIAL.
            LOOP AT predicate-literal_values INTO DATA(value).
              APPEND VALUE #( kind = 'STRING' value = value ) TO literals.
            ENDLOOP.
          ENDIF.
          CHECK literals IS NOT INITIAL.
          LOOP AT literals INTO DATA(literal).
            bind_literal( EXPORTING literal = literal field = lhs open_sql = open_sql
              IMPORTING expression = DATA(item_sql) CHANGING bindings = bindings ).
            IF item_sql IS INITIAL. RETURN. ENDIF.
            APPEND item_sql TO values_sql.
          ENDLOOP.
          rhs_sql = concat_lines_of( table = values_sql sep = `, ` ).
        ENDIF.
        operation = COND #( WHEN operation = 'IN' THEN 'IN' ELSE 'NOT IN' ).
        expression = |{ lhs-expression } { operation } ( { rhs_sql } )|.
        RETURN.
      WHEN 'LIKE' OR 'NOT_LIKE'.
        CHECK predicate-rhs_kind = 'LITERAL' AND predicate-literal-kind = 'STRING'.
        bind_text_literal( EXPORTING value = predicate-literal-value max_length = 512 open_sql = open_sql
          IMPORTING expression = rhs_sql CHANGING bindings = bindings ).
        CHECK rhs_sql IS NOT INITIAL.
        DATA escape_sql TYPE string.
        IF predicate-escape IS NOT INITIAL.
          CHECK strlen( predicate-escape ) = 1.
          IF open_sql = abap_true.
            escape_sql = | ESCAPE { cl_abap_dyn_prg=>quote( predicate-escape ) }|.
          ELSE.
            bind_c( EXPORTING value = predicate-escape length = 1 CHANGING bindings = bindings ).
            escape_sql = ` ESCAPE ?`.
          ENDIF.
        ENDIF.
        operation = COND #( WHEN operation = 'LIKE' THEN 'LIKE' ELSE 'NOT LIKE' ).
        expression = |{ lhs-expression } { operation } { rhs_sql }{ escape_sql }|.
        RETURN.
      WHEN 'BETWEEN' OR 'NOT_BETWEEN'.
        CHECK predicate-rhs_kind = 'LITERAL'.
        bind_literal( EXPORTING literal = predicate-literal field = lhs open_sql = open_sql
          IMPORTING expression = rhs_sql CHANGING bindings = bindings ).
        bind_literal( EXPORTING literal = predicate-literal2 field = lhs open_sql = open_sql
          IMPORTING expression = DATA(high_sql) CHANGING bindings = bindings ).
        CHECK rhs_sql IS NOT INITIAL AND high_sql IS NOT INITIAL.
        operation = COND #( WHEN operation = 'BETWEEN' THEN 'BETWEEN' ELSE 'NOT BETWEEN' ).
        expression = |{ lhs-expression } { operation } { rhs_sql } AND { high_sql }|.
        RETURN.
      WHEN '=' OR '<>' OR '<' OR '<=' OR '>' OR '>='.
        CASE predicate-rhs_kind.
          WHEN 'COLUMN'.
            DATA(rhs) = resolve_field( reference = predicate-rhs sources = sources allow_numeric = allow_numeric ).
            CHECK rhs-source_index > 0.
            rhs_sql = rhs-expression.
          WHEN 'LITERAL'.
            bind_literal( EXPORTING literal = predicate-literal field = lhs open_sql = open_sql
              IMPORTING expression = rhs_sql CHANGING bindings = bindings ).
            CHECK rhs_sql IS NOT INITIAL.
          WHEN OTHERS. RETURN.
        ENDCASE.
      WHEN OTHERS. RETURN.
    ENDCASE.
    expression = |{ lhs-expression } { operation } { rhs_sql }|.
  ENDMETHOD.

  METHOD subquery_sql.
    CLEAR: expression, status, error.
    DATA(source) = checked_source( query-table_name ).
    IF source-status <> 'OK'.
      status = source-status. error = source-message. RETURN.
    ENDIF.
    IF source-table_class <> 'TRANSP'.
      status = 'UNSUPPORTED_SQL'. error = '子查询只支持透明表。请将池表或簇表作为单表查询。'. RETURN.
    ENDIF.
    source-alias = COND #( WHEN query-alias IS INITIAL THEN query-table_name ELSE query-alias ).
    source-sql_alias = |ZS{ query_no }|.
    DATA(sources) = VALUE ty_sources( ( source ) ).
    DATA(projection) = resolve_field( reference = query-column sources = sources allow_numeric = abap_true ).
    CHECK projection-source_index > 0.
    bind_c( EXPORTING value = CONV #( sy-mandt ) length = 3 CHANGING bindings = bindings ).
    DATA(sql) = |SELECT { projection-expression } FROM "{ source-name }" { source-sql_alias } | &&
                |WHERE { source-sql_alias }."{ source-client_column }" = ?|.
    IF query-filters IS NOT INITIAL.
      build_predicates( EXPORTING predicates = query-filters sources = sources allow_numeric = abap_true
        IMPORTING expression = DATA(where_sql) status = status error = error CHANGING bindings = bindings ).
      CHECK where_sql IS NOT INITIAL.
      sql = |{ sql } AND ({ where_sql })|.
    ENDIF.
    expression = sql.
  ENDMETHOD.

  METHOD execute_plan.
    result = VALUE #( mode = mode client = sy-mandt max_rows = max_rows ).
    IF plan-single = abap_true. result-max_rows = 1. ENDIF.
    IF sy-dbsys <> 'ORACLE' AND sy-dbsys <> 'HDB'.
      result-status = 'UNSUPPORTED_DATABASE'. result-message = '当前数据库尚未验证此数据查询执行器。'. RETURN.
    ENDIF.
    DATA sources TYPE ty_sources.
    DATA columns TYPE ty_result_columns.
    DATA fields TYPE ty_fields.
    DATA bindings TYPE ty_bindings.
    DATA tables_sql TYPE string.
    DATA where_sql TYPE string_table.
    DATA group_sql TYPE string_table.
    DATA order_sql TYPE string_table.
    DATA projected TYPE string_table.
    DATA(allow_numeric) = CONV abap_bool( boolc( mode = 'SELECT' OR mode = 'FILTERED_READ' ) ).
    result-status = 'UNSUPPORTED_SQL'.
    result-message = '列引用、关联条件或比较值无法规划。文本条件需引号，数值条件请使用受支持的十进制数。'.
    TRY.
        LOOP AT plan-sources INTO DATA(requested).
          DATA(source_index) = sy-tabix.
          " 结构化计划在同一次调用内已经逐表校验字典与权限，复用该结果。其他入口逐表检查。
          DATA source TYPE ty_source.
          IF mode = 'FILTERED_READ' AND verified_sources IS SUPPLIED.
            READ TABLE verified_sources INDEX source_index INTO source.
            IF sy-subrc <> 0 OR source-name <> requested-table_name OR source-alias <> requested-alias.
              result-message = '查询来源与已校验的表不一致。'. RETURN.
            ENDIF.
          ELSE.
            source = checked_source( requested-table_name ).
          ENDIF.
          IF source-status <> 'OK'.
            result-status = source-status. result-message = source-message. RETURN.
          ENDIF.
          IF source-table_class <> 'TRANSP' AND lines( plan-sources ) > 1.
            result-message = '池表或簇表只支持单表查询。'. RETURN.
          ENDIF.
          source-alias = COND #( WHEN requested-alias IS INITIAL THEN requested-table_name ELSE requested-alias ).
          source-sql_alias = |ZA{ source_index }|.
          IF line_exists( sources[ alias = source-alias ] ). RETURN. ENDIF.
          APPEND source TO sources.
          IF source_index = 1.
            tables_sql = |"{ source-name }" { source-sql_alias }|.
            CONTINUE.
          ENDIF.
          IF requested-join_type <> 'INNER' AND requested-join_type <> 'LEFT'. RETURN. ENDIF.
          DATA(client_sql) = |{ source-sql_alias }."{ source-client_column }" = ? AND |.
          bind_c( EXPORTING value = CONV #( sy-mandt ) length = 3 CHANGING bindings = bindings ).
          build_predicates( EXPORTING predicates = requested-on_predicates sources = sources
            join_source = source_index allow_numeric = allow_numeric IMPORTING expression = DATA(on_sql) CHANGING bindings = bindings ).
          IF on_sql IS INITIAL. RETURN. ENDIF.
          tables_sql = |{ tables_sql } { requested-join_type } JOIN "{ source-name }" { source-sql_alias } ON { client_sql }{ on_sql }|.
        ENDLOOP.
        IF sources IS INITIAL. RETURN. ENDIF.
        DATA(base) = sources[ 1 ].
        DATA(selections) = plan-columns.
        DATA(ordering) = plan-ordering.
        " 两词投影待各来源授权后再按活动 DDIC 消歧。显式 AS 和聚合别名不参与。
        LOOP AT selections ASSIGNING FIELD-SYMBOL(<pick>) WHERE implicit_alias = abap_true AND aggregate IS INITIAL.
          DATA(matches) = 0.
          LOOP AT sources ASSIGNING FIELD-SYMBOL(<origin>).
            IF line_exists( <origin>-field_names[ table_line = <pick>-alias ] ). ADD 1 TO matches. ENDIF.
          ENDLOOP.
          IF matches = 0. CONTINUE. ENDIF.
          IF matches <> 1 OR lines( selections ) <> 1 OR <pick>-ref-field_name = <pick>-alias.
            result-message = |{ <pick>-alias } 可能是来源列或别名。多列请限定来源并用逗号分隔，别名请显式写 AS。|.
            RETURN.
          ENDIF.
          " 第二列仍须通过常规字段策略和类型校验。
          DATA(second_name) = <pick>-alias.
          CLEAR: <pick>-alias, <pick>-implicit_alias.
          APPEND VALUE #( ref-field_name = second_name ) TO selections.
          EXIT.
        ENDLOOP.
        IF mode = 'PREVIEW' OR ( mode = 'SOURCE_SELECT' AND plan-star_projection = abap_true ).
          " 默认列按活动 DDIC 识别，源码 SELECT * 保留原来的过滤条件。
          LOOP AT base-preview_fields INTO DATA(field_name).
            APPEND VALUE #( ref-field_name = field_name ref-qualifier = base-alias ) TO selections.
          ENDLOOP.
          IF mode = 'PREVIEW'.
            LOOP AT base-keys INTO field_name.
              APPEND VALUE #( ref-field_name = field_name ref-qualifier = base-alias ) TO ordering.
            ENDLOOP.
          ENDIF.
        ELSEIF plan-star_projection = abap_true.
          LOOP AT sources ASSIGNING FIELD-SYMBOL(<wildcard_source>).
            APPEND VALUE #( ref-qualifier = <wildcard_source>-alias ref-field_name = '*' ) TO selections.
          ENDLOOP.
        ENDIF.
        DATA(expanded) = boolc( line_exists( selections[ ref-field_name = '*' aggregate = '' ] ) ).
        DATA projection_limited TYPE abap_bool.
        IF expanded = abap_true.
          DATA(requested_columns) = selections.
          CLEAR selections.
          expand_wildcards( EXPORTING requested = requested_columns sources = sources
            IMPORTING selections = selections limited = projection_limited error = DATA(projection_error) ).
          IF projection_error IS NOT INITIAL. result-message = projection_error. RETURN. ENDIF.
        ENDIF.
        IF selections IS INITIAL. RETURN. ENDIF.
        IF base-table_class <> 'TRANSP'.
          CLEAR base-sql_alias.
          IF mode = 'PREVIEW' OR mode = 'FILTERED_READ'.
            " 旧数据库上的隐式排序可能让少量预览先解簇大量数据。
            CLEAR ordering.
          ENDIF.
          read_open_sql( EXPORTING plan = plan source = base selections = selections ordering = ordering
                         CHANGING result = result ).
          IF result-status = 'OK' OR result-status = 'NO_ROWS'.
            result-projection_limited = projection_limited.
            IF mode = 'SOURCE_SELECT' AND plan-star_projection = abap_true.
              result-projection_limited = abap_true.
            ENDIF.
            IF expanded = abap_true AND projection_limited = abap_true.
              result-projection_note = |星号按活动 DDIC 展开，部分字段已省略，共返回 { lines( result-columns ) } 列。|.
            ENDIF.
            numeric_context( EXPORTING sources = sources selections = selections plan = plan CHANGING result = result ).
          ENDIF.
          RETURN.
        ENDIF.
        APPEND |{ base-sql_alias }."{ base-client_column }" = ?| TO where_sql.
        bind_c( EXPORTING value = CONV #( sy-mandt ) length = 3 CHANGING bindings = bindings ).
        IF plan-filters IS NOT INITIAL.
          build_predicates( EXPORTING predicates = plan-filters sources = sources subqueries = plan-subqueries
            allow_numeric = allow_numeric
            IMPORTING expression = DATA(filters) status = DATA(filter_status) error = DATA(filter_error)
            CHANGING bindings = bindings ).
          IF filters IS INITIAL.
            IF filter_status IS NOT INITIAL. result-status = filter_status. result-message = filter_error. ENDIF.
            RETURN.
          ENDIF.
          " 完整括起用户条件，防止 OR 改变当前客户端限制的优先级。
          APPEND |({ filters })| TO where_sql.
        ENDIF.
        LOOP AT plan-grouping INTO DATA(group_ref).
          DATA(group_field) = resolve_field( reference = group_ref sources = sources allow_numeric = allow_numeric ).
          IF group_field-source_index = 0.
            result-message = 'GROUP BY 列不存在、有歧义或超出可查询字段范围。'. RETURN.
          ENDIF.
          IF NOT line_exists( group_sql[ table_line = group_field-expression ] ).
            APPEND group_field-expression TO group_sql.
          ENDIF.
        ENDLOOP.
        DATA has_aggregate TYPE abap_bool.
        DATA has_average TYPE abap_bool.
        has_aggregate = boolc( plan-having IS NOT INITIAL ).
        LOOP AT selections TRANSPORTING NO FIELDS WHERE aggregate IS NOT INITIAL.
          has_aggregate = abap_true. EXIT.
        ENDLOOP.
        LOOP AT selections INTO DATA(selection).
          DATA(position) = sy-tabix.
          resolve_projection( EXPORTING selection = selection sources = sources allow_numeric = allow_numeric
            IMPORTING field = DATA(column) label = DATA(label) error = DATA(column_error) ).
          IF column_error IS NOT INITIAL. result-message = column_error. RETURN. ENDIF.
          IF selection-aggregate IS INITIAL AND ( has_aggregate = abap_true OR group_sql IS NOT INITIAL )
            AND NOT line_exists( group_sql[ table_line = column-expression ] ).
            result-message = |列 { label } 需要加入 GROUP BY 或使用聚合函数。|. RETURN.
          ENDIF.
          IF selection-aggregate = 'AVG'. has_average = abap_true. ENDIF.
          APPEND column TO fields.
          " 直接使用实际投影绑定的 DDIC 字段，保留用户别名与聚合标题。
          APPEND VALUE #( label = label source_table = column-table_name source_field = column-field_name
            source_alias = COND #( WHEN column-field_name IS NOT INITIAL THEN sources[ column-source_index ]-alias ) ) TO columns.
          APPEND |{ column-expression } AS C{ position }| TO projected.
          IF selection-aggregate = 'COUNT'.
            APPEND |' ' AS N{ position }| TO projected.
          ELSE.
            APPEND |CASE WHEN { column-expression } IS NULL THEN 'X' ELSE ' ' END AS N{ position }| TO projected.
          ENDIF.
        ENDLOOP.
        LOOP AT ordering INTO DATA(sort_col).
          DATA order_expression TYPE string.
          CLEAR order_expression.
          IF mode = 'FILTERED_READ' AND has_aggregate = abap_true.
            READ TABLE selections WITH KEY ref = sort_col-ref TRANSPORTING NO FIELDS.
            IF sy-subrc <> 0. result-message = '统计排序列没有对应的结果列。'. RETURN. ENDIF.
            order_expression = |C{ sy-tabix }|.
          ENDIF.
          IF order_expression IS INITIAL AND sort_col-ref-qualifier IS INITIAL.
            LOOP AT selections INTO selection WHERE alias = sort_col-ref-field_name.
              IF order_expression IS NOT INITIAL. result-message = 'ORDER BY 别名重复。'. RETURN. ENDIF.
              order_expression = |C{ sy-tabix }|.
            ENDLOOP.
          ENDIF.
          IF order_expression IS INITIAL.
            DATA(order_field) = resolve_field( reference = sort_col-ref sources = sources allow_numeric = allow_numeric ).
            IF order_field-source_index = 0. result-message = 'ORDER BY 列不存在或有歧义。'. RETURN. ENDIF.
            order_expression = order_field-expression.
            IF ( has_aggregate = abap_true OR group_sql IS NOT INITIAL )
              AND NOT line_exists( group_sql[ table_line = order_expression ] ).
              result-message = '聚合查询须用 GROUP BY 列或聚合列别名排序。'. RETURN.
            ENDIF.
            IF plan-distinct = abap_true AND NOT line_exists( fields[ expression = order_expression ] ).
              result-message = 'DISTINCT 查询须按结果列排序。'. RETURN.
            ENDIF.
          ENDIF.
          APPEND |{ order_expression } { COND string( WHEN sort_col-descending = abap_true THEN 'DESC' ELSE 'ASC' ) }| TO order_sql.
        ENDLOOP.
        DATA(distinct_sql) = COND string( WHEN plan-distinct = abap_true THEN `DISTINCT ` ).
        DATA(statement) = |SELECT { distinct_sql }{ concat_lines_of( table = projected sep = ', ' ) } FROM { tables_sql }|.
        IF where_sql IS NOT INITIAL. statement = |{ statement } WHERE { concat_lines_of( table = where_sql sep = ` AND ` ) }|. ENDIF.
        IF group_sql IS NOT INITIAL. statement = |{ statement } GROUP BY { concat_lines_of( table = group_sql sep = ', ' ) }|. ENDIF.
        IF plan-having IS NOT INITIAL.
          build_predicates( EXPORTING predicates = plan-having sources = sources allow_numeric = allow_numeric
            IMPORTING expression = DATA(having_sql) status = filter_status error = filter_error CHANGING bindings = bindings ).
          IF having_sql IS INITIAL.
            IF filter_status IS NOT INITIAL. result-status = filter_status. result-message = filter_error. ENDIF.
            RETURN.
          ENDIF.
          statement = |{ statement } HAVING { having_sql }|.
        ENDIF.
        IF order_sql IS NOT INITIAL. statement = |{ statement } ORDER BY { concat_lines_of( table = order_sql sep = ', ' ) }|. ENDIF.
        DATA(fetch) = COND i( WHEN plan-single = abap_true THEN 1
          WHEN plan-row_limit > 0 THEN max_rows ELSE max_rows + 1 ).
        IF sy-dbsys = 'HDB'.
          statement = |{ statement } LIMIT { fetch }|.
        ELSE.
          statement = |SELECT * FROM ({ statement }) WHERE ROWNUM <= { fetch }|.
        ENDIF.
        result-columns = columns.
        read_rows( EXPORTING statement = statement fields = fields bindings = bindings max_rows = result-max_rows CHANGING result = result ).
        IF expanded = abap_true.
          result-projection_limited = projection_limited.
          result-projection_note = |星号按活动 DDIC 展开，共返回 { lines( columns ) } 列。|.
          IF projection_limited = abap_true.
            result-projection_note = result-projection_note &&
              |部分字段因类型、数据范围或单表 { gc_star_columns_per_table } 列上限已省略。|.
          ENDIF.
        ELSEIF mode = 'SOURCE_SELECT'.
          result-projection_limited = plan-star_projection.
        ENDIF.
        IF has_average = abap_true.
          IF result-projection_note IS NOT INITIAL. result-projection_note = result-projection_note && ` `. ENDIF.
          result-projection_note = result-projection_note && 'AVG 按字段精度返回，至少保留 6 位小数。'.
        ENDIF.
        result-ordered = boolc( order_sql IS NOT INITIAL ).
        result-evidence_basis = 'AUTHORIZED_DATABASE_SELECT'.
        IF result-rows IS INITIAL.
          result-status = 'NO_ROWS'. result-message = '当前授权数据范围内没有命中记录。'.
        ELSE.
          result-status = 'OK'. CLEAR result-message.
        ENDIF.
        numeric_context( EXPORTING sources = sources selections = selections plan = plan CHANGING result = result ).
      CATCH cx_root.
        CLEAR: result-columns, result-rows, result-more_rows, result-amounts.
        result-status = 'EXECUTION_ERROR'. result-message = '数据查询未能完成，请检查目标系统的表定义与查询环境。'.
    ENDTRY.
  ENDMETHOD.

  METHOD read_open_sql.
    result-message = '池表或簇表支持单表字段读取和筛选，暂不支持聚合、子查询或 DISTINCT。'.
    CHECK plan-grouping IS INITIAL AND plan-having IS INITIAL AND plan-subqueries IS INITIAL
      AND plan-distinct = abap_false.
    LOOP AT selections TRANSPORTING NO FIELDS WHERE aggregate IS NOT INITIAL.
      RETURN.
    ENDLOOP.

    DATA(sources) = VALUE ty_sources( ( source ) ).
    DATA(allow_numeric) = CONV abap_bool( boolc( result-mode = 'SELECT' OR result-mode = 'FILTERED_READ' ) ).
    DATA columns TYPE ty_result_columns.
    LOOP AT selections INTO DATA(selection).
      resolve_projection( EXPORTING selection = selection sources = sources allow_numeric = allow_numeric
        IMPORTING field = DATA(field) label = DATA(label) error = DATA(issue) ).
      IF issue IS NOT INITIAL. result-message = issue. RETURN. ENDIF.
      APPEND VALUE #( label = label source_table = source-name source_field = field-field_name
        source_alias = source-alias ) TO columns.
    ENDLOOP.

    DATA sort_fields TYPE string_table.
    LOOP AT ordering INTO DATA(sort).
      DATA(ref) = sort-ref.
      IF ref-qualifier IS INITIAL.
        LOOP AT selections INTO selection WHERE alias = sort-ref-field_name.
          IF ref <> sort-ref. result-message = 'ORDER BY 别名重复。'. RETURN. ENDIF.
          ref = selection-ref.
          ref-qualifier = source-alias.
        ENDLOOP.
      ENDIF.
      field = resolve_field( reference = ref sources = sources allow_numeric = allow_numeric ).
      IF field-source_index = 0. result-message = 'ORDER BY 列不存在或超出当前可查询的字段范围。'. RETURN. ENDIF.
      APPEND |{ field-field_name } { COND string( WHEN sort-descending = abap_true THEN 'DESCENDING' ELSE 'ASCENDING' ) }|
        TO sort_fields.
    ENDLOOP.

    DATA where_fields TYPE string.
    IF plan-filters IS NOT INITIAL.
      DATA bindings TYPE ty_bindings.
      build_predicates( EXPORTING predicates = plan-filters sources = sources allow_numeric = allow_numeric
        open_sql = abap_true IMPORTING expression = where_fields CHANGING bindings = bindings ).
      IF where_fields IS INITIAL.
        result-message = '池表或簇表的筛选条件无效，或数值超出字段可表示的范围或精度。未执行查询。'. RETURN.
      ENDIF.
    ENDIF.
    " 动态 WHERE 仅引用按序命名的局部宿主字段，IN 的每个值独立绑定。
    IF bindings IS NOT INITIAL.
      DATA components TYPE cl_abap_structdescr=>component_table.
      DATA cell_type TYPE REF TO cl_abap_datadescr.
      LOOP AT bindings INTO DATA(binding).
        cell_type ?= cl_abap_typedescr=>describe_by_data_ref( binding ).
        APPEND VALUE #( name = |N{ lines( components ) + 1 }| type = cell_type ) TO components.
      ENDLOOP.
      DATA(structure) = cl_abap_structdescr=>get( components ).
      DATA host TYPE REF TO data.
      CREATE DATA host TYPE HANDLE structure.
      ASSIGN host->* TO FIELD-SYMBOL(<numbers>).
      LOOP AT bindings INTO binding.
        ASSIGN COMPONENT sy-tabix OF STRUCTURE <numbers> TO FIELD-SYMBOL(<slot>).
        ASSIGN binding->* TO FIELD-SYMBOL(<bound>).
        <slot> = <bound>.
      ENDLOOP.
    ENDIF.
    DATA(sort_sql) = concat_lines_of( table = sort_fields sep = ` ` ).
    DATA table_rows TYPE REF TO data.
    CREATE DATA table_rows TYPE STANDARD TABLE OF (source-name).
    FIELD-SYMBOLS <rows> TYPE STANDARD TABLE.
    ASSIGN table_rows->* TO <rows>.
    DATA(fetch) = COND i( WHEN plan-single = abap_true OR plan-row_limit > 0 THEN result-max_rows
                          ELSE result-max_rows + 1 ).
    DATA(bseg_preview) = boolc( source-name = 'BSEG' AND where_fields IS INITIAL AND sort_sql IS INITIAL ).
    IF bseg_preview = abap_true.
      IF table_access( 'BKPF' ) <> 'OK'.
        result-status = 'FILTER_REQUIRED'.
        result-message = 'BSEG 无条件预览需要通过 BKPF 的显示检查。请按公司代码、会计年度和凭证号查询。'.
        RETURN.
      ENDIF.
      read_bseg_preview( EXPORTING fetch = fetch CHANGING rows = <rows> ).
    ELSE.
      " 字段和条件来自 DDIC 及已解析的表达式。Open SQL 自动限定客户端并由数据库接口解簇。
      SELECT * FROM (source-name) INTO TABLE <rows> UP TO fetch ROWS
        WHERE (where_fields) ORDER BY (sort_sql).
    ENDIF.
    result-columns = columns.
    result-more_rows = boolc( lines( <rows> ) > result-max_rows ).
    LOOP AT <rows> ASSIGNING FIELD-SYMBOL(<record>) TO result-max_rows.
      DATA row TYPE ty_row.
      CLEAR row.
      LOOP AT columns INTO DATA(column).
        ASSIGN COMPONENT column-source_field OF STRUCTURE <record> TO FIELD-SYMBOL(<value>).
        APPEND VALUE #( value = cell_text( <value> ) ) TO row-cells.
      ENDLOOP.
      APPEND row TO result-rows.
    ENDLOOP.
    result-ordered = boolc( sort_sql IS NOT INITIAL ).
    result-evidence_basis = 'AUTHORIZED_DATABASE_SELECT'.
    IF bseg_preview = abap_true.
      result-evidence_basis = 'AUTHORIZED_DOCUMENT_SAMPLE'.
      IF result-rows IS INITIAL.
        result-status = 'SAMPLE_NO_ROWS'.
        result-message = '本次抽取的凭证没有返回 BSEG 行项目。可以带凭证键进一步查询。'.
      ELSE.
        result-status = 'OK'.
        result-message = '按当前客户端的部分会计凭证取样预览。可按公司代码、会计年度和凭证号精确查询。'.
      ENDIF.
    ELSEIF result-rows IS INITIAL.
      result-status = 'NO_ROWS'. result-message = '当前授权数据范围内没有命中记录。'.
    ELSE.
      result-status = 'OK'. CLEAR result-message.
    ENDIF.
  ENDMETHOD.

  METHOD read_bseg_preview.
    TYPES: BEGIN OF ty_document,
             bukrs TYPE bkpf-bukrs,
             belnr TYPE bkpf-belnr,
             gjahr TYPE bkpf-gjahr,
           END OF ty_document.
    DATA documents TYPE STANDARD TABLE OF ty_document WITH EMPTY KEY.
    DATA(document_limit) = gc_max_rows + 1.
    " 先取少量会计凭证键，再按 RFBLG 可定位的完整凭证键读取逻辑 BSEG。
    SELECT bukrs belnr gjahr FROM bkpf INTO TABLE documents UP TO document_limit ROWS.
    LOOP AT documents INTO DATA(document).
      DATA(remaining) = fetch - lines( rows ).
      IF remaining <= 0. EXIT. ENDIF.
      SELECT * FROM bseg APPENDING TABLE rows UP TO remaining ROWS
        WHERE bukrs = document-bukrs AND belnr = document-belnr AND gjahr = document-gjahr.
    ENDLOOP.
  ENDMETHOD.

  METHOD read_rows.
    DATA components TYPE cl_abap_structdescr=>component_table.
    DATA cell_type TYPE REF TO cl_abap_datadescr.
    LOOP AT fields INTO DATA(field).
      DATA(pos) = sy-tabix.
      " 普通列保留活动 DDIC 类型，计算列与 SQL DECIMAL(31,scale) 对齐。
      IF field-packed_result = abap_true.
        DATA packed TYPE REF TO data.
        CREATE DATA packed TYPE p LENGTH 16 DECIMALS field-decimals.
        cell_type ?= cl_abap_typedescr=>describe_by_data_ref( packed ).
      ELSE.
        cell_type ?= cl_abap_typedescr=>describe_by_name( |{ field-table_name }-{ field-field_name }| ).
      ENDIF.
      APPEND VALUE #( name = |C{ pos }| type = cell_type ) TO components.
      APPEND VALUE #( name = |N{ pos }| type = cl_abap_elemdescr=>get_c( 1 ) ) TO components.
    ENDLOOP.
    DATA(structure) = cl_abap_structdescr=>create( components ).
    DATA(table) = cl_abap_tabledescr=>create( structure ).
    DATA data_rows TYPE REF TO data.
    CREATE DATA data_rows TYPE HANDLE table.
    DATA query TYPE REF TO cl_sql_prepared_statement.
    CREATE OBJECT query EXPORTING statement = statement.
    " 结果游标与预编译语句分别占用数据库资源。连续取证时两者均须释放。
    TRY.
        LOOP AT bindings INTO DATA(parameter).
          query->set_param( parameter ).
        ENDLOOP.
        DATA(cursor) = query->execute_query( ).
        cursor->set_param_table( data_rows ).
        cursor->next_package( upto = max_rows + 1 ).
        cursor->close( ).
        CLEAR cursor.
      CLEANUP.
        IF cursor IS BOUND.
          TRY. cursor->close( ). CATCH cx_sql_exception. ENDTRY.
        ENDIF.
        TRY. query->close( ). CATCH cx_sql_exception. ENDTRY.
    ENDTRY.
    query->close( ).
    FIELD-SYMBOLS <db_rows> TYPE STANDARD TABLE.
    ASSIGN data_rows->* TO <db_rows>.
    result-more_rows = boolc( lines( <db_rows> ) > max_rows ).
    LOOP AT <db_rows> ASSIGNING FIELD-SYMBOL(<record>) TO max_rows.
      DATA(row) = VALUE ty_row( ).
      DO lines( fields ) TIMES.
        pos = sy-index.
        ASSIGN COMPONENT |N{ pos }| OF STRUCTURE <record> TO FIELD-SYMBOL(<null>).
        IF <null> = 'X'.
          " 数据库 NULL 没有值，避免把 NUMC 等 ABAP 类型的初始值写入回执。
          APPEND VALUE #( is_null = abap_true ) TO row-cells.
        ELSE.
          ASSIGN COMPONENT |C{ pos }| OF STRUCTURE <record> TO FIELD-SYMBOL(<value>).
          APPEND VALUE #( value = cell_text( <value> ) ) TO row-cells.
        ENDIF.
      ENDDO.
      APPEND row TO result-rows.
    ENDLOOP.
  ENDMETHOD.
ENDCLASS.
