" 查表证据只读格式化。窗口、归档、时钟及恢复判断仍由会话控制。
CLASS lcl_table_evidence DEFINITION FINAL CREATE PRIVATE.
  PUBLIC SECTION.
    CLASS-METHODS sql_columns IMPORTING result TYPE zcl_ai_tool_read_table_data=>ty_result limit TYPE i RETURNING VALUE(text) TYPE string.
    CLASS-METHODS table_excerpt IMPORTING receipt TYPE string limit TYPE i RETURNING VALUE(text) TYPE string.
ENDCLASS.

CLASS lcl_table_evidence IMPLEMENTATION.
  METHOD sql_columns.
    " 以工具实际输出的标题为准，保留聚合表达式。仅记录列定义，不复制金额、单位值或筛选值。
    DATA item TYPE string.
    DATA used TYPE i.
    LOOP AT result-columns INTO DATA(col).
      DATA(pos) = sy-tabix.
      item = | 第{ pos }列 { col-label }|.
      IF col-source_table IS NOT INITIAL.
        item = |{ item } ({ col-source_alias } { col-source_table }-{ col-source_field })|.
      ENDIF.
      IF col-data_type = 'CURR' OR col-data_type = 'QUAN'.
        item = |{ item } { col-data_type } DDIC小数位{ col-decimals }|.
        IF col-reference_field IS NOT INITIAL.
          item = |{ item } 参考{ col-reference_table }-{ col-reference_field }|.
        ENDIF.
        IF col-reference_position > 0 AND col-reference_position <= lines( result-columns ).
          item = |{ item }(第{ col-reference_position }列)|.
        ELSE.
          item = item && '（无可定位参考列）'.
        ENDIF.
      ENDIF.
      IF strlen( text ) + strlen( item ) + 20 > limit. EXIT. ENDIF.
      text = text && item && '。'. ADD 1 TO used.
    ENDLOOP.
    IF used < lines( result-columns ) AND strlen( text ) + 12 <= limit.
      text = text && '部分列定义未展示。'.
    ENDIF.
  ENDMETHOD.

  METHOD table_excerpt.
    " 仅缩短送模副本，整行、全部列定义和同一行金额元数据同时保留或省略。原始工具契约不变。
    DATA result TYPE zcl_ai_tool_read_table_data=>ty_result.
    DATA(unverified) = CONV string( 'READ_TABLE_DATA 证据不足，无法确认结果。' ).
    text = COND #( WHEN limit >= strlen( unverified ) THEN unverified ELSE '' ).
    IF receipt CP '已归档的 SAP 表查询摘要*'.
      IF strlen( receipt ) <= limit. text = receipt. ENDIF.
      RETURN.
    ENDIF.
    TRY.
        zcl_llm_common=>from_json( EXPORTING json = receipt CHANGING data = result ).
        CHECK result-status IS NOT INITIAL.
        DATA(header) = |READ_TABLE_DATA { result-status }。|.
        IF result-status <> 'OK' AND result-status <> 'NO_ROWS'.
          DATA(issue) = header && result-message.
          IF strlen( issue ) <= limit.
            text = issue.
          ELSEIF strlen( header ) <= limit.
            text = header.
          ENDIF.
          RETURN.
        ENDIF.
        DATA(total) = lines( result-rows ).
        header = |{ header }原回执返回 { total } 行，仅为结果行数，统计值以聚合列为准。|.
        IF result-more_rows = abap_true. header = header && '原回执行已截断。'. ENDIF.
        IF result-projection_limited = abap_true. header = header && '原回执列不全。'. ENDIF.
        DATA(count) = nmin( val1 = 2 val2 = total ).
        WHILE count > 0 AND result-columns IS NOT INITIAL.
          DATA(first_omitted) = count + 1.
          DELETE result-rows FROM first_omitted.
          DELETE result-amounts WHERE row_index > count.
          DATA(view) = |{ header }以下为前 { count } 行，未列出的值未知。|
            && cl_abap_char_utilities=>newline && zcl_llm_common=>to_json( data = result compress = abap_false ).
          IF strlen( view ) <= limit. text = view. RETURN. ENDIF.
          SUBTRACT 1 FROM count.
        ENDWHILE.
        header = header && '未展示单元格，不能据此回答数值。'.
        IF strlen( header ) <= limit.
          text = header && sql_columns( result = result limit = limit - strlen( header ) ).
        ENDIF.
      CATCH cx_root.
        " 无法解析时仅保留缺证提示。
    ENDTRY.
  ENDMETHOD.
ENDCLASS.

CLASS lcl_trace_evidence DEFINITION FINAL CREATE PRIVATE.
  PUBLIC SECTION.
    CLASS-METHODS trace_key_points IMPORTING result TYPE zcl_ai_code_trace=>ty_result RETURNING VALUE(text) TYPE string.
    CLASS-METHODS trace_excerpt IMPORTING result TYPE zcl_ai_code_trace=>ty_result limit TYPE i
      RETURNING VALUE(text) TYPE string.
  PRIVATE SECTION.
    CLASS-METHODS trace_input_match IMPORTING result TYPE zcl_ai_code_trace=>ty_result
      call_line TYPE i call_col TYPE i actual TYPE string transfer TYPE string
      RETURNING VALUE(ok) TYPE abap_bool.
ENDCLASS.

