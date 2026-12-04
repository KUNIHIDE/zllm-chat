CLASS zcl_ai_sap_doc_evidence DEFINITION PUBLIC FINAL CREATE PRIVATE.
  PUBLIC SECTION.
    TYPES: BEGIN OF ty_note_reference,
             note_number TYPE string,
             url TYPE string,
           END OF ty_note_reference,
           ty_note_references TYPE STANDARD TABLE OF ty_note_reference WITH DEFAULT KEY,
           BEGIN OF ty_item,
             sequence TYPE i,
             marker TYPE string,
             text TYPE string,
           END OF ty_item,
           ty_items TYPE STANDARD TABLE OF ty_item WITH DEFAULT KEY,
           BEGIN OF ty_source,
             title TYPE string,
             product TYPE string,
             version TYPE string,
             version_status TYPE string,
             url TYPE string,
             excerpt TYPE string,
             language TYPE string,
             language_status TYPE string,
             section_kind TYPE string,
             section_heading TYPE string,
             items TYPE ty_items,
             coverage TYPE string,
             truncated TYPE abap_bool,
             truncation_reason TYPE string,
             note_references TYPE ty_note_references,
             retrieval TYPE string,
             fetched_date TYPE string,
             content_form TYPE string,
           END OF ty_source,
           ty_sources TYPE STANDARD TABLE OF ty_source WITH DEFAULT KEY,
           BEGIN OF ty_result,
             status TYPE string,
             reason TYPE string,
             sources TYPE ty_sources,
             retry_url TYPE string,
             candidate_url TYPE string,
             search_calls TYPE i,
             extract_calls TYPE i,
           END OF ty_result.
    CLASS-METHODS parse
      IMPORTING iv_body TYPE string
                iv_product TYPE string OPTIONAL
                iv_version TYPE string OPTIONAL
                iv_url TYPE string OPTIONAL
                iv_query TYPE string OPTIONAL
                iv_focus TYPE string OPTIONAL
                iv_exact TYPE abap_bool DEFAULT abap_false
                iv_search TYPE abap_bool DEFAULT abap_false
      RETURNING VALUE(rs_result) TYPE ty_result.
    CLASS-METHODS without_note_urls
      IMPORTING iv_text TYPE string
      RETURNING VALUE(rv_text) TYPE string.
    CLASS-METHODS curated_section
      IMPORTING iv_topic_id TYPE string
                is_request TYPE zcl_ai_sap_doc_input=>ty_request
      RETURNING VALUE(rs_result) TYPE ty_result.

  PRIVATE SECTION.
    CONSTANTS c_extract TYPE string VALUE 'tavily_extract_web_page'.
    CONSTANTS c_search TYPE string VALUE 'web_search_tavily'.
    CONSTANTS c_max_body TYPE i VALUE 1048576.
    CONSTANTS c_max_events TYPE i VALUE 1500.
    CONSTANTS c_max_excerpt TYPE i VALUE 460.
    CONSTANTS c_max_items TYPE i VALUE 12.
    CONSTANTS c_max_item_text TYPE i VALUE 2400.
    CONSTANTS c_article_lines TYPE i VALUE 600.
    CONSTANTS c_max_notes TYPE i VALUE 5.
    TYPES ty_lines TYPE STANDARD TABLE OF string WITH DEFAULT KEY.
    TYPES: BEGIN OF ty_event,
             type TYPE string,
             chain_type TYPE string,
             data TYPE string,
             status TYPE string,
             code TYPE string,
           END OF ty_event,
           BEGIN OF ty_args,
             url TYPE string,
           END OF ty_args,
           BEGIN OF ty_tool,
             id TYPE string,
             name TYPE string,
             args TYPE ty_args,
             result TYPE string,
           END OF ty_tool,
           BEGIN OF ty_call,
             id TYPE string,
             name TYPE string,
             url TYPE zcl_ai_sap_doc_input=>ty_url,
             answered TYPE abap_bool,
           END OF ty_call,
           ty_calls TYPE HASHED TABLE OF ty_call WITH UNIQUE KEY id,
           BEGIN OF ty_state,
             ended TYPE abap_bool,
             wrong_product TYPE abap_bool,
             wrong_version TYPE abap_bool,
             unknown_version TYPE abap_bool,
             wrong_topic TYPE abap_bool,
             missing_section TYPE abap_bool,
             retry_url TYPE string,
             retry_ambiguous TYPE abap_bool,
             calls TYPE ty_calls,
           END OF ty_state.

    CLASS-METHODS consume_event
      IMPORTING iv_json TYPE string
                iv_event TYPE string
                iv_product TYPE string
                iv_version TYPE string
                is_expected_url TYPE zcl_ai_sap_doc_input=>ty_url
                iv_mode TYPE c
                iv_focus TYPE string
                iv_query TYPE string
                it_terms TYPE ty_lines
      CHANGING cs_state TYPE ty_state
               cs_result TYPE ty_result.
    CLASS-METHODS collect_source
      IMPORTING is_call TYPE ty_call
                iv_result TYPE string
                iv_version TYPE string
                iv_exact TYPE abap_bool
                iv_focus TYPE string
                iv_require_topic TYPE abap_bool
                it_terms TYPE ty_lines
      CHANGING cs_state TYPE ty_state
               cs_result TYPE ty_result.
    CLASS-METHODS match_variant
      IMPORTING is_wanted TYPE zcl_ai_sap_doc_input=>ty_url
                is_actual TYPE zcl_ai_sap_doc_input=>ty_url
                is_source TYPE ty_source OPTIONAL
                iv_observed TYPE abap_bool DEFAULT abap_false
      RETURNING VALUE(rv_reason) TYPE string.
    CLASS-METHODS read_article
      IMPORTING iv_body TYPE string
                iv_product TYPE string
                iv_focus TYPE string
                iv_require_topic TYPE abap_bool
                it_terms TYPE ty_lines
      EXPORTING ev_article_anchor TYPE i
      CHANGING cs_source TYPE ty_source
               cv_wrong_topic TYPE abap_bool
               cv_missing_section TYPE abap_bool.
    CLASS-METHODS read_section
      IMPORTING it_lines TYPE ty_lines
                iv_anchor TYPE i
                iv_focus TYPE string
      CHANGING cs_source TYPE ty_source.
    CLASS-METHODS add_section_item
      CHANGING cs_source TYPE ty_source
               cv_chars TYPE i
               cs_item TYPE ty_item.
    CLASS-METHODS excluded_html_line
      IMPORTING iv_raw TYPE string
      EXPORTING ev_excluded TYPE abap_bool
      CHANGING cv_end TYPE string.
    CLASS-METHODS read_note_references
      IMPORTING iv_body TYPE string iv_article_anchor TYPE i
      RETURNING VALUE(rt_notes) TYPE ty_note_references.
    CLASS-METHODS collect_note_links
      IMPORTING iv_raw TYPE string iv_notes_context TYPE abap_bool
      CHANGING ct_notes TYPE ty_note_references.
    CLASS-METHODS collect_note_labels
      IMPORTING iv_raw TYPE string
      CHANGING ct_notes TYPE ty_note_references.
    CLASS-METHODS section_kind
      IMPORTING iv_heading TYPE string
      RETURNING VALUE(rv_kind) TYPE string.
    CLASS-METHODS term_matches
      IMPORTING iv_line TYPE string it_terms TYPE ty_lines
      RETURNING VALUE(rv_count) TYPE i.
    CLASS-METHODS read_version_label
      IMPORTING iv_line TYPE string
                iv_product TYPE string
      RETURNING VALUE(rv_version) TYPE string.
    CLASS-METHODS read_language_label
      IMPORTING iv_line TYPE string
      RETURNING VALUE(rv_language) TYPE string.
    CLASS-METHODS version_matches
      IMPORTING iv_wanted TYPE string
                iv_actual TYPE string
                iv_product TYPE string
      RETURNING VALUE(rv_match) TYPE abap_bool.
    CLASS-METHODS substantive
      IMPORTING iv_line TYPE string
                iv_body_item TYPE abap_bool
      RETURNING VALUE(rv_yes) TYPE abap_bool.
    CLASS-METHODS portal_boilerplate
      IMPORTING iv_line TYPE string
      RETURNING VALUE(rv_yes) TYPE abap_bool.
    CLASS-METHODS plain_line
      IMPORTING iv_line TYPE string
      RETURNING VALUE(rv_line) TYPE string.
    CLASS-METHODS terms_for_query
      IMPORTING iv_query TYPE string
      RETURNING VALUE(rt_terms) TYPE ty_lines.
ENDCLASS.

