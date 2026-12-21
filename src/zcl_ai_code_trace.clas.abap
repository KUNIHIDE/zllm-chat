CLASS zcl_ai_code_trace DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    TYPES: BEGIN OF ty_input,
             object_type TYPE string, object_name TYPE string, package_name TYPE string,
             anchor_line TYPE i, anchor_column TYPE i, symbol TYPE string, offset TYPE i, max_results TYPE i,
           END OF ty_input,
           BEGIN OF ty_event,
             line TYPE i, col TYPE i, end_line TYPE i, end_col TYPE i, kind TYPE string,
             statement TYPE string, guards TYPE string, relation TYPE string,
             source_operand TYPE string, target_operand TYPE string, effect TYPE string,
           END OF ty_event,
           ty_events TYPE STANDARD TABLE OF ty_event WITH EMPTY KEY,
           BEGIN OF ty_bypass,
             opening TYPE i, departure TYPE i, skipped TYPE i, closing TYPE i,
             target TYPE string, closer TYPE string,
           END OF ty_bypass,
           ty_bypasses TYPE STANDARD TABLE OF ty_bypass WITH EMPTY KEY,
           BEGIN OF ty_binding,
             call_line TYPE i, call_col TYPE i, line TYPE i, col TYPE i, call_name TYPE string,
             direction TYPE string, formal TYPE string, actual TYPE string, transfer TYPE string,
             on_symbol TYPE abap_bool,
           END OF ty_binding,
           ty_bindings TYPE STANDARD TABLE OF ty_binding WITH EMPTY KEY,
           BEGIN OF ty_condition,
             id TYPE string, statement TYPE string,
           END OF ty_condition,
           ty_conditions TYPE SORTED TABLE OF ty_condition WITH UNIQUE KEY id,
           BEGIN OF ty_stop,
             line TYPE i, col TYPE i, condition TYPE string, guards TYPE string, effect TYPE string,
           END OF ty_stop,
           ty_stops TYPE STANDARD TABLE OF ty_stop WITH EMPTY KEY,
           BEGIN OF ty_hop,
             call_line TYPE i, call_col TYPE i, binding_line TYPE i, formal TYPE string, actual TYPE string,
             transfer TYPE string, status TYPE string, target_type TYPE string, target_name TYPE string,
             physical_include TYPE string, package_name TYPE string, first_line TYPE i, last_line TYPE i,
             first_reference TYPE ty_event, direct_mentions TYPE i, partial TYPE abap_bool,
           END OF ty_hop,
           ty_hops TYPE STANDARD TABLE OF ty_hop WITH EMPTY KEY,
           BEGIN OF ty_result,
             status TYPE string, message TYPE string, physical_include TYPE string, package_name TYPE string,
             scope_type TYPE string, scope_name TYPE string, first_line TYPE i, last_line TYPE i,
             symbol TYPE string, basis TYPE string, issues TYPE string_table, events TYPE ty_events,
             truncated TYPE abap_bool, next_offset TYPE i, match_count TYPE i, earlier_events TYPE i,
             bypasses TYPE ty_bypasses, bindings TYPE ty_bindings, guard_sites TYPE ty_conditions,
             hops TYPE ty_hops, block_stops TYPE ty_stops, facts_partial TYPE abap_bool,
           END OF ty_result.
    METHODS trace IMPORTING input TYPE ty_input flow TYPE abap_bool RETURNING VALUE(result) TYPE ty_result.
  PRIVATE SECTION.
    TYPES: BEGIN OF ty_block,
             kind TYPE string, name TYPE string, first TYPE i, last TYPE i,
           END OF ty_block,
           BEGIN OF ty_frame,
             opener TYPE string, id TYPE string, branch TYPE string, loop TYPE abap_bool, first_step TYPE i,
           END OF ty_frame,
           BEGIN OF ty_step,
             event TYPE ty_event, words TYPE string_table,
             src TYPE string, dst TYPE string, dynamic TYPE abap_bool, closed TYPE abap_bool,
             owner_step TYPE i, closing_row TYPE i, shared_row TYPE abap_bool,
             site_name TYPE string, token_from TYPE i,
           END OF ty_step,
           ty_steps TYPE STANDARD TABLE OF ty_step WITH EMPTY KEY,
           BEGIN OF ty_link,
             name TYPE string, first TYPE i, last TYPE i, guards TYPE string,
           END OF ty_link.
    DATA local_only TYPE abap_bool.
    METHODS follow_calls.
    DATA conditions TYPE ty_conditions.
    METHODS binding_map IMPORTING step TYPE ty_step.
    METHODS record_context IMPORTING guards TYPE string.
    METHODS partial IMPORTING reason TYPE string.
    METHODS facts CHANGING step TYPE ty_step.
    DATA doc TYPE zcl_ai_call_hierarchy=>ty_unit.
    DATA options TYPE ty_input.
    DATA answer TYPE ty_result.
    DATA blocks TYPE STANDARD TABLE OF ty_block WITH EMPTY KEY.
    DATA frames TYPE STANDARD TABLE OF ty_frame WITH EMPTY KEY.
    DATA steps TYPE ty_steps.
    DATA skip TYPE zcl_ai_call_hierarchy=>ty_scopes.
    DATA block TYPE ty_block.
    DATA watched TYPE STANDARD TABLE OF ty_link WITH EMPTY KEY.
    METHODS issue IMPORTING reason TYPE string.
    METHODS locate.
    METHODS collect.
    METHODS bypasses.
    METHODS static_target IMPORTING words TYPE string_table RETURNING VALUE(name) TYPE string.
    METHODS classify CHANGING step TYPE ty_step.
    METHODS compatible IMPORTING left TYPE string right TYPE string RETURNING VALUE(yes) TYPE abap_bool.
    METHODS follow IMPORTING backward TYPE abap_bool.
    METHODS filter IMPORTING flow TYPE abap_bool.
    METHODS refers IMPORTING token TYPE string symbol TYPE string RETURNING VALUE(yes) TYPE abap_bool.
    METHODS clean IMPORTING token TYPE string RETURNING VALUE(name) TYPE string.
    METHODS in_range IMPORTING token TYPE stokes RETURNING VALUE(yes) TYPE abap_bool.
    METHODS guard_text RETURNING VALUE(text) TYPE string.
    METHODS part IMPORTING words TYPE string_table pos TYPE i RETURNING VALUE(value) TYPE string.
    METHODS after IMPORTING words TYPE string_table marker TYPE string RETURNING VALUE(value) TYPE string.
ENDCLASS.

