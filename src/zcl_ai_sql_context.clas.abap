CLASS zcl_ai_sql_context DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    TYPES: BEGIN OF ty_input,
             mode TYPE string, object_type TYPE string, object_name TYPE string, package_name TYPE string,
             line TYPE i, column TYPE i, max_results TYPE i,
           END OF ty_input,
           BEGIN OF ty_statement,
             physical_include TYPE string, scope_type TYPE string, scope_name TYPE string,
             start_line TYPE i, start_column TYPE i, end_line TYPE i, end_column TYPE i,
             read_source_args TYPE zcl_ai_repository=>ty_source_target,
           END OF ty_statement,
           ty_statements TYPE STANDARD TABLE OF ty_statement WITH EMPTY KEY,
           BEGIN OF ty_source,
             table_name TYPE string, alias TYPE string, join_type TYPE string, status TYPE string,
             line TYPE i, column TYPE i,
           END OF ty_source,
           ty_sources TYPE STANDARD TABLE OF ty_source WITH EMPTY KEY,
           BEGIN OF ty_field,
             role TYPE string, token TYPE string, alias TYPE string, table_name TYPE string, field_name TYPE string,
             status TYPE string, metadata TYPE zcl_ai_repository=>ty_ddic_field, line TYPE i, column TYPE i,
           END OF ty_field,
           ty_fields TYPE STANDARD TABLE OF ty_field WITH EMPTY KEY,
           BEGIN OF ty_operand, role TYPE string, name TYPE string, line TYPE i, column TYPE i, END OF ty_operand,
           ty_operands TYPE STANDARD TABLE OF ty_operand WITH EMPTY KEY,
           BEGIN OF ty_clause, role TYPE string, text TYPE string, line TYPE i, column TYPE i, END OF ty_clause,
           ty_clauses TYPE STANDARD TABLE OF ty_clause WITH EMPTY KEY,
           BEGIN OF ty_detail,
             statement TYPE ty_statement, source_text TYPE string, sources TYPE ty_sources, fields TYPE ty_fields,
             operands TYPE ty_operands, clauses TYPE ty_clauses, flags TYPE string_table, issues TYPE string_table,
             complete TYPE abap_bool,
           END OF ty_detail,
           BEGIN OF ty_result,
             status TYPE string, message TYPE string, root TYPE zcl_ai_repository=>ty_object_info,
             statements TYPE ty_statements, detail TYPE ty_detail, has_more TYPE abap_bool,
             next_line TYPE i, next_column TYPE i, issues TYPE string_table,
           END OF ty_result.
    METHODS read_sql_context IMPORTING input TYPE ty_input RETURNING VALUE(result) TYPE ty_result.
  PRIVATE SECTION.
    TYPES: BEGIN OF ty_word,
             str TYPE string, row TYPE i, col TYPE i, role TYPE string, skip TYPE abap_bool, literal TYPE abap_bool,
           END OF ty_word,
           ty_words TYPE STANDARD TABLE OF ty_word WITH EMPTY KEY,
           BEGIN OF ty_table_state, name TYPE string, status TYPE string, END OF ty_table_state,
           BEGIN OF ty_lookup, tab TYPE string, field TYPE string, state TYPE string,
             metadata TYPE zcl_ai_repository=>ty_ddic_field, END OF ty_lookup.
    DATA repo TYPE REF TO zcl_ai_repository.
    DATA doc TYPE zcl_ai_call_hierarchy=>ty_unit.
    DATA root TYPE zcl_ai_repository=>ty_object_info.
    DATA phys TYPE progname.
    DATA words TYPE ty_words.
    DATA detail TYPE ty_detail.
    DATA tables TYPE HASHED TABLE OF ty_table_state WITH UNIQUE KEY name.
    DATA cache TYPE HASHED TABLE OF ty_lookup WITH UNIQUE KEY tab field.
    DATA projection_aliases TYPE HASHED TABLE OF string WITH UNIQUE KEY table_line.
    METHODS describe IMPORTING st TYPE sstmnt RETURNING VALUE(item) TYPE ty_statement.
    METHODS covers IMPORTING span TYPE zcl_ai_call_hierarchy=>ty_scope row TYPE i col TYPE i RETURNING VALUE(yes) TYPE abap_bool.
    METHODS extract IMPORTING first_row TYPE i first_col TYPE i last_row TYPE i last_col TYPE i RETURNING VALUE(value) TYPE string.
    METHODS tokenize IMPORTING st TYPE sstmnt.
    METHODS sources_visible IMPORTING st TYPE sstmnt RETURNING VALUE(visible) TYPE abap_bool.
    METHODS classify.
    METHODS collect_sources.
    METHODS collect_fields.
    METHODS issue IMPORTING reason TYPE string.
    METHODS flag IMPORTING name TYPE string.
    METHODS table_status IMPORTING name TYPE string RETURNING VALUE(state) TYPE string.
    METHODS field_info IMPORTING tab TYPE string field TYPE string RETURNING VALUE(item) TYPE ty_lookup.
    METHODS bind_field IMPORTING word TYPE ty_word possible_host TYPE abap_bool.
    METHODS operand IMPORTING word TYPE ty_word.
    METHODS identifier IMPORTING name TYPE string RETURNING VALUE(yes) TYPE abap_bool.
    METHODS parse IMPORTING st TYPE sstmnt item TYPE ty_statement.
