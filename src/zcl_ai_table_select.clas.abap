CLASS zcl_ai_table_select DEFINITION PUBLIC FINAL CREATE PRIVATE.
  PUBLIC SECTION.
    TYPES: BEGIN OF ty_ref,
             qualifier TYPE string,
             field_name TYPE fieldname,
           END OF ty_ref,
           BEGIN OF ty_literal,
             kind TYPE string,
             value TYPE string,
           END OF ty_literal,
           BEGIN OF ty_predicate,
             lhs TYPE ty_ref,
             operator TYPE string,
             rhs_kind TYPE string,
             rhs TYPE ty_ref,
             literal TYPE ty_literal,
             literal_values TYPE string_table,
           END OF ty_predicate,
           ty_predicates TYPE STANDARD TABLE OF ty_predicate WITH EMPTY KEY,
           BEGIN OF ty_source,
             table_name TYPE tabname,
             alias TYPE string,
             join_type TYPE string,
             on_predicates TYPE ty_predicates,
           END OF ty_source,
           ty_sources TYPE STANDARD TABLE OF ty_source WITH EMPTY KEY,
           BEGIN OF ty_column,
             ref TYPE ty_ref,
             alias TYPE string,
           END OF ty_column,
           ty_columns TYPE STANDARD TABLE OF ty_column WITH EMPTY KEY,
           BEGIN OF ty_order,
             ref TYPE ty_ref,
             descending TYPE abap_bool,
           END OF ty_order,
           ty_ordering TYPE STANDARD TABLE OF ty_order WITH EMPTY KEY,
           BEGIN OF ty_plan,
             status TYPE string,
             error TYPE string,
             sources TYPE ty_sources,
             columns TYPE ty_columns,
             star_projection TYPE abap_bool,
             filters TYPE ty_predicates,
             ordering TYPE ty_ordering,
           END OF ty_plan.
    CLASS-METHODS parse IMPORTING sql TYPE string RETURNING VALUE(result) TYPE ty_plan.
    CLASS-METHODS parse_source_select IMPORTING sql TYPE string RETURNING VALUE(result) TYPE ty_plan.
    CLASS-METHODS extract_user_sql IMPORTING user_text TYPE string RETURNING VALUE(result) TYPE string.

  PRIVATE SECTION.
    TYPES: BEGIN OF ty_token,
             kind TYPE string,
             text TYPE string,
           END OF ty_token.
    CONSTANTS gc_letters TYPE string VALUE 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz_'.
    CONSTANTS gc_digits TYPE string VALUE '0123456789'.
    CONSTANTS gc_ident TYPE string VALUE 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz_0123456789'.
    CONSTANTS gc_max_text TYPE i VALUE 8192.
    CONSTANTS gc_max_tokens TYPE i VALUE 300.
    CONSTANTS gc_max_sources TYPE i VALUE 3.
    CONSTANTS gc_max_columns TYPE i VALUE 16.
    CONSTANTS gc_max_conditions TYPE i VALUE 12.
    CONSTANTS gc_max_in_values TYPE i VALUE 50.
    CONSTANTS gc_max_sort TYPE i VALUE 8.
    DATA tokens TYPE STANDARD TABLE OF ty_token WITH EMPTY KEY.
    DATA position TYPE i VALUE 1.
    DATA failure_status TYPE string.
    DATA failure_text TYPE string.
    DATA source_select TYPE abap_bool.

    METHODS tokenize IMPORTING sql TYPE string.
    METHODS read_quoted IMPORTING sql TYPE string EXPORTING result TYPE string CHANGING offset TYPE i.
    METHODS read_number IMPORTING sql TYPE string EXPORTING result TYPE string CHANGING offset TYPE i.
    METHODS read_query RETURNING VALUE(result) TYPE ty_plan.
    METHODS read_source_query RETURNING VALUE(result) TYPE ty_plan.
    METHODS read_destination.
    METHODS require_end.
    METHODS read_columns RETURNING VALUE(result) TYPE ty_columns.
    METHODS has_abap_ref IMPORTING token_index TYPE i RETURNING VALUE(result) TYPE abap_bool.
    METHODS read_sources RETURNING VALUE(result) TYPE ty_sources.
    METHODS read_predicates IMPORTING in_join TYPE abap_bool RETURNING VALUE(result) TYPE ty_predicates.
    METHODS read_predicate IMPORTING in_join TYPE abap_bool RETURNING VALUE(result) TYPE ty_predicate.
    METHODS read_in_values RETURNING VALUE(result) TYPE string_table.
    METHODS read_ordering RETURNING VALUE(result) TYPE ty_ordering.
    METHODS read_ref IMPORTING allow_wildcard TYPE abap_bool DEFAULT abap_false RETURNING VALUE(result) TYPE ty_ref.
    METHODS read_alias RETURNING VALUE(result) TYPE string.
    METHODS take_name RETURNING VALUE(result) TYPE string.
    METHODS is_name IMPORTING token TYPE ty_token RETURNING VALUE(result) TYPE abap_bool.
    METHODS peek RETURNING VALUE(result) TYPE ty_token.
    METHODS accept IMPORTING word TYPE string RETURNING VALUE(result) TYPE abap_bool.
    METHODS expect IMPORTING word TYPE string.
    METHODS set_error IMPORTING text TYPE string status TYPE string DEFAULT 'INVALID_SQL'.
    CLASS-METHODS parse_text IMPORTING sql TYPE string is_source TYPE abap_bool RETURNING VALUE(result) TYPE ty_plan.
    CLASS-METHODS has_select_prefix IMPORTING text TYPE string RETURNING VALUE(result) TYPE abap_bool.