CLASS lcl_trace_evidence IMPLEMENTATION.
  METHOD trace_input_match.
    " 无精确变量锚点时仍是过程概览。精确锚点只关联该语句入口的直接回写候选。
    IF result-anchor_status <> 'EXACT_EVENT' OR result-symbol IS INITIAL.
      ok = abap_true. RETURN.
    ENDIF.
    CHECK actual = result-symbol AND call_line > 0 AND call_col > 0.
    CHECK transfer = 'TO_CALLER' OR transfer = 'BIDIRECTIONAL' OR transfer = 'POSITIONAL_BY_REFERENCE'.
    ASSIGN result-target_event TO FIELD-SYMBOL(<target>).
    CHECK call_line < <target>-line OR ( call_line = <target>-line AND call_col < <target>-col ).
    READ TABLE result-states ASSIGNING FIELD-SYMBOL(<state>) WITH KEY at_target = abap_true
      line = <target>-line col = <target>-col path_id = <target>-path_id.
    CHECK sy-subrc = 0.
    LOOP AT <state>-incoming INTO DATA(id) WHERE table_line > 0.
      READ TABLE result-origins WITH TABLE KEY id = id ASSIGNING FIELD-SYMBOL(<origin>).
      CHECK sy-subrc = 0 AND <origin>-action = 'POSSIBLE_WRITEBACK'.
      IF <origin>-line = call_line AND <origin>-col = call_col.
        ok = abap_true. RETURN.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD trace_key_points.
    " 只生成可回到本次回执的坐标。模型需读原文，不能凭这里的候选位置补写结论。
    CHECK result-status = 'OK' AND result-physical_include IS NOT INITIAL.
    DATA(focus) = result-target_event.
    DATA label TYPE string.
    IF result-symbol IS NOT INITIAL.
      label = | { result-symbol }|.
      IF result-anchor_status = 'EXACT_EVENT'.
        READ TABLE result-states INTO DATA(mark) WITH KEY at_target = abap_true
          line = focus-line col = focus-col path_id = focus-path_id.
      ELSE.
        READ TABLE result-states INTO mark WITH KEY at_target = abap_true.
      ENDIF.
      IF sy-subrc = 0 AND mark-incoming IS NOT INITIAL.
        DATA prior TYPE string.
        LOOP AT mark-incoming INTO DATA(n).
          IF n = 0. prior = prior && ' 入口未知'. CONTINUE. ENDIF.
          READ TABLE result-origins WITH TABLE KEY id = n INTO DATA(origin).
          IF sy-subrc = 0 AND ( result-anchor_status <> 'EXACT_EVENT' OR
            ( origin-line > 0 AND origin-col > 0 AND ( origin-line < focus-line
              OR ( origin-line = focus-line AND origin-col < focus-col ) ) ) ).
            prior = prior && | { origin-line }:{ origin-col }|.
            IF result-anchor_status = 'EXACT_EVENT' AND origin-path_id > 0.
              prior = prior && |(路径{ origin-path_id })|.
            ENDIF.
          ELSE. prior = prior && ' 有省略'. ENDIF.
        ENDLOOP.
        text = |{ mark-line }:{ mark-col } 进入前候选写点{ prior }。|.
        IF mark-incomplete = abap_true. text = text && '来源未闭合。'. ENDIF.
      ENDIF.
      LOOP AT result-hops INTO DATA(hop) WHERE status = 'STATIC_REFERENCE' AND writes IS NOT INITIAL.
        CHECK trace_input_match( result = result call_line = hop-call_line call_col = hop-call_col
          actual = hop-actual transfer = hop-transfer ) = abap_true.
        DATA refs TYPE string.
        CLEAR refs.
        LOOP AT hop-writes INTO DATA(wr).
          IF wr-on_return = 'POSSIBLE_ON_NORMAL_RETURN'. refs = refs && | { wr-line }|. ENDIF.
        ENDLOOP.
        CHECK refs IS NOT INITIAL.
        text = text && |调用 { hop-call_line } 的 { hop-formal } 在 { hop-physical_include } 候选写行{ refs }。|.
        IF result-anchor_status = 'EXACT_EVENT'.
          IF hop-entry_may_survive = abap_true. text = text && '可能保留入口值。'. ENDIF.
          IF hop-after_call-line = focus-line AND hop-after_call-col = focus-col.
            text = text && |回到调用者核对 { focus-line }:{ focus-col }。|.
          ENDIF.
        ELSEIF hop-after_call-line > 0.
          text = text && |回到调用者核对 { hop-after_call-line } 行。|.
        ENDIF.
        IF hop-partial = abap_true. text = text && '被调方证据不全。'. ENDIF.
        EXIT.
      ENDLOOP.
    ENDIF.
    IF focus-path_id > 0.
      READ TABLE result-paths INDEX focus-path_id INTO DATA(path).
      IF sy-subrc = 0.
        DATA terms TYPE string.
        LOOP AT path-required INTO DATA(term).
          IF term CP 'FALSE *' OR term CP 'NO_MATCH *'. terms = terms && | { term }|. ENDIF.
          IF strlen( terms ) > 105. EXIT. ENDIF.
        ENDLOOP.
        IF terms IS NOT INITIAL. text = text && |{ focus-line } 行需整式取反或未命中{ terms }。|. ENDIF.
        IF path-joined_at IS NOT INITIAL. text = text && |{ focus-line } 行有合流，分别检查各支。|. ENDIF.
      ENDIF.
    ENDIF.
    " 同一判断一真一假的两个退出点不能合成同一条条件。
    DATA contrast TYPE abap_bool.
    DATA(exits) = result-prior_exits.
    SORT exits BY line DESCENDING col DESCENDING.
    LOOP AT exits INTO DATA(a) WHERE path_id > 0.
      DATA(start) = sy-tabix + 1.
      READ TABLE result-paths INDEX a-path_id INTO DATA(pa).
      CHECK sy-subrc = 0.
      LOOP AT exits INTO DATA(b) FROM start WHERE path_id > 0.
        CHECK a-if_taken = b-if_taken.
        READ TABLE result-paths INDEX b-path_id INTO DATA(pb).
        CHECK sy-subrc = 0.
        LOOP AT pa-required INTO DATA(test).
          SPLIT test AT space INTO DATA(mode) DATA(site).
          CHECK mode = 'TRUE' OR mode = 'FALSE' OR mode = 'MATCH' OR mode = 'NO_MATCH'.
          DATA(opposite) = COND string( WHEN mode = 'TRUE' THEN 'FALSE' WHEN mode = 'FALSE' THEN 'TRUE'
            WHEN mode = 'MATCH' THEN 'NO_MATCH' ELSE 'MATCH' ).
          DATA(needle) = |{ opposite } { site }|.
          CHECK line_exists( pb-required[ table_line = needle ] ).
          text = text && |退出点 { a-line }:{ a-col } 与 { b-line }:{ b-col } 对 { site } 分别为 { mode }、{ opposite }，不能合并。|. contrast = abap_true.
          EXIT.
        ENDLOOP.
        IF contrast = abap_true. EXIT. ENDIF.
      ENDLOOP.
      IF contrast = abap_true. EXIT. ENDIF.
    ENDLOOP.
    IF text IS NOT INITIAL.
      text = |{ result-physical_include }{ label }，{ text }|.
      IF result-states_partial = abap_true OR result-exits_partial = abap_true. text = text && '有未决或省略。'. ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD trace_excerpt.
    CHECK result-status IS NOT INITIAL AND limit > 0.
    DATA(nl) = cl_abap_char_utilities=>newline.
    DATA(heading) = |静态定位 { result-status } { result-physical_include } { result-package_name } { result-scope_type } { result-scope_name }|.
    IF result-first_line > 0. heading = heading && | { result-first_line }–{ result-last_line }|. ENDIF.
    heading = heading && | { result-symbol }，本页 { lines( result-events ) } 项。|.
    IF result-earlier_events > 0. heading = heading && |前方省略 { result-earlier_events } 项，可从过程首行查。|. ENDIF.
    IF result-truncated = abap_true OR result-next_offset > 0.
      heading = heading && '扫描结果有截断。'.
      IF result-next_offset > 0. heading = heading && |续查 offset={ result-next_offset }。|. ENDIF.
    ENDIF.
    IF result-issues IS NOT INITIAL. heading = heading && |未决 { lines( result-issues ) } 项。|. ENDIF.
    IF result-status = 'NOT_FOUND'. heading = heading && '仅在当前过程和输入条件下未找到。请核对调用者、锚点和变量后选取对应过程。'. ENDIF.
    IF result-facts_partial = abap_true. heading = heading && '条件或传递证据有省略，需读原文。'. ENDIF.
    " 调用声明不一致时，路径上的可能写入不能当成已经返回的值。
    DATA(has_conflict) = CONV abap_bool( boolc( line_exists( result-interfaces[ status = 'CONFLICT' ] ) ) ).
    IF has_conflict = abap_true. heading = heading && '接口冲突，正常返回和写回未核实。'. ENDIF.
    DATA(omitted) = nl && '仅摘录部分回执，省略处不可推断。'.
    DATA(room) = limit - strlen( omitted ).
    IF strlen( heading ) > room.
      DATA(short) = |静态定位 { result-status }，摘要空间不足，请核对原回执。|.
      IF has_conflict = abap_true. short = '接口冲突，正常返回和写回未核实。'. ENDIF.
      IF strlen( short ) <= limit. text = short. ENDIF. RETURN.
    ENDIF.
    text = heading.
    DATA(partial) = abap_false.
    LOOP AT result-interfaces INTO DATA(iface) WHERE status = 'CONFLICT'.
      LOOP AT iface-checks INTO DATA(check_arg) WHERE direction_check <> 'MATCH' OR shape_check = 'CONFLICT'.
        DATA(diag) = |{ nl }{ iface-call_line }:{ iface-call_col } { iface-target } { check_arg-direction } { check_arg-formal } = { check_arg-actual }|
          && |，活动形参段 { check_arg-declared }，方向 { check_arg-direction_check }，形态 { check_arg-shape_check }|.
        IF strlen( text ) + strlen( diag ) > room. partial = abap_true. EXIT. ENDIF.
        text = text && diag.
      ENDLOOP.
    ENDLOOP.
    " 在预算内先保留目标与实际条件的关联，不能让分页前后的退出作用到另一条路径。
    IF result-anchor_status = 'EXACT_EVENT' AND result-target_event-path_id > 0.
      DATA(focus) = result-target_event.
      DATA(anchor) = |{ nl }目标 { focus-line }:{ focus-col } { focus-statement } 路径{ focus-path_id }|.
      IF strlen( text ) + strlen( anchor ) <= room. text = text && anchor.
      ELSE. partial = abap_true. ENDIF.
    ELSEIF result-anchor_status IS NOT INITIAL.
      DATA(anchor_label) = | 目标 { result-anchor_status }|.
      IF strlen( text ) + strlen( anchor_label ) <= room. text = text && anchor_label.
      ELSE. partial = abap_true. ENDIF.
    ENDIF.
    " 按已识别的使用点显示来源，不把词法提及当作本次输出。原值未知时不补值。
    LOOP AT result-observations INTO DATA(used).
      IF sy-tabix > 3. partial = abap_true. EXIT. ENDIF.
      DATA(use_line) = |{ nl }{ used-line }:{ used-col } { used-role } 来源#{ used-producer } { used-basis }|.
      IF used-rc_line > 0. use_line = use_line && | 返回码判断行 { used-rc_line }|. ENDIF.
      IF strlen( text ) + strlen( use_line ) > room. partial = abap_true. EXIT. ENDIF.
      text = text && use_line.
    ENDLOOP.
    IF result-states IS NOT INITIAL.
      DATA(summary) = trace_key_points( result ).
      IF summary IS NOT INITIAL AND strlen( text ) + strlen( summary ) + 1 <= room.
        text = text && nl && summary.
      ELSEIF summary IS NOT INITIAL. partial = abap_true. ENDIF.
      " 摘录只显示线索，完整候选集和写入条件留在原回执。
      partial = abap_true.
    ENDIF.
    IF result-paths IS NOT INITIAL.
      DATA(note_path) = |{ nl }必要条件按原语句整体判断，FALSE 为整式不成立。仅限静态路径。|.
      IF strlen( text ) + strlen( note_path ) <= room. text = text && note_path. ENDIF.
      DATA(share) = strlen( text ) + ( room - strlen( text ) ) * 55 DIV 100.
      DATA(saved) = VALUE string_table( ).
      DATA printed TYPE i.
      LOOP AT result-paths INTO DATA(path).
        DATA(detail) = |{ nl }路径{ path-id } { path-reachability }|.
        IF path-partial = abap_true. detail = detail && '（部分）'. ENDIF.
        IF path-joined_at IS NOT INITIAL. detail = detail && | { path-joined_at }|. ENDIF.
        DATA(pending) = VALUE string_table( ).
        LOOP AT path-required INTO DATA(term).
          SPLIT term AT space INTO DATA(sign) DATA(key).
          detail = detail && | { term }|.
          IF NOT line_exists( saved[ table_line = key ] ).
            READ TABLE result-guard_sites WITH TABLE KEY id = key INTO DATA(gate).
            IF sy-subrc = 0.
              detail = detail && | [{ gate-statement }]|.
              APPEND key TO pending.
            ELSE. partial = abap_true. ENDIF.
          ENDIF.
        ENDLOOP.
        IF strlen( text ) + strlen( detail ) > share. partial = abap_true. EXIT. ENDIF.
        text = text && detail. APPEND LINES OF pending TO saved. printed = path-id.
      ENDLOOP.
      LOOP AT result-prior_exits INTO DATA(prev).
        IF prev-path_id > printed. partial = abap_true. CONTINUE. ENDIF.
        DATA(departure) = |{ nl }目标前可能跳过 { prev-line }:{ prev-col } 路径{ prev-path_id } { prev-statement } { prev-if_taken } { prev-destination }|.
        IF strlen( text ) + strlen( departure ) > room. partial = abap_true. EXIT. ENDIF.
        text = text && departure.
      ENDLOOP.
      IF result-exits_partial = abap_true. partial = abap_true. ENDIF.
    ENDIF.
    LOOP AT result-bypasses INTO DATA(jump).
      IF sy-tabix > 6. partial = abap_true. EXIT. ENDIF.
      DATA(skip_hint) = |{ nl }静态跳转：第 { jump-departure } 行 EXIT 若执行，本轮跳过第 { jump-skipped } 行 { jump-target }，从 { jump-closing } 行 { jump-closer } 之后继续。请回读原文。|.
      IF strlen( text ) + strlen( skip_hint ) > room. partial = abap_true. EXIT. ENDIF.
      text = text && skip_hint.
    ENDLOOP.
    " 先保留可能改变结论的整条条件、具名传参和直接操作，不把未回读的部分补成事实。
    DATA facts TYPE string_table.
    " 目标调用自己的传参单列。语句行列定位调用，参数行可以落在同一语句的后续行。
    IF result-anchor_status = 'EXACT_EVENT' AND result-symbol IS NOT INITIAL AND
      ( result-target_event-kind = 'CALL' OR result-target_event-kind = 'SPECIAL_CALL' OR result-target_event-kind = 'DEFERRED_CALL' ).
      LOOP AT result-bindings INTO DATA(arg) WHERE call_line = result-target_event-line AND call_col = result-target_event-col.
        CHECK arg-call_line > 0 AND arg-call_col > 0 AND arg-line >= arg-call_line
          AND ( arg-line = arg-call_line OR arg-line <= result-target_event-end_line ).
        DATA(place) = |{ arg-line }|.
        IF arg-col > 0. place = place && |:{ arg-col }|. ENDIF.
        APPEND |目标调用 { arg-call_line }:{ arg-call_col } 传参 { place } { arg-direction } 形参 { arg-formal } = 实参 { arg-actual } { arg-transfer }| TO facts.
      ENDLOOP.
    ENDIF.
    LOOP AT result-hops INTO DATA(callee) WHERE status = 'STATIC_REFERENCE' AND writes IS NOT INITIAL.
      CHECK trace_input_match( result = result call_line = callee-call_line call_col = callee-call_col
        actual = callee-actual transfer = callee-transfer ) = abap_true.
      DATA(writes) = |{ callee-call_line } { callee-actual } → { callee-physical_include } { callee-formal }，{ callee-writeback }|.
      IF callee-partial = abap_true. writes = writes && '（未完整核实）'. ENDIF.
      IF callee-entry_may_survive = abap_true.
        IF callee-formal_entry = 'INITIAL_NOT_CALLER_OLD'. writes = writes && ' 可能保留形参初值，非调用者旧值'.
        ELSE. writes = writes && ' 可能保留入口值'. ENDIF.
      ENDIF.
      IF callee-after_call-line > 0 AND ( result-anchor_status <> 'EXACT_EVENT' OR result-symbol IS INITIAL
        OR ( callee-after_call-line = result-target_event-line AND callee-after_call-col = result-target_event-col ) ).
        writes = writes && |，返回后核对调用方 { callee-after_call-line } 行|.
      ENDIF.
      APPEND writes TO facts.
      LOOP AT callee-writes INTO DATA(wr) WHERE on_return = 'POSSIBLE_ON_NORMAL_RETURN'.
        APPEND |{ callee-physical_include }:{ wr-line }:{ wr-col } 候选 { wr-statement }，须回读该处条件。| TO facts.
        EXIT.
      ENDLOOP.
    ENDLOOP.
    LOOP AT result-block_stops INTO DATA(stop).
      APPEND |过程内 { stop-line }:{ stop-col } { stop-condition }，若执行且为假则离开过程。核对先后及条件 { stop-guards }| TO facts.
    ENDLOOP.
    LOOP AT result-bindings INTO DATA(b) WHERE on_symbol = abap_true.
      CHECK trace_input_match( result = result call_line = b-call_line call_col = b-call_col
        actual = b-actual transfer = b-transfer ) = abap_true.
      APPEND |{ b-line }:{ b-col } { b-direction } 形参 { b-formal } = 调用者实参 { b-actual } { b-transfer }，调用行 { b-call_line }| TO facts.
    ENDLOOP.
    LOOP AT result-events INTO DATA(act) WHERE effect = 'ADD_ROW_FROM_OPERAND' OR effect = 'READ_ROW_ON_HIT'
        OR effect = 'NEXT_ITERATION_IF_FALSE' OR effect = 'REGISTERED_NOT_EXECUTED_HERE'.
      APPEND |{ act-line }:{ act-col } { act-effect } { act-statement } 条件 { act-guards }| TO facts.
    ENDLOOP.
    LOOP AT result-hops INTO DATA(h).
      CHECK trace_input_match( result = result call_line = h-call_line call_col = h-call_col
        actual = h-actual transfer = h-transfer ) = abap_true.
      DATA(target) = |调用 { h-call_line } 参数 { h-binding_line } { h-formal } { h-status }|.
      IF h-status = 'STATIC_REFERENCE'.
        target = target && | { h-target_type } { h-target_name } { h-package_name } { h-physical_include }:{ h-first_reference-line }|
          && | 首处提及 { h-first_reference-statement }，需另读原文，未核实执行。|.
      ENDIF.
      IF h-partial = abap_true. target = target && ' 信息不全。'. ENDIF.
      APPEND target TO facts.
    ENDLOOP.
    LOOP AT result-guard_sites INTO DATA(g).
      CHECK NOT line_exists( saved[ table_line = g-id ] ).
      APPEND |条件 { g-id } { g-statement }| TO facts.
    ENDLOOP.
    LOOP AT result-bindings INTO b WHERE on_symbol = abap_false.
      CHECK result-anchor_status <> 'EXACT_EVENT' OR result-symbol IS INITIAL.
      APPEND |{ b-line }:{ b-col } { b-direction } 形参 { b-formal } = 实参 { b-actual } { b-transfer }，调用行 { b-call_line }| TO facts.
    ENDLOOP.
    " 留出空间给原事件与未解析原因。单条装不下则跳过，不切断标识符或条件。
    DATA(ceiling) = strlen( text ) + ( room - strlen( text ) ) * 3 DIV 5.
    LOOP AT facts INTO DATA(fact).
      IF strlen( text ) + strlen( fact ) + 1 > ceiling. partial = abap_true. CONTINUE. ENDIF.
      text = text && nl && fact.
    ENDLOOP.
    DATA(notes) = result-issues.
    IF result-message IS NOT INITIAL. INSERT result-message INTO notes INDEX 1. ENDIF.
    LOOP AT notes INTO DATA(note).
      IF strlen( text ) + strlen( note ) + 1 > room. partial = abap_true. EXIT. ENDIF.
      text = text && nl && note.
    ENDLOOP.
    " 事件与条件一并保留，不能用半句或省略的分支构造因果链。
    LOOP AT result-events INTO DATA(event_row).
      DATA(piece) = |{ nl }{ event_row-line }:{ event_row-col }–{ event_row-end_line }:{ event_row-end_col } | &&
        |{ event_row-kind } { event_row-effect } { event_row-relation } { event_row-statement }|.
      IF event_row-path_id > 0.
        IF event_row-path_id <= printed. piece = piece && | 路径{ event_row-path_id }|.
        ELSE. piece = piece && ' 路径省略'. partial = abap_true. ENDIF.
      ENDIF.
      IF event_row-guards IS NOT INITIAL. piece = piece && | 条件 { event_row-guards }|. ENDIF.
      IF strlen( text ) + strlen( piece ) > room. partial = abap_true. EXIT. ENDIF.
      text = text && piece.
    ENDLOOP.
    IF partial = abap_true. text = text && omitted. ENDIF.
  ENDMETHOD.
