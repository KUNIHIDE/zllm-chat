CLASS zcl_ai_tool_read_table_data DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES zif_llm_tool.
    CONSTANTS gc_name TYPE string VALUE 'READ_TABLE_DATA'.
    TYPES: BEGIN OF ty_input,
             mode TYPE string,
             table_name TYPE string,
             max_rows TYPE i,
             object_type TYPE string,
             object_name TYPE string,
             package_name TYPE string,
             line TYPE i,
             column TYPE i,
           END OF ty_input,
           BEGIN OF ty_result_column,
             label TYPE string,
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
           END OF ty_result.
    METHODS execute_user_select IMPORTING sql TYPE string tool_call_id TYPE string
      RETURNING VALUE(result) TYPE zif_llm_tool=>tool_result.
  PRIVATE SECTION.
    CONSTANTS gc_default_rows TYPE i VALUE 50.
    CONSTANTS gc_max_rows TYPE i VALUE 100.
    CONSTANTS gc_default_columns TYPE i VALUE 16.
    CONSTANTS gc_star_columns_per_table TYPE i VALUE 48.
    CONSTANTS gc_require_registration TYPE abap_bool VALUE abap_false.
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
             client_column TYPE fieldname,
             fields TYPE ty_definitions,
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
           END OF ty_field,
           ty_fields TYPE STANDARD TABLE OF ty_field WITH EMPTY KEY,
           ty_bindings TYPE STANDARD TABLE OF REF TO data WITH EMPTY KEY.
    DATA last_result TYPE zif_llm_tool=>tool_result.
    CLASS-METHODS policy_for IMPORTING name TYPE tabname RETURNING VALUE(result) TYPE ty_policy.
    CLASS-METHODS table_access IMPORTING name TYPE tabname RETURNING VALUE(result) TYPE string.
    CLASS-METHODS authority_enabled IMPORTING auth_object TYPE xuobject RETURNING VALUE(result) TYPE abap_bool.
    CLASS-METHODS describe_source IMPORTING name TYPE tabname RETURNING VALUE(result) TYPE ty_source.
    CLASS-METHODS expand_wildcards IMPORTING requested TYPE zcl_ai_table_select=>ty_columns sources TYPE ty_sources
      EXPORTING selections TYPE zcl_ai_table_select=>ty_columns limited TYPE abap_bool error TYPE string.
    CLASS-METHODS resolve_field IMPORTING reference TYPE zcl_ai_table_select=>ty_ref sources TYPE ty_sources
      RETURNING VALUE(field) TYPE ty_field.
    CLASS-METHODS bind_c IMPORTING value TYPE string length TYPE i CHANGING bindings TYPE ty_bindings.
    CLASS-METHODS bind_text_literal IMPORTING value TYPE string max_length TYPE i
      EXPORTING expression TYPE string CHANGING bindings TYPE ty_bindings.
    CLASS-METHODS build_predicates IMPORTING predicates TYPE zcl_ai_table_select=>ty_predicates sources TYPE ty_sources
      join_source TYPE i DEFAULT 0 EXPORTING expression TYPE string CHANGING bindings TYPE ty_bindings.
    CLASS-METHODS execute_plan IMPORTING plan TYPE zcl_ai_table_select=>ty_plan mode TYPE string max_rows TYPE i
      RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS read_rows IMPORTING statement TYPE string fields TYPE ty_fields bindings TYPE ty_bindings max_rows TYPE i
      CHANGING result TYPE ty_result RAISING cx_sql_exception cx_sy_struct_creation cx_sy_table_creation.
    CLASS-METHODS preview IMPORTING input TYPE ty_input RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS source_select IMPORTING input TYPE ty_input RETURNING VALUE(result) TYPE ty_result.
    METHODS receipt IMPORTING data TYPE ty_result tool_call_id TYPE string RETURNING VALUE(result) TYPE zif_llm_tool=>tool_result.
ENDCLASS.

