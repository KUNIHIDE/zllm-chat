CLASS lcl_chat_evidence DEFINITION FINAL CREATE PRIVATE.
  PUBLIC SECTION.
    CONSTANTS message_name TYPE string VALUE 'ZAI_EVIDENCE_ANSWER'.
    TYPES: BEGIN OF ty_citation,
             id TYPE i, first_line TYPE i, last_line TYPE i,
           END OF ty_citation,
           BEGIN OF ty_receipt,
             id TYPE i, tool TYPE string, kind TYPE string, location TYPE string, excerpt TYPE string,
             call_id TYPE string, scope TYPE string, stock_path TYPE string,
             unit TYPE string, jumps TYPE zcl_ai_code_trace=>ty_bypasses, trace_first TYPE i, trace_last TYPE i,
           END OF ty_receipt,
           ty_receipts TYPE STANDARD TABLE OF ty_receipt WITH EMPTY KEY,
           BEGIN OF ty_item,
             kind TYPE string, text TYPE string, receipts TYPE ty_receipts,
           END OF ty_item,
           BEGIN OF ty_answer,
             boundary TYPE string, notice TYPE string, raw_text TYPE string,
             items TYPE STANDARD TABLE OF ty_item WITH EMPTY KEY,
           END OF ty_answer.
    CLASS-METHODS focus IMPORTING receipts TYPE ty_receipts draft TYPE string budget TYPE i
      RETURNING VALUE(selected) TYPE ty_receipts.
    CLASS-METHODS adt_source IMPORTING adt TYPE zcl_ai_tool_query_adt=>ty_result
      CHANGING card TYPE ty_receipt.
    CLASS-METHODS current_source IMPORTING page TYPE zcl_ai_tool_read_source=>ty_output
      CHANGING card TYPE ty_receipt.
    CLASS-METHODS dictionary_excerpt IMPORTING ddic TYPE zcl_ai_tool_read_ddic=>ty_output draft TYPE string
      RETURNING VALUE(text) TYPE string.
    CLASS-METHODS label IMPORTING kind TYPE string RETURNING VALUE(text) TYPE string.
    CLASS-METHODS tool_boundary IMPORTING tool TYPE string RETURNING VALUE(text) TYPE string.
    CLASS-METHODS source_coverage IMPORTING page TYPE zcl_ai_tool_read_source=>ty_output
      RETURNING VALUE(text) TYPE string.
  PRIVATE SECTION.
    CLASS-METHODS line_card IMPORTING receipts TYPE ty_receipts include_name TYPE string num TYPE i
      RETURNING VALUE(card) TYPE ty_receipt.
    CLASS-METHODS cite IMPORTING ref TYPE ty_citation receipt TYPE ty_receipt
      RETURNING VALUE(card) TYPE ty_receipt.
ENDCLASS.