ENDCLASS.

CLASS zcl_ai_sql_context IMPLEMENTATION.
  METHOD read_sql_context.
    CLEAR: doc, root, phys, words, detail, tables, cache, projection_aliases.
    repo = NEW #( ).
    DATA(mode) = to_upper( condense( input-mode ) ).
    DATA(kind) = to_upper( condense( input-object_type ) ).
    DATA(pkg) = to_upper( condense( input-package_name ) ).
    IF mode IS INITIAL. mode = 'LIST'. ENDIF.
    DATA(limit) = input-max_results.
    IF limit = 0. limit = 10. ENDIF.
    result-status = 'INVALID_INPUT'.
    IF ( mode <> 'LIST' AND mode <> 'DETAIL' ) OR input-line < 0 OR input-column < 0
       OR ( input-line = 0 AND input-column <> 0 ) OR ( mode = 'DETAIL' AND input-line < 1 )
       OR limit < 1 OR limit > 50.
      result-message = 'Use LIST or DETAIL; DETAIL needs a 1-based physical line, optional column. max_results: 1..50.'.
      RETURN.
    ENDIF.
    IF kind <> 'PROG' AND kind <> 'INCL' AND kind <> 'METH'.
      result-status = 'UNSUPPORTED'. result-message = 'Choose one physical PROG, INCL or qualified METH.'. RETURN.
    ENDIF.
    DATA(found) = repo->get_object_info( VALUE #( object_type = kind object_name = input-object_name package_name = pkg ) ).
    result-status = found-status. result-message = found-message.
    IF found-status <> 'OK'. RETURN. ENDIF.
    root = found-objects[ 1 ]. result-root = root.
    IF root-source_status <> 'READABLE'.
      result-status = 'SOURCE_UNAVAILABLE'. result-message = root-source_status. RETURN.
    ENDIF.
    phys = root-physical_include.
    IF phys IS INITIAL. phys = root-object_name. ENDIF.
    DATA(master) = phys.
    IF root-owner_type = 'CLAS'.
      master = cl_oo_classname_service=>get_classpool_name( CONV #( root-owner_name ) ).
    ELSEIF root-owner_type = 'PROG' AND root-owner_name IS NOT INITIAL.
      master = root-owner_name.
    ENDIF.
    DATA(physical_kind) = CONV string( 'INCL' ).
    IF root-object_type = 'PROG'. physical_kind = 'PROG'. ENDIF.
    DATA(scanner) = NEW zcl_ai_call_hierarchy( ).
    doc = scanner->scan_unit( physical = phys master = master kind = physical_kind package_name = pkg lexical_only = abap_true ).
    LOOP AT doc-issues INTO DATA(scan_issue).
      APPEND scan_issue-reason TO result-issues.
    ENDLOOP.
    IF doc-source IS INITIAL AND result-issues IS NOT INITIAL.
      result-status = 'SOURCE_UNAVAILABLE'. result-message = result-issues[ 1 ]. RETURN.
    ENDIF.
    DATA selected TYPE sstmnt.
    DATA native TYPE abap_bool.
    LOOP AT doc-statements INTO DATA(st).
      CHECK st-from > 0 AND st-to >= st-from AND st-to <= lines( doc-tokens ).
      DATA(first) = doc-tokens[ st-from ].
      IF first-str = 'EXEC' AND st-from < st-to AND doc-tokens[ st-from + 1 ]-str = 'SQL'.
        native = abap_true. CONTINUE.
      ENDIF.
      IF first-str = 'ENDEXEC'. CLEAR native. CONTINUE. ENDIF.
      CHECK native IS INITIAL AND first-str = 'SELECT'.
      IF mode = 'DETAIL'.
        CHECK first-row <= input-line AND st-trow >= input-line.
        IF input-column > 0 AND ( ( first-row = input-line AND first-col + 1 > input-column )
                              OR ( st-trow = input-line AND st-tcol + 1 < input-column ) ). CONTINUE. ENDIF.
      ELSE.
        CHECK first-row > input-line OR ( first-row = input-line AND first-col + 1 >= input-column ).
      ENDIF.
      " 分页及坐标只能基于两端都可显示的语句，嵌套 SELECT 也核对其数据源。
      CHECK sources_visible( st ) = abap_true.
      DATA(item) = describe( st ).
      CHECK item IS NOT INITIAL.
      " LIST 通过下一条真实语句的坐标续页，同一行有多个句子也能逐个访问。
      IF mode = 'LIST' AND lines( result-statements ) >= limit.
        result-has_more = abap_true. result-next_line = item-start_line. result-next_column = item-start_column. EXIT.
      ENDIF.
      IF mode = 'DETAIL' AND lines( result-statements ) >= 50.
        result-has_more = abap_true. EXIT.
      ENDIF.
      APPEND item TO result-statements. selected = st.
    ENDLOOP.
    IF mode = 'LIST'.
      IF result-statements IS INITIAL.
        result-message = 'No statically verified SELECT is available in the remaining visible source.'.
      ENDIF.
      RETURN.
    ENDIF.
    CASE lines( result-statements ).
      WHEN 0. result-status = 'NOT_FOUND'. result-message = 'No visible, statically verified SELECT at this location.'.
      WHEN 1. parse( st = selected item = result-statements[ 1 ] ). result-detail = detail.
      WHEN OTHERS. result-status = 'AMBIGUOUS'. result-message = 'Pass the physical column of one listed SELECT.'.
    ENDCASE.
  ENDMETHOD.

  METHOD covers.
    IF row < span-first OR row > span-last. RETURN. ENDIF.
    IF row = span-first AND col < span-col_from. RETURN. ENDIF.
    IF row = span-last AND col > span-col_to. RETURN. ENDIF.
    yes = abap_true.
  ENDMETHOD.

  METHOD describe.
    DATA(first) = doc-tokens[ st-from ].
    LOOP AT doc-test_ranges INTO DATA(span) WHERE first <= first-row AND last >= first-row.
      IF covers( span = span row = first-row col = CONV #( first-col ) ) = abap_true. RETURN. ENDIF.
    ENDLOOP.
    LOOP AT doc-macro_ranges INTO span WHERE first <= first-row AND last >= first-row.
      IF covers( span = span row = first-row col = CONV #( first-col ) ) = abap_true. RETURN. ENDIF.
    ENDLOOP.
    item-physical_include = phys. item-start_line = first-row. item-start_column = first-col + 1.
    item-end_line = st-trow. item-end_column = st-tcol + 1.
    item-scope_name = root-object_name. item-scope_type = root-object_type.
    LOOP AT doc-scopes INTO span WHERE first <= first-row AND last >= first-row.
      IF covers( span = span row = first-row col = CONV #( first-col ) ) = abap_true.
        item-scope_name = span-name. item-scope_type = span-kind. EXIT.
      ENDIF.
    ENDLOOP.
    item-read_source_args-object_name = phys.
    IF root-object_type = 'PROG'. item-read_source_args-object_type = 'PROG'.
    ELSE. item-read_source_args-object_type = 'INCL'. ENDIF.
    item-read_source_args-start_line = item-start_line. item-read_source_args-end_line = item-end_line.
    item-read_source_args-max_lines = nmin( val1 = 2000 val2 = item-end_line - item-start_line + 1 ).
  ENDMETHOD.

  METHOD extract.
    CHECK first_row >= 1 AND last_row >= first_row AND last_row <= lines( doc-source ).
    LOOP AT doc-source INTO DATA(piece) FROM first_row TO last_row.
      DATA(idx) = sy-tabix.
      DATA(off) = 0. DATA(finish) = strlen( piece ).
      IF idx = first_row. off = first_col - 1. ENDIF.
      IF idx = last_row. finish = nmin( val1 = finish val2 = last_col ). ENDIF.
      IF idx > first_row. value = value && cl_abap_char_utilities=>newline. ENDIF.
      IF off >= 0 AND finish > off. value = value && substring( val = piece off = off len = finish - off ). ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD parse.
    CLEAR: words, detail.
    detail-statement = item.
    IF item-end_line < item-start_line OR item-end_line > lines( doc-source ).
      issue( 'SOURCE_RANGE_UNAVAILABLE' ). RETURN.
    ENDIF.
    " 超大单句保留精确定位，避免把成千上万行送入对话或产生无界的 DDIC 查询。
    IF item-end_line - item-start_line > 249 OR st-to - st-from > 999.
      issue( 'STATEMENT_LIMIT' ). RETURN.
    ENDIF.
    detail-source_text = extract( first_row = item-start_line first_col = item-start_column
                                  last_row = item-end_line last_col = item-end_column ).
    IF strlen( detail-source_text ) > 24000.
      CLEAR detail-source_text. issue( 'STATEMENT_LIMIT' ). RETURN.
    ENDIF.
    tokenize( st ). classify( ). collect_sources( ). collect_fields( ).
    detail-complete = boolc( detail-issues IS INITIAL ).
  ENDMETHOD.

  METHOD sources_visible.
    CLEAR words.
    CHECK st-to >= st-from AND st-to - st-from <= 999.
    tokenize( st ).
    DATA(seen) = abap_false.
    LOOP AT words INTO DATA(word).
      DATA(position) = sy-tabix + 1.
      CHECK word-literal = abap_false AND ( word-str = 'JOIN' OR word-str = 'FROM' ).
      IF position > lines( words ). RETURN. ENDIF.
      DATA(source) = words[ position ].
      IF source-literal = abap_true OR identifier( source-str ) = abap_false.
        RETURN.
      ENDIF.
      IF table_status( source-str ) <> 'VERIFIED'. RETURN. ENDIF.
      seen = abap_true.
    ENDLOOP.
    visible = seen.
  ENDMETHOD.

  METHOD issue.
    IF NOT line_exists( detail-issues[ table_line = reason ] ). APPEND reason TO detail-issues. ENDIF.
  ENDMETHOD.

  METHOD flag.
    IF NOT line_exists( detail-flags[ table_line = name ] ). APPEND name TO detail-flags. ENDIF.
  ENDMETHOD.

  METHOD tokenize.
    " SCAN 已处理 ABAP 注释和字面量。只将连写的 SQL 括号与逗号细分，保留每个词的物理坐标。
    LOOP AT doc-tokens INTO DATA(t) FROM st-from TO st-to.
      DATA(s) = t-str.
      IF s IS INITIAL. CONTINUE. ENDIF.
      IF s(1) = '''' OR s(1) = '`' OR s(1) = '|'.
        APPEND VALUE #( str = s row = t-row col = t-col + 1 literal = abap_true ) TO words. CONTINUE.
      ENDIF.
      DATA(idx) = 0. DATA(off) = 0.
      WHILE idx < strlen( s ).
        IF s+idx(1) CA '(),'.
          IF idx > off.
            APPEND VALUE #( str = substring( val = s off = off len = idx - off ) row = t-row col = t-col + off + 1 ) TO words.
          ENDIF.
          APPEND VALUE #( str = s+idx(1) row = t-row col = t-col + idx + 1 ) TO words.
          off = idx + 1.
        ENDIF.
        ADD 1 TO idx.
      ENDWHILE.
      IF off < idx.
        APPEND VALUE #( str = substring( val = s off = off ) row = t-row col = t-col + off + 1 ) TO words.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.
  METHOD classify.
    " 第一次只划分 SQL 子句。直到全部 FROM/JOIN 实例已知后，才解析字段归属。
    DATA: role TYPE string, start_at TYPE i, nest TYPE i, last TYPE i, opaque TYPE abap_bool.
    LOOP AT words ASSIGNING FIELD-SYMBOL(<w>).
      DATA(i) = sy-tabix. DATA(s) = <w>-str.
      DATA(next) = CONV string( '' ).
      IF i < lines( words ). next = words[ i + 1 ]-str. ENDIF.
      IF nest > 0.
        <w>-skip = abap_true. <w>-role = 'SUBQUERY'.
        IF s = '('. ADD 1 TO nest. ELSEIF s = ')'. SUBTRACT 1 FROM nest. ENDIF.
        IF nest = 0.
          APPEND VALUE #( role = 'SUBQUERY' line = words[ last ]-row column = words[ last ]-col
            text = extract( first_row = words[ last ]-row first_col = words[ last ]-col last_row = <w>-row last_col = <w>-col ) )
            TO detail-clauses.
        ENDIF.
        CONTINUE.
      ENDIF.
      IF s = '(' AND next = 'SELECT'.
        issue( 'SUBQUERY_NOT_EXPANDED' ). nest = 1. last = i.
        <w>-role = 'SUBQUERY'. <w>-skip = abap_true. CONTINUE.
      ENDIF.
      IF opaque = abap_true. <w>-skip = abap_true. CONTINUE. ENDIF.
      DATA(new_role) = CONV string( '' ).
      CASE s.
        WHEN 'SELECT' OR 'FROM' OR 'ON' OR 'WHERE' OR 'HAVING'. new_role = s.
        WHEN 'JOIN'. new_role = 'JOIN'.
        WHEN 'INTO' OR 'APPENDING'. new_role = 'INTO'.
        WHEN 'ORDER'. IF next = 'BY'. new_role = 'ORDER_BY'. flag( 'ORDER_BY' ). ENDIF.
        WHEN 'GROUP'. IF next = 'BY'. new_role = 'GROUP_BY'. ENDIF.
        WHEN 'UP'. IF next = 'TO'. new_role = 'ROW_LIMIT'. ENDIF.
        WHEN 'BYPASSING' OR 'CONNECTION' OR 'CLIENT' OR 'FOR' OR 'PACKAGE' OR '%_HINTS' OR 'UNION' OR 'INTERSECT' OR 'EXCEPT'.
          new_role = 'OTHER'. issue( 'UNSUPPORTED_CLAUSE' ). opaque = abap_true.
      ENDCASE.
      IF new_role IS NOT INITIAL.
        DATA(boundary) = i.
        " INNER / LEFT OUTER 属于下一个 JOIN；三表联查时不能留在上一段 ON 里。
        IF new_role = 'JOIN'.
          IF boundary > 1 AND words[ boundary - 1 ]-str = 'OUTER'. SUBTRACT 1 FROM boundary. ENDIF.
          IF boundary > 1.
            DATA(modifier) = words[ boundary - 1 ]-str.
            IF modifier = 'INNER' OR modifier = 'LEFT' OR modifier = 'RIGHT' OR modifier = 'CROSS'.
              SUBTRACT 1 FROM boundary.
            ENDIF.
          ENDIF.
          DATA(k) = boundary.
          WHILE k < i.
            words[ k ]-role = new_role. words[ k ]-skip = abap_true. ADD 1 TO k.
          ENDWHILE.
        ENDIF.
        IF start_at > 0.
          DATA(prev) = words[ boundary - 1 ].
          DATA(head) = words[ start_at ].
          APPEND VALUE #( role = role line = head-row column = head-col
            text = extract( first_row = head-row first_col = head-col last_row = prev-row last_col = prev-col + strlen( prev-str ) - 1 ) )
            TO detail-clauses.
        ENDIF.
        start_at = boundary. role = new_role. <w>-skip = abap_true.
      ENDIF.
      <w>-role = role.
    ENDLOOP.
    IF start_at > 0.
      head = words[ start_at ]. prev = words[ lines( words ) ].
      APPEND VALUE #( role = role line = head-row column = head-col
        text = extract( first_row = head-row first_col = head-col last_row = prev-row last_col = prev-col + strlen( prev-str ) - 1 ) )
        TO detail-clauses.
    ENDIF.
  ENDMETHOD.

  METHOD identifier.
    IF name IS INITIAL OR strlen( name ) > 30 OR name CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/'
       OR name(1) CO '0123456789'. RETURN. ENDIF.
    yes = abap_true.
  ENDMETHOD.

  METHOD table_status.
    READ TABLE tables INTO DATA(cached) WITH TABLE KEY name = name.
    IF sy-subrc = 0. state = cached-status. RETURN. ENDIF.
    state = 'UNVERIFIED'.
    IF identifier( name ) = abap_true.
      " 与 READ_DDIC 相同，核对实际包的显示权限；这里只取活动表头，绝不展开整张宽表。
      DATA: tab TYPE tabname, pkg TYPE tadir-devclass, tabclass TYPE dd02l-tabclass, kind TYPE tadir-object.
      tab = name.
      SELECT SINGLE devclass object INTO (pkg, kind) FROM tadir WHERE pgmid = 'R3TR' AND ( object = 'TABL' OR object = 'VIEW' )
        AND obj_name = tab AND delflag = space.
      IF sy-subrc = 0 AND zcl_ai_tool_read_table_data=>authority_enabled( 'S_DEVELOP' ) = abap_true.
        AUTHORITY-CHECK OBJECT 'S_DEVELOP' ID 'ACTVT' FIELD '03' ID 'DEVCLASS' FIELD pkg
          ID 'OBJTYPE' FIELD kind ID 'OBJNAME' FIELD tab ID 'P_GROUP' DUMMY.
        IF sy-subrc = 0.
          SELECT SINGLE tabclass INTO tabclass FROM dd02l WHERE tabname = tab AND as4local = 'A' AND as4vers = '0000'.
          IF sy-subrc = 0 AND ( tabclass = 'TRANSP' OR tabclass = 'POOL' OR tabclass = 'CLUSTER' OR tabclass = 'VIEW' ).
            state = 'VERIFIED'.
          ENDIF.
        ENDIF.
      ENDIF.
    ENDIF.
    INSERT VALUE #( name = name status = state ) INTO TABLE tables.
  ENDMETHOD.

  METHOD collect_sources.
    LOOP AT words INTO DATA(keyword).
      DATA(i) = sy-tabix.
      CHECK keyword-skip = abap_true AND ( keyword-role = 'FROM' OR keyword-role = 'JOIN' ) AND keyword-str = keyword-role.
      DATA(item) = VALUE ty_source( join_type = keyword-role ).
      IF keyword-role = 'JOIN'.
        item-join_type = 'INNER'.
        IF i > 1.
          DATA(before) = words[ i - 1 ]-str.
          IF before = 'OUTER' AND i > 2. before = words[ i - 2 ]-str. ENDIF.
          IF before = 'LEFT'. item-join_type = 'LEFT_OUTER'.
          ELSEIF before = 'RIGHT' OR before = 'CROSS'. item-join_type = before. issue( 'UNSUPPORTED_JOIN' ). ENDIF.
        ENDIF.
      ENDIF.
      IF i >= lines( words ). issue( 'SOURCE_UNRESOLVED' ). CONTINUE. ENDIF.
      ADD 1 TO i.
      ASSIGN words[ i ] TO FIELD-SYMBOL(<name>).
      item-line = <name>-row. item-column = <name>-col.
      IF <name>-str = '(' OR <name>-str CP '@*'.
        item-status = 'DYNAMIC'. issue( 'DYNAMIC_OR_COMPOUND_SOURCE' ).
        IF <name>-str = '(' AND i + 2 <= lines( words ) AND words[ i + 2 ]-str = ')'.
          operand( words[ i + 1 ] ). i = i + 2.
        ENDIF.
      ELSEIF identifier( <name>-str ) = abap_true.
        item-table_name = <name>-str. item-status = table_status( item-table_name ).
        IF item-status <> 'VERIFIED'. issue( 'DDIC_SOURCE_UNVERIFIED' ). ENDIF.
      ELSE.
        item-status = 'UNVERIFIED'. issue( 'SOURCE_UNRESOLVED' ).
      ENDIF.
      IF i + 2 <= lines( words ) AND words[ i + 1 ]-str = 'AS' AND identifier( words[ i + 2 ]-str ) = abap_true.
        item-alias = words[ i + 2 ]-str.
      ENDIF.
      APPEND item TO detail-sources.
    ENDLOOP.
    IF detail-sources IS INITIAL. issue( 'SOURCE_UNRESOLVED' ). ENDIF.
  ENDMETHOD.

  METHOD field_info.
    READ TABLE cache INTO item WITH TABLE KEY tab = tab field = field.
    IF sy-subrc = 0. RETURN. ENDIF.
    item-tab = tab. item-field = field. item-state = 'UNVERIFIED'.
    IF lines( cache ) >= 128. issue( 'FIELD_LOOKUP_LIMIT' ). RETURN. ENDIF.
    DATA(found) = repo->read_ddic( iv_object_name = tab iv_field_name = field ).
    IF found-object_kind = 'TABLE' AND found-success = abap_true AND lines( found-fields ) = 1.
      item-state = 'VERIFIED'. item-metadata = found-fields[ 1 ].
    ELSEIF found-object_kind = 'TABLE' AND found-message = 'Field not found in this DDIC definition.'.
      item-state = 'ABSENT'.
    ENDIF.
    INSERT item INTO TABLE cache.
  ENDMETHOD.

  METHOD operand.
    APPEND VALUE #( role = word-role name = word-str line = word-row column = word-col ) TO detail-operands.
  ENDMETHOD.

  METHOD bind_field.
    DATA(f) = VALUE ty_field( role = word-role token = word-str line = word-row column = word-col ).
    IF word-str CS '~'. SPLIT word-str AT '~' INTO f-alias f-field_name.
    ELSE. f-field_name = word-str. ENDIF.
    IF identifier( f-field_name ) <> abap_true OR ( f-alias IS NOT INITIAL AND identifier( f-alias ) <> abap_true ).
      issue( 'UNSUPPORTED_FIELD_EXPRESSION' ). RETURN.
    ENDIF.
    DATA: seen TYPE i, verified TYPE i, unknown TYPE abap_bool, target TYPE ty_source, info TYPE ty_lookup.
    LOOP AT detail-sources INTO DATA(src).
      IF f-alias IS NOT INITIAL.
        IF src-alias IS NOT INITIAL AND src-alias <> f-alias. CONTINUE. ENDIF.
        IF src-alias IS INITIAL AND src-table_name <> f-alias.
          IF src-table_name IS INITIAL. unknown = abap_true. ENDIF.
          CONTINUE.
        ENDIF.
      ENDIF.
      ADD 1 TO seen.
      IF src-status <> 'VERIFIED'. unknown = abap_true. CONTINUE. ENDIF.
      DATA(check) = field_info( tab = src-table_name field = f-field_name ).
      CASE check-state.
        WHEN 'VERIFIED'. ADD 1 TO verified. target = src. info = check.
        WHEN 'ABSENT'.
        WHEN OTHERS. unknown = abap_true.
      ENDCASE.
    ENDLOOP.
    " 裸名可能是旧 Open SQL 的主变量；只有所有来源都核实无此列才按 ABAP 操作数报告。
    IF possible_host = abap_true AND f-alias IS INITIAL AND unknown IS INITIAL AND seen > 0 AND verified = 0.
      operand( word ). RETURN.
    ENDIF.
    IF verified > 1. f-status = 'AMBIGUOUS'.
    ELSEIF possible_host = abap_true AND f-alias IS INITIAL AND verified = 1.
      " 旧语法右操作数若与表列同名，仅凭词法无法排除 ABAP 变量。勿给出已核实绑定。
      f-status = 'UNRESOLVED'.
    ELSEIF unknown IS INITIAL AND verified = 1 AND ( f-alias IS INITIAL OR seen = 1 ).
      f-status = 'VERIFIED'. f-table_name = target-table_name. f-alias = target-alias. f-metadata = info-metadata.
    ELSE. f-status = 'UNRESOLVED'. ENDIF.
    IF f-status <> 'VERIFIED'. issue( 'FIELD_' && f-status ). ENDIF.
    APPEND f TO detail-fields.
  ENDMETHOD.

  METHOD collect_fields.
    DATA: skip_idx TYPE i, comparison TYPE abap_bool, between_bounds TYPE abap_bool, prev_role TYPE string.
    LOOP AT words INTO DATA(w).
      DATA(i) = sy-tabix.
      IF prev_role <> w-role. CLEAR: comparison, between_bounds. prev_role = w-role. ENDIF.
      CHECK i > skip_idx AND w-skip IS INITIAL AND w-literal IS INITIAL.
      CHECK w-role <> 'FROM' AND w-role <> 'JOIN' AND w-role <> 'OTHER' AND w-role <> 'SUBQUERY'.
      DATA(s) = w-str.
      DATA(next) = CONV string( '' ). DATA(prev) = CONV string( '' ).
      IF i > 1. prev = words[ i - 1 ]-str. ENDIF.
      IF i < lines( words ). next = words[ i + 1 ]-str. ENDIF.
      " 明确输出及 ABAP 变量与 DDIC 列分开，即便字段名称相同。
      IF w-role = 'INTO'.
        CASE s.
          WHEN 'CORRESPONDING' OR 'FIELDS' OR 'OF' OR 'TABLE' OR '(' OR ')' OR ',' OR '@DATA' OR 'DATA' OR '@'.
          WHEN OTHERS. operand( w ).
        ENDCASE.
        CONTINUE.
      ENDIF.
      IF w-role = 'ROW_LIMIT'.
        IF s <> 'TO' AND s <> 'ROWS' AND s CN '0123456789'. operand( w ). ENDIF.
        CONTINUE.
      ENDIF.
      IF s = '(' AND i + 2 <= lines( words ) AND words[ i + 2 ]-str = ')' AND
         ( prev = 'SELECT' OR prev = 'DISTINCT' OR prev = 'SINGLE' OR prev = 'WHERE'
           OR prev = 'HAVING' OR prev = 'ON' OR ( prev = 'BY' AND ( w-role = 'GROUP_BY' OR w-role = 'ORDER_BY' ) ) ).
        issue( 'DYNAMIC_' && w-role ). operand( words[ i + 1 ] ). skip_idx = i + 2. CONTINUE.
      ENDIF.
      CASE s.
        WHEN 'SINGLE' OR 'DISTINCT'. flag( s ). CONTINUE.
        WHEN 'COUNT' OR 'MIN' OR 'MAX' OR 'SUM' OR 'AVG'.
          IF next = '('. CONTINUE. ENDIF.
        WHEN '*'.
          IF prev = '(' AND i > 2 AND words[ i - 2 ]-str = 'COUNT'. flag( 'COUNT_STAR' ).
          ELSEIF w-role = 'SELECT' AND ( prev = 'SELECT' OR prev = 'SINGLE' OR prev = 'DISTINCT' OR prev = ',' ).
            flag( 'WILDCARD' ).
          ELSE. issue( 'UNSUPPORTED_FIELD_EXPRESSION' ). ENDIF.
          CONTINUE.
        WHEN 'AS'.
          IF w-role = 'SELECT' AND identifier( next ) = abap_true. INSERT next INTO TABLE projection_aliases. ENDIF.
          skip_idx = i + 1. CONTINUE.
        WHEN '=' OR '<>' OR '>' OR '<' OR '<=' OR '>=' OR 'EQ' OR 'NE' OR 'LE' OR 'LT' OR 'GE' OR 'GT'
          OR 'LIKE' OR 'IN'. comparison = abap_true. CONTINUE.
        WHEN 'BETWEEN'. comparison = abap_true. between_bounds = abap_true. CONTINUE.
        WHEN 'AND'.
          IF between_bounds = abap_true. CLEAR between_bounds. ELSE. CLEAR comparison. ENDIF. CONTINUE.
        WHEN 'OR'. CLEAR: comparison, between_bounds. CONTINUE.
        WHEN 'BY' OR 'ASCENDING' OR 'DESCENDING' OR 'PRIMARY' OR 'KEY' OR 'NOT' OR 'IS' OR 'NULL' OR 'EXISTS'
          OR ',' OR '(' OR ')'. CONTINUE.
      ENDCASE.
      IF s CO '0123456789'. CONTINUE. ENDIF.
      IF s CP '*~#*'. flag( 'WILDCARD' ). CONTINUE. ENDIF.
      IF w-role = 'ORDER_BY' AND line_exists( projection_aliases[ table_line = s ] ).
        issue( 'ORDER_BY_PROJECTION_ALIAS' ). CONTINUE.
      ENDIF.
      " 运算符和表达式若被扫描器合并在同一词里，不能将整个表达式冒充主变量。
      IF s CS '=' AND s NS '=>'. issue( 'UNSUPPORTED_FIELD_EXPRESSION' ). CONTINUE. ENDIF.
      IF s CP '@*' OR ( s NS '~' AND ( s CS '-' OR s CS '=>' OR s CP '<*>' ) ).
        operand( w ). CONTINUE.
      ENDIF.
      bind_field( word = w possible_host = comparison ).
    ENDLOOP.
  ENDMETHOD.
ENDCLASS.