ENDCLASS.

CLASS lcl_doc_receipt DEFINITION FINAL.
  PUBLIC SECTION.
    CLASS-METHODS doc_note_requested IMPORTING it_messages TYPE zllm_msgs iv_first TYPE i
      RETURNING VALUE(rv_requested) TYPE abap_bool.
    CLASS-METHODS doc_note_disclosure IMPORTING it_messages TYPE zllm_msgs iv_first TYPE i
      iv_requested_only TYPE abap_bool DEFAULT abap_false RETURNING VALUE(rv_text) TYPE string.
    CLASS-METHODS docs_receipt IMPORTING is_message TYPE zllm_msg iv_limit TYPE i
                                   iv_detail TYPE abap_bool DEFAULT abap_true
                                   iv_status TYPE abap_bool DEFAULT abap_true
                                   iv_notes TYPE abap_bool DEFAULT abap_true
                         RETURNING VALUE(rv_text) TYPE string.
ENDCLASS.

CLASS lcl_doc_receipt IMPLEMENTATION.
  METHOD doc_note_requested.
    CHECK iv_first > 0.
    READ TABLE it_messages INDEX iv_first INTO DATA(question).
    CHECK sy-subrc = 0 AND question-role = zif_llm_client=>role_user.
    FIND REGEX `SAP[[:space:]]*(NOTES?|注释|备注|注记)|NOTE[[:space:]]*#?[[:space:]]*[0-9]+|/notes/[0-9]+`
      IN question-content IGNORING CASE.
    IF sy-subrc <> 0.
      FIND REGEX `(^|[^A-Za-z0-9_])Notes?([^A-Za-z0-9_]|$)` IN question-content.
    ENDIF.
    rv_requested = boolc( sy-subrc = 0 ).
  ENDMETHOD.

  METHOD doc_note_disclosure.
    CHECK iv_first > 0.
    CHECK iv_requested_only = abap_false OR doc_note_requested( it_messages = it_messages iv_first = iv_first ) = abap_true.
    DATA seen TYPE string_table.
    DATA rows TYPE string_table.
    LOOP AT it_messages INTO DATA(message) FROM iv_first
        WHERE role = zif_llm_client=>role_tool AND name = zcl_ai_tool_search_sap_docs=>gc_name.
      DATA document TYPE zcl_ai_tool_search_sap_docs=>ty_result.
      CLEAR document.
      TRY.
          zcl_llm_common=>from_json( EXPORTING json = message-content CHANGING data = document ).
        CATCH cx_root.
          CONTINUE.
      ENDTRY.
      CHECK document-status = 'OK'.
      LOOP AT document-sources INTO DATA(source).
        CHECK source-note_references IS NOT INITIAL AND ( source-excerpt IS NOT INITIAL OR source-items IS NOT INITIAL ).
        DATA(article) = zcl_ai_sap_doc_input=>check_url( source-url ).
        CHECK article-official_url IS NOT INITIAL AND article-product = source-product.
        LOOP AT source-note_references INTO DATA(reference).
          DATA(number) = reference-note_number.
          FIND REGEX '^[1-9][0-9]{0,9}$' IN number.
          CHECK sy-subrc = 0 AND NOT line_exists( seen[ table_line = number ] ).
          " 兼容旧回执的已核实地址。编号可以带入总结，链接不带入。
          CHECK reference-url IS INITIAL OR reference-url = |https://me.sap.com/notes/{ number }|.
          APPEND number TO seen.
          APPEND |- SAP Note { number }| TO rows.
        ENDLOOP.
      ENDLOOP.
    ENDLOOP.
    CHECK rows IS NOT INITIAL.
    DATA(newline) = cl_abap_char_utilities=>newline.
    rv_text = |公开 SAP Help 正文提到以下 Note。本次未读取全文，修正内容和对 { sy-sysid } 的适用性尚未核实。|
      && newline && newline && concat_lines_of( table = rows sep = newline ).
  ENDMETHOD.

  METHOD docs_receipt.
    DATA document TYPE zcl_ai_tool_search_sap_docs=>ty_result.
    TRY.
        zcl_llm_common=>from_json( EXPORTING json = is_message-content CHANGING data = document ).
      CATCH cx_root.
        RETURN.
    ENDTRY.
    CHECK document-status IS NOT INITIAL.
    DATA(newline) = cl_abap_char_utilities=>newline.
    IF iv_status = abap_true.
      rv_text = |SEARCH_SAP_DOCS { document-status }。{ document-message }|.
    ENDIF.
    CHECK document-status = 'OK'.
    DATA verified TYPE zcl_ai_sap_doc_evidence=>ty_sources.
    LOOP AT document-sources INTO DATA(article).
      DATA(url) = zcl_ai_sap_doc_input=>check_url( article-url ).
      CHECK url-official_url IS NOT INITIAL AND article-product = url-product
        AND ( document-requested_product IS INITIAL OR document-requested_product = article-product )
        AND ( article-excerpt IS NOT INITIAL OR article-items IS NOT INITIAL ).
      DATA(version) = COND string( WHEN article-version IS INITIAL THEN '未核实' ELSE article-version ).
      DATA(version_status) = COND string( WHEN article-version_status = 'VERIFIED' THEN '已核实' ELSE '未核实' ).
      DATA(requested) = COND string( WHEN document-requested_version IS INITIAL THEN '未指定' ELSE document-requested_version ).
      DATA(coverage) = COND string( WHEN article-coverage = 'COMPLETE' AND article-truncated = abap_false THEN '完整'
                                    WHEN article-coverage = 'PARTIAL' OR article-truncated = abap_true THEN '部分'
                                    ELSE '完整度未知' ).
      DATA(heading) = COND string( WHEN article-section_heading IS INITIAL THEN '未标注' ELSE article-section_heading ).
      DATA(row) = |- { article-title } · [SAP Help]({ article-url }) · { article-product } · 请求版本 { requested }|
        && | · 正文版本 { version }（{ version_status }） · 章节 { heading } · { coverage }|.
      IF article-language_status = 'VERIFIED' AND article-language IS NOT INITIAL.
        row = |{ row } · 语言 { article-language }|.
      ENDIF.
      IF article-retrieval = 'CURATED'.
        row = |{ row } · 知识库 { article-fetched_date } · 含中文释义|.
      ENDIF.
      IF article-truncated = abap_true.
        row = |{ row } · 正文回执已截断|.
      ENDIF.
      row = zcl_ai_sap_doc_evidence=>without_note_urls( row ).
      IF strlen( rv_text ) + strlen( row ) + 1 > iv_limit. EXIT. ENDIF.
      IF rv_text IS NOT INITIAL. rv_text = rv_text && newline. ENDIF.
      rv_text = rv_text && row.
      APPEND article TO verified.
    ENDLOOP.
    IF verified IS INITIAL.
      IF iv_status = abap_true. rv_text = rv_text && ' 当前摘要没有可引用的正文条目。'. ENDIF.
      RETURN.
    ENDIF.
    IF iv_notes = abap_true.
      DATA(notes) = doc_note_disclosure( it_messages = VALUE #( ( is_message ) ) iv_first = 1 ).
      IF notes IS NOT INITIAL AND strlen( rv_text ) + strlen( notes ) + 2 <= iv_limit.
        rv_text = rv_text && newline && newline && notes.
      ENDIF.
    ENDIF.
    CHECK iv_detail = abap_true.
    CONSTANTS omitted_text TYPE string VALUE '紧凑回执省略了部分正文条目。'.
    DATA(detail_limit) = iv_limit - strlen( omitted_text ) - 1.
    DATA(omitted) = abap_false.
    LOOP AT verified INTO article.
      IF article-items IS INITIAL.
        DATA(preview) = newline && zcl_ai_sap_doc_evidence=>without_note_urls( article-excerpt ).
        IF strlen( rv_text ) + strlen( preview ) > detail_limit. omitted = abap_true. EXIT. ENDIF.
        rv_text = rv_text && preview.
        CONTINUE.
      ENDIF.
      LOOP AT article-items INTO DATA(item).
        DATA(marker) = item-marker.
        FIND REGEX '^[0-9]+[.)]$' IN marker.
        IF sy-subrc <> 0. marker = '-'. ENDIF.
        DATA(item_line) = |{ newline }{ marker } | && zcl_ai_sap_doc_evidence=>without_note_urls( item-text ).
        IF strlen( rv_text ) + strlen( item_line ) > detail_limit. omitted = abap_true. EXIT. ENDIF.
        rv_text = rv_text && item_line.
      ENDLOOP.
      IF omitted = abap_true. EXIT. ENDIF.
    ENDLOOP.
    IF omitted = abap_true AND strlen( rv_text ) + strlen( omitted_text ) + 1 <= iv_limit.
      rv_text = rv_text && newline && omitted_text.
    ENDIF.
  ENDMETHOD.
ENDCLASS.

CLASS lcl_receipt_format DEFINITION FINAL.
  PUBLIC SECTION.
    CLASS-METHODS enhancement_facts IMPORTING is_found TYPE zcl_ai_enhancement=>ty_find_result iv_limit TYPE i
      RETURNING VALUE(rt_rows) TYPE string_table.
    CLASS-METHODS compact_receipt IMPORTING is_message TYPE zllm_msg iv_sql_scope TYPE abap_bool iv_limit TYPE i DEFAULT 3400 iv_force TYPE abap_bool DEFAULT abap_false
      RETURNING VALUE(rv_text) TYPE string.
  PRIVATE SECTION.
    CLASS-METHODS hier_excerpt
      IMPORTING result TYPE zcl_ai_call_hierarchy=>ty_result
                limit TYPE i
      RETURNING VALUE(text) TYPE string.
ENDCLASS.

CLASS lcl_receipt_format IMPLEMENTATION.
  METHOD hier_excerpt.
    " 入向查询也按调用方到被调用方记录。摘要省略和工具未查全分开。
    CHECK result-status IS NOT INITIAL AND limit > 0.
    DATA(nl) = cl_abap_char_utilities=>newline.
    DATA(tail) = nl && '摘要有省略，未列出的关系不能据此排除。'.
    DATA(room) = limit - strlen( tail ).
    DATA(title) = |GET_CALL_HIERARCHY { result-status }|.
    CHECK strlen( title ) <= limit.
    IF result-status <> 'OK'.
      text = title.
      IF result-message IS NOT INITIAL AND
         strlen( text ) + strlen( result-message ) + 1 <= limit.
        text = text && nl && result-message.
      ENDIF.
      RETURN.
    ENDIF.
    CHECK result-root_id IS NOT INITIAL AND
      ( result-direction = 'INCOMING' OR
        result-direction = 'OUTGOING' ).
    DATA(cov) = result-coverage.
    DATA(state) = COND string(
      WHEN cov-complete = abap_true AND cov-issues IS INITIAL
      THEN '请求范围已查完' ELSE '覆盖不完整' ).
    DATA(head) = |{ title } { result-direction } { result-root_id }| &&
      |{ nl }静态调用方 -> 目标，不证明运行命中或实际实现。| &&
      |{ state } { cov-stop_reason }，核对 { cov-verified_sites } 处，| &&
      |未决 { lines( cov-issues ) } 项。|.
    IF strlen( head ) > room.
      IF strlen( title ) <= room. text = title && tail. ENDIF.
      RETURN.
    ENDIF.
    text = head.
    DATA partial TYPE abap_bool.
    DATA piece TYPE string.
    DATA shown TYPE i.
    " 优先说明首个未决原因，不让问题清单挤掉所有可回读位置。
    LOOP AT cov-issues INTO DATA(issue) TO 1.
      piece = |{ nl }未决 { issue-node_id } { issue-reason }| &&
              | ({ issue-count })|.
      IF strlen( text ) + strlen( piece ) <= room.
        text = text && piece.
      ELSE.
        partial = abap_true.
      ENDIF.
    ENDLOOP.
    IF lines( cov-issues ) > 1. partial = abap_true. ENDIF.
    " 动态语句只是待核实的调用位置，单列且不计入已证实的边数。
    LOOP AT result-dynamic_sites INTO DATA(ds) TO 2.
      piece = |{ nl }动态候选 { ds-reason } { ds-site-physical_include }:{ ds-site-operand_line }:{ ds-site-operand_column }|
        && | { ds-boundary } { ds-operand } { ds-candidate_status }|.
      IF strlen( text ) + strlen( piece ) > room. EXIT. ENDIF.
      text = text && piece.
    ENDLOOP.
    IF result-dynamic_sites IS NOT INITIAL. partial = abap_true. ENDIF.
    IF cov-evidence_basis = 'ACTIVE_FORM_EXPLICIT_CALL_SITES'.
      " 此视图只含调用语句。没有目标边，不能把零条边解释成没有调用。
      LOOP AT result-contexts INTO DATA(local) WHERE status = 'LEXICAL_CALL_SITE'.
        piece = |{ nl }{ local-physical_include }:{ local-start_line }–{ local-end_line }（仅调用点，未展开）|.
        IF strlen( text ) + strlen( piece ) > room. partial = abap_true. EXIT. ENDIF.
        text = text && piece. ADD 1 TO shown.
      ENDLOOP.
    ENDIF.
    LOOP AT result-edges INTO DATA(edge).
      IF edge-caller_id IS INITIAL OR edge-callee_id IS INITIAL OR
         edge-relation IS INITIAL OR edge-sites IS INITIAL.
        partial = abap_true. CONTINUE.
      ENDIF.
      DATA(link) = |{ nl }{ edge-caller_id } -> { edge-callee_id }| &&
                   | { edge-relation }|.
      IF edge-cycle = abap_true. link = link && '（环）'. ENDIF.
      LOOP AT edge-sites INTO DATA(site).
        IF site-caller_name IS INITIAL OR site-start_line <= 0 OR
           site-end_line < site-start_line OR
           ( site-relation IS NOT INITIAL AND
             site-relation <> edge-relation ).
          partial = abap_true. CONTINUE.
        ENDIF.
        piece = link.
        IF site-binding IS NOT INITIAL.
          piece = |{ piece } { site-binding }|.
        ENDIF.
        piece = |{ piece } { site-package_name } | &&
                |{ site-caller_name }:{ site-start_line }| &&
                |–{ site-end_line }|.
        IF site-operand_line > 0 AND site-operand_column > 0.
          piece = |{ piece } 操作数 { site-operand_line }:| &&
                  |{ site-operand_column }|.
        ENDIF.
        DATA(args) = site-read_source_args.
        IF args-object_name IS NOT INITIAL AND
           args-object_type IS NOT INITIAL AND args-start_line > 0 AND
           args-end_line >= args-start_line.
          piece = |{ piece } READ_SOURCE { args-object_type } | &&
            |{ args-object_name }:{ args-start_line }| &&
            |–{ args-end_line }|.
        ENDIF.
        " 摘要只取同一物理调用点的上下文，不混合不同的分支和传参。
        READ TABLE result-contexts INTO DATA(point) WITH KEY caller_id = edge-caller_id callee_id = edge-callee_id
          physical_include = site-caller_name operand_line = site-operand_line operand_column = site-operand_column.
        IF sy-subrc = 0.
          DATA(extra) = | { point-status } { point-main_program }|.
          IF point-definition_line > 0.
            extra = extra && | 定义 { point-definition_include }:{ point-definition_line }|.
          ENDIF.
          IF point-statement IS NOT INITIAL AND strlen( point-statement ) <= 320.
            extra = extra && | 调用语句 { point-statement }|.
          ELSE.
            partial = abap_true.
          ENDIF.
          IF point-guard_outcomes IS NOT INITIAL.
            extra = extra && | 外层 { concat_lines_of( table = point-guard_outcomes sep = `, ` ) }|.
          ENDIF.
          IF point-entry_conditions IS NOT INITIAL.
            extra = extra && | 入口 { point-entry_conditions[ 1 ] }|.
          ENDIF.
          IF point-guards IS NOT INITIAL OR point-guards_partial = abap_true OR point-parameters IS NOT INITIAL.
            partial = abap_true.
          ENDIF.
          IF strlen( text ) + strlen( piece ) + strlen( extra ) <= room.
            piece = piece && extra.
          ELSE.
            partial = abap_true.
          ENDIF.
        ENDIF.
        " 每个调用点保留为整行，避免把另一条关系的坐标接在本行。
        IF strlen( text ) + strlen( piece ) > room.
          partial = abap_true. CONTINUE.
        ENDIF.
        text = text && piece.
        ADD 1 TO shown.
      ENDLOOP.
    ENDLOOP.
    IF partial = abap_true OR shown <> cov-verified_sites.
      text = text && tail.
    ENDIF.
  ENDMETHOD.

  METHOD enhancement_facts.
    TYPES: BEGIN OF ty_row, priority TYPE i, registration_key TYPE i, source_line TYPE i, source_col TYPE i, text TYPE string, END OF ty_row.
    DATA rows TYPE STANDARD TABLE OF ty_row WITH EMPTY KEY.
    DATA linked_registrations TYPE HASHED TABLE OF i WITH UNIQUE KEY table_line.
    DATA(host) = COND string( WHEN is_found-entry_include IS NOT INITIAL THEN is_found-entry_include ELSE is_found-entry_program ).
    DATA(newline) = cl_abap_char_utilities=>newline.
    DATA(header) = |**{ host }:{ is_found-block_start }–{ is_found-block_end } · { is_found-block_name }**|.
    IF is_found-stop_reason IS NOT INITIAL. header = |{ header }（覆盖受限 { is_found-stop_reason }）|. ENDIF.
    CHECK iv_limit > strlen( header ) + 55.
    APPEND header TO rt_rows.
    DATA(remaining) = iv_limit - strlen( header ) - 55.
    LOOP AT is_found-block_facts INTO DATA(fact).
      DATA(next_idx) = sy-tabix + 1.
      CHECK fact-program IS INITIAL OR fact-program = host.
      DATA(location) = |{ host }:{ fact-line }|.
      IF fact-start_column > 0. location = |{ location }:{ fact-start_column }|. ENDIF.
      IF fact-statement_index > 0. location = |{ location }（语句 { fact-statement_index }）|. ENDIF.
      DATA(label) = COND string( WHEN fact-name IS NOT INITIAL THEN |{ fact-kind } { fact-name }|
                                ELSE |{ fact-kind } `{ fact-statement }`| ).
      DATA(priority) = 1.
      DATA(bindings) = CONV string( '' ).
      DATA(displayed) = 0.
      CASE fact-kind.
        WHEN 'CLASSIC_BADI' OR 'NEW_BADI' OR 'CUSTOMER_EXIT' OR 'UNRESOLVED_CALL' OR 'STATIC_ATTRIBUTE_CALL'.
          " 有输出实参的调用与紧随的分支优先成组，避免短摘要只剩注册和提交位置。
          priority = COND #( WHEN line_exists( fact-bindings[ direction = 'CHANGING' ] )
                              OR line_exists( fact-bindings[ direction = 'IMPORTING' ] )
                              OR line_exists( fact-bindings[ direction = 'RECEIVING' ] ) THEN 6
                            WHEN fact-kind = 'STATIC_ATTRIBUTE_CALL' THEN 4 ELSE 5 ).
          " 相邻只用于摘要排序，不能据此断言调用决定了条件。
          READ TABLE is_found-block_facts INDEX next_idx ASSIGNING FIELD-SYMBOL(<next_fact>).
          IF sy-subrc = 0 AND <next_fact>-kind = 'AFTER_CALL_IF' AND <next_fact>-nearby_controls IS NOT INITIAL.
            priority = 7.
          ENDIF.
          IF fact-bindings IS NOT INITIAL. bindings = '，形参 = 实参'. ENDIF.
          DATA(binding_limit) = 12.
          LOOP AT fact-bindings INTO DATA(binding) WHERE direction <> 'EXPORTING'.
            IF displayed >= binding_limit. EXIT. ENDIF.
            DATA(source) = binding-actual.
            DATA(links) = CONV string( '' ).
            IF binding-direction = 'CHANGING' OR binding-direction = 'TABLES'.
              LOOP AT is_found-block_facts INTO DATA(registration) WHERE kind = 'UPDATE_TASK'.
                CHECK registration-program IS INITIAL OR registration-program = host.
                DATA(reg_idx) = sy-tabix.
                LOOP AT registration-bindings INTO DATA(registered)
                  WHERE direction = 'TABLES' OR direction = 'EXPORTING' OR direction = 'CHANGING'.
                  DATA(destination) = registered-actual.
                  CHECK source IS NOT INITIAL AND destination = source.
                  DATA(timing) = COND string( WHEN registration-line > fact-line THEN '随后文本位置'
                    WHEN registration-line < fact-line THEN '较早文本位置' ELSE '同行次序未核实' ).
                  IF registration-statement_index > 0 AND fact-statement_index > 0.
                    timing = COND #( WHEN registration-statement_index > fact-statement_index THEN '随后文本位置' ELSE '较早文本位置' ).
                    timing = |{ timing }语句 { registration-statement_index }，|.
                  ENDIF.
                  links = |{ links }，{ timing }行 { registered-line } 实参写法相同|.
                  " 使用本次事实表中的唯一条目，旧回执同行登记也不会彼此提权。
                  INSERT reg_idx INTO TABLE linked_registrations.
                  EXIT.
                ENDLOOP.
              ENDLOOP.
            ENDIF.
            bindings = |{ bindings }。{ binding-direction } `{ binding-formal } = { binding-actual }`（行 { binding-line }{ links }）|.
            ADD 1 TO displayed.
          ENDLOOP.
          DATA(exports) = 0.
          LOOP AT fact-bindings INTO binding WHERE direction = 'EXPORTING'.
            IF exports >= 4. EXIT. ENDIF.
            bindings = |{ bindings }。EXPORTING `{ binding-formal } = { binding-actual }`（行 { binding-line }）|.
            ADD 1 TO exports.
          ENDLOOP.
          IF displayed + exports < lines( fact-bindings ).
            bindings = |{ bindings }。另有 { lines( fact-bindings ) - displayed - exports } 项实参，需回读 { host }:{ fact-line }–{ fact-end_line }|.
          ENDIF.
          IF fact-kind = 'STATIC_ATTRIBUTE_CALL'.
            bindings = |{ bindings }。仅定位到属性调用，接口归属须按声明另核|.
          ENDIF.
        WHEN 'USER_EXIT' OR 'COMMIT_WORK' OR 'ROLLBACK_WORK'.
          priority = 4.
          IF fact-kind = 'USER_EXIT'.
            READ TABLE is_found-perform_sites INTO DATA(perform_site) WITH KEY program = host call_line = fact-line form_name = fact-name
              statement_index = fact-statement_index start_column = fact-start_column.
            IF sy-subrc = 0.
              IF perform_site-target_info_args-object_name IS NOT INITIAL.
                bindings = |，已核实定义。GET_ENHANCEMENT_INFO USER_EXIT object_name={ perform_site-target_info_args-object_name } |
                  && |implementation_name={ perform_site-target_info_args-implementation_name }|.
              ELSEIF perform_site-unresolved_reason IS NOT INITIAL.
                bindings = |，定义待核实 { perform_site-unresolved_reason }|.
              ENDIF.
            ENDIF.
          ELSE.
            priority = 5.
          ENDIF.
        WHEN 'UPDATE_TASK'.
          priority = 2.
        WHEN 'CONTROL' OR 'AFTER_CALL_IF'.
          priority = 2.
          IF fact-kind = 'AFTER_CALL_IF' AND fact-nearby_source-end_line > fact-line.
            priority = COND #( WHEN fact-nearby_controls IS NOT INITIAL THEN 7 ELSE 4 ).
            bindings = |，可回读 { fact-line }–{ fact-nearby_source-end_line } 行核实分支|.
            LOOP AT fact-nearby_controls INTO DATA(control).
              DATA(control_pos) = |{ host }:{ control-line }|.
              IF control-start_column > 0. control_pos = |{ control_pos }:{ control-start_column }|. ENDIF.
              bindings = |{ bindings }。邻近 { control_pos } `{ control-statement }`|.
            ENDLOOP.
          ELSEIF fact-statement CP 'CHECK *'.
            priority = 4.
          ENDIF.
        WHEN 'ENHANCEMENT-SECTION' OR 'ENHANCEMENT-POINT'.
          IF fact-kind = 'ENHANCEMENT-SECTION'.
            priority = 3.
            IF fact-end_line > fact-line. location = |{ location }–{ fact-end_line }|. ENDIF.
          ENDIF.
          READ TABLE is_found-options INTO DATA(option) WITH KEY kind = fact-kind name = fact-name host = host
            statement_index = fact-statement_index start_column = fact-start_column.
          IF sy-subrc = 0 AND option-implementations IS NOT INITIAL.
            LOOP AT option-implementations INTO DATA(attachment) TO 3.
              bindings = |{ bindings }，框架关联 { attachment-name }（块 { attachment-block_id }）|.
            ENDLOOP.
          ENDIF.
      ENDCASE.
      IF fact-branch_path IS NOT INITIAL.
        IF fact-branch_limited = abap_true.
          bindings = bindings && '。分支条件未列全，请回读原文'.
        ENDIF.
        bindings = bindings && '。源码分支'.
        LOOP AT fact-branch_path INTO DATA(branch).
          DATA(branch_pos) = |{ host }:{ branch-line }|.
          IF branch-start_column > 0. branch_pos = |{ branch_pos }:{ branch-start_column }|. ENDIF.
          bindings = |{ bindings } { branch_pos } `{ branch-statement }`|.
        ENDLOOP.
      ENDIF.
      APPEND VALUE #( priority = priority source_line = fact-line source_col = fact-start_column
        text = |- `{ location }` { label }{ bindings }|
        registration_key = COND #( WHEN fact-kind = 'UPDATE_TASK' THEN next_idx - 1 ) ) TO rows.
    ENDLOOP.
    LOOP AT rows ASSIGNING FIELD-SYMBOL(<registration>) WHERE registration_key > 0.
      IF line_exists( linked_registrations[ table_line = <registration>-registration_key ] ). <registration>-priority = 5. ENDIF.
    ENDLOOP.
    SORT rows STABLE BY priority DESCENDING.
    " 重要性用于取舍，展示顺序按物理坐标。源码先后不代表实际执行顺序。
    DATA kept LIKE rows.
    DATA(omitted) = abap_false.
    LOOP AT rows INTO DATA(row).
      IF strlen( row-text ) + strlen( newline ) > remaining. omitted = abap_true. CONTINUE. ENDIF.
      APPEND row TO kept.
      remaining = remaining - strlen( row-text ) - strlen( newline ).
    ENDLOOP.
    SORT kept STABLE BY source_line source_col.
    LOOP AT kept INTO row.
      APPEND row-text TO rt_rows.
    ENDLOOP.
    IF omitted = abap_true. APPEND '部分位置已省略，可查看同一工具的完整回执。' TO rt_rows. ENDIF.
  ENDMETHOD.

  METHOD compact_receipt.
    DATA(newline) = cl_abap_char_utilities=>newline.
    rv_text = is_message-content.
    CHECK iv_force = abap_true OR strlen( rv_text ) > iv_limit OR is_message-name = 'READ_SOURCE'
      OR is_message-name = 'REPLAY_SQL' OR is_message-name = 'READ_SQL_CONTEXT'
      OR is_message-name = zcl_ai_tool_fenginfo=>gc_name
      OR ( is_message-name = zcl_ai_tool_search_sap_docs=>gc_name
           AND rv_text <> zcl_ai_sap_doc_evidence=>without_note_urls( rv_text ) ).
    " 完整回执仍在会话中。发送副本使用带物理位置的证据，不截断 JSON 或源码行。
    rv_text = |{ is_message-name }：完整回执保存在会话中，紧凑视图省略明细。|.
    TRY.
        CASE is_message-name.
          WHEN 'GET_CALL_HIERARCHY'.
            CLEAR rv_text.
            DATA hierarchy TYPE zcl_ai_call_hierarchy=>ty_result.
            zcl_llm_common=>from_json(
              EXPORTING json = is_message-content
              CHANGING data = hierarchy ).
            rv_text = hier_excerpt( result = hierarchy
                                    limit = iv_limit ).
          WHEN 'TRACE_DATA_FLOW' OR 'TRACE_EXECUTION_PATH'.
            DATA trace_result TYPE zcl_ai_code_trace=>ty_result.
            zcl_llm_common=>from_json( EXPORTING json = is_message-content CHANGING data = trace_result ).
            DATA(summary) = lcl_trace_evidence=>trace_excerpt( result = trace_result limit = iv_limit ).
            IF summary IS NOT INITIAL. rv_text = summary. ENDIF.
          WHEN zcl_ai_tool_fenginfo=>gc_name.
            DATA fenginfo_result TYPE zcl_ai_tool_fenginfo=>ty_result.
            zcl_llm_common=>from_json( EXPORTING json = is_message-content CHANGING data = fenginfo_result ).
            rv_text = |枫竹丹青（第三方，版本未核实） { fenginfo_result-status }。{ fenginfo_result-message }|.
            IF fenginfo_result-content_state = 'PARTIAL' OR fenginfo_result-missing_pages IS NOT INITIAL.
              rv_text = rv_text && ' 文章正文覆盖不全。'.
            ENDIF.
            LOOP AT fenginfo_result-hits INTO DATA(article_hit).
              DATA(candidate_link) = |{ newline }{ article_hit-title } { article_hit-url }|.
              IF strlen( rv_text ) + strlen( candidate_link ) > iv_limit. EXIT. ENDIF.
              rv_text = rv_text && candidate_link.
            ENDLOOP.
            IF fenginfo_result-title IS NOT INITIAL.
              rv_text = |{ rv_text } { fenginfo_result-title } { fenginfo_result-url }。|.
            ENDIF.
            LOOP AT fenginfo_result-blocks INTO DATA(article_block) WHERE text IS NOT INITIAL.
              DATA(fragment) = |{ newline }{ article_block-url } { article_block-text }|.
              IF strlen( rv_text ) + strlen( fragment ) > iv_limit.
                rv_text = rv_text && ` 紧凑视图只保留部分正文。`.
                EXIT.
              ENDIF.
              rv_text = rv_text && fragment.
            ENDLOOP.
          WHEN zcl_ai_tool_search_sap_docs=>gc_name.
            DATA(doc_text) = lcl_doc_receipt=>docs_receipt( is_message = is_message iv_limit = iv_limit ).
            IF doc_text IS NOT INITIAL. rv_text = doc_text. ENDIF.
          WHEN zcl_ai_tool_read_po_iv=>gc_name.
            DATA(po_text) = zcl_ai_po_iv_scenario=>receipt( is_message ).
            IF po_text IS NOT INITIAL. rv_text = po_text. ENDIF.
          WHEN 'READ_SOURCE'.
            DATA page TYPE zcl_ai_tool_read_source=>ty_output.
            zcl_llm_common=>from_json( EXPORTING json = is_message-content CHANGING data = page ).
            IF page-status <> 'OK'.
              rv_text = |READ_SOURCE { page-status } { page-object_name }。{ page-message }|. RETURN.
            ENDIF.
            DATA(physical) = page-include_name.
            rv_text = |活动源码 { page-object_name }。{ lcl_chat_evidence=>source_coverage( page ) }|.
            IF physical IS NOT INITIAL. rv_text = |{ rv_text } 物理 Include { physical }。|. ENDIF.
            IF page-object_type = 'CLAS' OR page-object_type = 'INTF'.
              rv_text = rv_text && ' 坐标为 ADT 文档行。'.
            ENDIF.
            IF page-source IS INITIAL. RETURN. ENDIF.
            IF strlen( rv_text ) + strlen( page-source ) + 1 <= iv_limit.
              rv_text = rv_text && newline && page-source.
              RETURN.
            ENDIF.
            DATA rows TYPE string_table.
            SPLIT page-source AT newline INTO TABLE rows.
            DATA code_rows TYPE string_table.
            LOOP AT rows INTO DATA(source_row).
              FIND REGEX '^[[:space:]]*[0-9]+[[:space:]]*\|[[:space:]]*(\*|"|$)' IN source_row.
              IF sy-subrc <> 0. APPEND source_row TO code_rows. ENDIF.
            ENDLOOP.
            DATA(code) = concat_lines_of( table = code_rows sep = newline ).
            IF strlen( rv_text ) + strlen( code ) + 40 <= iv_limit.
              rv_text = rv_text && ' 以下仅列代码行，省略空行和整行注释；行号断开处需回读。' && newline && code.
              RETURN.
            ENDIF.
            " 仅在原文和去注释版均放不下时保留少量原文坐标，不绑定为实际执行。
            DATA(point_budget) = iv_limit DIV 5.
            LOOP AT page-static_index-sites INTO DATA(anchor_site).
              DATA(index_piece) = |{ newline }静态 { anchor_site-physical_line }:{ anchor_site-col } { anchor_site-action } { anchor_site-operand }|.
              IF anchor_site-prior_call_line > 0.
                IF anchor_site-action = 'FUNCTION_BINDING_ONLY_RETURN_UNVERIFIED'.
                  index_piece = index_piece && | 本调用起始行 { anchor_site-prior_call_line }|.
                ELSE.
                  index_piece = index_piece && | 前一调用 { anchor_site-prior_call_line }|.
                ENDIF.
              ENDIF.
              IF strlen( index_piece ) > point_budget OR strlen( rv_text ) + strlen( index_piece ) + 100 > iv_limit. EXIT. ENDIF.
              rv_text = rv_text && index_piece. point_budget = point_budget - strlen( index_piece ).
            ENDLOOP.
            rv_text = rv_text && ' 以下为保留的带行号摘录，省略处可定点回读。'.
            TYPES: BEGIN OF ty_pick, row TYPE i, priority TYPE i, END OF ty_pick.
            DATA picks TYPE STANDARD TABLE OF ty_pick WITH EMPTY KEY.
            LOOP AT rows INTO DATA(row).
              DATA(pos) = sy-tabix.
              FIND REGEX '\|[[:space:]]*(ENHANCEMENT(-POINT|-SECTION)?|CALL[[:space:]]+(METHOD|FUNCTION)|WHEN|CHANGING|IMPORTING|EXPORTING|TABLES|PERFORM|CHECK|RETURN|EXIT|MESSAGE)\b|(?:=>|->)[A-Z0-9_/~]+[[:space:]]*\('
                IN row IGNORING CASE.
              DATA(priority) = 1.
              IF sy-subrc <> 0 AND iv_sql_scope = abap_true.
                FIND REGEX '\|[[:space:]]*(IF|ELSEIF|ELSE|ENDIF|CASE|ENDCASE|SELECT|ENDSELECT|FROM|WHERE|INTO|APPENDING|FOR[[:space:]]+ALL[[:space:]]+ENTRIES)\b'
                  IN row IGNORING CASE.
              ENDIF.
              IF sy-subrc = 0.
                priority = 3.
              ELSE.
                FIND REGEX '\|[[:space:]]*(METHOD|FUNCTION|IF|ELSE(IF)?|LOOP|READ[[:space:]]+TABLE|MOVE(-CORRESPONDING)?|MODIFY|INSERT|APPEND)[[:space:]]'
                  IN row IGNORING CASE.
                IF sy-subrc = 0 OR row CS ' = ' OR pos <= 4 OR pos >= lines( rows ) - 2.
                  priority = 2.
                ENDIF.
              ENDIF.
              APPEND VALUE #( row = pos priority = priority ) TO picks.
            ENDLOOP.
            SORT picks STABLE BY priority DESCENDING.
            DATA(selected) = VALUE string_table( ).
            DATA retained TYPE SORTED TABLE OF i WITH UNIQUE KEY table_line.
            DATA(remaining) = iv_limit - strlen( rv_text ) - 2.
            LOOP AT picks INTO DATA(pick).
              IF remaining < 20. EXIT. ENDIF.
              DATA(last) = nmin( val1 = lines( rows ) val2 = pick-row + 1 ).
              DATA(idx) = pick-row.
              WHILE idx <= last.
                row = rows[ idx ].
                IF strlen( row ) + 24 < remaining AND NOT line_exists( retained[ table_line = idx ] ).
                  INSERT idx INTO TABLE retained.
                  remaining = remaining - strlen( row ) - 24.
                ENDIF.
                ADD 1 TO idx.
              ENDWHILE.
            ENDLOOP.
            DATA(previous) = 0.
            LOOP AT retained INTO idx.
              IF idx > previous + 1. APPEND '[… 中间源码未展示 …]' TO selected. ENDIF.
              APPEND rows[ idx ] TO selected.
              previous = idx.
            ENDLOOP.
            DATA excerpt TYPE string.
            CONCATENATE LINES OF selected INTO excerpt SEPARATED BY newline.
            rv_text = rv_text && newline && excerpt.
          WHEN 'SEARCH_SOURCE'.
            DATA search TYPE zcl_ai_tool_search_source=>ty_output.
            zcl_llm_common=>from_json( EXPORTING json = is_message-content CHANGING data = search ).
            rv_text = |SEARCH_SOURCE { search-status }；本次命中 { search-match_count }，停因 { search-stop_reason }。|
              && |成功读取 { search-read_objects } 个对象，读取失败 { search-failed_objects }，不可读取 { search-unavailable_objects }。|.
            IF search-truncated = abap_true OR search-stop_reason <> 'COMPLETE'.
              rv_text = rv_text && ' 搜索覆盖未获完整确认。'.
            ENDIF.
            rv_text = rv_text && | 范围 { search-scope } 包 { search-package_name } |
              && |主程序 { search-main_program } Include { search-physical_include }。以下命中为摘录。|.
            IF search-message IS NOT INITIAL AND strlen( rv_text ) + strlen( search-message ) + 1 <= iv_limit.
              rv_text = rv_text && newline && search-message.
            ENDIF.
            LOOP AT search-matches INTO DATA(hit).
              DATA(inc) = COND string( WHEN hit-include_name IS INITIAL THEN hit-object_name ELSE hit-include_name ).
              DATA(piece) = |{ newline }{ inc }:{ hit-line_number } { hit-source_line }|.
              IF strlen( rv_text ) + strlen( piece ) > iv_limit. EXIT. ENDIF.
              rv_text = rv_text && piece.
            ENDLOOP.
          WHEN 'FIND_REFERENCES' OR 'ANALYZE_DEPENDENCY' OR 'GET_ENHANCEMENT_INFO'.
            rv_text = lcl_tool_evidence=>summarize( message = is_message budget = iv_limit ).
          WHEN 'FIND_ENHANCEMENT'.
            DATA found TYPE zcl_ai_enhancement=>ty_find_result.
            zcl_llm_common=>from_json( EXPORTING json = is_message-content CHANGING data = found ).
            rv_text = |FIND_ENHANCEMENT { found-status } 入口 { found-entry_program } { found-entry_include } |
              && |事务 { found-transaction_code } { found-transaction_text } 屏幕 { found-entry_screen } 停因 { found-stop_reason }。|.
            IF found-message IS NOT INITIAL.
              rv_text = rv_text && | { found-message }|.
            ENDIF.
            IF found-excluded_sources > 0 OR found-unavailable_sources > 0.
              piece = |{ newline }范围外或被排除的源码 { found-excluded_sources }，不可读取的源码 { found-unavailable_sources }。|.
              IF strlen( rv_text ) + strlen( piece ) <= iv_limit. rv_text = rv_text && piece. ENDIF.
            ENDIF.
            " 压缩回执也保留已扫和未扫的区别，供最终答复交代覆盖边界。
            LOOP AT found-coverage INTO DATA(scanned).
              piece = |{ newline }{ scanned-category } { scanned-state } 定义 { scanned-definition_count } |
                && |调用 { scanned-call_site_count } 未解析 { scanned-unresolved_call_count }|.
              IF strlen( rv_text ) + strlen( piece ) > iv_limit. EXIT. ENDIF.
              rv_text = rv_text && piece.
            ENDLOOP.
            IF found-options IS NOT INITIAL.
              " 计数只针对回执。索引按相同宿主分组，空间不足时保留分类计数，不截断名称。
              DATA(points) = 0.
              DATA(sections) = 0.
              DATA(decl_index) = CONV string( '' ).
              DATA(links_index) = CONV string( '' ).
              DATA(last_host) = CONV string( '' ).
              DATA(index_limit) = iv_limit DIV 4.
              LOOP AT found-options INTO DATA(decl).
                CASE decl-kind.
                  WHEN 'ENHANCEMENT-POINT'. ADD 1 TO points.
                  WHEN 'ENHANCEMENT-SECTION'. ADD 1 TO sections.
                  WHEN OTHERS. CONTINUE.
                ENDCASE.
                CHECK found-block_name IS NOT INITIAL AND strlen( decl_index ) <= index_limit
                  AND decl-host IS NOT INITIAL AND decl-original-start_line > 0.
                DATA(marker) = COND string( WHEN decl-kind = 'ENHANCEMENT-POINT' THEN 'P' ELSE 'S' ).
                DATA(coord) = |{ newline }{ marker } { decl-original-start_line }|.
                IF decl-start_column > 0. coord = |{ coord }:{ decl-start_column }|. ENDIF.
                IF last_host <> decl-host.
                  last_host = decl-host.
                  coord = |{ newline }{ last_host }{ coord }|.
                ENDIF.
                coord = |{ coord } { decl-name }|.
                decl_index = decl_index && coord.
                CHECK strlen( links_index ) <= index_limit.
                links_index = links_index && coord.
                LOOP AT decl-implementations INTO DATA(link).
                  links_index = |{ links_index } { link-name }#{ link-block_id }|.
                  IF strlen( links_index ) > index_limit. EXIT. ENDIF.
                ENDLOOP.
                IF decl-attachments_complete = abap_false.
                  links_index = links_index && ' 关联待核'.
                ELSEIF decl-implementations IS INITIAL.
                  links_index = |{ links_index } { decl-attachment_status }|.
                ENDIF.
              ENDLOOP.
              piece = |{ newline }本次回执显式声明 POINT(P) { points }，SECTION(S) { sections }。|.
              IF strlen( rv_text ) + strlen( piece ) <= iv_limit. rv_text = rv_text && piece. ENDIF.
              " 按声明原位绑定实现和块号。放不下整份关联时仅列位置，明确提示按原回执补证。
              IF decl_index IS NOT INITIAL.
                DATA(space_left) = nmin( val1 = index_limit val2 = iv_limit DIV 3 - strlen( rv_text ) - 55 ).
                IF strlen( links_index ) <= space_left.
                  rv_text = rv_text && '静态索引（类型 行列 名称 关联实现#块号），不证明运行命中。' && links_index.
                ELSEIF strlen( decl_index ) <= space_left.
                  rv_text = rv_text && '定位索引（类型 行列 名称），关联明细请查原回执。' && decl_index.
                ENDIF.
              ENDIF.
            ENDIF.
            IF found-block_name IS NOT INITIAL.
              IF found-block_bypass_state IS NOT INITIAL.
                piece = |{ newline }循环退出核对 { found-block_bypass_state }，未列出的路径不可据此排除。|.
                IF strlen( rv_text ) + strlen( piece ) <= iv_limit. rv_text = rv_text && piece. ENDIF.
              ENDIF.
              LOOP AT found-block_bypasses INTO DATA(closed).
                piece = |{ newline }静态定位 { closed-departure } EXIT 若执行，跳过 { closed-skipped } { closed-target }，|
                  && |从 { closed-closing } { closed-closer } 后继续。核对原文。|.
                IF strlen( rv_text ) + strlen( piece ) > iv_limit DIV 3. EXIT. ENDIF.
                rv_text = rv_text && piece.
              ENDLOOP.
              " 长块的事实不能挤掉唯一的静态接口归属。
              LOOP AT found-matches INTO DATA(typed_match).
                LOOP AT typed_match-sites INTO DATA(typed_site) WHERE declaration_program IS NOT INITIAL AND interface_name IS NOT INITIAL.
                  CHECK typed_site-declaration_line > 0 AND typed_site-call_line > 0.
                  DATA(typed_pos) = |{ typed_site-program }:{ typed_site-call_line }|.
                  IF typed_site-start_column > 0. typed_pos = |{ typed_pos }:{ typed_site-start_column }|. ENDIF.
                  piece = |{ newline }静态接口 { typed_pos } { typed_site-method_name }|
                    && | 句柄 { typed_site-handle_name } 声明 { typed_site-declaration_program }:{ typed_site-declaration_line } { typed_site-interface_name }|
                    && | 定义 { typed_match-info_args-object_name }，实现待核。|.
                  IF strlen( rv_text ) + strlen( piece ) > iv_limit DIV 2. EXIT. ENDIF.
                  rv_text = rv_text && piece.
                ENDLOOP.
              ENDLOOP.
              DATA(rows_of_evidence) = enhancement_facts( is_found = found iv_limit = iv_limit - strlen( rv_text ) ).
              LOOP AT rows_of_evidence INTO DATA(row_of_evidence).
                rv_text = rv_text && newline && row_of_evidence.
              ENDLOOP.
              RETURN.
            ENDIF.
            LOOP AT found-perform_sites INTO DATA(perform_site).
              piece = |{ newline }PERFORM { perform_site-form_name } { perform_site-program }:{ perform_site-call_line }|.
              IF perform_site-start_column > 0. piece = |{ piece }:{ perform_site-start_column }|. ENDIF.
              IF perform_site-statement_index > 0. piece = |{ piece }（语句 { perform_site-statement_index }）|. ENDIF.
              IF perform_site-target_info_args-object_name IS NOT INITIAL.
                piece = piece && | 目标 USER_EXIT { perform_site-target_info_args-object_name } |
                  && |{ perform_site-target_info_args-implementation_name }|.
              ELSEIF perform_site-unresolved_reason IS NOT INITIAL.
                piece = piece && | { perform_site-unresolved_reason }|.
              ENDIF.
              IF strlen( rv_text ) + strlen( piece ) > iv_limit * 2 DIV 5. EXIT. ENDIF.
              rv_text = rv_text && piece.
            ENDLOOP.
            LOOP AT found-matches INTO DATA(match).
              piece = |{ newline }{ match-info_args-object_type } { match-info_args-object_name }|.
              IF match-info_args-object_type = 'USER_EXIT'.
                piece = piece && | { match-info_args-implementation_name }|.
              ENDIF.
              LOOP AT match-sites INTO DATA(site) TO 3.
                piece = piece && | { site-program }|.
                DATA(site_line) = COND i( WHEN site-call_line > 0 THEN site-call_line ELSE site-read_source_args-start_line ).
                IF site_line > 0.
                  piece = |{ piece }:{ site_line }|.
                  IF site-start_column > 0. piece = |{ piece }:{ site-start_column }|. ENDIF.
                  IF site-statement_index > 0. piece = |{ piece }（语句 { site-statement_index }）|. ENDIF.
                ENDIF.
                piece = |{ piece } { site-evidence_kind }|.
                IF site-method_name IS NOT INITIAL. piece = piece && | { site-method_name }|. ENDIF.
                IF site-declaration_program IS NOT INITIAL AND site-interface_name IS NOT INITIAL AND site-declaration_line > 0.
                  piece = piece && | 静态声明 { site-declaration_program }:{ site-declaration_line } { site-handle_name } TYPE REF TO { site-interface_name }|.
                ENDIF.
              ENDLOOP.
              IF found-options IS NOT INITIAL AND strlen( rv_text ) + strlen( piece ) > iv_limit * 3 DIV 4. EXIT. ENDIF.
              IF strlen( rv_text ) + strlen( piece ) > iv_limit. EXIT. ENDIF.
              rv_text = rv_text && piece.
            ENDLOOP.
            LOOP AT found-options INTO DATA(option).
              DATA(option_line) = COND i( WHEN option-original-start_line > 0 THEN option-original-start_line ELSE option-declaration_end ).
              piece = |{ newline }{ option-kind } { option-name } { option-host }:{ option_line }|.
              IF option-start_column > 0. piece = |{ piece }:{ option-start_column }|. ENDIF.
              IF option-end_marker > 0. piece = piece && |–{ option-end_marker }|. ENDIF.
              IF strlen( rv_text ) + strlen( piece ) > iv_limit. EXIT. ENDIF.
              rv_text = rv_text && piece.
            ENDLOOP.
          WHEN 'READ_SQL_CONTEXT'.
            DATA(sql_context) = VALUE zcl_ai_sql_context=>ty_result( ).
            zcl_llm_common=>from_json( EXPORTING json = is_message-content CHANGING data = sql_context ).
            IF sql_context-status IS INITIAL. RETURN. ENDIF.
            rv_text = |READ_SQL_CONTEXT { sql_context-status }。以下为回执摘录。|.
            IF sql_context-has_more = abap_true.
              rv_text = |{ rv_text }，续查 line={ sql_context-next_line } column={ sql_context-next_column }。|.
            ENDIF.
            IF sql_context-issues IS NOT INITIAL OR sql_context-detail-issues IS NOT INITIAL.
              rv_text = |{ rv_text } 范围问题 { lines( sql_context-issues ) } 个，语句解析问题 { lines( sql_context-detail-issues ) } 个。|.
            ENDIF.
            LOOP AT sql_context-issues INTO DATA(sql_issue).
              IF strlen( rv_text ) + strlen( sql_issue ) + 1 > iv_limit. EXIT. ENDIF.
              rv_text = rv_text && newline && sql_issue.
            ENDLOOP.
            LOOP AT sql_context-detail-issues INTO sql_issue.
              IF strlen( rv_text ) + strlen( sql_issue ) + 1 > iv_limit. EXIT. ENDIF.
              rv_text = rv_text && newline && sql_issue.
            ENDLOOP.
            IF sql_context-detail-statement-start_line > 0.
              IF sql_context-detail-complete = abap_false. rv_text = rv_text && ' 语句仅部分解析。'. ENDIF.
              DATA(sql_statement) = sql_context-detail-statement.
              rv_text = |{ rv_text }，{ sql_statement-scope_type } { sql_statement-scope_name } |
                && |{ sql_statement-physical_include }:{ sql_statement-start_line }:{ sql_statement-start_column }|.
              LOOP AT sql_context-detail-sources INTO DATA(sql_source).
                piece = |{ newline }来源 { sql_source-join_type } { sql_source-table_name }|.
                IF strlen( rv_text ) + strlen( piece ) > iv_limit. EXIT. ENDIF.
                rv_text = rv_text && piece.
              ENDLOOP.
              LOOP AT sql_context-detail-clauses INTO DATA(sql_clause) WHERE role = 'INTO' OR role = 'APPENDING' OR role = 'TARGET'.
                piece = |{ newline }{ sql_clause-role } { sql_clause-text }|.
                IF strlen( rv_text ) + strlen( piece ) > iv_limit. EXIT. ENDIF.
                rv_text = rv_text && piece.
              ENDLOOP.
              IF strlen( rv_text ) + strlen( sql_context-detail-source_text ) + 1 <= iv_limit.
                rv_text = rv_text && newline && sql_context-detail-source_text.
              ENDIF.
            ELSE.
              LOOP AT sql_context-statements INTO DATA(candidate).
                piece = |{ newline }{ candidate-physical_include }:{ candidate-start_line }:{ candidate-start_column } |
                  && |{ candidate-scope_type } { candidate-scope_name }|.
                IF strlen( rv_text ) + strlen( piece ) > iv_limit. EXIT. ENDIF.
                rv_text = rv_text && piece.
              ENDLOOP.
            ENDIF.
            IF sql_context-message IS NOT INITIAL AND strlen( rv_text ) + strlen( sql_context-message ) + 1 <= iv_limit.
              rv_text = rv_text && newline && sql_context-message.
            ENDIF.
          WHEN 'QUERY_ADT'.
            DATA(group_listing) = VALUE zcl_ai_tool_query_adt=>ty_result( ).
            zcl_llm_common=>from_json( EXPORTING json = is_message-content CHANGING data = group_listing ).
            IF group_listing-operation = 'SCREEN_DETAILS' OR group_listing-operation = 'GUI_STATUS'.
              DATA(dynpro) = group_listing-dynpro.
              rv_text = |QUERY_ADT { group_listing-status } { group_listing-operation } { dynpro-program_name } |
                && |屏幕 { dynpro-screen_number } GUI 状态 { dynpro-gui_status }。|
                && |工具返回 { lines( dynpro-flow_logic ) } 条流逻辑行和 { lines( dynpro-elements ) } 个元素；以下为摘录。|.
              IF dynpro-limited = abap_true OR dynpro-module_lookup_limited = abap_true OR dynpro-status_lookup_limited = abap_true.
                rv_text = rv_text && '工具范围尚未覆盖全部项目。'.
              ENDIF.
              IF dynpro-next_start_line > 0.
                rv_text = rv_text && | 同条件续页 start_line={ dynpro-next_start_line }。|.
              ENDIF.
              DATA(shown) = 0.
              LOOP AT dynpro-modules INTO DATA(linked).
                piece = |{ newline }{ linked-phase } 流行 { linked-flow_line } 模块 { linked-name } { linked-module_type } { linked-binding }|.
                IF linked-physical_line > 0. piece = piece && | { linked-physical_include }:{ linked-physical_line }|. ENDIF.
                IF strlen( rv_text ) + strlen( piece ) + 48 > iv_limit. EXIT. ENDIF.
                rv_text = rv_text && piece. ADD 1 TO shown.
              ENDLOOP.
              LOOP AT dynpro-subscreens INTO DATA(subscreen).
                piece = |{ newline }{ subscreen-phase } 流行 { subscreen-flow_line } 子屏幕 { subscreen-area } { subscreen-binding }|
                  && | { subscreen-program_operand } { subscreen-screen_operand }|.
                IF strlen( rv_text ) + strlen( piece ) + 48 > iv_limit. EXIT. ENDIF.
                rv_text = rv_text && piece. ADD 1 TO shown.
              ENDLOOP.
              LOOP AT dynpro-status_locations INTO DATA(status_site).
                piece = |{ newline }状态候选 { status_site-name } { status_site-physical_include }:{ status_site-physical_line }|.
                IF strlen( rv_text ) + strlen( piece ) + 48 > iv_limit. EXIT. ENDIF.
                rv_text = rv_text && piece. ADD 1 TO shown.
              ENDLOOP.
              LOOP AT dynpro-flow_logic INTO DATA(flow_row).
                piece = |{ newline }屏幕流逻辑 { flow_row-line_number }：{ flow_row-text }|.
                IF strlen( rv_text ) + strlen( piece ) + 48 > iv_limit. EXIT. ENDIF.
                rv_text = rv_text && piece. ADD 1 TO shown.
              ENDLOOP.
              " 旧会话只保存独立的声明位置，不能按同名绑定到某个屏幕阶段。
              IF dynpro-modules IS INITIAL.
                LOOP AT dynpro-module_locations INTO DATA(module_site).
                  piece = |{ newline }模块候选 { module_site-name } { module_site-physical_include }:{ module_site-physical_line }|.
                  IF strlen( rv_text ) + strlen( piece ) + 48 > iv_limit. EXIT. ENDIF.
                  rv_text = rv_text && piece. ADD 1 TO shown.
                ENDLOOP.
              ENDIF.
              LOOP AT dynpro-elements INTO DATA(element).
                piece = |{ newline }屏幕元素 { element-name } { element-element_type }|.
                IF strlen( rv_text ) + strlen( piece ) + 48 > iv_limit. EXIT. ENDIF.
                rv_text = rv_text && piece. ADD 1 TO shown.
              ENDLOOP.
              LOOP AT dynpro-function_codes INTO DATA(function_code).
                piece = |{ newline }功能码 { function_code-function_code } { function_code-function_text }|.
                IF strlen( rv_text ) + strlen( piece ) + 48 > iv_limit. EXIT. ENDIF.
                rv_text = rv_text && piece. ADD 1 TO shown.
              ENDLOOP.
              DATA(declarations) = COND i( WHEN dynpro-modules IS INITIAL THEN lines( dynpro-module_locations ) ELSE lines( dynpro-modules ) ).
              IF shown < lines( dynpro-flow_logic ) + lines( dynpro-elements ) + declarations + lines( dynpro-subscreens )
                + lines( dynpro-function_codes ) + lines( dynpro-status_locations ).
                rv_text = rv_text && newline && '篇幅受限，部分条目未展示，不能据此排除其他字段或逻辑。'.
              ENDIF.
              RETURN.
            ENDIF.
            CHECK group_listing-operation = 'OBJECT_STRUCTURE'.
            rv_text = lcl_tool_evidence=>summarize( message = is_message budget = iv_limit ).
          WHEN 'READ_TABLE_DATA'.
            rv_text = lcl_table_evidence=>table_excerpt( receipt = is_message-content limit = iv_limit ).
          WHEN 'READ_BUSINESS_TEXT'.
            DATA(business_text) = VALUE zcl_ai_tool_read_bus_text=>ty_result( ).
            zcl_llm_common=>from_json( EXPORTING json = is_message-content CHANGING data = business_text ).
            IF business_text-status IS INITIAL. RETURN. ENDIF.
            rv_text = |READ_BUSINESS_TEXT { business_text-status }，客户端 { business_text-client }，{ business_text-source }。|.
            piece = newline && business_text-message.
            IF business_text-message IS NOT INITIAL AND strlen( rv_text ) + strlen( piece ) <= iv_limit.
              rv_text = rv_text && piece.
            ENDIF.
            IF business_text-text_object IS NOT INITIAL AND business_text-text_name IS NOT INITIAL.
              piece = |{ newline }文本对象 { business_text-text_object }，名称 { business_text-text_name }。|.
              IF strlen( rv_text ) + strlen( piece ) <= iv_limit. rv_text = rv_text && piece. ENDIF.
            ENDIF.
            IF business_text-truncated = abap_true. rv_text = rv_text && '回执有截断。'. ENDIF.
            rv_text = rv_text && '以下只列本次能保留的文本键和行数。'.
            LOOP AT business_text-texts INTO DATA(text_header).
              piece = |{ newline }类型 { text_header-text_id }，语言 { text_header-language }，|
                && |状态 { text_header-status }，原回执正文 { lines( text_header-lines ) } 行。|.
              IF text_header-truncated = abap_true. piece = piece && '正文有截断。'. ENDIF.
              IF strlen( rv_text ) + strlen( piece ) > iv_limit. EXIT. ENDIF.
              rv_text = rv_text && piece.
            ENDLOOP.
          WHEN 'READ_JOB'.
            DATA(jobs) = VALUE zcl_ai_job_reader=>ty_result( ).
            zcl_llm_common=>from_json( EXPORTING json = is_message-content CHANGING data = jobs ).
            CHECK jobs-status IS NOT INITIAL.
            rv_text = |READ_JOB { jobs-status } { jobs-scope } { jobs-filters-time_basis }。返回 { lines( jobs-jobs ) } 个作业，步骤状态 { jobs-steps_status }。|.
            IF jobs-coverage_complete = abap_false OR jobs-more_jobs = abap_true.
              rv_text = rv_text && ' 作业结果未获完整确认。'.
            ENDIF.
            rv_text = rv_text && ' 作业运行与配置步骤不能证明实际步骤命中；明细见原回执。'.
          WHEN 'READ_APPLICATION_LOG'.
            DATA(logs) = VALUE zcl_ai_app_log_reader=>ty_result( ).
            zcl_llm_common=>from_json( EXPORTING json = is_message-content CHANGING data = logs ).
            CHECK logs-status IS NOT INITIAL.
            rv_text = |READ_APPLICATION_LOG { logs-status }。返回 { lines( logs-logs ) } 个日志，更多日志 { logs-more_logs }；消息见原回执。|.
          WHEN 'READ_DUMP'.
            DATA(dumps) = VALUE zcl_ai_dump_reader=>ty_result( ).
            zcl_llm_common=>from_json( EXPORTING json = is_message-content CHANGING data = dumps ).
            CHECK dumps-status IS NOT INITIAL.
            rv_text = |READ_DUMP { dumps-status } { dumps-scope } 日期 { dumps-dump_date }。返回 { lines( dumps-dumps ) } 条，不可读取 { dumps-unavailable } 条。|.
            IF dumps-truncated = abap_true. rv_text = rv_text && ' 回执有截断。'. ENDIF.
            rv_text = rv_text && ' 终止详情见原回执。'.
          WHEN 'READ_TRANSPORT'.
            DATA(transport) = VALUE zcl_ai_transport_reader=>ty_result( ).
            zcl_llm_common=>from_json( EXPORTING json = is_message-content CHANGING data = transport ).
            CHECK transport-status IS NOT INITIAL.
            rv_text = |READ_TRANSPORT { transport-status }。返回 { lines( transport-tasks ) } 个任务、{ lines( transport-objects ) } 个对象。|.
            IF transport-more_tasks = abap_true OR transport-more_objects = abap_true.
              rv_text = rv_text && ' 任务或对象清单有截断。'.
            ENDIF.
            rv_text = rv_text && ' 明细见原回执。'.
          WHEN 'REPLAY_SQL'.
            DATA(sql) = VALUE zcl_ai_sql_replay=>ty_result( ).
            zcl_llm_common=>from_json( EXPORTING json = is_message-content CHANGING data = sql ).
            IF sql-status IS INITIAL. RETURN. ENDIF.
            IF sql-status = 'NOT_EXECUTED' AND strlen( is_message-content ) <= iv_limit.
              rv_text = is_message-content.
            ELSE.
              rv_text = zcl_ai_tool_replay_sql=>excerpt( sql = sql limit = iv_limit ).
            ENDIF.
        ENDCASE.
      CATCH cx_root.
        " 无法解析时给出完整回执仍在的提示，避免把截断内容当成证据。
    ENDTRY.
  ENDMETHOD.
ENDCLASS.