CLASS zcl_ai_code_trace IMPLEMENTATION.
  METHOD trace.
    CLEAR: conditions, doc, answer, blocks, frames, steps, skip, block, watched.
    options = input.
    options-object_type = to_upper( condense( input-object_type ) ).
    options-package_name = to_upper( condense( input-package_name ) ).
    IF options-max_results = 0. options-max_results = 24. ENDIF.
    answer-basis = 'STATIC_ACTIVE_PROCEDURE'.
    answer-status = 'INVALID_INPUT'.
    result = answer.
    IF options-anchor_line < 0 OR options-anchor_column < 0 OR ( options-anchor_line = 0 AND options-anchor_column > 0 )
      OR options-offset < 0 OR options-max_results NOT BETWEEN 1 AND 50 OR input-object_name IS INITIAL.
      result-message = 'Specify a source object, optional physical anchor, offset >= 0 and max_results 1..50.'. RETURN.
    ENDIF.
    IF flow = abap_true.
      answer-symbol = to_upper( condense( input-symbol ) ).
      FIND REGEX '^([A-Z_/][A-Z0-9_/]*|<[A-Z0-9_]+>)((->|=>|-)[A-Z0-9_/~]+)*(\[\])?$' IN answer-symbol.
      IF sy-subrc <> 0 OR strlen( answer-symbol ) > 120.
        result-message = 'Supply one exact ABAP identifier, field symbol or structure component.'. RETURN.
      ENDIF.
      answer-symbol = clean( answer-symbol ).
    ELSEIF input-symbol IS NOT INITIAL.
      result-message = 'Use TRACE_DATA_FLOW for a symbol, or omit symbol for a path.'. RETURN.
    ENDIF.
    CASE options-object_type.
      WHEN 'PROG' OR 'INCL' OR 'FUNC' OR 'METH'.
      WHEN OTHERS. result-message = 'Supported objects: PROG, INCL, FUNC, METH.'. RETURN.
    ENDCASE.
    DATA(repo) = NEW zcl_ai_repository( ).
    DATA(found) = repo->get_object_info( VALUE #( object_type = options-object_type object_name = input-object_name
                                                 package_name = options-package_name ) ).
    IF found-status <> 'OK' OR lines( found-objects ) <> 1.
      result-status = found-status. result-message = found-message. RETURN.
    ENDIF.
    DATA(root) = found-objects[ 1 ].
    IF root-source_status <> 'READABLE'.
      result-status = 'SOURCE_UNAVAILABLE'. result-message = root-source_status. RETURN.
    ENDIF.
    DATA phys TYPE progname.
    phys = root-physical_include.
    IF phys IS INITIAL. phys = root-object_name. ENDIF.
    DATA(master) = phys.
    IF root-owner_type = 'CLAS'.
      master = cl_oo_classname_service=>get_classpool_name( CONV #( root-owner_name ) ).
    ELSEIF root-owner_type = 'PROG' AND root-owner_name IS NOT INITIAL.
      master = root-owner_name.
    ENDIF.
    DATA(kind) = CONV string( 'INCL' ).
    IF root-object_type = 'PROG'. kind = 'PROG'. ENDIF.
    DATA(scanner) = NEW zcl_ai_call_hierarchy( ).
    doc = scanner->scan_unit( physical = phys master = master kind = kind package_name = options-package_name lexical_only = abap_true ).
    LOOP AT doc-issues INTO DATA(problem). issue( problem-reason ). ENDLOOP.
    IF doc-source IS INITIAL.
      answer-status = 'SOURCE_UNAVAILABLE'. result = answer. RETURN.
    ENDIF.
    answer-physical_include = phys. answer-package_name = root-package_name.
    skip = doc-test_ranges. APPEND LINES OF doc-macro_ranges TO skip.
    locate( ).
    IF answer-status = 'OK'. collect( ). ENDIF.
    IF answer-status = 'OK'. filter( flow ). ENDIF.
    IF answer-status = 'OK'. bypasses( ). ENDIF.
    IF answer-status = 'OK' AND flow = abap_true AND local_only = abap_false. follow_calls( ). ENDIF.
    result = answer.
  ENDMETHOD.

  METHOD issue.
    IF NOT line_exists( answer-issues[ table_line = reason ] ). APPEND reason TO answer-issues. ENDIF.
  ENDMETHOD.

  METHOD in_range.
    LOOP AT skip INTO DATA(span) WHERE first <= token-row AND last >= token-row.
      IF span-first = token-row AND token-col < span-col_from. CONTINUE. ENDIF.
      IF span-last = token-row AND token-col > span-col_to. CONTINUE. ENDIF.
      yes = abap_true. RETURN.
    ENDLOOP.
  ENDMETHOD.

  METHOD locate.
    " 坐标使用物理源文件。用语句下标划分过程，不能把同一行的多个过程连起来。
    DATA current TYPE ty_block.
    DATA event TYPE abap_bool.
    LOOP AT doc-statements INTO DATA(st).
      DATA(idx) = sy-tabix.
      CHECK st-from > 0 AND st-to >= st-from AND st-to <= lines( doc-tokens ).
      DATA(head) = doc-tokens[ st-from ].
      CHECK in_range( head ) = abap_false.
      DATA(word) = head-str.
      DATA second TYPE string. CLEAR second.
      IF st-to > st-from. second = doc-tokens[ st-from + 1 ]-str. ENDIF.
      event = abap_false.
      CASE word.
        WHEN 'START-OF-SELECTION' OR 'END-OF-SELECTION' OR 'INITIALIZATION' OR 'LOAD-OF-PROGRAM'
          OR 'TOP-OF-PAGE' OR 'END-OF-PAGE'.
          event = abap_true.
        WHEN 'AT'.
          IF second = 'SELECTION-SCREEN' OR second = 'LINE-SELECTION' OR second = 'USER-COMMAND' OR second = 'PF-STATUS'.
            event = abap_true.
          ENDIF.
      ENDCASE.
      IF word = 'FORM' OR word = 'FUNCTION' OR word = 'METHOD' OR word = 'MODULE' OR event = abap_true OR word = 'CLASS'.
        IF current-kind = 'EVENT'.
          current-last = idx - 1. APPEND current TO blocks. CLEAR current.
        ENDIF.
        CHECK word <> 'CLASS'.
        current = VALUE #( kind = word name = second first = idx ).
        IF event = abap_true. current-kind = 'EVENT'. current-name = |{ word } { second }|. ENDIF.
        LOOP AT doc-scopes INTO DATA(span) WHERE first = head-row AND col_from = head-col.
          current-name = span-name. current-kind = span-kind. EXIT.
        ENDLOOP.
      ELSEIF word = 'ENDFORM' OR word = 'ENDFUNCTION' OR word = 'ENDMETHOD' OR word = 'ENDMODULE'.
        IF current IS NOT INITIAL. current-last = idx. APPEND current TO blocks. CLEAR current. ENDIF.
      ENDIF.
    ENDLOOP.
    IF current-kind = 'EVENT'.
      current-last = lines( doc-statements ). APPEND current TO blocks.
    ENDIF.
    IF blocks IS INITIAL AND doc-statements IS NOT INITIAL AND skip IS INITIAL AND options-anchor_line > 0.
      APPEND VALUE #( kind = 'FRAGMENT' name = answer-physical_include first = 1 last = lines( doc-statements ) ) TO blocks.
      issue( 'FRAGMENT_ONLY_OUTER_SCOPE_UNKNOWN' ).
    ENDIF.
    LOOP AT blocks INTO DATA(candidate).
      DATA(start) = doc-statements[ candidate-first ].
      DATA(finish) = doc-statements[ candidate-last ].
      CHECK start-from > 0 AND finish-to >= start-from.
      DATA(first) = doc-tokens[ start-from ].
      " 精确具名过程已唯一解析时，错用文档行不应掩盖整个过程。
      IF options-anchor_line > 0 AND lines( blocks ) = 1
        AND ( options-object_type = 'METH' OR options-object_type = 'FUNC' )
        AND to_upper( condense( options-object_name ) ) = candidate-name
        AND ( options-anchor_line < first-row OR options-anchor_line > finish-trow ).
        issue( 'ANCHOR_OUTSIDE_NAMED_SCOPE_USED_WHOLE_PROCEDURE' ).
        CLEAR: options-anchor_line, options-anchor_column.
      ENDIF.
      IF options-anchor_line > 0.
        CHECK first-row <= options-anchor_line AND finish-trow >= options-anchor_line.
        IF options-anchor_column > 0.
          IF first-row = options-anchor_line AND first-col >= options-anchor_column. CONTINUE. ENDIF.
          IF finish-trow = options-anchor_line AND finish-tcol + 1 < options-anchor_column. CONTINUE. ENDIF.
        ENDIF.
      ENDIF.
      IF block IS NOT INITIAL.
        answer-status = 'AMBIGUOUS'. answer-message = 'Choose one procedure by physical anchor_line and optional anchor_column.'. RETURN.
      ENDIF.
      block = candidate. answer-first_line = first-row. answer-last_line = finish-trow.
    ENDLOOP.
    IF block IS INITIAL.
      answer-status = 'NOT_FOUND'. answer-message = 'No supported procedure covers this location. Verify the physical object and line.'. RETURN.
    ENDIF.
    answer-scope_name = block-name. answer-scope_type = block-kind.
    answer-status = 'OK'.
  ENDMETHOD.

  METHOD guard_text.
    LOOP AT frames INTO DATA(frame).
      IF text IS NOT INITIAL. text = text && ' / '. ENDIF.
      text = text && frame-id.
      IF frame-branch IS NOT INITIAL. text = text && ' > ' && frame-branch. ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD part.
    IF pos > 0 AND pos <= lines( words ). value = words[ pos ]. ENDIF.
  ENDMETHOD.

  METHOD after.
    READ TABLE words WITH KEY table_line = marker TRANSPORTING NO FIELDS.
    CHECK sy-subrc = 0.
    DATA(pos) = sy-tabix + 1.
    WHILE pos <= lines( words ).
      value = words[ pos ].
      IF value <> 'TABLE' AND value <> 'CORRESPONDING' AND value <> 'FIELDS' AND value <> 'OF' AND value <> 'REFERENCE'.
        RETURN.
      ENDIF.
      CLEAR value. ADD 1 TO pos.
    ENDWHILE.
  ENDMETHOD.

  METHOD clean.
    name = token.
    CHECK token CA '@[('.
    REPLACE FIRST OCCURRENCE OF REGEX '^@' IN name WITH ''.
    REPLACE FIRST OCCURRENCE OF REGEX '\[\]$' IN name WITH ''.
    REPLACE FIRST OCCURRENCE OF REGEX '^(DATA|FIELD-SYMBOL)\(([^()]+)\)$' IN name WITH '$2'.
  ENDMETHOD.

  METHOD refers.
    DATA(name) = token.
    CHECK name IS NOT INITIAL AND symbol IS NOT INITIAL.
    IF name = symbol. yes = abap_true. RETURN. ENDIF.
    " 结构与其分量可以发生整体传递，相似名称不属于同一变量。
    DATA(size) = strlen( symbol ).
    IF strlen( name ) > size AND name(size) = symbol AND name+size(1) = '-'.
      yes = abap_true.
    ELSEIF strlen( name ) < size.
      size = strlen( name ).
      IF symbol(size) = name AND symbol+size(1) = '-'. yes = abap_true. ENDIF.
    ENDIF.
  ENDMETHOD.
  METHOD collect.
    " 扫描整个选中过程再分页。保留每个分支的位置，兄弟分支不能表示顺序必经。
    DATA native TYPE abap_bool.
    DATA total TYPE i.
    DATA loop_flag TYPE abap_bool.
    DATA title TYPE string.
    DATA open_selects TYPE STANDARD TABLE OF i WITH EMPTY KEY.
    DATA loop_selects TYPE SORTED TABLE OF i WITH UNIQUE KEY table_line.
    LOOP AT doc-statements INTO DATA(q) FROM block-first TO block-last.
      CHECK q-from > 0 AND q-to >= q-from AND q-to <= lines( doc-tokens ).
      IF doc-tokens[ q-from ]-str = 'SELECT'.
        DATA(single) = abap_false.
        DATA(package) = abap_false.
        LOOP AT doc-tokens INTO DATA(sql_word) FROM q-from TO q-to.
          IF sql_word-str = 'SINGLE' OR sql_word-str = 'TABLE'. single = abap_true. ENDIF.
          IF sql_word-str = 'PACKAGE'. package = abap_true. ENDIF.
        ENDLOOP.
        IF single IS INITIAL OR package = abap_true. APPEND q-from TO open_selects. ENDIF.
      ELSEIF doc-tokens[ q-from ]-str = 'ENDSELECT' AND open_selects IS NOT INITIAL.
        DATA(last) = lines( open_selects ).
        INSERT open_selects[ last ] INTO TABLE loop_selects.
        DELETE open_selects INDEX last.
      ENDIF.
    ENDLOOP.
    LOOP AT doc-statements INTO DATA(st) FROM block-first TO block-last.
      CHECK st-from > 0 AND st-to >= st-from AND st-to <= lines( doc-tokens ).
      DATA(head) = doc-tokens[ st-from ].
      IF in_range( head ) = abap_true. issue( 'MACRO_OR_TEST_SKIPPED' ). CONTINUE. ENDIF.
      IF head-str = 'EXEC' AND st-from < st-to AND doc-tokens[ st-from + 1 ]-str = 'SQL'.
        native = abap_true. issue( 'NATIVE_SQL_SKIPPED' ).
      ENDIF.
      IF head-str = 'ENDEXEC'. CLEAR native. CONTINUE. ENDIF.
      CHECK native IS INITIAL.
      total = total + st-to - st-from + 1.
      IF total > 60000 OR lines( steps ) >= 8000.
        answer-status = 'SCOPE_LIMIT'. answer-message = 'Procedure exceeds static analysis limit. Use READ_SOURCE in smaller ranges.'. RETURN.
      ENDIF.
      DATA(step) = VALUE ty_step( token_from = st-from event = VALUE #( line = head-row col = head-col + 1
        end_line = st-trow end_col = st-tcol + 1 ) ).
      " 旁证只有行号，遇到多个语句共用一行时不能唯一定位。原事件仍保留列号。
      IF ( st-from > 1 AND doc-tokens[ st-from - 1 ]-row = head-row )
        OR ( st-to < lines( doc-tokens ) AND doc-tokens[ st-to + 1 ]-row = st-trow ).
        step-shared_row = abap_true.
      ENDIF.
      LOOP AT doc-tokens INTO DATA(token) FROM st-from TO st-to.
        APPEND token-str TO step-words.
      ENDLOOP.
      DATA(word) = step-words[ 1 ].
      DATA(depth) = lines( frames ).
      IF depth > 64. answer-status = 'SCOPE_LIMIT'. answer-message = 'Nesting limit.'. RETURN. ENDIF.
      title = |{ word }@{ head-row }:{ head-col + 1 }|.
      IF word = 'ENDIF' OR word = 'ENDCASE' OR word = 'ENDLOOP' OR word = 'ENDDO' OR word = 'ENDWHILE'
        OR word = 'ENDTRY' OR word = 'ENDSELECT' OR word = 'ENDAT' OR word = 'ENDPROVIDE'.
        IF depth > 0 AND word = |END{ frames[ depth ]-opener }|.
          " 从内往外闭合。退出只归属最近的一层循环，不用展示页的最后一行猜终点。
          IF frames[ depth ]-loop = abap_true.
            DATA(lo) = frames[ depth ]-first_step.
            LOOP AT steps ASSIGNING FIELD-SYMBOL(<exit>) FROM lo WHERE closed = abap_false.
              CASE <exit>-event-kind.
                WHEN 'EXIT_LOOP'.
                  <exit>-event-relation = |若执行则跳过本循环其余语句，从 { title } 之后继续|.
                  IF step-shared_row IS INITIAL.
                    <exit>-owner_step = lo - 1.
                    <exit>-closing_row = head-row.
                  ENDIF.
                WHEN 'CONTINUE'.
                  <exit>-event-relation = |结束本次迭代，循环边界 { title }|.
                WHEN 'CHECK_FALSE'.
                  <exit>-event-relation = |条件不成立时结束本次迭代，循环边界 { title }|.
                WHEN OTHERS. CONTINUE.
              ENDCASE.
              <exit>-closed = abap_true.
            ENDLOOP.
          ENDIF.
          DELETE frames INDEX depth.
        ELSE.
          issue( 'UNBALANCED_CONTROL_CONTEXT' ).
        ENDIF.
        CONTINUE.
      ENDIF.
      IF word = 'ELSEIF' OR word = 'ELSE' OR word = 'WHEN' OR word = 'CATCH' OR word = 'CLEANUP'.
        IF depth > 0.
          IF frames[ depth ]-branch IS NOT INITIAL. partial( 'PRIOR_ALTERNATIVES_READ_SOURCE' ). ENDIF.
          frames[ depth ]-branch = title.
        ELSE.
          issue( 'UNBALANCED_CONTROL_CONTEXT' ).
        ENDIF.
      ENDIF.
      step-event-guards = guard_text( ).
      classify( CHANGING step = step ).
      IF step-event-kind IS NOT INITIAL.
        " 仅用词法摘要导航；不把省略空白、链式语句展开或长文本截断视为源码。
        LOOP AT step-words INTO DATA(piece).
          IF step-event-statement IS INITIAL. step-event-statement = piece.
          ELSE. step-event-statement = |{ step-event-statement } { piece }|. ENDIF.
          IF strlen( step-event-statement ) > 220.
            step-event-statement = step-event-statement(220) && '...'. partial( 'LONG_STATEMENT_READ_SOURCE' ). EXIT.
          ENDIF.
        ENDLOOP.
        facts( CHANGING step = step ).
        IF step-event-kind = 'BRANCH' OR step-event-kind = 'LOOP' OR word = 'SELECT'.
          INSERT VALUE #( id = title statement = step-event-statement ) INTO TABLE conditions.
        ENDIF.
        APPEND step TO steps.
      ENDIF.
      CLEAR loop_flag.
      CASE word.
        WHEN 'LOOP' OR 'WHILE' OR 'DO' OR 'PROVIDE'. loop_flag = abap_true.
        WHEN 'SELECT'.
          " 扫描器以语句块闭合为准，避免把单条查询当作循环。
          CHECK line_exists( loop_selects[ table_line = st-from ] ).
          loop_flag = abap_true. issue( 'SELECT_LOOP_VERIFY' ).
        WHEN 'AT'. CHECK lines( step-words ) >= 2. CHECK step-words[ 2 ] = 'FIRST' OR step-words[ 2 ] = 'LAST' OR step-words[ 2 ] = 'NEW' OR step-words[ 2 ] = 'END'.
        WHEN 'IF' OR 'CASE' OR 'TRY'.
        WHEN OTHERS. CONTINUE.
      ENDCASE.
      APPEND VALUE #( opener = word id = title loop = loop_flag first_step = lines( steps ) + 1 ) TO frames.
    ENDLOOP.
    IF frames IS NOT INITIAL OR native = abap_true. issue( 'UNBALANCED_CONTROL_CONTEXT' ). ENDIF.
  ENDMETHOD.

  METHOD static_target.
    " 只接受可按原名回读的语句。不解析动态目标、外部 PERFORM、异步或更新任务。
    DATA(op) = part( words = words pos = 1 ).
    DATA(two) = part( words = words pos = 2 ).
    DATA(three) = part( words = words pos = 3 ).
    IF op = 'PERFORM'.
      CHECK three IS INITIAL OR three = 'TABLES' OR three = 'USING' OR three = 'CHANGING'.
      FIND REGEX '^[A-Z_/][A-Z0-9_/]*$' IN two.
      IF sy-subrc = 0. name = two. ENDIF.
    ELSEIF op = 'CALL'.
      DATA(four) = part( words = words pos = 4 ).
      CHECK four IS INITIAL OR four = 'EXPORTING' OR four = 'IMPORTING' OR four = 'CHANGING'
        OR four = 'EXCEPTIONS' OR four = 'RECEIVING' OR four = 'TABLES'.
      IF two = 'FUNCTION'.
        FIND REGEX `^'([A-Z_/][A-Z0-9_/]*)'$` IN three IGNORING CASE SUBMATCHES name.
      ELSEIF two = 'METHOD' AND three <> 'OF'.
        " 保留接收者及接口限定名，只证明调用点，不能据此推定运行时的实现类。
        FIND REGEX '^([A-Z_/][A-Z0-9_/]*(=>|->))?([A-Z_/][A-Z0-9_/]*~)?[A-Z_/][A-Z0-9_/]*$' IN three.
        IF sy-subrc = 0. name = three. ENDIF.
      ENDIF.
    ENDIF.
    IF strlen( name ) > 96. CLEAR name. ENDIF.
  ENDMETHOD.

  METHOD bypasses.
    " 仅作过程内的条件旁证。与 events 的分页、符号匹配和条数独立，不证明实际执行。
    CHECK block-kind <> 'FRAGMENT' AND NOT line_exists( answer-issues[ table_line = 'UNBALANCED_CONTROL_CONTEXT' ] ).
    TYPES: BEGIN OF ty_choice, distance TYPE i, path TYPE ty_bypass, END OF ty_choice.
    DATA best TYPE STANDARD TABLE OF ty_choice WITH EMPTY KEY.
    DATA(count) = lines( steps ).
    " 逆序登记同一路径上的下一处直接调用。退出只可向上匹配本分支的共同前缀，
    " 不能横跨同级 ELSE/WHEN，也不能越过最内层循环的边界。
    TYPES: BEGIN OF ty_next, guards TYPE string, pos TYPE i, END OF ty_next.
    DATA sites TYPE HASHED TABLE OF ty_next WITH UNIQUE KEY guards.
    DO count TIMES.
      DATA(idx) = count + 1 - sy-index.
      READ TABLE steps INDEX idx ASSIGNING FIELD-SYMBOL(<s>).
      CHECK <s>-shared_row IS INITIAL.
      IF <s>-event-kind = 'CALL' AND <s>-dynamic IS INITIAL AND <s>-event-guards IS NOT INITIAL.
        <s>-site_name = static_target( <s>-words ).
        CHECK <s>-site_name IS NOT INITIAL.
        MODIFY TABLE sites FROM VALUE #( guards = <s>-event-guards pos = idx ).
        IF sy-subrc <> 0. INSERT VALUE #( guards = <s>-event-guards pos = idx ) INTO TABLE sites. ENDIF.
        CONTINUE.
      ENDIF.
      CHECK <s>-event-kind = 'EXIT_LOOP' AND <s>-closed = abap_true AND lines( <s>-words ) = 1
        AND <s>-owner_step > 0 AND <s>-owner_step < idx.
      READ TABLE steps INDEX <s>-owner_step ASSIGNING FIELD-SYMBOL(<root>).
      CHECK <root>-shared_row IS INITIAL AND <root>-event-kind = 'LOOP' AND <root>-event-end_line < <s>-event-line.
      DATA(op) = <root>-words[ 1 ].
      CHECK op = 'DO' OR op = 'LOOP' OR op = 'WHILE'.
      DATA(parent) = <s>-event-guards.
      DATA(best_pos) = count + 1.
      WHILE parent IS NOT INITIAL.
        READ TABLE sites WITH TABLE KEY guards = parent INTO DATA(found).
        IF sy-subrc = 0 AND found-pos < best_pos. best_pos = found-pos. ENDIF.
        REPLACE REGEX '[ ]*/[^/]*$' IN parent WITH ''.
        IF sy-subrc <> 0. EXIT. ENDIF.
      ENDWHILE.
      CHECK best_pos <= count AND best_pos > idx.
      READ TABLE steps INDEX best_pos ASSIGNING FIELD-SYMBOL(<site>).
      CHECK <s>-event-end_line < <site>-event-line AND <site>-event-end_line < <s>-closing_row.
      APPEND VALUE #( distance = abs( <s>-event-line - options-anchor_line )
        path = VALUE #( opening = <root>-event-line departure = <s>-event-line
          skipped = <site>-event-line closing = <s>-closing_row target = <site>-site_name closer = |END{ op }| ) ) TO best.
      SORT best BY distance path-departure.
      IF lines( best ) > 6. DELETE best INDEX 7. ENDIF.
    ENDDO.
    LOOP AT best INTO DATA(candidate). APPEND candidate-path TO answer-bypasses. ENDLOOP.
  ENDMETHOD.

  METHOD classify.
    DATA(w) = step-words.
    DATA(op) = w[ 1 ].
    DATA(two) = part( words = w pos = 2 ).
    DATA(three) = part( words = w pos = 3 ).
    DATA kind TYPE string.
    DATA hint TYPE string.
    DATA(loop) = CONV abap_bool( boolc( line_exists( frames[ loop = abap_true ] ) ) ).
    CASE op.
      WHEN 'IF' OR 'ELSEIF' OR 'ELSE' OR 'CASE' OR 'WHEN' OR 'TRY' OR 'CATCH' OR 'CLEANUP'.
        kind = 'BRANCH'.
      WHEN 'AT'.
        kind = 'BRANCH'.
      WHEN 'DO' OR 'WHILE' OR 'LOOP' OR 'PROVIDE'.
        kind = 'LOOP'.
        IF op = 'LOOP' AND two = 'AT'. step-src = three. ENDIF.
      WHEN 'CHECK'.
        kind = 'CHECK_FALSE'.
        IF loop = abap_true. hint = 'next iteration'. ELSE. hint = 'leave processing block'. ENDIF.
      WHEN 'EXIT'.
        IF loop = abap_true. kind = 'EXIT_LOOP'. hint = 'verify continuation after loop'.
        ELSE. kind = 'EXIT_BLOCK'. ENDIF.
      WHEN 'RETURN' OR 'CONTINUE' OR 'STOP' OR 'REJECT' OR 'LEAVE' OR 'RAISE' OR 'RESUME'.
        kind = op.
      WHEN 'MESSAGE'.
        kind = 'MESSAGE'.
        IF line_exists( w[ table_line = 'INTO' ] ). hint = 'format into field'.
        ELSE. hint = 'check message type and processing context'. ENDIF.
      WHEN 'CALL' OR 'PERFORM' OR 'SUBMIT'.
        kind = 'CALL'.
        DATA(fourth) = part( words = w pos = 4 ).
        IF op = 'CALL' AND two = 'FUNCTION' AND fourth = 'IN'
          AND part( words = w pos = 5 ) = 'UPDATE' AND part( words = w pos = 6 ) = 'TASK'.
          hint = 'registered for update'. kind = 'DEFERRED_CALL'.
        ELSEIF ( op = 'CALL' AND two = 'FUNCTION' AND ( fourth = 'DESTINATION' OR fourth = 'STARTING' OR fourth = 'IN' ) )
          OR ( op = 'PERFORM' AND three = 'ON' AND ( fourth = 'COMMIT' OR fourth = 'ROLLBACK' ) )
          OR ( op = 'SUBMIT' AND line_exists( w[ table_line = 'JOB' ] ) ).
          hint = 'check execution context'. kind = 'SPECIAL_CALL'.
        ENDIF.
        IF two CP '(*' OR three CP '(*' OR three CS '->(' OR three CS '=>(' OR
          ( two = 'FUNCTION' AND three NP '''*' ). step-dynamic = abap_true. ENDIF.
      WHEN 'CLEAR' OR 'FREE' OR 'REFRESH' OR 'UNASSIGN'.
        kind = 'RESET'. step-dst = two.
        IF two = 'MEMORY' OR two = 'OBJECT'. CLEAR step-dst. ENDIF.
      WHEN 'ASSIGN'.
        kind = 'ALIAS'. step-src = two. step-dst = after( words = w marker = 'TO' ).
        IF two CP '(*' OR two = 'COMPONENT' OR two = 'TABLE'. step-dynamic = abap_true. CLEAR step-src. ENDIF.
      WHEN 'MOVE' OR 'MOVE-CORRESPONDING'.
        kind = op. step-src = two. step-dst = after( words = w marker = 'TO' ).
        IF op = 'MOVE-CORRESPONDING'. hint = 'verify common components'. ENDIF.
      WHEN 'APPEND' OR 'COLLECT'.
        kind = op. step-src = two. step-dst = after( words = w marker = 'TO' ).
        IF op = 'APPEND' AND two = 'LINES'.
          LOOP AT w INTO DATA(separator) WHERE table_line = 'TO'.
            step-dst = part( words = w pos = sy-tabix + 1 ).
          ENDLOOP.
        ENDIF.
        IF op = 'COLLECT'. step-dst = after( words = w marker = 'INTO' ). ENDIF.
        IF two = 'LINES'. step-src = after( words = w marker = 'OF' ). ENDIF.
        IF two = 'INITIAL'. CLEAR step-src. ENDIF.
      WHEN 'READ'.
        IF two = 'TABLE'. kind = 'READ_TABLE'. step-src = three. ELSE. kind = 'READ'. ENDIF.
      WHEN 'SELECT' OR 'FETCH'.
        kind = 'DB_READ'.
        step-dst = after( words = w marker = 'INTO' ).
        IF step-dst IS INITIAL. step-dst = after( words = w marker = 'APPENDING' ). ENDIF.
        hint = 'verify projection and host fields'.
      WHEN 'INSERT' OR 'MODIFY' OR 'DELETE' OR 'UPDATE'.
        kind = op. step-dst = two.
        IF two = 'TABLE'. step-dst = three. ENDIF.
        step-src = after( words = w marker = 'FROM' ).
        IF op = 'INSERT' AND line_exists( w[ table_line = 'INTO' ] ).
          step-src = two. step-dst = after( words = w marker = 'INTO' ).
          IF two = 'LINES'. step-src = after( words = w marker = 'OF' ). ENDIF.
          IF two = 'INITIAL'. CLEAR step-src. ENDIF.
        ENDIF.
        IF op = 'DELETE'.
          IF two = 'FROM'. step-dst = three.
          ELSEIF two = 'ADJACENT'. step-dst = step-src.
          ELSEIF two = 'DATASET' OR two = 'REPORT' OR two = 'MEMORY' OR two = 'DATABASE'.
            CLEAR step-dst.
          ENDIF.
          CLEAR step-src.
        ENDIF.
        hint = 'check table kind and key'.
      WHEN 'IMPORT' OR 'EXPORT' OR 'COMMIT' OR 'ROLLBACK' OR 'ENHANCEMENT' OR 'ENHANCEMENT-POINT'
        OR 'ENHANCEMENT-SECTION' OR 'INCLUDE' OR 'SET' OR 'AUTHORITY-CHECK'.
        kind = op.
      WHEN 'FORM' OR 'FUNCTION' OR 'METHOD' OR 'MODULE' OR 'ENDFORM' OR 'ENDFUNCTION' OR 'ENDMETHOD' OR 'ENDMODULE'.
        RETURN.
      WHEN 'DATA' OR 'TYPES' OR 'CONSTANTS' OR 'STATICS' OR 'FIELD-SYMBOLS'.
        kind = 'DECLARATION'.
      WHEN OTHERS.
        IF two = '=' OR two = '?='.
          kind = 'ASSIGNMENT'. step-dst = op.
          IF lines( w ) = 3. step-src = three. ELSE. hint = 'expression'. ENDIF.
        ELSEIF op CS '(' AND ( op CS '->' OR op CS '=>' OR op CP '*(' ).
          kind = 'CALL'.
          IF op CS '->(' OR op CS '=>('. step-dynamic = abap_true. ENDIF.
        ELSE.
          kind = 'REFERENCE'.
        ENDIF.
    ENDCASE.
    IF op = 'READ' OR op = 'LOOP'.
      step-dst = after( words = w marker = 'INTO' ).
      IF step-dst IS INITIAL. step-dst = after( words = w marker = 'ASSIGNING' ). ENDIF.
    ENDIF.
    IF step-dynamic = abap_true. hint = 'dynamic target unresolved'. issue( 'DYNAMIC_TARGET' ). ENDIF.
    step-src = clean( step-src ). step-dst = clean( step-dst ).
    IF step-src IS NOT INITIAL. hint = |{ hint } from { step-src }|. ENDIF.
    IF step-dst IS NOT INITIAL. hint = |{ hint } to { step-dst }|. ENDIF.
    step-event-relation = condense( hint ). step-event-kind = kind.
  ENDMETHOD.
  METHOD follow_calls.
    " 只沿用户查询符号对应的同页具名实参核对下一层。子调用复用活动源码准入和指定包，不递归。
    TYPES: BEGIN OF ty_seen,
             obj TYPE string, formal TYPE string, snapshot TYPE ty_hop,
           END OF ty_seen.
    DATA cache TYPE HASHED TABLE OF ty_seen WITH UNIQUE KEY obj formal.
    LOOP AT answer-bindings INTO DATA(b) WHERE on_symbol = abap_true.
      IF lines( answer-hops ) >= 6. partial( 'CALL_HOPS_PARTIAL' ). EXIT. ENDIF.
      DATA(hop) = VALUE ty_hop( call_line = b-call_line call_col = b-call_col binding_line = b-line formal = b-formal
        actual = b-actual transfer = b-transfer status = 'TARGET_UNVERIFIED' ).
      READ TABLE answer-events WITH KEY line = b-call_line col = b-call_col INTO DATA(site).
      IF sy-subrc <> 0 OR site-kind <> 'CALL'.
        hop-status = 'EXECUTION_CONTEXT_UNVERIFIED'.
      ELSEIF clean( b-actual ) <> answer-symbol.
        hop-status = 'COMPONENT_MAPPING_UNVERIFIED'.
      ELSE.
        DATA(obj) = b-call_name.
        REPLACE FIRST OCCURRENCE OF REGEX '\($' IN obj WITH ''.
        DATA(kind) = CONV string( '' ).
        FIND REGEX `^'[A-Z_/][A-Z0-9_/]*'$` IN obj IGNORING CASE.
        IF sy-subrc = 0.
          REPLACE ALL OCCURRENCES OF '''' IN obj WITH ''. obj = to_upper( obj ). kind = 'FUNC'.
        ELSE.
          FIND REGEX '^[A-Z_/][A-Z0-9_/]*=>[A-Z_/][A-Z0-9_/]*$' IN obj.
          IF sy-subrc = 0. kind = 'METH'. ENDIF.
        ENDIF.
        IF kind IS NOT INITIAL.
          READ TABLE cache WITH TABLE KEY obj = obj formal = b-formal INTO DATA(seen).
          IF sy-subrc = 0.
            hop = seen-snapshot.
            hop-call_line = b-call_line. hop-call_col = b-call_col. hop-binding_line = b-line.
            hop-actual = b-actual. hop-transfer = b-transfer.
          ELSEIF lines( cache ) >= 3.
            hop-status = 'TARGET_LIMIT'.
          ELSE.
            " 无法确认真实派发时只返回调用点。禁止由同名变量猜测接收者或继承实现。
            TRY.
                DATA(child) = NEW zcl_ai_code_trace( ).
                child->local_only = abap_true.
                DATA(res) = child->trace( input = VALUE #( object_type = kind object_name = obj
                  package_name = options-package_name symbol = b-formal max_results = 1 ) flow = abap_true ).
                IF res-status = 'OK' AND res-physical_include IS NOT INITIAL AND res-events IS NOT INITIAL
                  AND res-scope_type <> 'FRAGMENT' AND ( options-package_name IS INITIAL OR res-package_name = options-package_name ).
                  hop-target_type = kind. hop-target_name = obj. hop-status = 'STATIC_REFERENCE'.
                  hop-physical_include = res-physical_include. hop-package_name = res-package_name.
                  hop-first_line = res-first_line. hop-last_line = res-last_line.
                  hop-first_reference = res-events[ 1 ]. hop-direct_mentions = res-match_count.
                  IF res-truncated = abap_true OR res-issues IS NOT INITIAL. hop-partial = abap_true. ENDIF.
                ENDIF.
              CATCH cx_root.
                hop-status = 'TARGET_UNVERIFIED'.
            ENDTRY.
            INSERT VALUE #( obj = obj formal = b-formal snapshot = hop ) INTO TABLE cache.
          ENDIF.
        ENDIF.
      ENDIF.
      IF hop-status <> 'STATIC_REFERENCE'. partial( 'CALL_TARGET_PARTIAL' ). ENDIF.
      APPEND hop TO answer-hops.
    ENDLOOP.
  ENDMETHOD.

  METHOD partial.
    answer-facts_partial = abap_true. issue( reason ).
  ENDMETHOD.

  METHOD record_context.
    " 单独列出本页条件，ELSE / WHEN 同时携带外层开启点。坐标均来自同一份扫描。
    CHECK guards IS NOT INITIAL.
    DATA parts TYPE string_table.
    DATA(key) = guards.
    REPLACE ALL OCCURRENCES OF '>' IN key WITH '/'.
    SPLIT key AT '/' INTO TABLE parts.
    LOOP AT parts INTO DATA(segment).
      DATA(id) = condense( segment ).
      CHECK NOT line_exists( answer-guard_sites[ id = id ] ).
      IF lines( answer-guard_sites ) >= 24. partial( 'GUARD_SITES_PARTIAL' ). EXIT. ENDIF.
      READ TABLE conditions WITH TABLE KEY id = id INTO DATA(item).
      IF sy-subrc = 0.
        INSERT item INTO TABLE answer-guard_sites.
      ELSE. partial( 'GUARD_SITE_UNAVAILABLE' ). ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD facts.
    " 词法事实与推测的值传播分开。只记录能判定的直接操作，不把前一步赋值当成唯一写入分量。
    ASSIGN step-event TO FIELD-SYMBOL(<e>).
    DATA(w) = step-words.
    CASE <e>-kind.
      WHEN 'CHECK_FALSE'.
        IF line_exists( frames[ loop = abap_true ] ). <e>-effect = 'NEXT_ITERATION_IF_FALSE'.
        ELSEIF block-kind <> 'FRAGMENT' AND block-kind <> 'EVENT' AND block-kind IS NOT INITIAL
          AND NOT line_exists( answer-issues[ table_line = 'UNBALANCED_CONTROL_CONTEXT' ] ).
          <e>-effect = 'LEAVE_PROCEDURE_IF_FALSE'.
        ELSE. <e>-effect = 'LEAVE_BLOCK_IF_FALSE'. ENDIF.
      WHEN 'READ_TABLE'.
        <e>-source_operand = step-src.
        DATA(at_transport) = line_index( w[ table_line = 'TRANSPORTING' ] ).
        IF at_transport > 0 AND part( words = w pos = at_transport + 1 ) = 'NO'
          AND part( words = w pos = at_transport + 2 ) = 'FIELDS'.
          <e>-effect = 'EXISTENCE_ONLY'. CLEAR step-dst.
        ELSEIF line_exists( w[ table_line = 'INTO' ] ) AND
          part( words = w pos = line_index( w[ table_line = 'INTO' ] ) - 1 ) = 'REFERENCE'.
          <e>-effect = 'REFERENCE_ON_HIT'.
        ELSEIF line_exists( w[ table_line = 'INTO' ] ).
          <e>-effect = COND #( WHEN line_exists( w[ table_line = 'TRANSPORTING' ] ) THEN 'READ_FIELDS_ON_HIT' ELSE 'READ_ROW_ON_HIT' ).
        ELSEIF line_exists( w[ table_line = 'ASSIGNING' ] ) AND step-dst CP '<*>'.
          <e>-effect = 'ALIAS_ON_HIT'.
        ENDIF.
        <e>-target_operand = step-dst.
      WHEN 'INSERT' OR 'APPEND'.
        CHECK <e>-kind = 'APPEND' OR line_exists( w[ table_line = 'INTO' ] ).
        CHECK step-dst IS NOT INITIAL AND step-src IS NOT INITIAL.
        CHECK w[ 2 ] <> 'REPORT' AND w[ 2 ] <> 'INTO' AND w[ 2 ] <> 'VALUE' AND w[ 2 ] <> 'CORRESPONDING'.
        CHECK w[ 2 ] = 'LINES' OR ( <e>-kind = 'INSERT' AND part( words = w pos = 3 ) = 'INTO' )
          OR ( <e>-kind = 'APPEND' AND part( words = w pos = 3 ) = 'TO' ).
        <e>-effect = COND #( WHEN w[ 2 ] = 'LINES' THEN 'ADD_LINES' ELSE 'ADD_ROW_FROM_OPERAND' ).
        <e>-source_operand = step-src. <e>-target_operand = step-dst.
      WHEN 'MOVE' OR 'ASSIGNMENT' OR 'MOVE-CORRESPONDING' OR 'LOOP' OR 'DB_READ' OR 'RESET'.
        <e>-source_operand = step-src. <e>-target_operand = step-dst.
        IF <e>-kind = 'LOOP'. <e>-effect = 'ITERATE_SOURCE'.
        ELSEIF <e>-kind = 'MOVE-CORRESPONDING'. <e>-effect = 'MATCHING_COMPONENTS_ONLY'.
        ELSEIF w[ 1 ] = 'UNASSIGN'. <e>-effect = 'DETACH_ALIAS'.
        ELSEIF <e>-kind = 'RESET'. <e>-effect = 'RESET_TARGET'.
        ELSEIF <e>-kind = 'ASSIGNMENT' AND step-src IS INITIAL.
          <e>-effect = 'EXPRESSION_VERIFY'.
          LOOP AT w INTO DATA(term) FROM 3.
            IF term CP '*(' AND term <> '('. partial( 'EXPRESSION_BINDINGS_READ_SOURCE' ). EXIT. ENDIF.
          ENDLOOP.
        ENDIF.
      WHEN 'MESSAGE'.
        IF line_exists( w[ table_line = 'INTO' ] ). <e>-effect = 'FORMAT_INTO'.
        ELSE. <e>-effect = 'REQUIRES_PROCESSING_CONTEXT'. ENDIF.
      WHEN 'DEFERRED_CALL'. <e>-effect = 'REGISTERED_NOT_EXECUTED_HERE'.
      WHEN 'EXIT_LOOP'. <e>-effect = 'LEAVE_INNERMOST_LOOP'.
      WHEN 'RETURN' OR 'EXIT_BLOCK'. <e>-effect = 'LEAVE_BLOCK'.
    ENDCASE.
  ENDMETHOD.

  METHOD binding_map.
    " CALL 语句从调用者看方向。仅收纳完整、具名、单一实参，不拆表达式或把异常映射算作传参。
    DATA(w) = step-words.
    DATA(op) = w[ 1 ].
    DATA(n) = lines( w ).
    CHECK n >= 4.
    IF step-shared_row = abap_true. partial( 'CHAIN_BINDING_READ_SOURCE' ). RETURN. ENDIF.
    DATA(first) = 4.
    DATA(dir) = CONV string( '' ).
    DATA name TYPE string.
    IF op = 'CALL' AND ( w[ 2 ] = 'METHOD' OR w[ 2 ] = 'FUNCTION' OR w[ 2 ] = 'BADI' ).
      name = w[ 3 ].
    ELSEIF op CP '*(' AND ( op CS '->' OR op CS '=>' OR op CO 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/~(' ).
      first = 2. name = op. dir = 'EXPORTING'.
    ELSE. RETURN. ENDIF.
    IF step-dynamic = abap_true. partial( 'DYNAMIC_BINDING_UNVERIFIED' ). RETURN. ENDIF.
    IF strlen( name ) > 120. partial( 'CALL_NAME_LIMIT' ). RETURN. ENDIF.
    DATA(idx) = first.
    WHILE idx <= n.
      DATA(formal) = w[ idx ].
      IF formal = ')' OR formal = 'EXCEPTIONS'. EXIT. ENDIF.
      DATA(next) = part( words = w pos = idx + 1 ).
      IF next <> '='.
        CASE formal.
          WHEN 'EXPORTING' OR 'IMPORTING' OR 'TABLES' OR 'CHANGING' OR 'RECEIVING'.
            dir = formal. ADD 1 TO idx. CONTINUE.
          WHEN 'IN' OR 'UPDATE' OR 'TASK' OR 'BACKGROUND' OR 'LOCAL'.
            IF dir IS INITIAL. ADD 1 TO idx. CONTINUE. ENDIF.
        ENDCASE.
        partial( 'COMPLEX_BINDING_READ_SOURCE' ). EXIT.
      ENDIF.
      IF dir IS INITIAL OR idx + 2 > n. partial( 'COMPLEX_BINDING_READ_SOURCE' ). EXIT. ENDIF.
      DATA(arg) = w[ idx + 2 ].
      DATA(after_arg) = part( words = w pos = idx + 3 ).
      IF arg CS '(' AND arg NP 'DATA(*)' AND arg NP 'FIELD-SYMBOL(*)'.
        partial( 'COMPLEX_BINDING_READ_SOURCE' ). EXIT.
      ENDIF.
      IF after_arg IS NOT INITIAL AND after_arg <> ')' AND after_arg <> 'EXCEPTIONS'
        AND after_arg <> 'EXPORTING' AND after_arg <> 'IMPORTING' AND after_arg <> 'TABLES'
        AND after_arg <> 'CHANGING' AND after_arg <> 'RECEIVING' AND part( words = w pos = idx + 4 ) <> '='.
        partial( 'COMPLEX_BINDING_READ_SOURCE' ). EXIT.
      ENDIF.
      FIND REGEX '^[A-Z_/][A-Z0-9_/]*$' IN formal.
      IF sy-subrc <> 0. partial( 'COMPLEX_BINDING_READ_SOURCE' ). EXIT. ENDIF.
      DATA(operand) = clean( arg ).
      FIND REGEX '^([A-Z_/][A-Z0-9_/]*|<[A-Z0-9_]+>)((->|=>|-)[A-Z0-9_/~]+)*$' IN operand.
      IF sy-subrc <> 0 OR strlen( arg ) > 120.
        partial( 'EXPRESSION_OR_LITERAL_NOT_FOLLOWED' ). ADD 3 TO idx. CONTINUE.
      ENDIF.
      " 为页面后段直接匹配的实参留位，避免前几处长签名耗尽整页。
      IF lines( answer-bindings ) >= 50. partial( 'BINDINGS_LIMIT' ). EXIT. ENDIF.
      IF lines( answer-bindings ) >= 36 AND refers( token = operand symbol = answer-symbol ) = abap_false.
        partial( 'BINDINGS_LIMIT' ). ADD 3 TO idx. CONTINUE.
      ENDIF.
      READ TABLE doc-tokens INDEX step-token_from + idx - 1 INTO DATA(tok).
      IF sy-subrc <> 0. partial( 'BINDING_POSITION_UNAVAILABLE' ). EXIT. ENDIF.
      DATA(pair) = VALUE ty_binding( call_line = step-event-line call_col = step-event-col line = tok-row col = tok-col + 1
        call_name = name direction = dir formal = formal actual = arg on_symbol = refers( token = operand symbol = answer-symbol )
        transfer = COND #( WHEN dir = 'EXPORTING' THEN 'TO_CALLEE'
                           WHEN dir = 'IMPORTING' OR dir = 'RECEIVING' THEN 'TO_CALLER' ELSE 'BIDIRECTIONAL' ) ).
      APPEND pair TO answer-bindings.
      ADD 3 TO idx.
    ENDWHILE.
  ENDMETHOD.

  METHOD compatible.
    " 每一层用开启语句的物理坐标区分。相同 IF/CASE 的不同分支不能直接相连。
    yes = abap_true.
    CHECK left IS NOT INITIAL AND right IS NOT INITIAL AND left <> right.
    DATA a TYPE string_table. DATA b TYPE string_table.
    SPLIT left AT '/' INTO TABLE a. SPLIT right AT '/' INTO TABLE b.
    LOOP AT a INTO DATA(x).
      DATA(pos) = sy-tabix.
      IF pos > lines( b ). RETURN. ENDIF.
      DATA(y) = b[ pos ].
      " 分隔符两边可能有空格。父路径的末层与嵌套路径的同层要按同一格式比较。
      CHECK condense( x ) <> condense( y ).
      DATA lx TYPE string. DATA ly TYPE string. DATA rest TYPE string.
      SPLIT x AT '>' INTO lx rest. SPLIT y AT '>' INTO ly rest.
      IF condense( lx ) = condense( ly ). yes = abap_false. ENDIF.
      RETURN.
    ENDLOOP.
  ENDMETHOD.

  METHOD follow.
    " 正向与反向各走一次。只跟随有界的候选副本，不用变量名跨过程拼接。
    DATA(count) = lines( steps ).
    DATA(base) = lines( watched ).
    DO count TIMES.
      DATA(i) = sy-index.
      IF backward = abap_true. i = count + 1 - i. ENDIF.
      READ TABLE steps INDEX i ASSIGNING FIELD-SYMBOL(<step>).
      CHECK <step>-dst IS NOT INITIAL.
      DATA(src) = <step>-src. DATA(dst) = <step>-dst.
      IF backward = abap_true. src = <step>-dst. dst = <step>-src. ENDIF.
      DATA(guards) = <step>-event-guards.
      DATA(n) = lines( watched ).
      LOOP AT watched ASSIGNING FIELD-SYMBOL(<link>) TO n.
        DATA(idx) = sy-tabix.
        CHECK idx = 1 OR idx > base.
        CHECK <link>-first <= i AND <link>-last >= i.
        CHECK compatible( left = <link>-guards right = guards ) = abap_true.
        " 派生副本的无条件覆盖或清空在此截断。条件覆盖不能作为原值延续的证明。
        IF idx > 1 AND <link>-name = <step>-dst AND <step>-src <> <step>-dst
          AND ( <step>-event-kind = 'RESET' OR <step>-event-kind = 'MOVE'
          OR <step>-event-kind = 'ASSIGNMENT' OR <step>-event-kind = 'ALIAS' ).
          IF backward = abap_true. <link>-first = i. ELSE. <link>-last = i. ENDIF.
          IF guards IS NOT INITIAL AND guards <> <link>-guards. issue( 'CONDITIONAL_REBIND_VERIFY' ). ENDIF.
        ENDIF.
        CHECK <step>-dynamic IS INITIAL AND src IS NOT INITIAL AND dst IS NOT INITIAL AND src <> dst.
        DATA(target) = dst.
        IF src <> <link>-name.
          DATA(size) = strlen( src ).
          CHECK strlen( <link>-name ) > size AND <link>-name(size) = src AND <link>-name+size(1) = '-'.
          CHECK <step>-event-kind = 'MOVE-CORRESPONDING' OR <step>-event-kind = 'ASSIGNMENT'
             OR <step>-event-kind = 'MOVE' OR <step>-event-kind = 'READ_TABLE' OR <step>-event-kind = 'LOOP'.
          target = dst && <link>-name+size.
          issue( 'COMPONENT_MAPPING_UNVERIFIED' ).
        ENDIF.
        CHECK target <> answer-symbol.
        FIND REGEX '^([A-Z_/][A-Z0-9_/]*|<[A-Z0-9_]+>)((->|=>|-)[A-Z0-9_/~]+)*$' IN target.
        CHECK sy-subrc = 0 AND target <> 'SPACE' AND target <> 'ABAP_TRUE' AND target <> 'ABAP_FALSE'.
        IF lines( watched ) >= 12. issue( 'LINK_LIMIT' ). CONTINUE. ENDIF.
        DATA(next_guard) = guards.
        IF next_guard IS INITIAL. next_guard = <link>-guards. ENDIF.
        IF backward = abap_true.
          APPEND VALUE #( name = target first = 1 last = i guards = next_guard ) TO watched.
        ELSE.
          APPEND VALUE #( name = target first = i last = count guards = next_guard ) TO watched.
        ENDIF.
        EXIT.
      ENDLOOP.
    ENDDO.
  ENDMETHOD.

  METHOD filter.
    IF flow = abap_true.
      APPEND VALUE #( name = answer-symbol first = 1 last = lines( steps ) ) TO watched.
      " 子过程只摘录直接出现的形参，间接候选不得成为首个提及点。
      IF local_only = abap_false. follow( abap_false ). follow( abap_true ). ENDIF.
      answer-message = 'Static references and possible transfers in this scope. Check branches, aliases, rebinding, keys and actual parameters in READ_SOURCE. No runtime values.'.
    ELSE.
      answer-message = 'Static control sites in source order. Guards use line:column. Alternatives and prior exits may prevent execution. Verify callees separately.'.
      " 长过程从锚点附近开始，显式披露前方未展示的事件。再次从过程起点查可看完整前缀。
      IF options-anchor_line > 0.
        LOOP AT steps ASSIGNING FIELD-SYMBOL(<prior>).
          IF <prior>-event-end_line >= options-anchor_line. EXIT. ENDIF.
          IF <prior>-event-kind <> 'REFERENCE' AND <prior>-event-kind <> 'DECLARATION'.
            ADD 1 TO answer-earlier_events.
          ENDIF.
        ENDLOOP.
        answer-earlier_events = nmax( val1 = 0 val2 = answer-earlier_events - options-max_results DIV 4 ).
        IF answer-earlier_events > 0. issue( 'PREFIX_OMITTED_USE_PROCEDURE_START' ). ENDIF.
      ENDIF.
    ENDIF.
    DATA bytes TYPE i.
    LOOP AT steps ASSIGNING FIELD-SYMBOL(<s>).
      DATA(step_idx) = sy-tabix.
      DATA(e) = <s>-event.
      IF local_only = abap_true AND e-kind = 'DECLARATION'. CONTINUE. ENDIF.
      IF flow = abap_true.
        DATA(hit) = abap_false.
        DATA(call) = CONV abap_bool( boolc( e-kind = 'CALL' OR e-kind = 'DEFERRED_CALL' OR e-kind = 'SPECIAL_CALL' ) ).
        " 优先直接引用；命名实参的等号左边属于被调过程。
        LOOP AT watched INTO DATA(link) WHERE first <= step_idx AND last >= step_idx.
          CHECK compatible( left = link-guards right = e-guards ) = abap_true.
          LOOP AT <s>-words INTO DATA(raw).
            DATA(pos) = sy-tabix.
            IF pos < lines( <s>-words ) AND <s>-words[ pos + 1 ] = '=' AND
              ( call = abap_true OR ( e-effect = 'EXPRESSION_VERIFY' AND pos > 2 ) OR
                ( e-kind = 'READ_TABLE' AND pos > 3 ) ). CONTINUE. ENDIF.
            IF refers( token = clean( raw ) symbol = link-name ) = abap_true.
              hit = abap_true. EXIT.
            ENDIF.
          ENDLOOP.
          IF hit = abap_true. EXIT. ENDIF.
        ENDLOOP.
        CHECK hit = abap_true.
        IF link-name <> answer-symbol. e-relation = |possible via { link-name } { e-relation }|. ENDIF.
      ELSE.
        CHECK e-kind <> 'REFERENCE' AND e-kind <> 'DECLARATION'.
      ENDIF.
      ADD 1 TO answer-match_count.
      CHECK answer-match_count - answer-earlier_events > options-offset.
      IF lines( answer-events ) >= options-max_results OR bytes >= 12000.
        answer-truncated = abap_true. answer-next_offset = options-offset + lines( answer-events ). CONTINUE.
      ENDIF.
      bytes = bytes + strlen( e-statement ) + strlen( e-guards ) + strlen( e-relation ) + 140.
      record_context( e-guards ).
      IF e-kind = 'CALL' OR e-kind = 'DEFERRED_CALL' OR e-kind = 'SPECIAL_CALL'.
        DATA(first_pair) = lines( answer-bindings ) + 1.
        binding_map( <s> ).
        IF flow = abap_true.
          LOOP AT answer-bindings INTO DATA(pair) FROM first_pair.
            CHECK refers( token = clean( pair-actual ) symbol = link-name ) = abap_true.
            e-relation = |{ e-relation } { pair-direction } { pair-formal } = { pair-actual }|.
            IF strlen( e-relation ) > 200. partial( 'PARAMETERS_PARTIAL' ). EXIT. ENDIF.
          ENDLOOP.
        ENDIF.
      ENDIF.
      APPEND e TO answer-events.
    ENDLOOP.
    IF answer-events IS NOT INITIAL AND NOT line_exists( answer-issues[ table_line = 'UNBALANCED_CONTROL_CONTEXT' ] ).
      " 退出条件单列，不修改事件总数或分页。与当前变量无关的检查也可能阻断后续调用。
      LOOP AT steps ASSIGNING FIELD-SYMBOL(<gate>) WHERE event-effect = 'LEAVE_PROCEDURE_IF_FALSE'.
        IF lines( answer-block_stops ) >= 8. partial( 'BLOCK_STOPS_PARTIAL' ). EXIT. ENDIF.
        APPEND VALUE #( line = <gate>-event-line col = <gate>-event-col condition = <gate>-event-statement
          guards = <gate>-event-guards effect = <gate>-event-effect ) TO answer-block_stops.
        record_context( <gate>-event-guards ).
      ENDLOOP.
    ENDIF.
    " 较长页压缩时优先带出本页退出与循环边界。仍需回读条件及退出后的处理。
    IF flow = abap_false.
      DATA shown TYPE i.
      LOOP AT answer-events INTO DATA(jump) WHERE kind = 'EXIT_LOOP'.
        CHECK jump-relation CS '@'.
        answer-message = answer-message && | 第 { jump-line } 行 EXIT { jump-relation }。|.
        ADD 1 TO shown.
        IF shown = 3. EXIT. ENDIF.
      ENDLOOP.
    ENDIF.
    IF answer-match_count = 0. answer-status = 'NOT_FOUND'.
    ELSEIF answer-events IS INITIAL. answer-status = 'PAGE_EXHAUSTED'. ENDIF.
  ENDMETHOD.
ENDCLASS.