CLASS zcl_ai_sap_doc_evidence IMPLEMENTATION.
  METHOD curated_section.
    " 单篇来源只覆盖实际采集的章节。指定链接始终由原链接读取流程处理。
    CHECK is_request-status = 'OK' AND is_request-official_url IS INITIAL
      AND is_request-product = 'SAP_ERP'.
    DATA(source) = VALUE ty_source(
      product = 'SAP_ERP' version = '6.0 EHP8' version_status = 'VERIFIED'
      language = 'en' language_status = 'VERIFIED' retrieval = 'CURATED'
      fetched_date = '2026-12-04' content_form = 'SOURCE_EXCERPT_ZH_ITEMS' ).
    DATA(topic_id) = to_upper( condense( iv_topic_id ) ).
    IF topic_id = 'SALES_DELIVERY_COMPLETION' AND is_request-version <> '6.0 EHP8'.
      source-version = '6.0 EHP7'.
    ENDIF.
    CHECK version_matches( iv_wanted = is_request-version iv_actual = source-version
                           iv_product = source-product ) = abap_true.
    CONSTANTS root TYPE string VALUE 'https://help.sap.com/docs/SAP_ERP/'.
    CASE topic_id.
      WHEN 'GR_BASED_INVOICE_VERIFICATION'.
        source-title = 'Goods-Receipt-Based Invoice Verification'.
        source-url = root && '7de135920d6b44298b1d498e57882cf6/a97eb65334e6b54ce10000000a174cb4.html'
                          && '?locale=en-US&state=PRODUCTION&version=6.18.latest'.
        CASE is_request-section.
          WHEN space OR 'PREREQUISITES'.
            source-section_kind = 'PREREQUISITES'.
            source-section_heading = 'Prerequisites'.
            source-coverage = 'COMPLETE'.
            source-excerpt = 'A goods receipt must occur before the invoice is entered in the system.'.
            source-items = VALUE #(
              ( sequence = 1 text = '采购订单的相应行项目须勾选基于收货的发票校验。' )
              ( sequence = 2 text = '在系统录入发票之前，须已发生收货。' ) ).
          WHEN 'PURPOSE'.
            source-section_kind = 'PURPOSE'.
            source-section_heading = 'Use'.
            source-coverage = 'PARTIAL'.
            source-excerpt = 'the reference document for the invoice is not the PO'.
            source-items = VALUE #( ( sequence = 1 text = '发票对应具体交付，可按送货单或收货凭证核对。' ) ).
          WHEN OTHERS.
            RETURN.
        ENDCASE.
      WHEN 'SALES_AREA'.
        CHECK is_request-section IS INITIAL OR is_request-section = 'PURPOSE'.
        source-title = 'Sales Area'.
        source-url = root && 'a428aae377ba4a1199c3ecc8b7f5f33d/6f8bc95360267214e10000000a174cb4.html'.
        source-section_kind = 'PURPOSE'.
        source-section_heading = 'Use'.
        source-coverage = 'PARTIAL'.
        source-excerpt = 'A specific combination of three organizational units forms the sales area'.
        source-items = VALUE #(
          ( sequence = 1 text = '销售范围由销售组织、分销渠道和产品组的具体组合确定。' )
          ( sequence = 2 text = '官网举例说明，同一个渠道可在某个销售组织用于两个产品组，而在另一个销售组织仅用于一个产品组。' ) ).
        IF is_request-section IS INITIAL.
          APPEND source TO rs_result-sources.
          source-section_kind = 'FEATURES'.
          source-section_heading = 'Features'.
          source-coverage = 'COMPLETE'.
          source-excerpt = 'exclude unwanted or unfeasible combinations of different organizational units'.
          source-items = VALUE #( ( sequence = 1 text = '企业通过设置销售范围，可以排除不需要或不可行的组织组合。' ) ).
        ENDIF.
      WHEN 'SALES_ORDER_CREATION'.
        CHECK is_request-section IS INITIAL.
        source-title = 'Creating a Sales Order'.
        source-url = root && 'cb7b96d71e9c486e897c8fb57d5669a8/df86c1536ca9b54ce10000000a174cb4.html'.
        source-section_kind = 'ARTICLE'.
        source-section_heading = source-title.
        source-coverage = 'PARTIAL'.
        source-excerpt = 'the system determines it from the sold-to party or ship-to party'.
        source-items = VALUE #(
          ( sequence = 1 text = '在创建标准销售订单的初始界面输入订单类型。销售范围各字段可由用户参数预填。' )
          ( sequence = 2 text = '初始界面未指定销售范围时，系统可根据概览界面输入的售达方或送达方确定。' )
          ( sequence = 3 text = '客户对应多个销售范围时，系统可弹窗供选择。' )
          ( sequence = 4 text = '只输入送达方时，系统会尝试据此确定售达方和未指定的销售范围。如果无法确定售达方，状态栏会显示错误。' ) ).
      WHEN 'SALES_DELIVERY_COMPLETION'.
        CHECK is_request-section IS INITIAL.
        " SAP Help 的 EHP7 与 EHP8 相同文章正文经分别核实。
        DATA(delivery_version) = COND string(
          WHEN source-version = '6.0 EHP7' THEN '6.17.latest' ELSE '6.18.latest' ).
        source-title = 'Updating Delivery Status in Sales Orders'.
        source-url = root && '072e1e902dfa4546970c7966a47c42da/5a1bbf53d25ab64ce10000000a174cb4.html'
                          && |?locale=en-US&state=PRODUCTION&version={ delivery_version }|.
        source-section_kind = 'ARTICLE'.
        source-section_heading = source-title.
        source-coverage = 'PARTIAL'.
        source-excerpt = 'The order is updated when the delivery is created.'
          && ` The delivery status is updated at header and item level.`.
        source-items = VALUE #(
          ( sequence = 1 text = '创建交货单时，系统更新销售订单抬头和项目的交货状态。两层状态分别在相应的状态界面查看。' )
          ( sequence = 2 text = '整单交货状态依据各项目的交货状态汇总。所有项目都完全交付后，整单才显示完全交付。' )
          ( sequence = 3 text = '本次工具查证范围：独立“交货完成”字段或复选框尚未核实。是否还有其他更新时点，以及未创建交货单时的具体状态，也未核实。' ) ).
      WHEN OTHERS.
        RETURN.
    ENDCASE.
    APPEND source TO rs_result-sources.
    rs_result-status = 'OK'.
    rs_result-reason = 'CURATED_SECTION'.
  ENDMETHOD.

  METHOD parse.
    DATA: body TYPE string,
          payload TYPE string,
          event_name TYPE string,
          value TYPE string,
          lines TYPE ty_lines,
          state TYPE ty_state,
          event_count TYPE i.
    IF strlen( iv_body ) > c_max_body.
      rs_result-status = 'RESPONSE_TOO_LARGE'.
      RETURN.
    ENDIF.

    DATA(wanted_url) = zcl_ai_sap_doc_input=>check_url( iv_url ).
    IF ( iv_url IS NOT INITIAL AND wanted_url-retry_url IS INITIAL )
      OR ( iv_exact = abap_true AND ( wanted_url-retry_url IS INITIAL OR iv_search = abap_true ) )
      OR ( iv_search = abap_true AND ( iv_url IS NOT INITIAL OR iv_product IS INITIAL ) ).
      rs_result-status = 'INVALID_RESPONSE'.
      RETURN.
    ENDIF.
    DATA(mode) = COND char1( WHEN iv_exact = abap_true THEN 'E' WHEN iv_search = abap_true THEN 'S' ).
    DATA(wanted_version) = iv_version.
    IF wanted_version IS INITIAL.
      wanted_version = wanted_url-version.
      IF wanted_version IS INITIAL.
        wanted_version = wanted_url-version_id.
      ENDIF.
    ENDIF.
    body = iv_body.
    REPLACE ALL OCCURRENCES OF cl_abap_char_utilities=>cr_lf IN body WITH cl_abap_char_utilities=>newline.
    SPLIT body AT cl_abap_char_utilities=>newline INTO TABLE lines.
    DATA(terms) = terms_for_query( iv_query ).
    LOOP AT lines INTO DATA(line).
      IF line IS INITIAL.
        IF payload IS NOT INITIAL OR event_name = 'error'.
          event_count = event_count + 1.
          IF event_count > c_max_events.
            rs_result-status = 'RESPONSE_TOO_LARGE'.
            EXIT.
          ENDIF.
          consume_event( EXPORTING iv_json = payload
                                   iv_event = event_name
                                   iv_product = iv_product
                                   iv_version = wanted_version
                                   is_expected_url = wanted_url
                                   iv_mode = mode
                                   iv_focus = iv_focus
                                   iv_query = iv_query
                                   it_terms = terms
                         CHANGING cs_state = state
                                  cs_result = rs_result ).
          IF rs_result-status IS NOT INITIAL.
            EXIT.
          ENDIF.
        ENDIF.
        CLEAR: payload, event_name.
        CONTINUE.
      ENDIF.
      IF line+0(1) = ':'.
        CONTINUE.
      ENDIF.
      IF line CP 'data:*'.
        value = line+5.
        IF value IS NOT INITIAL AND value+0(1) = space.
          value = value+1.
        ENDIF.
        IF payload IS INITIAL.
          payload = value.
        ELSE.
          payload = payload && cl_abap_char_utilities=>newline && value.
        ENDIF.
      ELSEIF line CP 'event:*'.
        event_name = line+6.
        CONDENSE event_name.
      ENDIF.
    ENDLOOP.

    IF iv_exact = abap_true AND iv_query IS NOT INITIAL AND rs_result-sources IS NOT INITIAL.
      LOOP AT rs_result-sources INTO DATA(article_source).
        IF zcl_ai_sap_doc_input=>matches_official_title( iv_terms = iv_query iv_title = article_source-title ) = abap_false.
          state-wrong_topic = abap_true.
          EXIT.
        ENDIF.
      ENDLOOP.
      IF state-wrong_topic = abap_true. CLEAR rs_result-sources. ENDIF.
    ENDIF.
    IF rs_result-status IS NOT INITIAL.
      CLEAR: rs_result-sources, rs_result-retry_url, rs_result-candidate_url.
    ELSEIF event_count = 0 AND payload IS INITIAL.
      rs_result-status = 'INVALID_RESPONSE'.
    ELSEIF state-ended = abap_false OR payload IS NOT INITIAL.
      rs_result-status = 'INCOMPLETE_RESPONSE'.
      CLEAR: rs_result-sources, rs_result-candidate_url.
    ELSEIF rs_result-sources IS NOT INITIAL OR rs_result-candidate_url IS NOT INITIAL.
      rs_result-status = 'OK'.
      IF iv_exact = abap_true AND rs_result-sources IS NOT INITIAL.
        rs_result-sources[ 1 ]-url = wanted_url-official_url.
      ENDIF.
    ELSEIF rs_result-reason CP 'VERSION_SELECTOR*'.
      rs_result-status = COND #( WHEN rs_result-reason = 'VERSION_SELECTOR_MISMATCH' THEN 'VERSION_MISMATCH'
                                 ELSE 'VERSION_UNVERIFIED' ).
    ELSE.
      IF state-unknown_version = abap_true.
        rs_result-status = 'VERSION_UNVERIFIED'.
      ELSEIF state-wrong_version = abap_true.
        rs_result-status = 'VERSION_MISMATCH'.
      ELSEIF state-wrong_topic = abap_true.
        rs_result-status = 'TOPIC_UNVERIFIED'.
      ELSEIF state-missing_section = abap_true.
        rs_result-status = 'SECTION_UNVERIFIED'.
      ELSEIF state-wrong_product = abap_true.
        rs_result-status = 'PRODUCT_MISMATCH'.
      ELSE.
        rs_result-status = 'NO_VERIFIED_SOURCE'.
        IF rs_result-reason IS INITIAL AND mode IS NOT INITIAL.
          IF rs_result-search_calls + rs_result-extract_calls = 0.
            rs_result-reason = 'EXPECTED_TOOL_MISSING'.
          ENDIF.
        ENDIF.
      ENDIF.
      IF mode IS INITIAL AND state-retry_ambiguous = abap_false.
        rs_result-retry_url = state-retry_url.
      ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD consume_event.
    DATA: event TYPE ty_event,
          tool TYPE ty_tool,
          call TYPE ty_call.
    FIELD-SYMBOLS <call> TYPE ty_call.
    IF iv_event = 'error'.
      cs_result-status = 'UPSTREAM_ERROR'.
      RETURN.
    ENDIF.

    TRY.
        " 类型字段先于正文解码，保存通知里的 data 是对象，不是字符串。
        TYPES: BEGIN OF ty_event_type,
                 type TYPE string,
                 chain_type TYPE string,
               END OF ty_event_type.
        DATA(event_type) = VALUE ty_event_type( ).
        zcl_llm_common=>from_json( EXPORTING json = iv_json CHANGING data = event_type ).
        CASE event_type-type.
          WHEN 'error'.
            cs_result-status = 'UPSTREAM_ERROR'.
            RETURN.
          WHEN 'end'.
            cs_state-ended = abap_true.
            RETURN.
          WHEN 'plain' OR 'complete'.
            zcl_llm_common=>from_json( EXPORTING json = iv_json CHANGING data = event ).
          WHEN space.
            cs_result-status = 'INVALID_RESPONSE'.
            RETURN.
          WHEN OTHERS.
            RETURN.
        ENDCASE.

        IF event-chain_type <> 'tool_call' AND event-chain_type <> 'tool_call_result'.
          DATA(error_text) = to_upper( event-data ).
          CONDENSE error_text.
          FIND REGEX '^(ERROR([: ]|$)|WEBCHAT RUN FAILED|LLM 请求失败|LLM REQUEST FAILED|模型请求失败|请求上游模型失败|处理请求时发生错误|发生了错误|FATAL ERROR|API(ERROR|STATUSERROR):)' IN error_text.
          IF sy-subrc = 0 OR event-status = 'error' OR event-status = 'failed'.
            cs_result-status = 'UPSTREAM_ERROR'.
          ENDIF.
          RETURN.
        ENDIF.
        IF event-type <> 'plain' OR cs_state-ended = abap_true.
          IF iv_mode IS NOT INITIAL.
            cs_result-status = 'INVALID_RESPONSE'.
            cs_result-reason = 'UNEXPECTED_TOOL_CALL'.
          ENDIF.
          RETURN.
        ENDIF.

        zcl_llm_common=>from_json( EXPORTING json = event-data CHANGING data = tool ).
        IF tool-id IS INITIAL OR strlen( tool-id ) > 128.
          IF iv_mode IS NOT INITIAL.
            cs_result-status = 'INVALID_RESPONSE'.
            cs_result-reason = 'INVALID_TOOL_ID'.
          ENDIF.
          RETURN.
        ENDIF.
        IF event-chain_type = 'tool_call'.
          " 同一响应内所有 id 只登记一次，避免搜索结果或重复事件借用提取调用。
          CASE tool-name.
            WHEN c_search. ADD 1 TO cs_result-search_calls.
            WHEN c_extract. ADD 1 TO cs_result-extract_calls.
          ENDCASE.
          IF ( iv_mode = 'S' AND ( tool-name <> c_search OR cs_result-search_calls <> 1 ) )
            OR ( iv_mode = 'E' AND ( tool-name <> c_extract OR cs_result-extract_calls <> 1 ) ).
            cs_result-status = 'INVALID_RESPONSE'.
            cs_result-reason = 'UNEXPECTED_TOOL_CALL'.
            RETURN.
          ENDIF.
          call-id = tool-id.
          call-name = tool-name.
          IF call-name = c_extract.
            call-url = zcl_ai_sap_doc_input=>check_url( tool-args-url ).
          ENDIF.
          INSERT call INTO TABLE cs_state-calls.
          IF sy-subrc <> 0.
            READ TABLE cs_state-calls ASSIGNING <call> WITH TABLE KEY id = tool-id.
            IF sy-subrc = 0 AND <call>-answered = abap_false.
              CLEAR: <call>-name, <call>-url.
            ENDIF.
          ENDIF.
          RETURN.
        ENDIF.

        READ TABLE cs_state-calls ASSIGNING <call> WITH TABLE KEY id = tool-id.
        IF sy-subrc <> 0.
          IF iv_mode IS NOT INITIAL.
            cs_result-status = 'INVALID_RESPONSE'.
            cs_result-reason = 'UNMATCHED_TOOL_RESULT'.
          ENDIF.
          RETURN.
        ENDIF.
        IF iv_mode IS NOT INITIAL AND <call>-answered = abap_true.
          cs_result-status = 'INVALID_RESPONSE'.
          cs_result-reason = 'DUPLICATE_TOOL_RESULT'.
          RETURN.
        ENDIF.
        IF iv_mode = 'S'.
          <call>-answered = abap_true.
          cs_result-candidate_url = zcl_ai_sap_doc_input=>select_candidate(
            iv_result = tool-result iv_product = iv_product iv_version = iv_version iv_terms = iv_query ).
          IF cs_result-candidate_url IS INITIAL. cs_result-reason = 'NO_MATCHING_ARTICLE'. ENDIF.
          RETURN.
        ENDIF.
        IF iv_mode = 'E'.
          <call>-answered = abap_true.
          cs_result-reason = match_variant( is_wanted = is_expected_url is_actual = <call>-url ).
          IF cs_result-reason IS NOT INITIAL. RETURN. ENDIF.
        ELSE.
          IF <call>-answered = abap_true OR <call>-name <> c_extract OR <call>-url-retry_url IS INITIAL.
            RETURN.
          ENDIF.
          <call>-answered = abap_true.
          IF is_expected_url-retry_url IS NOT INITIAL AND <call>-url-retry_url <> is_expected_url-retry_url.
            RETURN.
          ENDIF.
        ENDIF.
        IF iv_product IS NOT INITIAL AND <call>-url-product <> iv_product.
          cs_state-wrong_product = abap_true.
          RETURN.
        ENDIF.
        IF lines( cs_result-sources ) < 3.
          collect_source( EXPORTING is_call = <call>
                                    iv_result = tool-result
                                    iv_version = iv_version
                                    iv_exact = boolc( iv_mode = 'E' )
                                    iv_focus = iv_focus
                                    iv_require_topic = boolc( it_terms IS NOT INITIAL )
                                    it_terms = it_terms
                          CHANGING cs_state = cs_state
                                   cs_result = cs_result ).
        ENDIF.
      CATCH cx_root.
        cs_result-status = 'INVALID_RESPONSE'.
    ENDTRY.
  ENDMETHOD.

  METHOD collect_source.
    DATA: result TYPE string,
          url_line TYPE string,
          article TYPE string,
          source TYPE ty_source,
          article_anchor TYPE i.
    " 只有实际提取回执可以进入证据，普通搜索结果和模型生成正文始终忽略。
    result = iv_result.
    REPLACE ALL OCCURRENCES OF cl_abap_char_utilities=>cr_lf IN result WITH cl_abap_char_utilities=>newline.
    DATA(separator) = cl_abap_char_utilities=>newline && `Content:`.
    SPLIT result AT separator INTO url_line article.
    IF url_line CP 'URL: *'.
      " 分隔符后的单个传输空格不能掩盖正文首行的 Markdown 标题。
      IF article IS NOT INITIAL AND article+0(1) = ` `.
        article = article+1.
      ENDIF.
      DATA(url_value) = substring( val = url_line off = 5 ).
      DATA(observed_url) = zcl_ai_sap_doc_input=>check_url( url_value ).
      IF observed_url-retry_url <> is_call-url-retry_url.
        IF iv_exact = abap_true. cs_result-reason = 'VARIANT_MISMATCH'. ENDIF.
        RETURN.
      ENDIF.
      source-url = observed_url-official_url.
      source-product = observed_url-product.
      read_article( EXPORTING iv_body = article
                              iv_product = source-product
                              iv_focus = iv_focus
                              iv_require_topic = iv_require_topic
                              it_terms = it_terms
                    IMPORTING ev_article_anchor = article_anchor
                    CHANGING cs_source = source
                             cv_wrong_topic = cs_state-wrong_topic
                             cv_missing_section = cs_state-missing_section ).
      IF iv_exact = abap_true AND article_anchor = 0 AND source-excerpt IS NOT INITIAL.
        CLEAR source-excerpt.
        cs_result-reason = 'ARTICLE_BODY_UNVERIFIED'.
      ENDIF.
    ELSEIF result NS 'Tavily web searcher does not return any results'.
      RETURN.
    ENDIF.

    IF source-excerpt IS INITIAL.
      IF iv_exact = abap_false AND is_call-url-official_url <> is_call-url-retry_url
        AND ( is_call-url-version_id IS INITIAL OR is_call-url-version IS NOT INITIAL ).
        IF cs_state-retry_url IS INITIAL.
          cs_state-retry_url = is_call-url-retry_url.
        ELSEIF cs_state-retry_url <> is_call-url-retry_url.
          cs_state-retry_ambiguous = abap_true.
        ENDIF.
      ENDIF.
      RETURN.
    ENDIF.

    IF iv_exact = abap_true.
      cs_result-reason = match_variant( is_wanted = is_call-url is_actual = observed_url
        is_source = source iv_observed = abap_true ).
      IF cs_result-reason IS NOT INITIAL. RETURN. ENDIF.
      source-url = is_call-url-official_url.
    ENDIF.
    IF source-language_status <> 'CONFLICTING' AND observed_url-locale IS NOT INITIAL
      AND ( source-language IS INITIAL OR strlen( source-language ) = 2 ).
      source-language = observed_url-locale.
    ENDIF.
    source-language_status = COND #( WHEN source-language IS INITIAL THEN 'UNVERIFIED' ELSE 'VERIFIED' ).

    IF source-version IS INITIAL.
      source-version_status = 'UNVERIFIED'.
      IF iv_version IS NOT INITIAL.
        cs_state-unknown_version = abap_true.
        RETURN.
      ENDIF.
    ELSE.
      IF observed_url-version IS NOT INITIAL
        AND version_matches( iv_wanted = observed_url-version iv_actual = source-version
                             iv_product = source-product ) = abap_false.
        cs_state-wrong_version = abap_true.
        RETURN.
      ENDIF.
      source-version_status = 'VERIFIED'.
      IF version_matches( iv_wanted = iv_version iv_actual = source-version
                          iv_product = source-product ) = abap_false.
        cs_state-wrong_version = abap_true.
        RETURN.
      ENDIF.
    ENDIF.
    LOOP AT cs_result-sources INTO DATA(previous).
      DATA(previous_url) = zcl_ai_sap_doc_input=>check_url( previous-url ).
      IF previous_url-retry_url = observed_url-retry_url.
        RETURN.
      ENDIF.
    ENDLOOP.
    IF article_anchor > 0.
      source-note_references = read_note_references( iv_body = article iv_article_anchor = article_anchor ).
    ENDIF.
    APPEND source TO cs_result-sources.
  ENDMETHOD.

  METHOD match_variant.
    IF is_actual-retry_url IS INITIAL OR is_actual-retry_url <> is_wanted-retry_url.
      rv_reason = 'VARIANT_MISMATCH'.
      RETURN.
    ENDIF.
    IF is_actual-version_id <> is_wanted-version_id.
      IF is_actual-version_id IS NOT INITIAL OR is_wanted-version_id IS INITIAL OR iv_observed = abap_false.
        rv_reason = 'VERSION_SELECTOR_MISMATCH'.
        RETURN.
      ENDIF.
      " 去参数后的当前页面不能证明已核实 latest 选择器或未知版本映射。
      IF is_wanted-version_id CP '*.latest' OR is_wanted-version IS INITIAL OR is_source-version IS INITIAL
        OR version_matches( iv_wanted = is_wanted-version iv_actual = is_source-version
                            iv_product = is_wanted-product ) = abap_false.
        rv_reason = 'VERSION_SELECTOR_UNVERIFIED'.
        RETURN.
      ENDIF.
    ENDIF.
    IF is_actual-state <> is_wanted-state.
      rv_reason = COND #( WHEN is_actual-state IS INITIAL AND iv_observed = abap_true THEN 'STATE_UNVERIFIED'
                         ELSE 'STATE_MISMATCH' ).
      RETURN.
    ENDIF.
    IF is_wanted-locale IS NOT INITIAL AND is_source-language_status = 'CONFLICTING'.
      rv_reason = 'LANGUAGE_UNVERIFIED'.
    ELSEIF is_wanted-locale IS NOT INITIAL AND is_source-language IS NOT INITIAL
      AND is_source-language <> is_wanted-locale AND is_source-language <> is_wanted-locale(2).
      rv_reason = 'LANGUAGE_MISMATCH'.
    ELSEIF is_actual-locale <> is_wanted-locale.
      IF is_actual-locale IS NOT INITIAL OR iv_observed = abap_false.
        rv_reason = 'LANGUAGE_MISMATCH'.
      ELSEIF is_source-language <> is_wanted-locale.
        rv_reason = 'LANGUAGE_UNVERIFIED'.
      ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD read_article.
    DATA: article_lines TYPE ty_lines,
          section TYPE string,
          topic_title TYPE string,
          passage TYPE string,
          starts_in_focus TYPE abap_bool,
          focused_level TYPE i,
          heading_level TYPE i,
          title_level TYPE i,
          title_anchor TYPE i,
          candidate_score TYPE i,
          title_score TYPE i,
          min_topic_score TYPE i,
          saw_passage TYPE abap_bool,
          version TYPE string,
          article_version TYPE string,
          language TYPE string,
          article_language TYPE string,
          lower TYPE string,
          best_score TYPE i VALUE -1,
          score TYPE i,
          count TYPE i,
          body_item TYPE abap_bool,
          fenced TYPE abap_bool,
          html_block TYPE string,
          excluded TYPE abap_bool,
          conflicting_version TYPE abap_bool,
          conflicting_language TYPE abap_bool.
    IF iv_require_topic = abap_true.
      min_topic_score = ( lines( it_terms ) * 2 + 2 ) DIV 3.
    ENDIF.
    SPLIT iv_body AT cl_abap_char_utilities=>newline INTO TABLE article_lines.
    LOOP AT article_lines INTO DATA(raw).
      count = count + 1.
      IF count > c_article_lines.
        EXIT.
      ENDIF.
      DATA(trimmed) = condense( raw ).
      FIND REGEX '^(```|~~~)' IN trimmed.
      IF sy-subrc = 0.
        fenced = boolc( fenced = abap_false ).
        CONTINUE.
      ENDIF.
      IF fenced = abap_true. CONTINUE. ENDIF.
      excluded_html_line( EXPORTING iv_raw = trimmed IMPORTING ev_excluded = excluded CHANGING cv_end = html_block ).
      IF excluded = abap_true. CONTINUE. ENDIF.
      DATA(line) = plain_line( raw ).
      IF line IS INITIAL OR portal_boilerplate( line ) = abap_true.
        CONTINUE.
      ENDIF.
      IF count <= 120.
        language = read_language_label( line ).
        IF language IS NOT INITIAL.
          IF article_language IS NOT INITIAL AND article_language <> language.
            conflicting_language = abap_true.
          ELSE.
            article_language = language.
          ENDIF.
          CONTINUE.
        ENDIF.
        version = read_version_label( iv_line = line iv_product = iv_product ).
        IF version IS NOT INITIAL.
          IF article_version IS NOT INITIAL AND article_version <> version.
            " 同一页若同时列出版本下拉选项且无法确认选中项，保持未核实。
            conflicting_version = abap_true.
          ELSE.
            article_version = version.
          ENDIF.
          CONTINUE.
        ENDIF.
      ENDIF.

      heading_level = 0.
      FIND REGEX '^#+ ' IN raw MATCH LENGTH heading_level.
      DATA(kind) = section_kind( line ).
      IF heading_level > 0 OR kind IS NOT INITIAL.
        IF heading_level = 0.
          heading_level = 3.
        ENDIF.
        section = line.
        IF kind IS NOT INITIAL AND kind = iv_focus.
          starts_in_focus = abap_true.
          focused_level = heading_level.
        ELSEIF focused_level > 0 AND heading_level <= focused_level.
          CLEAR: starts_in_focus, focused_level.
        ENDIF.
        lower = to_lower( line ).
        IF strlen( line ) BETWEEN 3 AND 140 AND lower <> 'sap help portal'
          AND lower NS 'loading' AND lower NS 'skip to' AND lower NS 'javascript'
          AND lower <> 'table of contents' AND lower <> 'site navigation' AND lower <> 'directory'
          AND lower <> 'page navigation' AND lower <> 'navigation menu' AND lower <> '目录'
          AND kind IS INITIAL.
          candidate_score = term_matches( iv_line = line it_terms = it_terms ).
          IF topic_title IS INITIAL OR ( heading_level <= title_level AND candidate_score >= title_score )
            OR ( title_score < min_topic_score AND candidate_score >= min_topic_score ).
            topic_title = line.
            title_score = candidate_score.
            title_level = heading_level.
            title_anchor = count.
          ENDIF.
        ENDIF.
        CLEAR passage.
        CONTINUE.
      ENDIF.
      FIND REGEX '^[[:space:]]*([-*]|[0-9]+[.)])[[:space:]]+' IN raw.
      body_item = boolc( sy-subrc = 0 AND focused_level > 0 ).
      IF substantive( iv_line = line iv_body_item = body_item ) = abap_false.
        " Tavily 有时省略 Markdown 标题标记，只以独立标题行匹配主题。
        IF strlen( line ) BETWEEN 3 AND 140 AND line NS '://' AND line NA '.?!。！？'
          AND min_topic_score > 0 AND title_score < min_topic_score.
          candidate_score = term_matches( iv_line = line it_terms = it_terms ).
          IF candidate_score >= min_topic_score.
            topic_title = line.
            title_score = candidate_score.
            title_level = 2.
            title_anchor = count.
          ENDIF.
        ENDIF.
        CLEAR passage.
        CONTINUE.
      ENDIF.
      saw_passage = abap_true.
      IF title_score < min_topic_score.
        CONTINUE.
      ENDIF.
      IF iv_focus IS NOT INITIAL AND starts_in_focus = abap_false.
        CONTINUE.
      ENDIF.

      " 连续两句可保留同一小节的证据，例如并列的前提条件。
      IF passage IS NOT INITIAL AND strlen( passage ) + strlen( line ) < c_max_excerpt.
        passage = passage && ` ` && line.
      ELSE.
        passage = line.
      ENDIF.
      score = term_matches( iv_line = section && ` ` && passage it_terms = it_terms ) * 2.
      IF section IS NOT INITIAL.
        score = score + 1.
      ENDIF.
      IF score > best_score OR ( score = best_score AND strlen( cs_source-excerpt ) < strlen( passage )
        AND passage CS cs_source-excerpt ).
        best_score = score.
        cs_source-excerpt = passage.
        cs_source-title = topic_title.
        ev_article_anchor = title_anchor.
        IF strlen( cs_source-excerpt ) > c_max_excerpt.
          cs_source-excerpt = cs_source-excerpt+0(c_max_excerpt) && '…'.
        ENDIF.
      ENDIF.
    ENDLOOP.
    IF conflicting_version = abap_false.
      cs_source-version = article_version.
    ENDIF.
    IF conflicting_language = abap_false.
      cs_source-language = article_language.
    ELSE.
      cs_source-language_status = 'CONFLICTING'.
    ENDIF.
    IF iv_focus IS NOT INITIAL AND ev_article_anchor > 0.
      CLEAR cs_source-excerpt.
      read_section( EXPORTING it_lines = article_lines iv_anchor = ev_article_anchor iv_focus = iv_focus
                    CHANGING cs_source = cs_source ).
    ENDIF.
    IF cs_source-excerpt IS INITIAL.
      IF saw_passage = abap_true AND title_score < min_topic_score.
        cv_wrong_topic = abap_true.
      ELSEIF iv_focus IS NOT INITIAL AND title_anchor > 0.
        cv_missing_section = abap_true.
      ENDIF.
      RETURN.
    ENDIF.
    IF cs_source-title IS INITIAL.
      cs_source-title = 'SAP Help Portal'.
    ENDIF.
    IF cs_source-coverage IS INITIAL. cs_source-coverage = 'UNKNOWN'. ENDIF.
  ENDMETHOD.

  METHOD read_section.
    DATA: item TYPE ty_item,
          heading_level TYPE i,
          section_level TYPE i,
          anchor_level TYPE i,
          navigation_level TYPE i,
          chars TYPE i,
          item_indent TYPE i,
          blank_line TYPE abap_bool,
          fenced TYPE abap_bool,
          bounded TYPE abap_bool,
          html_block TYPE string,
          excluded TYPE abap_bool,
          line_number TYPE i,
          subheading TYPE string.
    DATA(start_line) = iv_anchor + 1.
    DATA(anchor) = it_lines[ iv_anchor ].
    FIND REGEX '^#+ ' IN anchor MATCH LENGTH anchor_level.
    LOOP AT it_lines INTO DATA(raw) FROM start_line TO c_article_lines.
      line_number = sy-tabix.
      DATA(line) = plain_line( raw ).
      DATA(lower) = to_lower( line ).
      DATA(trimmed) = condense( raw ).
      FIND REGEX '^(```|~~~)' IN trimmed.
      IF sy-subrc = 0.
        fenced = boolc( fenced = abap_false ).
        CONTINUE.
      ENDIF.
      IF fenced = abap_true. CONTINUE. ENDIF.
      excluded_html_line( EXPORTING iv_raw = trimmed IMPORTING ev_excluded = excluded CHANGING cv_end = html_block ).
      IF excluded = abap_true. CONTINUE. ENDIF.

      FIND REGEX '^(footer|privacy statement|was this page helpful[?]?|此页面是否有帮助[？?]?)$' IN lower.
      IF sy-subrc = 0.
        bounded = abap_true.
        EXIT.
      ENDIF.
      IF portal_boilerplate( line ) = abap_true. CONTINUE. ENDIF.

      CLEAR heading_level.
      FIND REGEX '^#+ ' IN raw MATCH LENGTH heading_level.
      FIND REGEX '^(table of contents|page navigation|site navigation|navigation menu|cookie preferences|目录|网站导航)$' IN lower.
      IF sy-subrc = 0.
        IF section_level > 0.
          bounded = abap_true.
          EXIT.
        ENDIF.
        navigation_level = COND #( WHEN heading_level > 0 THEN heading_level ELSE 99 ).
        CONTINUE.
      ENDIF.
      IF navigation_level > 0.
        IF heading_level = 0 OR heading_level > navigation_level. CONTINUE. ENDIF.
        CLEAR navigation_level.
      ENDIF.
      DATA(kind) = section_kind( line ).
      IF ( heading_level > 0 AND line IS NOT INITIAL ) OR kind IS NOT INITIAL.
        IF heading_level = 0. heading_level = 3. ENDIF.
        IF section_level > 0 AND heading_level <= section_level.
          add_section_item( CHANGING cs_source = cs_source cv_chars = chars cs_item = item ).
          IF cs_source-items IS NOT INITIAL OR cs_source-truncated = abap_true.
            bounded = abap_true.
            EXIT.
          ENDIF.
          CLEAR: section_level, cs_source-section_heading, subheading.
        ENDIF.
        IF section_level = 0.
          IF kind = iv_focus.
            section_level = heading_level.
            cs_source-section_heading = line.
          ELSEIF anchor_level > 0 AND heading_level <= anchor_level AND kind IS INITIAL.
            EXIT.
          ENDIF.
        ELSE.
          add_section_item( CHANGING cs_source = cs_source cv_chars = chars cs_item = item ).
          subheading = line.
        ENDIF.
        CONTINUE.
      ENDIF.
      CHECK section_level > 0.

      IF raw IS INITIAL OR trimmed IS INITIAL.
        blank_line = abap_true.
        CONTINUE.
      ENDIF.
      IF line IS INITIAL. CONTINUE. ENDIF.
      IF strlen( raw ) > c_max_item_text.
        IF blank_line = abap_true.
          add_section_item( CHANGING cs_source = cs_source cv_chars = chars cs_item = item ).
        ELSE.
          CLEAR item.
        ENDIF.
        cs_source-truncated = abap_true.
        cs_source-truncation_reason = 'ITEM_TOO_LONG'.
        EXIT.
      ENDIF.
      DATA(marker) = VALUE string( ).
      DATA(content_offset) = 0.
      FIND REGEX '^[[:blank:]]*([-+*]|[0-9]+[.)])[[:blank:]]+' IN raw MATCH LENGTH content_offset SUBMATCHES marker.
      DATA(indent) = 0.
      FIND REGEX '^[[:blank:]]+' IN raw MATCH LENGTH indent.
      DATA(text) = substring( val = raw off = content_offset ).
      REPLACE ALL OCCURRENCES OF REGEX '\[([^]]+)\]\([^)]*\)' IN text WITH '$1'.
      line = plain_line( text ).
      IF portal_boilerplate( line ) = abap_true. CONTINUE. ENDIF.
      DATA(statement_intro) = boolc( strlen( line ) >= 33 AND ( line CP '*:' OR line CP '*：' ) ).
      IF substantive( iv_line = line iv_body_item = boolc( marker IS NOT INITIAL OR statement_intro = abap_true ) ) = abap_false.
        IF item-text IS INITIAL OR blank_line = abap_true OR marker IS NOT INITIAL OR line CS '://'. CONTINUE. ENDIF.
      ENDIF.
      DATA(nested) = boolc( marker IS NOT INITIAL AND item-marker IS NOT INITIAL AND indent > item_indent ).
      IF ( item-marker IS INITIAL AND marker IS NOT INITIAL )
        OR ( marker IS NOT INITIAL AND nested = abap_false )
        OR ( blank_line = abap_true AND indent <= item_indent ).
        add_section_item( CHANGING cs_source = cs_source cv_chars = chars cs_item = item ).
        IF cs_source-truncated = abap_true. EXIT. ENDIF.
      ENDIF.
      IF item-text IS INITIAL.
        item-marker = marker.
        item_indent = indent.
        IF subheading IS NOT INITIAL.
          item-text = subheading && cl_abap_char_utilities=>newline.
          CLEAR subheading.
        ENDIF.
      ELSEIF nested = abap_true.
        item-text = item-text && cl_abap_char_utilities=>newline && marker && ` `.
      ELSE.
        item-text = item-text && ` `.
      ENDIF.
      item-text = item-text && line.
      blank_line = abap_false.
      IF strlen( item-text ) > c_max_item_text.
        CLEAR item.
        cs_source-truncated = abap_true.
        cs_source-truncation_reason = 'ITEM_TOO_LONG'.
        EXIT.
      ENDIF.
    ENDLOOP.

    IF bounded = abap_false AND line_number >= c_article_lines AND lines( it_lines ) > c_article_lines
      AND section_level > 0 AND cs_source-truncated = abap_false.
      " 超过扫描范围时不能确认最后一项是否完整。
      CLEAR item.
      cs_source-truncated = abap_true.
      cs_source-truncation_reason = 'SCAN_LIMIT'.
    ENDIF.
    add_section_item( CHANGING cs_source = cs_source cv_chars = chars cs_item = item ).
    IF cs_source-items IS INITIAL. RETURN. ENDIF.
    cs_source-section_kind = iv_focus.
    cs_source-coverage = COND #( WHEN cs_source-truncated = abap_true THEN 'PARTIAL'
                                WHEN bounded = abap_true THEN 'COMPLETE' ELSE 'UNKNOWN' ).
    LOOP AT cs_source-items INTO item.
      DATA(preview) = COND string( WHEN cs_source-excerpt IS INITIAL THEN item-text
                                   ELSE cs_source-excerpt && ` ` && item-text ).
      IF strlen( preview ) > c_max_excerpt.
        IF cs_source-excerpt IS INITIAL. cs_source-excerpt = preview(c_max_excerpt) && '…'. ENDIF.
        EXIT.
      ENDIF.
      cs_source-excerpt = preview.
    ENDLOOP.
  ENDMETHOD.

  METHOD add_section_item.
    IF cs_item-text IS INITIAL OR cs_source-truncated = abap_true.
      CLEAR cs_item.
      RETURN.
    ENDIF.
    DATA(total) = cv_chars + strlen( cs_item-text ) + strlen( cs_item-marker ).
    IF total > c_max_item_text OR lines( cs_source-items ) >= c_max_items.
      cs_source-truncated = abap_true.
      cs_source-truncation_reason = 'SECTION_LIMIT'.
    ELSE.
      cv_chars = total.
      cs_item-sequence = lines( cs_source-items ) + 1.
      APPEND cs_item TO cs_source-items.
    ENDIF.
    CLEAR cs_item.
  ENDMETHOD.

  METHOD excluded_html_line.
    CLEAR ev_excluded.
    DATA(upper) = to_upper( iv_raw ).
    IF cv_end IS NOT INITIAL.
      IF upper CS cv_end. CLEAR cv_end. ENDIF.
      ev_excluded = abap_true.
      RETURN.
    ENDIF.
    DATA(tag) = VALUE string( ).
    FIND REGEX '^<(NAV|ASIDE|FOOTER|SCRIPT|STYLE|PRE)([[:space:]>])' IN upper SUBMATCHES tag.
    IF sy-subrc = 0.
      cv_end = |</{ tag }|.
      IF upper CS cv_end. CLEAR cv_end. ENDIF.
      ev_excluded = abap_true.
    ENDIF.
  ENDMETHOD.

  METHOD read_note_references.
    DATA: article_lines TYPE ty_lines,
          notes_level TYPE i,
          shell_level TYPE i,
          heading_level TYPE i,
          notes_table TYPE abap_bool,
          fenced TYPE abap_bool,
          html_block TYPE string.
    DATA(note_label) = `SAP[[:space:]]+(NOTES?|HINWEISE?|注释|备注)`.
    SPLIT iv_body AT cl_abap_char_utilities=>newline INTO TABLE article_lines.
    LOOP AT article_lines INTO DATA(raw) FROM iv_article_anchor TO c_article_lines.
      IF lines( rt_notes ) >= c_max_notes. EXIT. ENDIF.
      IF strlen( raw ) > 4000. CONTINUE. ENDIF.
      DATA(upper_raw) = to_upper( condense( raw ) ).
      " 代码示例和网页壳层里的链接不作为文档引用。
      FIND REGEX '^(```|~~~)' IN upper_raw.
      IF sy-subrc = 0.
        fenced = boolc( fenced = abap_false ).
        CONTINUE.
      ENDIF.
      IF fenced = abap_true. CONTINUE. ENDIF.
      IF html_block IS NOT INITIAL.
        IF upper_raw CS html_block. CLEAR html_block. ENDIF.
        CONTINUE.
      ENDIF.
      DATA(tag) = VALUE string( ).
      FIND REGEX '^<(NAV|ASIDE|FOOTER|SCRIPT|STYLE|PRE)([[:space:]>])' IN upper_raw SUBMATCHES tag.
      IF sy-subrc = 0.
        html_block = |</{ tag }|.
        IF upper_raw CS html_block. CLEAR html_block. ENDIF.
        CONTINUE.
      ENDIF.

      DATA(line) = to_upper( plain_line( raw ) ).
      heading_level = 0.
      FIND REGEX '^#+ ' IN raw MATCH LENGTH heading_level.
      IF heading_level > 0.
        IF shell_level > 0 AND heading_level <= shell_level. CLEAR shell_level. ENDIF.
        IF notes_level > 0 AND heading_level <= notes_level. CLEAR notes_level. ENDIF.
        CLEAR notes_table.
      ENDIF.
      FIND REGEX '^(FOOTER|PRIVACY STATEMENT|WAS THIS PAGE HELPFUL[?]?)$' IN line.
      IF sy-subrc = 0. EXIT. ENDIF.
      FIND REGEX '^(TABLE OF CONTENTS|SITE NAVIGATION|PAGE NAVIGATION|NAVIGATION MENU|COOKIE PREFERENCES|目录|网站导航)$' IN line.
      IF sy-subrc = 0.
        shell_level = heading_level.
        IF shell_level = 0. shell_level = 99. ENDIF.
        CLEAR: notes_level, notes_table.
        CONTINUE.
      ENDIF.
      IF shell_level > 0. CONTINUE. ENDIF.
      IF heading_level > 0.
        FIND REGEX note_label IN line.
        IF sy-subrc = 0 AND line NS 'KNOWLEDGE BASE' AND line NS 'KBA' AND line NS '知识库'.
          notes_level = heading_level.
        ENDIF.
      ELSE.
        FIND REGEX '^(IMPORTANT[[:space:]]+|RELATED[[:space:]]+|RELEVANT[[:space:]]+)?SAP[[:space:]]+(NOTES?|HINWEISE?|注释|备注)$' IN line.
        IF sy-subrc = 0. notes_level = 99. ENDIF.
      ENDIF.
      IF upper_raw CP '|*'.
        FIND REGEX '^\|[[:space:]]*SAP[[:space:]]+(NOTES?|HINWEISE?|注释|备注)([[:space:]]+NUMBER)?[[:space:]]*\|'
          IN upper_raw.
        IF sy-subrc = 0. notes_table = abap_true. ENDIF.
      ELSEIF upper_raw IS NOT INITIAL.
        CLEAR notes_table.
      ENDIF.
      collect_note_links( EXPORTING iv_raw = raw iv_notes_context = boolc( notes_level > 0 OR notes_table = abap_true )
                          CHANGING ct_notes = rt_notes ).
      IF heading_level = 0.
        collect_note_labels( EXPORTING iv_raw = raw CHANGING ct_notes = rt_notes ).
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD collect_note_links.
    CHECK iv_raw CS 'https://'.
    " SAP Help 的文本提取可能在 Note 路径和编号间插入一个空格。保留官方地址校验。
    DATA(url_pattern) = `(^|[[:space:]<("'])https://(me[.]sap[.]com/notes|launchpad[.]support[.]sap[.]com/#/notes|service[.]sap[.]com/sap/support/notes)/` &&
      `[ ]{0,1}([1-9][0-9]{0,9})(/[A-Z]{1,2})?($|[[:space:])>,;"'|，。；]|[.!?]($|[[:space:])>]))`.
    FIND ALL OCCURRENCES OF REGEX url_pattern IN iv_raw IGNORING CASE RESULTS DATA(matches).
    LOOP AT matches INTO DATA(match).
      IF lines( ct_notes ) >= c_max_notes. EXIT. ENDIF.
      DATA(host_part) = match-submatches[ 2 ].
      DATA(lang_part) = match-submatches[ 4 ].
      IF lang_part-length > 0.
        DATA(host_path) = substring( val = iv_raw off = host_part-offset len = host_part-length ).
        IF to_lower( host_path ) <> 'me.sap.com/notes'. CONTINUE. ENDIF.
      ENDIF.
      DATA(id_part) = match-submatches[ 3 ].
      DATA(number) = substring( val = iv_raw off = id_part-offset len = id_part-length ).
      READ TABLE ct_notes TRANSPORTING NO FIELDS WITH KEY note_number = number.
      IF sy-subrc = 0. CONTINUE. ENDIF.

      DATA(lead_part) = match-submatches[ 1 ].
      DATA(prefix_length) = match-offset + lead_part-length.
      DATA(prefix) = to_upper( substring( val = iv_raw len = prefix_length ) ).
      DATA(label) = VALUE string( ).
      DATA(label_start) = 0.
      FIND REGEX `\[([^]]*)\]\($` IN prefix MATCH OFFSET label_start SUBMATCHES label.
      IF sy-subrc = 0.
        " 图片、数字或 Note 名称和 URL 中编号不一致的链接均不采纳。
        IF label_start > 0.
          DATA(pre_label) = substring( val = prefix off = label_start - 1 len = 1 ).
          IF pre_label = '!'. CONTINUE. ENDIF.
        ENDIF.
        prefix = substring( val = prefix len = label_start ).
      ELSE.
        FIND REGEX `<A[[:space:]][^>]*HREF[[:space:]]*=[[:space:]]*["']$` IN prefix MATCH OFFSET label_start.
        IF sy-subrc = 0.
          prefix = substring( val = prefix len = label_start ).
          DATA(suffix) = substring( val = iv_raw off = id_part-offset + id_part-length ).
          FIND REGEX `^(/[A-Z]{1,2})?["'][^>]*>([^<]*)</A[[:space:]]*>` IN suffix IGNORING CASE SUBMATCHES DATA(language) label.
          label = to_upper( label ).
        ENDIF.
      ENDIF.
      FIND REGEX `(KBA|KNOWLEDGE BASE ARTICLES?|知识库文章)` IN label.
      IF sy-subrc = 0. CONTINUE. ENDIF.
      FIND REGEX `(KBA|KNOWLEDGE BASE ARTICLES?|知识库文章)[[:space:]#:(-]*([0-9]+)?[[:space:]#:(-]*$` IN prefix.
      IF sy-subrc = 0. CONTINUE. ENDIF.

      DATA(has_note_label) = abap_false.
      DATA(label_number) = VALUE string( ).
      DATA(prefix_number) = VALUE string( ).
      DATA(label_pattern) = `(^|[[:space:](])(SAP[[:space:]]+(NOTES?|HINWEISE?|注释|备注)|NOTES?)[[:space:]#:-]*([0-9]+)?($|[[:space:]:),.-])`.
      FIND REGEX label_pattern IN label SUBMATCHES DATA(label_start_boundary) DATA(label_kind) DATA(label_locale) label_number.
      IF sy-subrc = 0.
        has_note_label = abap_true.
      ELSE.
        FIND REGEX `^[[:space:]]*([0-9]+)[[:space:]]*$` IN label SUBMATCHES label_number.
      ENDIF.
      DATA(prefix_pattern) = `SAP[[:space:]]+(NOTES?|HINWEISE?|注释|备注)[[:space:]#:(-]*([0-9]+)?[[:space:]#:(-]*$`.
      FIND REGEX prefix_pattern IN prefix SUBMATCHES DATA(prefix_locale) prefix_number.
      IF sy-subrc = 0. has_note_label = abap_true. ENDIF.
      IF ( label_number IS NOT INITIAL AND label_number <> number )
        OR ( prefix_number IS NOT INITIAL AND prefix_number <> number ).
        CONTINUE.
      ENDIF.
      IF has_note_label = abap_false.
        FIND REGEX `(^|[[:space:]])(IMPLEMENT|APPLY|CONSULT|SEE|REFER[[:space:]]+TO|参考|参见|实施)[[:space:]:：(]*$` IN prefix.
        has_note_label = boolc( sy-subrc = 0 ).
      ENDIF.
      CHECK has_note_label = abap_true OR iv_notes_context = abap_true.
      APPEND VALUE #( note_number = number ) TO ct_notes.
    ENDLOOP.
  ENDMETHOD.

  METHOD collect_note_labels.
    " 裸编号只从正文明确的 SAP Note 标签取得；含链接的行继续走链接校验。
    CHECK lines( ct_notes ) < c_max_notes AND iv_raw NS '`'.
    FIND REGEX `(://|//|HREF[[:space:]]*=|\][[:space:]]*(\(|\[|:)|[.]([a-z]{2,})/)` IN iv_raw IGNORING CASE.
    IF sy-subrc = 0. RETURN. ENDIF.
    DATA(pattern) = `(^|[[:space:](（|])SAP[[:space:]]+(NOTES?|HINWEISE?|注释|备注)[[:space:]#：:-]*` &&
      `([1-9][0-9]{0,9})($|[[:space:]),;:，。；：）]|[.!?]($|[[:space:]]))`.
    FIND ALL OCCURRENCES OF REGEX pattern IN iv_raw IGNORING CASE RESULTS DATA(matches).
    LOOP AT matches INTO DATA(match).
      IF lines( ct_notes ) >= c_max_notes. EXIT. ENDIF.
      DATA(number_part) = match-submatches[ 3 ].
      DATA(number) = substring( val = iv_raw off = number_part-offset len = number_part-length ).
      READ TABLE ct_notes TRANSPORTING NO FIELDS WITH KEY note_number = number.
      IF sy-subrc <> 0. APPEND VALUE #( note_number = number ) TO ct_notes. ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD without_note_urls.
    rv_text = iv_text.
    CHECK rv_text CS '/notes'.
    " 仅移除已知 Note 入口地址，保留公开 SAP Help 链接与原可读标签。
    DATA(url) = `(https?://|//)?(me[.]sap[.]com/notes|launchpad[.]support[.]sap[.]com/#/notes|` &&
      `service[.]sap[.]com/sap/support/notes)/[ ]?[^[:space:]<>()"'，。；！？]*`.
    DATA(html) = `<a[[:space:]][^<>]*href[[:space:]]*=[[:space:]]*["']` && url &&
      `["'][^<>]*>([^<]*)</a[[:space:]]*>`.
    REPLACE ALL OCCURRENCES OF REGEX html IN rv_text WITH '$3' IGNORING CASE.
    DATA(markdown) = `!?\[([^]]*)\]\([[:space:]]*<?` && url && `>?([[:space:]]+["'][^)]*["'])?[[:space:]]*\)`.
    REPLACE ALL OCCURRENCES OF REGEX markdown IN rv_text WITH '$1' IGNORING CASE.
    DATA(angle) = `<` && url && `>`.
    REPLACE ALL OCCURRENCES OF REGEX angle IN rv_text WITH `` IGNORING CASE.
    DATA(bare) = `(^|[[:space:]<("']|\[)` && url.
    REPLACE ALL OCCURRENCES OF REGEX bare IN rv_text WITH '$1' IGNORING CASE.
  ENDMETHOD.

  METHOD section_kind.
    DATA(heading) = to_lower( iv_heading ).
    FIND REGEX '^(prerequisites?|preconditions?|前提条件|前置条件|先决条件)[ :：]*$' IN heading.
    IF sy-subrc = 0.
      rv_kind = 'PREREQUISITES'.
      RETURN.
    ENDIF.
    FIND REGEX '^(procedure|steps|activities|过程|步骤|操作步骤)[ :：]*$' IN heading.
    IF sy-subrc = 0.
      rv_kind = 'PROCEDURE'.
      RETURN.
    ENDIF.
    FIND REGEX '^(purpose|use|用途|目的)[ :：]*$' IN heading.
    IF sy-subrc = 0.
      rv_kind = 'PURPOSE'.
      RETURN.
    ENDIF.
    FIND REGEX '^(definition|定义)[ :：]*$' IN heading.
    IF sy-subrc = 0.
      rv_kind = 'DEFINITION'.
      RETURN.
    ENDIF.
    FIND REGEX '^(results?|outcome|结果)[ :：]*$' IN heading.
    IF sy-subrc = 0.
      rv_kind = 'RESULT'.
      RETURN.
    ENDIF.
    FIND REGEX '^(context|上下文|背景)[ :：]*$' IN heading.
    IF sy-subrc = 0.
      rv_kind = 'CONTEXT'.
    ENDIF.
  ENDMETHOD.

  METHOD term_matches.
    DATA(line) = to_lower( iv_line ).
    REPLACE ALL OCCURRENCES OF REGEX '[^a-z0-9]' IN line WITH ` `.
    CONDENSE line.
    line = ` ` && line && ` `.
    REPLACE ALL OCCURRENCES OF REGEX ' deliveries ' IN line WITH ` delivery `.
    REPLACE ALL OCCURRENCES OF REGEX ' (archive|archives|archiving|archival) ' IN line WITH ` archived `.
    LOOP AT it_terms INTO DATA(term).
      IF term = 'deliveries'. term = 'delivery'. ENDIF.
      IF term = 'archive' OR term = 'archives' OR term = 'archiving' OR term = 'archival'. term = 'archived'. ENDIF.
      IF line CS | { term } | OR line CS | { term }s | OR line CS | { term }es |.
        rv_count = rv_count + 1.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD read_language_label.
    DATA(text) = to_lower( iv_line ).
    DATA(locale) = VALUE string( ).
    FIND REGEX '^(language|语言)[ :：]+([a-z]{2}-[a-z]{2})$' IN text SUBMATCHES DATA(label) locale.
    IF sy-subrc = 0.
      rv_language = locale(2) && `-` && to_upper( locale+3(2) ).
      RETURN.
    ENDIF.
    REPLACE FIRST OCCURRENCE OF REGEX '^(language|语言)[ :：]+' IN text WITH ''.
    CASE text.
      WHEN 'english (united states)' OR 'english (us)'. rv_language = 'en-US'.
      WHEN 'english (united kingdom)' OR 'english (uk)'. rv_language = 'en-GB'.
      WHEN 'english'. rv_language = 'en'.
      WHEN 'chinese (simplified)' OR 'simplified chinese' OR '简体中文'. rv_language = 'zh-CN'.
      WHEN 'chinese (traditional)' OR 'traditional chinese' OR '繁體中文'. rv_language = 'zh-TW'.
      WHEN 'german' OR 'deutsch'. rv_language = 'de'.
      WHEN 'japanese' OR '日本語'. rv_language = 'ja'.
      WHEN 'french' OR 'français'. rv_language = 'fr'.
      WHEN 'italian' OR 'italiano'. rv_language = 'it'.
      WHEN 'spanish' OR 'español'. rv_language = 'es'.
      WHEN 'korean' OR '한국어'. rv_language = 'ko'.
      WHEN 'portuguese (brazil)' OR 'português (brasil)'. rv_language = 'pt-BR'.
    ENDCASE.
  ENDMETHOD.

  METHOD read_version_label.
    DATA: text TYPE string,
          release TYPE string,
          enhancement TYPE string,
          pack_type TYPE string,
          service_pack TYPE string,
          label TYPE string,
          release_suffix TYPE string,
          pack_label TYPE string.
    text = to_upper( iv_line ).
    IF strlen( text ) > 100.
      RETURN.
    ENDIF.
    CASE iv_product.
      WHEN 'SAP_ERP'.
        FIND REGEX '^(VERSION[ :：]*|版本[ :：]*|SAP ERP[ ]+)((EHP[ ]*[0-8][ ]+FOR[ ]+SAP ERP[ ]+)?6[.]0([ ]+(EHP[ ]*[0-8]|ENHANCEMENT PACKAGE[ ]+[0-8]|SP[ ]?[0-9]+))?)([ ]|$)'
          IN text SUBMATCHES release.
        IF sy-subrc <> 0.
          FIND REGEX '^(VERSION[ :：]*|版本[ :：]*|SAP ERP[ ]+)(EHP[ ]*[0-8]|ENHANCEMENT PACKAGE[ ]+[0-8])([ ]|$)' IN text.
          IF sy-subrc <> 0.
            RETURN.
          ENDIF.
        ENDIF.
        FIND REGEX '(EHP|ENHANCEMENT PACKAGE)[ ]*([0-8])([^0-9]|$)' IN text SUBMATCHES release enhancement.
        IF sy-subrc = 0.
          rv_version = '6.0 EHP' && enhancement.
        ELSE.
          rv_version = '6.0'.
        ENDIF.
        FIND REGEX '[ ]SP[ ]*([0-9]{1,2})([ ]|$)' IN text SUBMATCHES service_pack.
        IF sy-subrc = 0.
          rv_version = rv_version && ' SP' && service_pack.
        ENDIF.
      WHEN 'SAP_S4HANA_ON_PREMISE'.
        FIND REGEX '^(VERSION[ :：]*|版本[ :：]*|SAP S/4HANA[ ]+)(1511|1610|1709|1809|1909|20[23][0-9])([ ]+(FPS|SPS)[ ]*([0-9]{1,2}))?([ ]|$)'
          IN text SUBMATCHES label release pack_label pack_type service_pack.
        IF sy-subrc = 0.
          rv_version = release.
          IF service_pack IS NOT INITIAL.
            rv_version = |{ rv_version } { pack_type }{ service_pack }|.
          ENDIF.
        ENDIF.
      WHEN 'SAP_S4HANA_CLOUD'.
        FIND REGEX '^(VERSION[ :：]*|版本[ :：]*|SAP S/4HANA CLOUD[ ]+)([0-9]{4}[.][0-9]{1,2}|[0-9]{4})([ ]|$)'
          IN text SUBMATCHES enhancement release.
        IF sy-subrc = 0.
          rv_version = release.
        ENDIF.
      WHEN 'SAP_NETWEAVER'.
        FIND REGEX '^(VERSION[ :：]*|版本[ :：]*|SAP NETWEAVER[ ]+)(7[.](00|01|02|03|30|31|40|50))([ ]+(SPS?)[ ]*([0-9]{1,2}))?([ ]|$)'
          IN text SUBMATCHES label release release_suffix pack_label pack_type service_pack.
        IF sy-subrc = 0.
          rv_version = release.
          IF service_pack IS NOT INITIAL.
            rv_version = |{ rv_version } { pack_type }{ service_pack }|.
          ENDIF.
        ENDIF.
    ENDCASE.
  ENDMETHOD.

  METHOD version_matches.
    IF iv_wanted IS INITIAL OR iv_actual = iv_wanted.
      rv_match = abap_true.
      RETURN.
    ENDIF.
    DATA(prefix) = iv_wanted && ` `.
    DATA(prefix_length) = strlen( prefix ).
    IF strlen( iv_actual ) > prefix_length
      AND ( iv_product = 'SAP_ERP' OR iv_product = 'SAP_S4HANA_ON_PREMISE' OR iv_product = 'SAP_NETWEAVER' ).
      rv_match = boolc( iv_actual(prefix_length) = prefix ).
    ENDIF.
  ENDMETHOD.

  METHOD substantive.
    IF ( strlen( iv_line ) < 33 AND iv_body_item = abap_false )
      OR strlen( iv_line ) < 12 OR iv_line CS '://' OR portal_boilerplate( iv_line ) = abap_true.
      RETURN.
    ENDIF.
    FIND REGEX '[.?!。！？]([[:space:]]|$)' IN iv_line.
    rv_yes = boolc( sy-subrc = 0 OR iv_body_item = abap_true ).
  ENDMETHOD.

  METHOD portal_boilerplate.
    DATA(lower) = to_lower( iv_line ).
    REPLACE ALL OCCURRENCES OF REGEX '[*_]' IN lower WITH ` `.
    CONDENSE lower.
    DATA(shell_pattern) = '^(loading|no content|error:|choose a language|select a language|select a version|privacy statement|cookie|copyright' &&
      '|all rights reserved|please enable javascript|javascript is required|skip to|this site uses|accept all|subscribe|sign in|terms of use' &&
      '|legal disclosure|sap help portal|welcome to|for the best experience|enable cookies|log on to try it out)'.
    FIND REGEX shell_pattern IN lower.
    rv_yes = boolc( sy-subrc = 0 OR ( lower CS 'ai answer' AND lower CS 'immediate answers' AND lower CS 'your questions' ) ).
  ENDMETHOD.

  METHOD plain_line.
    rv_line = without_note_urls( iv_line ).
    IF strlen( rv_line ) > c_max_item_text.
      rv_line = rv_line(c_max_item_text).
    ENDIF.
    REPLACE ALL OCCURRENCES OF REGEX '<[^>]+>' IN rv_line WITH ` `.
    REPLACE ALL OCCURRENCES OF REGEX '!?\[[^]]*\]\([^)]*\)' IN rv_line WITH ` `.
    REPLACE FIRST OCCURRENCE OF REGEX '^[[:space:]#>*+-]+' IN rv_line WITH ` `.
    REPLACE FIRST OCCURRENCE OF REGEX '^[0-9]+[.] ' IN rv_line WITH ` `.
    REPLACE ALL OCCURRENCES OF REGEX '[[:cntrl:]]' IN rv_line WITH ` `.
    REPLACE ALL OCCURRENCES OF '' IN rv_line WITH ` `.
    CONDENSE rv_line.
  ENDMETHOD.

  METHOD terms_for_query.
    DATA words TYPE ty_lines.
    DATA(query) = to_lower( iv_query ).
    REPLACE ALL OCCURRENCES OF REGEX '[^a-z0-9]' IN query WITH ` `.
    SPLIT query AT space INTO TABLE words.
    LOOP AT words INTO DATA(word).
      IF strlen( word ) < 3 OR word = 'please' OR word = 'official'
        OR word = 'include' OR word = 'hana' OR word = 'version' OR word = 'and'
        OR word = 'for' OR word = 'sap' OR word = 'erp' OR word = 'based'.
        CONTINUE.
      ENDIF.
      READ TABLE rt_terms TRANSPORTING NO FIELDS WITH KEY table_line = word.
      IF sy-subrc <> 0.
        APPEND word TO rt_terms.
        IF lines( rt_terms ) >= 12.
          EXIT.
        ENDIF.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.
ENDCLASS.