CLASS zcl_ai_tool_read_table_data IMPLEMENTATION.
  METHOD zif_llm_tool~get_tool_details.
    DATA input TYPE ty_input.
    DATA description TYPE zif_llm_tool_parser=>def_description.
    result-name = gc_name.
    result-type = zif_llm_tool=>type_function.
    result-description = `Read authorized data only. PREVIEW shows rows of an active transparent table in the current client. ` &&
      `SOURCE_SELECT reads rows for one previously located active single-table SELECT with literal conditions. ` &&
      `Use READ_DDIC for DDIC definitions and REPLAY_SQL for bound sample diagnostics. The application renders the returned rows.`.
    result-parameters-data_desc ?= cl_abap_typedescr=>describe_by_data( input ).
    description-fieldname = 'mode'.
    description-description = `PREVIEW (or empty) for table rows without a source statement. SOURCE_SELECT for a verified active SELECT at a physical line.`.
    APPEND description TO result-parameters-descriptions.
    description-fieldname = 'table_name'.
    description-description = `For PREVIEW give the exact SAP table name. For SOURCE_SELECT leave empty or give the expected table; the actual source controls the query.`.
    APPEND description TO result-parameters-descriptions.
    description-fieldname = 'max_rows'.
    description-description = `Number of rows requested, from 1 to 100. Use 0 for the default of 50.`.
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
      CASE to_upper( condense( input-mode ) ).
        WHEN '' OR 'PREVIEW'. output = preview( input ).
        WHEN 'SOURCE_SELECT'. output = source_select( input ).
        WHEN OTHERS. output-status = 'INVALID_INPUT'. output-message = '请选择表预览或活动源码查询。'.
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
      output = execute_plan( plan = plan mode = 'SELECT' max_rows = gc_default_rows ).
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
    " 保留既有表的展示字段与排序，恢复登记模式时也使用这份目录。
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

  METHOD authority_enabled.
    DATA flag TYPE usobx_c-okflag.
    DATA found TYPE xuobject.
    SELECT SINGLE objct FROM tobj INTO found WHERE objct = auth_object.
    CHECK sy-subrc = 0.
    SELECT SINGLE objct FROM tobj_off INTO found WHERE objct = auth_object.
    CHECK sy-subrc <> 0.
    IF sy-tcode IS NOT INITIAL.
      SELECT SINGLE okflag FROM usobx_c INTO flag WHERE name = sy-tcode AND type = 'TR' AND object = auth_object.
      IF sy-subrc <> 0 OR flag IS INITIAL OR flag = 'U'.
        SELECT SINGLE okflag FROM usobx INTO flag WHERE name = sy-tcode AND type = 'TR' AND object = auth_object.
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

  METHOD describe_source.
    result-name = name.
    result-status = 'UNSUPPORTED_TABLE'.
    result-message = |只支持能限定当前客户端的活动透明表，表 { name } 不符合要求。|.
    DATA(identifier) = CONV string( name ).
    CHECK identifier IS NOT INITIAL AND identifier CO gc_identifier_chars.
    IF name = 'ZLLM_CHAT_HIST'.
      result-status = 'PROTECTED_TABLE'. result-message = '会话存档只通过本人会话目录访问。'. RETURN.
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
    CHECK class = 'TRANSP' AND ( client_dependent = abap_true OR name = 'T000' ).
    DATA(policy) = policy_for( name ).
    IF gc_require_registration = abap_true AND policy-fields IS INITIAL.
      result-status = 'TABLE_NOT_ENABLED'. result-message = |当前数据查询目录未开放表 { name }。|. RETURN.
    ENDIF.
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
      ENDIF.
      IF field_name IS INITIAL OR field_name CN gc_identifier_chars OR field-leng < 1 OR field-leng > 256
        OR ( field-datatype <> 'CHAR' AND field-datatype <> 'NUMC' AND field-datatype <> 'DATS'
          AND field-datatype <> 'TIMS' AND field-datatype <> 'LANG' AND field-datatype <> 'CUKY'
          AND field-datatype <> 'UNIT' AND field_name <> result-client_column ).
        IF field-keyflag = abap_true. all_keys_supported = abap_false. ENDIF.
        CONTINUE.
      ENDIF.
      CHECK ( gc_require_registration = abap_false AND name <> 'T000' )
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
      IF selection-ref-field_name <> '*'.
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

  METHOD resolve_field.
    LOOP AT sources INTO DATA(source).
      DATA(index) = sy-tabix.
      CHECK reference-qualifier IS INITIAL OR reference-qualifier = source-alias.
      READ TABLE source-fields WITH KEY fieldname = reference-field_name INTO DATA(definition).
      CHECK sy-subrc = 0.
      IF field-source_index > 0. CLEAR field. RETURN. ENDIF.
      field = VALUE #( expression = |{ source-sql_alias }."{ definition-fieldname }"| source_index = index
        table_name = source-name field_name = definition-fieldname length = definition-leng ).
    ENDLOOP.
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

  METHOD build_predicates.
    CLEAR expression.
    DATA conditions TYPE string_table.
    DATA connected TYPE abap_bool.
    LOOP AT predicates INTO DATA(predicate).
      DATA(lhs) = resolve_field( reference = predicate-lhs sources = sources ).
      IF lhs-source_index = 0. RETURN. ENDIF.
      DATA(operation) = predicate-operator.
      IF operation = 'IS_NULL' OR operation = 'IS_NOT_NULL'.
        IF join_source > 0 OR predicate-rhs_kind IS NOT INITIAL. RETURN. ENDIF.
        DATA(null_test) = COND string( WHEN operation = 'IS_NULL' THEN `IS NULL` ELSE `IS NOT NULL` ).
        APPEND |{ lhs-expression } { null_test }| TO conditions.
        CONTINUE.
      ENDIF.
      IF operation = 'IN'.
        IF join_source > 0 OR predicate-literal_values IS INITIAL. RETURN. ENDIF.
        DATA values_sql TYPE string_table.
        CLEAR values_sql.
        LOOP AT predicate-literal_values INTO DATA(value).
          bind_text_literal( EXPORTING value = value max_length = lhs-length
            IMPORTING expression = DATA(value_sql) CHANGING bindings = bindings ).
          IF value_sql IS INITIAL. RETURN. ENDIF.
          APPEND value_sql TO values_sql.
        ENDLOOP.
        APPEND |{ lhs-expression } IN ({ concat_lines_of( table = values_sql sep = `, ` ) })| TO conditions.
        CONTINUE.
      ENDIF.
      CASE operation.
        WHEN '=' OR '<>' OR '<' OR '<=' OR '>' OR '>='.
        WHEN OTHERS. RETURN.
      ENDCASE.
      DATA rhs_sql TYPE string.
      CLEAR rhs_sql.
      CASE predicate-rhs_kind.
        WHEN 'COLUMN'.
          DATA(rhs) = resolve_field( reference = predicate-rhs sources = sources ).
          IF rhs-source_index = 0. RETURN. ENDIF.
          rhs_sql = rhs-expression.
          IF join_source > 0 AND operation = '=' AND lhs-source_index <> rhs-source_index
            AND ( lhs-source_index = join_source OR rhs-source_index = join_source ). connected = abap_true. ENDIF.
        WHEN 'LITERAL'.
          IF predicate-literal-kind <> 'STRING'. RETURN. ENDIF.
          bind_text_literal( EXPORTING value = predicate-literal-value max_length = lhs-length
            IMPORTING expression = rhs_sql CHANGING bindings = bindings ).
          IF rhs_sql IS INITIAL. RETURN. ENDIF.
        WHEN OTHERS. RETURN.
      ENDCASE.
      APPEND |{ lhs-expression } { operation } { rhs_sql }| TO conditions.
    ENDLOOP.
    IF join_source > 0 AND connected = abap_false. RETURN. ENDIF.
    expression = concat_lines_of( table = conditions sep = ` AND ` ).
  ENDMETHOD.

  METHOD execute_plan.
    result = VALUE #( mode = mode client = sy-mandt max_rows = max_rows ).
    IF sy-dbsys <> 'ORACLE' AND sy-dbsys <> 'HDB'.
      result-status = 'UNSUPPORTED_DATABASE'. result-message = '当前数据库尚未验证此数据查询执行器。'. RETURN.
    ENDIF.
    DATA sources TYPE ty_sources.
    DATA columns TYPE ty_result_columns.
    DATA fields TYPE ty_fields.
    DATA bindings TYPE ty_bindings.
    DATA tables_sql TYPE string.
    DATA where_sql TYPE string_table.
    DATA order_sql TYPE string_table.
    DATA projected TYPE string_table.
    result-status = 'UNSUPPORTED_SQL'.
    result-message = '列引用、关联条件或比较值无法规划，请用受支持的活动 DDIC 字符列和带引号的文本条件。'.
    TRY.
        LOOP AT plan-sources INTO DATA(requested).
          DATA(source_index) = sy-tabix.
          DATA(source) = describe_source( requested-table_name ).
          IF source-status <> 'OK'.
            result-status = source-status. result-message = source-message. RETURN.
          ENDIF.
          DATA(access) = table_access( requested-table_name ).
          CASE access.
            WHEN 'OK'.
            WHEN 'NO_AUTHORITY'.
              result-status = access. result-message = '当前 SAP 账号没有查询所需的表数据显示权限。'. RETURN.
            WHEN 'ROW_SCOPE_UNSUPPORTED'.
              result-status = access. result-message = '查询涉及按组织条件限制的表，当前无法在 SQL 中安全应用该限制。'. RETURN.
            WHEN OTHERS.
              result-status = access. result-message = '无法确认全部表的数据授权检查处于有效状态。'. RETURN.
          ENDCASE.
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
            join_source = source_index IMPORTING expression = DATA(on_sql) CHANGING bindings = bindings ).
          IF on_sql IS INITIAL. RETURN. ENDIF.
          tables_sql = |{ tables_sql } { requested-join_type } JOIN "{ source-name }" { source-sql_alias } ON { client_sql }{ on_sql }|.
        ENDLOOP.
        IF sources IS INITIAL. RETURN. ENDIF.
        DATA(base) = sources[ 1 ].
        DATA(selections) = plan-columns.
        DATA(ordering) = plan-ordering.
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
        DATA(expanded) = boolc( line_exists( selections[ ref-field_name = '*' ] ) ).
        DATA projection_limited TYPE abap_bool.
        IF expanded = abap_true.
          DATA(requested_columns) = selections.
          CLEAR selections.
          expand_wildcards( EXPORTING requested = requested_columns sources = sources
            IMPORTING selections = selections limited = projection_limited error = DATA(projection_error) ).
          IF projection_error IS NOT INITIAL. result-message = projection_error. RETURN. ENDIF.
        ENDIF.
        IF selections IS INITIAL. RETURN. ENDIF.
        APPEND |{ base-sql_alias }."{ base-client_column }" = ?| TO where_sql.
        bind_c( EXPORTING value = CONV #( sy-mandt ) length = 3 CHANGING bindings = bindings ).
        IF plan-filters IS NOT INITIAL.
          build_predicates( EXPORTING predicates = plan-filters sources = sources
            IMPORTING expression = DATA(filters) CHANGING bindings = bindings ).
          IF filters IS INITIAL. RETURN. ENDIF.
          APPEND filters TO where_sql.
        ENDIF.
        LOOP AT selections INTO DATA(selection).
          DATA(position) = sy-tabix.
          DATA(column) = resolve_field( reference = selection-ref sources = sources ).
          IF column-source_index = 0. RETURN. ENDIF.
          APPEND column TO fields.
          APPEND VALUE #( label = COND #( WHEN selection-alias IS INITIAL THEN column-field_name ELSE selection-alias ) ) TO columns.
          APPEND |{ column-expression } AS C{ position }| TO projected.
          APPEND |CASE WHEN { column-expression } IS NULL THEN 'X' ELSE ' ' END AS N{ position }| TO projected.
        ENDLOOP.
        LOOP AT ordering INTO DATA(sort_col).
          DATA order_field TYPE ty_field.
          CLEAR order_field.
          IF sort_col-ref-qualifier IS INITIAL.
            LOOP AT selections INTO selection WHERE alias = sort_col-ref-field_name.
              IF order_field-source_index > 0. RETURN. ENDIF.
              order_field = fields[ sy-tabix ].
            ENDLOOP.
          ENDIF.
          IF order_field-source_index = 0. order_field = resolve_field( reference = sort_col-ref sources = sources ). ENDIF.
          IF order_field-source_index = 0. RETURN. ENDIF.
          APPEND |{ order_field-expression } { COND string( WHEN sort_col-descending = abap_true THEN 'DESC' ELSE 'ASC' ) }| TO order_sql.
        ENDLOOP.
        DATA(statement) = |SELECT { concat_lines_of( table = projected sep = ', ' ) } FROM { tables_sql }|.
        IF where_sql IS NOT INITIAL. statement = |{ statement } WHERE { concat_lines_of( table = where_sql sep = ` AND ` ) }|. ENDIF.
        IF order_sql IS NOT INITIAL. statement = |{ statement } ORDER BY { concat_lines_of( table = order_sql sep = ', ' ) }|. ENDIF.
        DATA(fetch) = max_rows + 1.
        IF sy-dbsys = 'HDB'.
          statement = |{ statement } LIMIT { fetch }|.
        ELSE.
          statement = |SELECT * FROM ({ statement }) WHERE ROWNUM <= { fetch }|.
        ENDIF.
        result-columns = columns.
        read_rows( EXPORTING statement = statement fields = fields bindings = bindings max_rows = max_rows CHANGING result = result ).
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
        result-ordered = boolc( order_sql IS NOT INITIAL ).
        result-evidence_basis = 'AUTHORIZED_DATABASE_SELECT'.
        IF result-rows IS INITIAL.
          result-status = 'NO_ROWS'. result-message = '当前授权数据范围内没有命中记录。'.
        ELSE.
          result-status = 'OK'. CLEAR result-message.
        ENDIF.
      CATCH cx_root.
        CLEAR: result-columns, result-rows, result-more_rows.
        result-status = 'EXECUTION_ERROR'. result-message = '数据查询未能完成，请检查目标系统的表定义与查询环境。'.
    ENDTRY.
  ENDMETHOD.

  METHOD read_rows.
    DATA components TYPE cl_abap_structdescr=>component_table.
    DATA cell_type TYPE REF TO cl_abap_datadescr.
    LOOP AT fields INTO DATA(field).
      DATA(pos) = sy-tabix.
      " 与 SQL Explorer 的列类型构造一致，实际数据字段保留活动 DDIC 类型。
      cell_type ?= cl_abap_typedescr=>describe_by_name( |{ field-table_name }-{ field-field_name }| ).
      APPEND VALUE #( name = |C{ pos }| type = cell_type ) TO components.
      APPEND VALUE #( name = |N{ pos }| type = cl_abap_elemdescr=>get_c( 1 ) ) TO components.
    ENDLOOP.
    DATA(structure) = cl_abap_structdescr=>create( components ).
    DATA(table) = cl_abap_tabledescr=>create( structure ).
    DATA data_rows TYPE REF TO data.
    CREATE DATA data_rows TYPE HANDLE table.
    DATA query TYPE REF TO cl_sql_prepared_statement.
    CREATE OBJECT query EXPORTING statement = statement.
    LOOP AT bindings INTO DATA(parameter).
      query->set_param( parameter ).
    ENDLOOP.
    DATA(cursor) = query->execute_query( ).
    TRY.
        cursor->set_param_table( data_rows ).
        cursor->next_package( upto = max_rows + 1 ).
        cursor->close( ).
      CATCH cx_sql_exception INTO DATA(error).
        TRY. cursor->close( ). CATCH cx_sql_exception. ENDTRY.
        RAISE EXCEPTION error.
    ENDTRY.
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
          APPEND VALUE #( value = CONV string( <value> ) ) TO row-cells.
        ENDIF.
      ENDDO.
      APPEND row TO result-rows.
    ENDLOOP.
  ENDMETHOD.
ENDCLASS.