ENDCLASS.

CLASS zcl_ai_table_select IMPLEMENTATION.
  METHOD parse.
    result = parse_text( sql = sql is_source = abap_false ).
  ENDMETHOD.

  METHOD parse_source_select.
    result = parse_text( sql = sql is_source = abap_true ).
  ENDMETHOD.

  METHOD parse_text.
    DATA(parser) = NEW zcl_ai_table_select( ).
    parser->source_select = is_source.
    parser->tokenize( sql ).
    IF parser->failure_status IS INITIAL.
      result = parser->read_query( ).
    ENDIF.
    IF parser->failure_status IS NOT INITIAL.
      CLEAR result.
      result-status = parser->failure_status.
      result-error = parser->failure_text.
    ELSE.
      result-status = 'OK'.
    ENDIF.
  ENDMETHOD.

  METHOD extract_user_sql.
    " 只提取整条用户输入中的 SQL，保留查询字符，尤其是引号内的值。
    DATA(input) = user_text.
    DATA prefix_start TYPE i.
    DATA prefix_length TYPE i.
    FIND REGEX '^[[:space:]]*执行[[:blank:]]*SQL[[:blank:]]*[:：]' IN input IGNORING CASE
      MATCH OFFSET prefix_start MATCH LENGTH prefix_length.
    IF sy-subrc = 0 AND prefix_start = 0.
      input = input+prefix_length.
    ENDIF.
    IF has_select_prefix( input ) = abap_true.
      result = input.
      RETURN.
    ENDIF.

    DATA start TYPE i.
    DATA opening_end TYPE i.
    DATA closing_start TYPE i.
    DATA closing_length TYPE i.
    FIND REGEX '[^[:space:]]' IN input MATCH OFFSET start.
    CHECK sy-subrc = 0.
    DATA(block) = input+start.
    FIND FIRST OCCURRENCE OF cl_abap_char_utilities=>newline IN block MATCH OFFSET opening_end.
    CHECK sy-subrc = 0.
    FIND REGEX '^```(SQL)?[[:space:]]*$' IN block(opening_end) IGNORING CASE.
    CHECK sy-subrc = 0.
    ADD 1 TO opening_end.
    DATA(contents) = block+opening_end.
    DATA(fence_pattern) = cl_abap_char_utilities=>newline && '[[:blank:]]*```'.
    DATA(closing_pattern) = fence_pattern && '[[:space:]]*$'.
    FIND REGEX closing_pattern IN contents MATCH OFFSET closing_start MATCH LENGTH closing_length.
    CHECK sy-subrc = 0 AND closing_start + closing_length = strlen( contents ).
    ADD 1 TO closing_start.
    DATA(raw_sql) = contents(closing_start).
    FIND REGEX fence_pattern IN raw_sql.
    CHECK sy-subrc <> 0.
    IF has_select_prefix( raw_sql ) = abap_true.
      result = raw_sql.
    ENDIF.
  ENDMETHOD.

  METHOD has_select_prefix.
    DATA start TYPE i.
    DATA matched TYPE i.
    FIND REGEX '[^[:space:]]' IN text MATCH OFFSET start.
    CHECK sy-subrc = 0.
    " POSIX 的行首锚点也可能匹配后续行，必须核对实际偏移。
    DATA(contents) = text+start.
    FIND REGEX '^SELECT([[:space:]]|$)' IN contents IGNORING CASE MATCH OFFSET matched.
    result = boolc( sy-subrc = 0 AND matched = 0 ).
  ENDMETHOD.

  METHOD tokenize.
    DATA offset TYPE i.
    DATA start TYPE i.
    DATA span TYPE i.
    DATA token TYPE ty_token.
    DATA ch TYPE c LENGTH 1.
    DATA cr TYPE c LENGTH 1.
    DATA(size) = strlen( sql ).
    cr = cl_abap_char_utilities=>cr_lf.
    IF size > gc_max_text.
      set_error( text = 'SQL exceeds the maximum text length.' status = 'LIMIT_EXCEEDED' ).
      RETURN.
    ENDIF.

    WHILE offset < size.
      " 字符串中的一个空格与 C 型空格比较时语义不同，扫描统一使用单字符类型。
      ch = sql+offset(1).
      IF ch = space OR ch = cl_abap_char_utilities=>newline OR ch = cr OR ch = cl_abap_char_utilities=>horizontal_tab.
        ADD 1 TO offset.
        CONTINUE.
      ENDIF.
      IF lines( tokens ) >= gc_max_tokens.
        set_error( text = 'SQL exceeds the token limit.' status = 'LIMIT_EXCEEDED' ).
        RETURN.
      ENDIF.
      CLEAR token.
      IF ch CO gc_letters.
        start = offset.
        WHILE offset < size AND sql+offset(1) CO gc_ident.
          ADD 1 TO offset.
        ENDWHILE.
        span = offset - start.
        IF span > 30.
          set_error( text = 'SQL identifiers are limited to 30 characters.' status = 'LIMIT_EXCEEDED' ).
          RETURN.
        ENDIF.
        token-kind = 'WORD'.
        token-text = to_upper( sql+start(span) ).
      ELSEIF ch = ''''.
        token-kind = 'STRING'.
        read_quoted( EXPORTING sql = sql IMPORTING result = token-text CHANGING offset = offset ).
      ELSEIF ch CO gc_digits OR ch = '+' OR ch = '-'.
        token-kind = 'NUMBER'.
        read_number( EXPORTING sql = sql IMPORTING result = token-text CHANGING offset = offset ).
      ELSEIF ch CA ',.~;=<>*()'.
        token-kind = 'SYMBOL'.
        token-text = ch.
        ADD 1 TO offset.
        IF offset < size AND ( ( ch = '<' AND sql+offset(1) = '>' ) OR
                               ( ( ch = '<' OR ch = '>' ) AND sql+offset(1) = '=' ) ).
          token-text = token-text && sql+offset(1).
          ADD 1 TO offset.
        ENDIF.
      ELSE.
        set_error( text = 'SQL contains an unsupported character.' status = 'UNSUPPORTED_SQL' ).
      ENDIF.
      IF failure_status IS NOT INITIAL.
        RETURN.
      ENDIF.
      APPEND token TO tokens.
    ENDWHILE.
  ENDMETHOD.

  METHOD read_quoted.
    DATA(size) = strlen( sql ).
    ADD 1 TO offset.
    WHILE offset < size.
      DATA(ch) = sql+offset(1).
      ADD 1 TO offset.
      IF ch = ''''.
        IF offset >= size OR sql+offset(1) <> ''''.
          FIND REGEX '[[:cntrl:]]' IN result.
          IF sy-subrc = 0.
            set_error( text = 'Control characters in SQL literals are unsupported.' status = 'UNSUPPORTED_SQL' ).
          ENDIF.
          RETURN.
        ENDIF.
        ADD 1 TO offset.
      ENDIF.
      CONCATENATE result ch INTO result RESPECTING BLANKS.
      IF strlen( result ) > 512.
        set_error( text = 'A string literal exceeds the maximum length.' status = 'LIMIT_EXCEEDED' ).
        RETURN.
      ENDIF.
    ENDWHILE.
    set_error( text = 'A quoted literal is unterminated.' ).
  ENDMETHOD.

  METHOD read_number.
    DATA(start) = offset.
    DATA(size) = strlen( sql ).
    IF sql+offset(1) = '+' OR sql+offset(1) = '-'.
      ADD 1 TO offset.
    ENDIF.
    DATA(digit_start) = offset.
    WHILE offset < size AND sql+offset(1) CO gc_digits.
      ADD 1 TO offset.
    ENDWHILE.
    IF offset = digit_start.
      set_error( text = 'Expected a numeric literal after its sign.' status = 'UNSUPPORTED_SQL' ).
      RETURN.
    ENDIF.
    DATA(decimal_digit) = offset + 1.
    IF decimal_digit < size AND sql+offset(1) = '.' AND sql+decimal_digit(1) CO gc_digits.
      ADD 1 TO offset.
      WHILE offset < size AND sql+offset(1) CO gc_digits.
        ADD 1 TO offset.
      ENDWHILE.
    ENDIF.
    DATA(span) = offset - start.
    IF span > 40.
      set_error( text = 'A numeric literal exceeds the maximum length.' status = 'LIMIT_EXCEEDED' ).
      RETURN.
    ENDIF.
    result = sql+start(span).
  ENDMETHOD.

  METHOD read_query.
    expect( 'SELECT' ).
    CHECK failure_status IS INITIAL.
    IF source_select = abap_true.
      result = read_source_query( ).
      RETURN.
    ENDIF.
    result-star_projection = accept( '*' ).
    IF result-star_projection = abap_false.
      result-columns = read_columns( ).
    ENDIF.
    CHECK failure_status IS INITIAL.
    expect( 'FROM' ).
    CHECK failure_status IS INITIAL.
    result-sources = read_sources( ).
    CHECK failure_status IS INITIAL.
    IF accept( 'WHERE' ) = abap_true.
      result-filters = read_predicates( abap_false ).
    ENDIF.
    CHECK failure_status IS INITIAL.
    IF accept( 'ORDER' ) = abap_true.
      expect( 'BY' ).
      CHECK failure_status IS INITIAL.
      result-ordering = read_ordering( ).
    ENDIF.
    CHECK failure_status IS INITIAL.
    accept( ';' ).
    require_end( ).
  ENDMETHOD.

  METHOD read_source_query.
    " 仅解析已核实源码中的一个静态 SELECT。接收目标只作语法校验。
    IF accept( 'SINGLE' ) = abap_true.
      set_error( text = 'SELECT SINGLE is outside the source SELECT grammar.' status = 'UNSUPPORTED_SQL' ).
      RETURN.
    ENDIF.
    result-star_projection = accept( '*' ).
    IF result-star_projection = abap_false.
      result-columns = read_columns( ).
    ENDIF.
    CHECK failure_status IS INITIAL.
    DATA(into_first) = accept( 'INTO' ).
    IF into_first = abap_true. read_destination( ). ENDIF.
    expect( 'FROM' ).
    CHECK failure_status IS INITIAL.
    DATA(source) = VALUE ty_source( table_name = take_name( ) join_type = 'BASE' ).
    IF accept( 'AS' ) = abap_true. source-alias = take_name( ). ENDIF.
    IF into_first = abap_false.
      expect( 'INTO' ).
      read_destination( ).
    ENDIF.
    expect( 'WHERE' ).
    CHECK failure_status IS INITIAL.
    APPEND source TO result-sources.
    result-filters = read_predicates( abap_false ).
    CHECK failure_status IS INITIAL.
    READ TABLE result-filters WITH KEY rhs_kind = 'LITERAL' TRANSPORTING NO FIELDS.
    IF sy-subrc <> 0.
      set_error( text = 'A source SELECT needs at least one literal WHERE comparison.' status = 'UNSUPPORTED_SQL' ).
      RETURN.
    ENDIF.
    expect( '.' ).
    require_end( ).
  ENDMETHOD.

  METHOD read_destination.
    IF accept( 'CORRESPONDING' ) = abap_true.
      expect( 'FIELDS' ).
      expect( 'OF' ).
    ENDIF.
    expect( 'TABLE' ).
    IF failure_status IS INITIAL. take_name( ). ENDIF.
  ENDMETHOD.

  METHOD require_end.
    CHECK failure_status IS INITIAL.
    DATA(next) = peek( ).
    IF next-kind IS NOT INITIAL.
      set_error( text = 'Unexpected input after the supported query clauses.' status = 'UNSUPPORTED_SQL' ).
    ENDIF.
  ENDMETHOD.

  METHOD read_columns.
    DATA column TYPE ty_column.
    DATA classic_abap TYPE abap_bool.
    DATA separator TYPE string.
    classic_abap = boolc( source_select = abap_false AND has_abap_ref( position ) = abap_true
      AND has_abap_ref( position + 3 ) = abap_true ).
    DO.
      IF lines( result ) >= gc_max_columns.
        set_error( text = 'The projection exceeds the column limit.' status = 'LIMIT_EXCEEDED' ).
        RETURN.
      ENDIF.
      IF classic_abap = abap_true AND has_abap_ref( position ) = abap_false.
        set_error( text = 'Space-separated SQL columns must each use alias~field without an output alias.'
          status = 'UNSUPPORTED_SQL' ).
        RETURN.
      ENDIF.
      CLEAR column.
      column-ref = read_ref( allow_wildcard = boolc( source_select = abap_false ) ).
      IF source_select = abap_true.
        IF accept( 'AS' ) = abap_true. column-alias = take_name( ). ENDIF.
      ELSEIF classic_abap = abap_false AND column-ref-field_name <> '*'.
        column-alias = read_alias( ).
      ENDIF.
      IF failure_status IS NOT INITIAL.
        RETURN.
      ENDIF.
      APPEND column TO result.
      IF source_select = abap_false AND classic_abap = abap_false.
        IF accept( ',' ) = abap_false. EXIT. ENDIF.
        CONTINUE.
      ENDIF.
      DATA(next) = peek( ).
      IF next-kind = 'WORD' AND ( next-text = 'FROM' OR ( source_select = abap_true AND next-text = 'INTO' ) ).
        EXIT.
      ENDIF.
      IF source_select = abap_true.
        DATA(next_separator) = COND string( WHEN accept( ',' ) = abap_true THEN 'COMMA' ELSE 'SPACE' ).
        IF separator IS NOT INITIAL AND separator <> next_separator.
          set_error( text = 'Do not mix comma-separated and space-separated source columns.' status = 'UNSUPPORTED_SQL' ).
          RETURN.
        ENDIF.
        separator = next_separator.
      ENDIF.
    ENDDO.
  ENDMETHOD.

  METHOD has_abap_ref.
    DATA(separator_index) = token_index + 1.
    DATA(field_index) = token_index + 2.
    READ TABLE tokens INDEX token_index INTO DATA(qualifier).
    CHECK sy-subrc = 0 AND is_name( qualifier ) = abap_true.
    READ TABLE tokens INDEX separator_index INTO DATA(separator).
    CHECK sy-subrc = 0 AND separator-kind = 'SYMBOL' AND separator-text = '~'.
    READ TABLE tokens INDEX field_index INTO DATA(field_token).
    result = boolc( sy-subrc = 0 AND ( is_name( field_token ) = abap_true
      OR ( field_token-kind = 'SYMBOL' AND field_token-text = '*' ) ) ).
  ENDMETHOD.

  METHOD read_sources.
    DATA source TYPE ty_source.
    source-join_type = 'BASE'.
    DO.
      IF lines( result ) >= gc_max_sources.
        set_error( text = 'The query exceeds the table limit.' status = 'LIMIT_EXCEEDED' ).
        RETURN.
      ENDIF.
      source-table_name = take_name( ).
      source-alias = read_alias( ).
      IF failure_status IS NOT INITIAL.
        RETURN.
      ENDIF.
      IF source-join_type <> 'BASE'.
        expect( 'ON' ).
        IF failure_status IS NOT INITIAL.
          RETURN.
        ENDIF.
        source-on_predicates = read_predicates( abap_true ).
        IF failure_status IS NOT INITIAL.
          RETURN.
        ENDIF.
        READ TABLE source-on_predicates TRANSPORTING NO FIELDS WITH KEY rhs_kind = 'COLUMN'.
        IF sy-subrc <> 0.
          set_error( text = 'JOIN ON requires at least one column-to-column equality.' status = 'UNSUPPORTED_SQL' ).
          RETURN.
        ENDIF.
      ENDIF.
      APPEND source TO result.
      CLEAR source.
      IF accept( 'INNER' ) = abap_true.
        expect( 'JOIN' ).
        source-join_type = 'INNER'.
      ELSEIF accept( 'JOIN' ) = abap_true.
        source-join_type = 'INNER'.
      ELSEIF accept( 'LEFT' ) = abap_true.
        accept( 'OUTER' ).
        expect( 'JOIN' ).
        source-join_type = 'LEFT'.
      ELSE.
        EXIT.
      ENDIF.
      IF failure_status IS NOT INITIAL.
        RETURN.
      ENDIF.
    ENDDO.
  ENDMETHOD.

  METHOD read_predicates.
    DO.
      IF lines( result ) >= gc_max_conditions.
        set_error( text = 'A clause exceeds the predicate limit.' status = 'LIMIT_EXCEEDED' ).
        RETURN.
      ENDIF.
      DATA(predicate) = read_predicate( in_join ).
      IF failure_status IS NOT INITIAL.
        RETURN.
      ENDIF.
      APPEND predicate TO result.
      IF accept( 'AND' ) = abap_false.
        EXIT.
      ENDIF.
    ENDDO.
  ENDMETHOD.

  METHOD read_predicate.
    result-lhs = read_ref( ).
    CHECK failure_status IS INITIAL.
    IF in_join = abap_true.
      expect( '=' ).
      result-operator = '='.
    ELSEIF accept( 'IS' ) = abap_true.
      result-operator = COND #( WHEN accept( 'NOT' ) = abap_true THEN 'IS_NOT_NULL' ELSE 'IS_NULL' ).
      expect( 'NULL' ).
      RETURN.
    ELSEIF source_select = abap_false AND accept( 'IN' ) = abap_true.
      result-operator = 'IN'.
      result-literal_values = read_in_values( ).
      RETURN.
    ELSE.
      DATA(comparison) = peek( ).
      IF source_select = abap_true AND comparison-kind = 'WORD'.
        CASE comparison-text.
          WHEN 'EQ'. comparison-text = '='.
          WHEN 'NE'. comparison-text = '<>'.
          WHEN 'LT'. comparison-text = '<'.
          WHEN 'LE'. comparison-text = '<='.
          WHEN 'GT'. comparison-text = '>'.
          WHEN 'GE'. comparison-text = '>='.
        ENDCASE.
        comparison-kind = 'SYMBOL'.
      ENDIF.
      IF comparison-kind <> 'SYMBOL'.
        set_error( text = 'Expected a comparison operator, IN list or IS NULL.' ).
        RETURN.
      ENDIF.
      CASE comparison-text.
        WHEN '=' OR '<>' OR '<' OR '<=' OR '>' OR '>='.
          result-operator = comparison-text.
          ADD 1 TO position.
        WHEN OTHERS.
          set_error( text = 'Unsupported comparison operator.' status = 'UNSUPPORTED_SQL' ).
          RETURN.
      ENDCASE.
    ENDIF.
    CHECK failure_status IS INITIAL.
    DATA(token) = peek( ).
    IF token-kind = 'STRING' OR token-kind = 'NUMBER'.
      result-rhs_kind = 'LITERAL'.
      result-literal-kind = token-kind.
      result-literal-value = token-text.
      ADD 1 TO position.
    ELSEIF in_join = abap_true.
      result-rhs_kind = 'COLUMN'.
      result-rhs = read_ref( ).
    ELSE.
      set_error( text = 'WHERE comparisons require a quoted string or a numeric literal.' status = 'UNSUPPORTED_SQL' ).
    ENDIF.
  ENDMETHOD.

  METHOD read_in_values.
    expect( '(' ).
    CHECK failure_status IS INITIAL.
    DO.
      IF lines( result ) >= gc_max_in_values.
        set_error( text = 'An IN list may contain at most 50 values.' status = 'LIMIT_EXCEEDED' ).
        RETURN.
      ENDIF.
      DATA(token) = peek( ).
      IF token-kind <> 'STRING'.
        set_error( text = 'IN lists require one or more single-quoted text values.' status = 'UNSUPPORTED_SQL' ).
        RETURN.
      ENDIF.
      APPEND token-text TO result.
      ADD 1 TO position.
      IF accept( ',' ) = abap_false. EXIT. ENDIF.
    ENDDO.
    expect( ')' ).
  ENDMETHOD.

  METHOD read_ordering.
    DATA ordering TYPE ty_order.
    DO.
      IF lines( result ) >= gc_max_sort.
        set_error( text = 'ORDER BY exceeds the field limit.' status = 'LIMIT_EXCEEDED' ).
        RETURN.
      ENDIF.
      ordering-ref = read_ref( ).
      IF failure_status IS NOT INITIAL.
        RETURN.
      ENDIF.
      ordering-descending = accept( 'DESC' ).
      IF ordering-descending = abap_false.
        accept( 'ASC' ).
      ENDIF.
      APPEND ordering TO result.
      IF accept( ',' ) = abap_false.
        EXIT.
      ENDIF.
    ENDDO.
  ENDMETHOD.

  METHOD read_ref.
    DATA(name) = take_name( ).
    CHECK failure_status IS INITIAL.
    IF accept( '.' ) = abap_true OR accept( '~' ) = abap_true.
      result-qualifier = name.
      IF allow_wildcard = abap_true AND accept( '*' ) = abap_true.
        result-field_name = '*'.
      ELSE.
        result-field_name = take_name( ).
      ENDIF.
    ELSE.
      result-field_name = name.
    ENDIF.
  ENDMETHOD.

  METHOD read_alias.
    CHECK failure_status IS INITIAL.
    IF accept( 'AS' ) = abap_true OR is_name( peek( ) ) = abap_true.
      result = take_name( ).
    ENDIF.
  ENDMETHOD.

  METHOD take_name.
    DATA(token) = peek( ).
    IF is_name( token ) = abap_true.
      result = token-text.
      ADD 1 TO position.
    ELSE.
      set_error( text = 'Expected a plain SQL identifier.' ).
    ENDIF.
  ENDMETHOD.

  METHOD is_name.
    CHECK token-kind = 'WORD'.
    CASE token-text.
      WHEN 'SELECT' OR 'FROM' OR 'AS' OR 'WHERE' OR 'AND' OR 'OR' OR 'IS' OR 'NOT' OR 'NULL'
        OR 'JOIN' OR 'INNER' OR 'LEFT' OR 'RIGHT' OR 'CROSS' OR 'OUTER' OR 'FULL' OR 'NATURAL' OR 'ON' OR 'USING'
        OR 'ORDER' OR 'BY' OR 'ASC' OR 'DESC' OR 'GROUP' OR 'HAVING' OR 'UNION' OR 'EXCEPT' OR 'INTERSECT'
        OR 'INTO' OR 'UPDATE' OR 'SET' OR 'DELETE' OR 'INSERT' OR 'MERGE' OR 'DROP' OR 'CREATE' OR 'ALTER'
        OR 'WITH' OR 'DISTINCT' OR 'ALL' OR 'LIMIT' OR 'OFFSET' OR 'FETCH' OR 'FOR' OR 'UP' OR 'TOP'
        OR 'CLIENT' OR 'SPECIFIED' OR 'CONNECTION' OR 'BYPASSING' OR 'BUFFER' OR 'BETWEEN' OR 'LIKE'
        OR 'IN' OR 'EXISTS' OR 'INCLUDE' OR 'PRAGMA' OR 'EXEC' OR 'EXECUTE'.
        RETURN.
    ENDCASE.
    result = abap_true.
  ENDMETHOD.

  METHOD peek.
    READ TABLE tokens INDEX position INTO result.
  ENDMETHOD.

  METHOD accept.
    CHECK failure_status IS INITIAL.
    DATA(token) = peek( ).
    IF ( token-kind = 'WORD' OR token-kind = 'SYMBOL' ) AND token-text = word.
      ADD 1 TO position.
      result = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD expect.
    IF accept( word ) = abap_false.
      set_error( text = |Expected { word }.| ).
    ENDIF.
  ENDMETHOD.

  METHOD set_error.
    " 保留首个失败原因，解析失败时公开入口清空未完成计划。
    IF failure_status IS INITIAL.
      failure_status = status.
      failure_text = text.
    ENDIF.
  ENDMETHOD.
ENDCLASS.