CLASS lcl_chat_evidence IMPLEMENTATION.
  METHOD cite.
    card = receipt.
    IF receipt-kind <> 'SOURCE'.
      IF ref-first_line <> 0 OR ref-last_line <> 0.
        CLEAR card.
      ELSEIF receipt-scope IS NOT INITIAL.
        card-excerpt = card-excerpt && cl_abap_char_utilities=>newline && receipt-scope.
      ENDIF.
      RETURN.
    ENDIF.
    CLEAR card.
    IF ref-first_line < 1 OR ref-last_line < ref-first_line OR ref-last_line - ref-first_line > 19.
      RETURN.
    ENDIF.
    DATA(newline) = cl_abap_char_utilities=>newline.
    DATA rows TYPE string_table.
    DATA excerpt TYPE string_table.
    DATA(expected) = ref-first_line.
    SPLIT receipt-excerpt AT newline INTO TABLE rows.
    LOOP AT rows INTO DATA(row).
      FIND REGEX '^[ ]*([0-9]{1,8})[ ]*\|' IN row SUBMATCHES DATA(number).
      IF sy-subrc <> 0 OR CONV i( number ) <> expected.
        IF excerpt IS NOT INITIAL. RETURN. ENDIF.
        CONTINUE.
      ENDIF.
      APPEND row TO excerpt.
      ADD 1 TO expected.
      IF expected > ref-last_line. EXIT. ENDIF.
    ENDLOOP.
    CHECK expected > ref-last_line.
    card = receipt.
    card-location = |{ receipt-location }:{ ref-first_line }–{ ref-last_line }|.
    card-excerpt = concat_lines_of( table = excerpt sep = newline ).
    IF card-scope IS NOT INITIAL. card-excerpt = card-excerpt && newline && card-scope. ENDIF.
  ENDMETHOD.

  METHOD focus.
    " 草稿只决定顺序，引用编号及正文必须出自本题真实工具回执。
    TYPES: BEGIN OF ty_rank, points TYPE i, card TYPE ty_receipt, END OF ty_rank.
    DATA ranked TYPE STANDARD TABLE OF ty_rank WITH EMPTY KEY.
    DATA(remaining) = budget.
    " 只按技术位置和索引关联排序。保留不同实现，不由用户措辞推定唯一归属。
    DATA pieces TYPE string_table.
    DATA paired TYPE SORTED TABLE OF string WITH UNIQUE KEY table_line.
    LOOP AT receipts INTO DATA(mark) WHERE kind = 'INDEX' AND trace_first > 0.
      SPLIT mark-location AT space INTO DATA(source_unit) DATA(source_block).
      IF source_unit IS NOT INITIAL AND source_block IS NOT INITIAL. INSERT source_unit INTO TABLE paired. ENDIF.
    ENDLOOP.
    LOOP AT receipts INTO DATA(r).
      DATA(points) = 0.
      CASE r-kind.
        WHEN 'SOURCE'. points = 40.
        WHEN 'REGISTRATION'. points = 30.
        WHEN 'INDEX'.
          IF r-tool = 'QUERY_ADT' OR r-tool = 'READ_DDIC'. points = 25. ENDIF.
          IF r-tool = 'TRACE_DATA_FLOW' OR r-tool = 'TRACE_EXECUTION_PATH'. points = 20. ENDIF.
      ENDCASE.
      DATA(key) = r-location.
      SPLIT r-location AT '（' INTO key DATA(doc).
      SPLIT key AT '=' INTO DATA(host) DATA(detail).
      SPLIT host AT space INTO DATA(name) DATA(rest).
      IF name IS NOT INITIAL AND draft CS name. ADD 35 TO points. ENDIF.
      IF r-kind = 'SOURCE'.
        IF r-tool = 'READ_SOURCE' AND line_exists( paired[ table_line = r-location ] ). ADD 55 TO points. ENDIF.
        IF r-unit IS NOT INITIAL AND draft CS r-unit. ADD 35 TO points. ENDIF.
      ENDIF.
      IF r-jumps IS NOT INITIAL. ADD 150 TO points. ENDIF.
      APPEND VALUE #( points = points card = r ) TO ranked.
    ENDLOOP.
    " 优先原文。只有已经选择了对应活动源码的索引才可进入预留区，剩余空间归还普通候选。
    SORT ranked BY points DESCENDING card-id DESCENDING.
    DATA reserve TYPE i.
    IF budget >= 12000 AND line_exists( receipts[ kind = 'SOURCE' tool = 'READ_SOURCE' ] ).
      LOOP AT receipts TRANSPORTING NO FIELDS WHERE kind = 'INDEX' AND trace_first > 0.
        reserve = nmin( val1 = budget DIV 4 val2 = 13200 ). EXIT.
      ENDLOOP.
    ENDIF.
    DATA(available) = remaining - reserve.
    IF reserve > 0.
      LOOP AT ranked INTO DATA(original) WHERE card-kind = 'SOURCE' AND card-tool = 'READ_SOURCE'.
        DATA(cost) = strlen( original-card-excerpt ) + strlen( original-card-scope ) + 160 + strlen( original-card-unit ).
        IF cost > available. CONTINUE. ENDIF.
        APPEND original-card TO selected.
        SUBTRACT cost FROM available. SUBTRACT cost FROM remaining.
      ENDLOOP.
      DATA seen TYPE SORTED TABLE OF string WITH UNIQUE KEY table_line.
      LOOP AT ranked INTO DATA(link) WHERE card-kind = 'INDEX' AND card-trace_first > 0.
        SPLIT link-card-location AT space INTO DATA(inc) DATA(proc).
        CHECK inc IS NOT INITIAL AND proc IS NOT INITIAL.
        DATA(overlap) = abap_false.
        LOOP AT selected INTO DATA(unit_page) WHERE kind = 'SOURCE' AND tool = 'READ_SOURCE' AND location = inc.
          SPLIT unit_page-excerpt AT cl_abap_char_utilities=>newline INTO TABLE pieces.
          LOOP AT pieces INTO DATA(physical).
            SPLIT physical AT '|' INTO DATA(counter) DATA(raw_text).
            counter = condense( counter ).
            CHECK counter IS NOT INITIAL AND counter CO '0123456789' AND strlen( counter ) <= 8.
            IF CONV i( counter ) BETWEEN link-card-trace_first AND link-card-trace_last.
              overlap = abap_true. EXIT.
            ENDIF.
          ENDLOOP.
          IF overlap = abap_true. EXIT. ENDIF.
        ENDLOOP.
        CHECK overlap = abap_true.
        DATA(pair_key) = |{ link-card-tool }/{ inc }/{ link-card-trace_first }|.
        CHECK NOT line_exists( seen[ table_line = pair_key ] ).
        cost = strlen( link-card-excerpt ) + strlen( link-card-scope ) + 160 + strlen( link-card-unit ) + 190 * lines( link-card-jumps ).
        CHECK cost <= remaining AND cost <= reserve.
        INSERT pair_key INTO TABLE seen.
        APPEND link-card TO selected.
        SUBTRACT cost FROM reserve. SUBTRACT cost FROM remaining.
      ENDLOOP.
      " 只把已回读且不冲突的原始物理行补回。不能用索引生成缺失的结束行或推断运行结果。
      DATA(originals) = selected.
      DATA(nl) = cl_abap_char_utilities=>newline.
      LOOP AT originals INTO DATA(nav) WHERE kind = 'INDEX' AND jumps IS NOT INITIAL.
        SPLIT nav-location AT space INTO inc proc.
        LOOP AT nav-jumps INTO DATA(span) TO 3.
          DATA coords TYPE STANDARD TABLE OF i WITH EMPTY KEY.
          coords = VALUE #( ( span-departure ) ( span-skipped ) ( span-closing ) ).
          LOOP AT coords INTO DATA(num).
            CHECK remaining > 650 AND num > 0.
            DATA(line) = line_card( receipts = receipts include_name = inc num = num ).
            CHECK line IS NOT INITIAL AND line-call_id IS NOT INITIAL.
            READ TABLE receipts WITH KEY id = line-id call_id = line-call_id location = inc kind = 'SOURCE' INTO DATA(raw).
            CHECK sy-subrc = 0 AND raw-tool = 'READ_SOURCE'.
            SPLIT line-excerpt AT nl INTO DATA(single_row) DATA(tail).
            READ TABLE selected WITH KEY id = line-id ASSIGNING FIELD-SYMBOL(<existing>).
            IF sy-subrc = 0.
              CHECK NOT line_exists( originals[ id = line-id ] ).
              CHECK find( val = nl && <existing>-excerpt && nl sub = nl && single_row && nl ) < 0.
              DATA(addition) = nl && '[独立片段]' && nl && single_row.
              CHECK strlen( addition ) <= remaining.
              <existing>-excerpt = <existing>-excerpt && addition.
              remaining = remaining - strlen( addition ).
            ELSE.
              raw-excerpt = single_row. raw-scope = '仅保留回执中的独立原行，不表示片段相邻。' && raw-scope.
              cost = strlen( single_row ) + strlen( raw-scope ) + strlen( raw-unit ) + 160.
              CHECK cost <= remaining.
              APPEND raw TO selected. SUBTRACT cost FROM remaining.
            ENDIF.
          ENDLOOP.
        ENDLOOP.
      ENDLOOP.
    ENDIF.
    LOOP AT ranked INTO DATA(candidate).
      IF line_exists( selected[ id = candidate-card-id ] ). CONTINUE. ENDIF.
      DATA(size) = strlen( candidate-card-excerpt ) + strlen( candidate-card-scope ) + 160
        + strlen( candidate-card-unit ) + 190 * lines( candidate-card-jumps ).
      IF size > remaining. CONTINUE. ENDIF.
      APPEND candidate-card TO selected.
      SUBTRACT size FROM remaining.
    ENDLOOP.
    SORT selected BY id.
  ENDMETHOD.

  METHOD adt_source.
    " ADT 以文档起止坐标和无行号正文返回，校验行数后逐行标号，空行也占一行。
    DATA(page) = adt-source_page.
    CHECK adt-status = 'OK' AND adt-operation = 'ACTIVE_SOURCE' AND adt-object_name IS NOT INITIAL
      AND adt-evidence_basis = 'ADT_ACTIVE_SOURCE_DOCUMENT' AND page-status = 'OK'
      AND page-start_line > 0 AND page-end_line >= page-start_line AND page-end_line <= page-total_lines
      AND page-source IS NOT INITIAL.
    DATA rows TYPE string_table.
    DATA(nl) = cl_abap_char_utilities=>newline.
    SPLIT page-source AT nl INTO TABLE rows.
    CHECK lines( rows ) = page-end_line - page-start_line + 1.
    LOOP AT rows ASSIGNING FIELD-SYMBOL(<row>).
      <row> = |{ page-start_line + sy-tabix - 1 } | && `| ` && <row>.
    ENDLOOP.
    card-kind = 'SOURCE'.
    card-location = |{ adt-object_name }（ADT 文档行）|.
    IF adt-object_type = 'CLAS' OR adt-object_type = 'METH'. card-unit = to_upper( adt-object_name ). ENDIF.
    card-excerpt = concat_lines_of( table = rows sep = nl ).
    card-scope = |ADT 文档第 { page-start_line }–{ page-end_line } 行，共 { page-total_lines } 行；不得当作物理 Include 行。|
      && card-scope.
  ENDMETHOD.

  METHOD current_source.
    " 本题使用带调用标识的原回执。跨题重放仍须走 source_proof 及活动版本校验。
    CHECK page-status = 'OK' AND page-object_name IS NOT INITIAL AND page-source IS NOT INITIAL
      AND page-start_line > 0 AND page-end_line >= page-start_line AND page-returned_lines > 0.
    CASE page-object_type.
      WHEN 'CLAS' OR 'INTF'.
        card-location = |{ page-object_name }（ADT 文档行）|.
        card-scope = '类型合并文档坐标，不是物理 Include 行。' && card-scope.
      WHEN 'FUNC'.
        card-location = |{ page-object_name }（函数内行）|.
      WHEN 'FORM'.
        SPLIT page-object_name AT '=>' INTO TABLE DATA(parts).
        CHECK lines( parts ) = 2 AND parts[ 1 ] = page-physical_include AND parts[ 2 ] IS NOT INITIAL
          AND page-physical_include IS NOT INITIAL AND page-source_sha256 IS NOT INITIAL
          AND page-physical_start_line = page-start_line AND page-physical_end_line = page-end_line.
        card-location = page-physical_include.
        card-unit = to_upper( page-object_name ).
      WHEN 'PROG' OR 'INCL' OR 'METH'.
        card-location = COND #( WHEN page-include_name IS NOT INITIAL THEN page-include_name ELSE page-object_name ).
      WHEN OTHERS.
        RETURN.
    ENDCASE.
    card-kind = 'SOURCE'.
    " 旧回执可能由 WRITE 按登录区域设置输出千分位。仅规整已核对的行号前缀，源码逐字保留。
    DATA rows TYPE string_table.
    DATA(nl) = cl_abap_char_utilities=>newline.
    SPLIT page-source AT nl INTO TABLE rows.
    IF lines( rows ) <> page-returned_lines OR lines( rows ) <> page-end_line - page-start_line + 1.
      CLEAR card. RETURN.
    ENDIF.
    DATA(expected) = page-start_line.
    LOOP AT rows ASSIGNING FIELD-SYMBOL(<row>).
      FIND FIRST OCCURRENCE OF '|' IN <row> MATCH OFFSET DATA(bar).
      IF sy-subrc <> 0 OR bar > 16. CLEAR card. RETURN. ENDIF.
      DATA(prefix) = condense( substring( val = <row> len = bar ) ).
      FIND REGEX '^[0-9]{1,8}$|^[0-9]{1,3}([,.  ][0-9]{3}){1,2}$' IN prefix.
      IF sy-subrc <> 0. CLEAR card. RETURN. ENDIF.
      REPLACE ALL OCCURRENCES OF REGEX '[^0-9]' IN prefix WITH ''.
      IF prefix <> |{ expected NUMBER = RAW }|. CLEAR card. RETURN. ENDIF.
      <row> = prefix && ` ` && substring( val = <row> off = bar ).
      ADD 1 TO expected.
    ENDLOOP.
    IF page-object_type = 'METH' OR page-object_type = 'FUNC' OR page-object_type = 'CLAS'.
      card-unit = to_upper( page-object_name ).
    ELSEIF page-object_type = 'INCL'.
      " 类池合并源码保留原坐标。独立方法 Include 还须读到明确的方法声明才标注所属过程。
      FIND REGEX '^([A-Z0-9_/]+)=+(CS|CM[A-Z0-9]+)$' IN card-location SUBMATCHES DATA(cls) DATA(suffix).
      IF sy-subrc = 0 AND suffix = 'CS'.
        card-unit = cls.
      ELSEIF sy-subrc = 0 AND page-start_line = 1.
        FIND REGEX '^[ ]*1[ ]*[|] +METHOD +([A-Z0-9_/~]+) *[.]' IN page-source IGNORING CASE SUBMATCHES DATA(proc).
        IF sy-subrc = 0. card-unit = cls && '=>' && to_upper( proc ). ENDIF.
      ENDIF.
    ENDIF.
    card-excerpt = concat_lines_of( table = rows sep = nl ).
    card-scope = source_coverage( page ) && ` ` && card-scope.
  ENDMETHOD.

  METHOD dictionary_excerpt.
    " 宽表先展示草稿实际引用的字段。名称只用于排序，字段值均从原回执取得。
    DATA(nl) = cl_abap_char_utilities=>newline.
    IF ddic-fields IS INITIAL OR ddic-field_match_status IS NOT INITIAL.
      text = zcl_llm_common=>to_json( data = ddic compress = abap_true ).
      IF strlen( text ) <= 5400. RETURN. ENDIF.
      text = |{ ddic-object_name } { ddic-object_kind } { ddic-field_match_status } 候选 { ddic-field_candidate_count }，详情过长。|.
      IF ddic-fields IS INITIAL. RETURN. ENDIF.
    ENDIF.
    text = |{ ddic-object_name } { ddic-object_kind } 本次返回 { lines( ddic-fields ) } 个字段。|.
    DATA(count) = 0.
    DO 2 TIMES.
      DATA(priority) = sy-index.
      LOOP AT ddic-fields INTO DATA(field).
        DATA(mentioned) = boolc( field-field_name IS NOT INITIAL AND draft CS field-field_name ).
        IF ( priority = 1 AND mentioned <> abap_true ) OR ( priority = 2 AND mentioned = abap_true ). CONTINUE. ENDIF.
        DATA(line) = |{ nl }{ field-field_name } { field-field_text } 元素 { field-data_element } |
          && |{ field-data_type } 长度 { field-length } 小数 { field-decimals }|.
        IF field-reference_field IS NOT INITIAL.
          line = line && | 参考 { field-reference_table }-{ field-reference_field }|.
        ENDIF.
        IF strlen( text ) + strlen( line ) > 5300. EXIT. ENDIF.
        text = text && line.
        ADD 1 TO count.
      ENDLOOP.
    ENDDO.
    IF count < lines( ddic-fields ).
      text = text && |{ nl }仅摘录 { count } 个字段，未列出的字段不能据此判定不存在。|.
    ENDIF.
  ENDMETHOD.

  METHOD source_coverage.
    CHECK page-status = 'OK'.
    IF page-returned_lines = 0.
      text = |本次未返回源码行；对象共 { page-total_lines } 行。{ page-message }|.
      RETURN.
    ENDIF.
    text = |本次回执第 { page-start_line }–{ page-end_line } 行，返回 { page-returned_lines } 行，对象共 { page-total_lines } 行。|.
    IF page-physical_include IS NOT INITIAL AND page-physical_start_line > 0
      AND page-physical_end_line - page-physical_start_line + 1 = page-returned_lines.
      text = text && | { page-physical_include } 物理行 { page-physical_start_line }–{ page-physical_end_line }。|.
    ENDIF.
    IF page-next_start_line > 0.
      text = |{ text } 本请求还有下一页，从第 { page-next_start_line } 行续读。|.
    ELSEIF page-start_line > 1 OR page-end_line < page-total_lines.
      text = text && '只覆盖所读范围。'.
    ENDIF.
  ENDMETHOD.

  METHOD tool_boundary.
    CASE tool.
      WHEN 'READ_SOURCE'.
        text = '物理行号或文档坐标按回执。同一段引文需连续，跨页或省略处须补读；活动源码只证明静态语句与条件。'.
      WHEN 'SEARCH_SOURCE'.
        text = '关键词命中只提供定位。命中数限于本次搜索；范围、截断、不可读和失败会影响覆盖。零命中只适用于已扫描范围。'.
      WHEN 'GET_CALL_HIERARCHY' OR 'FIND_REFERENCES' OR 'ANALYZE_DEPENDENCY'.
        text = '区分静态调用、普通引用、依赖与索引候选。连接路径须逐边核对双方及分支。覆盖、深度和解析限制会留下未知路径。'.
      WHEN 'TRACE_DATA_FLOW' OR 'TRACE_EXECUTION_PATH'.
        text = '只在所列过程与扫描范围内静态定位。事件顺序不证明连续执行，同名变量不证明同一数据。按条件、参数方向和后续覆盖逐段回读源码；未解析与截断处保留未知。'.
      WHEN 'FIND_ENHANCEMENT' OR 'GET_ENHANCEMENT_INFO'.
        text = '区分候选定义、激活登记、静态挂接和实际命中。各定义和增强类型分别核对。'
          && '用户要求客户实现时，从与业务方法相符的定义中选取客户候选，按原定义和 implementation_name 查详情，回读同一实现的目标方法。'
          && '只查到标准示例或另一增强的实现时，不足以排除尚未核实的客户候选。'.
      WHEN 'GET_OBJECT_INFO' OR 'QUERY_ADT'.
        text = '对象、成员和屏幕字段仅说明查询范围内的元数据或静态定义。判断类型、位数或小数位时，METADATA_ONLY 不够，须用 READ_DDIC 核实相应字段或 DTEL。区分同名候选、下一页、屏幕流逻辑和物理 ABAP 行。'.
      WHEN 'READ_DDIC'.
        text = '字段标签匹配限于本次对象及匹配条件。候选不等于确切字段；字段元数据不证明数据值、业务用途或其他表的字段。'.
      WHEN 'READ_SQL_CONTEXT'.
        text = '只定位活动 SELECT 与可解析部分；扫描问题和语句解析缺口分开，静态条件不证明查询曾执行。'.
      WHEN 'REPLAY_SQL'.
        text = '按实际模式区分计划、静态追踪、内存模拟、当前样例与提交的运行观测。观测之间缺点时只报区间。核对绑定、样例键和读库次数。'.
      WHEN 'READ_TABLE_DATA'.
        text = '只证明本次客户端、实际查询条件和返回的行列。区分零行、未执行、字段未返回、SQL NULL 和初始值。术语来自列回执。'.
      WHEN 'READ_PO_IV'.
        text = '当前净收货及订单标志限指定项目。历史不全时保留未知；过账日与发票录入先后分别查证。'.
      WHEN 'READ_BUSINESS_TEXT'.
        text = '文本结论限实际对象、类型、键和返回语言。区分无正文、缺翻译、不可见和截断。日志只证明对应记录。'.
      WHEN 'READ_JOB'.
        text = '作业头与配置步骤是两层证据。作业运行不能证明某一步已运行；按作业号、时间口径及步骤证据说明。'.
      WHEN 'READ_DUMP'.
        text = '只证明查询范围内的已记录终止与当时的位置。终止位置不能直接作为根因，旧记录的行号要与当前版本重新核对。'.
      WHEN 'READ_APPLICATION_LOG'.
        text = '只证明所选日志中实际读取的消息。部分读取、不可读与未命中不同；记录顺序不证明中间没有其他业务步骤。'.
      WHEN 'READ_TRANSPORT'.
        text = '只证明请求、任务、对象及其记录状态；释放不能证明已导入目标系统或在目标系统生效。'.
      WHEN 'READ_ORG_AUTHORIZATIONS' OR 'READ_USER_AUTH_OBJECTS'.
        text = '仅按账号、权限对象或实际检查活动解释。保留授权实例字段的组合、配置或实际检查来源、分页；单据权限须独立核实。'.
      WHEN 'CHECK_SYNTAX'.
        text = '按回执区分内存草稿、活动对象、语法与 ATC 范围。未处理或未评估不能说通过；检查通过不证明运行正确。'.
      WHEN 'READ_FENGINFO'.
        text = '第三方资料，搜索摘要用于选文。实读正文须保留实际页、缺页及版本未知；不能替代 SAP 当前系统证据。'.
      WHEN 'SEARCH_SAP_DOCS'.
        text = '只能按已读 SAP Help 正文解释标准。说明实际产品、版本、章节和覆盖范围，现场事实须另行核实。'.
      WHEN 'REQUEST_TOOLS'.
        text = '只表示本轮可用工具的申请结果，不提供 SAP 业务证据。'.
    ENDCASE.
  ENDMETHOD.

  METHOD line_card.
    " 同一物理行有两份不一致的读取时不可拼接。只从本题独立取得的活动源码回执取原行。
    CHECK num > 0 AND include_name IS NOT INITIAL.
    DATA(body) = CONV string( '' ).
    LOOP AT receipts INTO DATA(r) WHERE kind = 'SOURCE' AND location = include_name AND tool = 'READ_SOURCE'.
      CHECK r-call_id IS NOT INITIAL.
      DATA(c) = cite( ref = VALUE #( id = r-id first_line = num last_line = num ) receipt = r ).
      CHECK c IS NOT INITIAL.
      SPLIT c-excerpt AT cl_abap_char_utilities=>newline INTO DATA(first) DATA(rest).
      IF body IS NOT INITIAL AND first <> body. CLEAR card. RETURN. ENDIF.
      body = first. card = c.
    ENDLOOP.
  ENDMETHOD.

  METHOD label.
    CASE kind.
      WHEN 'SOURCE'. text = '活动源码'.
      WHEN 'ADVICE'. text = '实施建议'.
      WHEN 'INDEX'. text = '静态定位'.
      WHEN 'REGISTRATION'. text = '增强登记'.
      WHEN 'CURRENT'. text = '当前样例重查'.
      WHEN 'OBSERVATION'. text = '同次运行观测'.
      WHEN 'GAP'. text = '待核实'.
      WHEN 'RECEIPT'. text = '原始查证'.
    ENDCASE.
  ENDMETHOD.
ENDCLASS.
