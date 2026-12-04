CLASS zcl_ai_sap_doc_input DEFINITION PUBLIC FINAL CREATE PRIVATE.
  PUBLIC SECTION.
    TYPES: BEGIN OF ty_url,
             product TYPE string,
             official_url TYPE string,
             retry_url TYPE string,
             version_id TYPE string,
             version TYPE string,
             locale TYPE string,
             state TYPE string,
           END OF ty_url,
           BEGIN OF ty_request,
             status TYPE string,
             message TYPE string,
             product TYPE string,
             version TYPE string,
             official_url TYPE string,
             retry_url TYPE string,
             topic_terms TYPE string,
             section TYPE string,
             public_query TYPE string,
           END OF ty_request.

    CLASS-METHODS prepare
      IMPORTING iv_topic_id TYPE string OPTIONAL
                iv_product TYPE string OPTIONAL
                iv_version TYPE string OPTIONAL
                iv_official_url TYPE string OPTIONAL
                iv_section TYPE string OPTIONAL
                iv_separate_search TYPE abap_bool DEFAULT abap_false
      RETURNING VALUE(result) TYPE ty_request.
    CLASS-METHODS check_url
      IMPORTING iv_url TYPE string
      RETURNING VALUE(result) TYPE ty_url.
    CLASS-METHODS same_variant
      IMPORTING is_left TYPE ty_url is_right TYPE ty_url
      RETURNING VALUE(result) TYPE abap_bool.
    CLASS-METHODS select_candidate
      IMPORTING iv_result TYPE string iv_product TYPE string
                iv_version TYPE string iv_terms TYPE string
      RETURNING VALUE(result) TYPE string.
    CLASS-METHODS matches_official_title
      IMPORTING iv_terms TYPE string iv_title TYPE string
      RETURNING VALUE(result) TYPE abap_bool.
    CLASS-METHODS topic_ids
      RETURNING VALUE(result) TYPE string.
    CLASS-METHODS topic_choices
      RETURNING VALUE(result) TYPE string.

  PRIVATE SECTION.
    TYPES: BEGIN OF ty_topic,
             id TYPE string,
             search_terms TYPE string,
             evidence_terms TYPE string,
             official_title TYPE string,
           END OF ty_topic,
           ty_topics TYPE SORTED TABLE OF ty_topic WITH UNIQUE KEY id.
    CLASS-METHODS topics
      RETURNING VALUE(result) TYPE ty_topics.
    CLASS-METHODS matches_pattern
      IMPORTING iv_value TYPE string iv_pattern TYPE string
      RETURNING VALUE(result) TYPE abap_bool.
    CLASS-METHODS display_url_version
      IMPORTING iv_product TYPE string iv_value TYPE string
      RETURNING VALUE(result) TYPE string.
    CLASS-METHODS includes_version
      IMPORTING iv_version TYPE string iv_family TYPE string
      RETURNING VALUE(result) TYPE abap_bool.
    CLASS-METHODS search_words
      IMPORTING iv_text TYPE string
      RETURNING VALUE(result) TYPE string.
    CLASS-METHODS expected_title
      IMPORTING iv_terms TYPE string
      RETURNING VALUE(result) TYPE string.
ENDCLASS.

CLASS zcl_ai_sap_doc_input IMPLEMENTATION.
  METHOD topics.
    result = VALUE #(
      ( id = 'GR_BASED_INVOICE_VERIFICATION' search_terms = 'Goods-Receipt-Based Invoice Verification'
        evidence_terms = 'Goods Receipt Invoice Verification' official_title = 'Goods-Receipt-Based Invoice Verification' )
      ( id = 'PURCHASE_ORDER' search_terms = 'Purchasing Purchase Order' evidence_terms = 'Purchase Order' )
      ( id = 'GOODS_RECEIPT' search_terms = 'Inventory Management Goods Receipt' evidence_terms = 'Goods Receipt' )
      ( id = 'INVOICE_VERIFICATION' search_terms = 'Logistics Invoice Verification' evidence_terms = 'Invoice Verification' )
      ( id = 'STOCK_TRANSFER' search_terms = 'Stock Transport Order Stock Transfer' evidence_terms = 'Stock Transfer Transport' )
      ( id = 'SALES_ORDER' search_terms = 'Sales and Distribution Sales Order' evidence_terms = 'Sales Order' )
      ( id = 'SALES_AREA' search_terms = 'Sales Area Sales Organization Distribution Channel Division'
        evidence_terms = 'Sales Area' official_title = 'Sales Area' )
      ( id = 'SALES_ORDER_CREATION' search_terms = 'Creating a Sales Order Sales Area Sold-To Party'
        evidence_terms = 'Creating a Sales Order' official_title = 'Creating a Sales Order' )
      ( id = 'SALES_DELIVERY_COMPLETION' search_terms = 'Updating Delivery Status in Sales Orders'
        evidence_terms = 'Sales Order Delivery Status' official_title = 'Updating Delivery Status in Sales Orders' )
      ( id = 'DELIVERY' search_terms = 'Delivery Processing Inbound Delivery Outbound Delivery' evidence_terms = 'Delivery' )
      ( id = 'ARCHIVED_DELIVERY' search_terms = 'Display Archived Deliveries' evidence_terms = 'Archived Delivery' )
      ( id = 'BILLING' search_terms = 'Sales and Distribution Billing Document' evidence_terms = 'Billing' )
      ( id = 'MATERIAL_MASTER' search_terms = 'Material Master' )
      ( id = 'PRODUCTION_ORDER' search_terms = 'Production Order' )
      ( id = 'INVENTORY_MANAGEMENT' search_terms = 'Inventory Management and Physical Inventory'
        evidence_terms = 'Inventory Management Physical' )
      ( id = 'BUSINESS_PARTNER' search_terms = 'Business Partner Customer Supplier' evidence_terms = 'Business Partner' )
      ( id = 'ACCOUNTING_DOCUMENT' search_terms = 'Financial Accounting Accounting Document' evidence_terms = 'Accounting Document' )
      ( id = 'AUTHORIZATION' search_terms = 'ABAP Authorization Objects and Authorization Checks' evidence_terms = 'Authorization' )
      ( id = 'ABAP_OPEN_SQL' search_terms = 'ABAP Open SQL ABAP SQL' evidence_terms = 'ABAP SQL' )
      ( id = 'ABAP_ENHANCEMENTS' search_terms = 'ABAP Enhancement Framework BAdI Customer Exit' evidence_terms = 'Enhancement' )
      ( id = 'SAPSCRIPT_TEXT' search_terms = 'SAPscript Text Management Long Text' evidence_terms = 'SAPscript Text' )
      ( id = 'BACKGROUND_JOBS' search_terms = 'Background Processing Background Jobs' evidence_terms = 'Background' ) ).
  ENDMETHOD.

  METHOD topic_ids.
    DATA catalog TYPE ty_topics.
    catalog = topics( ).
    LOOP AT catalog INTO DATA(topic).
      IF result IS INITIAL.
        result = topic-id.
      ELSE.
        result = |{ result }, { topic-id }|.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD topic_choices.
    DATA(catalog) = topics( ).
    DATA choices TYPE string_table.
    LOOP AT catalog INTO DATA(topic).
      DATA(label) = COND string( WHEN topic-official_title IS INITIAL THEN topic-search_terms ELSE topic-official_title ).
      APPEND |{ topic-id } = { label }| TO choices.
    ENDLOOP.
    result = concat_lines_of( table = choices sep = cl_abap_char_utilities=>newline ).
  ENDMETHOD.

  METHOD matches_pattern.
    FIND REGEX iv_pattern IN iv_value.
    result = boolc( sy-subrc = 0 ).
  ENDMETHOD.

  METHOD display_url_version.
    DATA support_pack TYPE string.
    CASE iv_product.
      WHEN 'SAP_ERP'.
        " 只转换已核实的 SAP Help 版本格式。
        IF iv_value = '6.0'.
          result = '6.0'.
        ELSEIF iv_value = '6.17.latest'.
          result = '6.0 EHP7'.
        ELSEIF iv_value = '6.18' OR iv_value = '6.18.latest'.
          result = '6.0 EHP8'.
        ELSE.
          FIND REGEX '^6[.]18[.]([0-9]{1,2})$' IN iv_value SUBMATCHES support_pack.
          IF sy-subrc = 0.
            result = |6.0 EHP8 SP{ support_pack }|.
          ENDIF.
        ENDIF.
      WHEN 'SAP_S4HANA_ON_PREMISE' OR 'SAP_S4HANA_CLOUD'.
        IF iv_value CO '0123456789'.
          result = iv_value.
        ENDIF.
      WHEN 'SAP_NETWEAVER'.
        FIND REGEX '^(7[.][0-9]{2})$' IN iv_value.
        IF sy-subrc = 0.
          result = iv_value.
        ELSE.
          FIND REGEX '^7[.]31[.]([0-9]{1,2})$' IN iv_value SUBMATCHES support_pack.
          IF sy-subrc = 0.
            result = |7.31 SPS{ support_pack }|.
          ENDIF.
        ENDIF.
    ENDCASE.
  ENDMETHOD.

  METHOD includes_version.
    DATA prefix TYPE string.
    DATA length TYPE i.
    prefix = |{ iv_family } |.
    length = strlen( prefix ).
    IF iv_version = iv_family.
      result = abap_true.
    ELSEIF strlen( iv_version ) > length.
      result = boolc( iv_version(length) = prefix ).
    ENDIF.
  ENDMETHOD.

  METHOD check_url.
    " 仅接收官方文档路径及公开版本参数，避免将任意地址、片段或跟踪参数发出。
    IF iv_url IS INITIAL OR strlen( iv_url ) > 230
       OR iv_url CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._:/?=&'.
      RETURN.
    ENDIF.

    DATA url_parts TYPE STANDARD TABLE OF string WITH EMPTY KEY.
    SPLIT iv_url AT '?' INTO TABLE url_parts.
    IF lines( url_parts ) > 2.
      RETURN.
    ENDIF.
    DATA url_path TYPE string.
    DATA query TYPE string.
    READ TABLE url_parts INDEX 1 INTO url_path.
    READ TABLE url_parts INDEX 2 INTO query.
    DATA limit TYPE i.
    limit = strlen( iv_url ) - 1.
    IF iv_url+limit(1) = '?' OR iv_url+limit(1) = '&'.
      RETURN.
    ENDIF.

    DATA product_segment TYPE string.
    DATA document_package TYPE string.
    DATA document_page TYPE string.
    FIND REGEX '^https://help[.]sap[.]com/docs/([A-Z0-9_-]+)/([a-fA-F0-9]{32})/([a-fA-F0-9]{32})[.]html$'
      IN url_path SUBMATCHES product_segment document_package document_page.
    IF sy-subrc <> 0.
      RETURN.
    ENDIF.

    DATA url TYPE ty_url.
    DATA version_pattern TYPE string.
    CASE product_segment.
      WHEN 'SAP_ERP' OR 'SAP_ERP_SPV'.
        url-product = 'SAP_ERP'.
        version_pattern = '^6[.](0[0-9]|1[0-8]|0)([.]([0-9]{1,2}|latest))?$'.
      WHEN 'SAP_S4HANA_ON-PREMISE'.
        url-product = 'SAP_S4HANA_ON_PREMISE'.
        version_pattern = '^(1511|1610|1709|1809|1909|20[23][0-9])([.]([0-9]{1,3}|latest))?$'.
      WHEN 'SAP_S4HANA_CLOUD'.
        url-product = 'SAP_S4HANA_CLOUD'.
        version_pattern = '^2[0-9](02|05|08|11)([.]([0-9]{1,3}|latest))?$'.
      WHEN 'SAP_NETWEAVER' OR 'SAP_NETWEAVER_700' OR 'SAP_NETWEAVER_701'
        OR 'SAP_NETWEAVER_702' OR 'SAP_NETWEAVER_731' OR 'SAP_NETWEAVER_731_BW_ABAP'
        OR 'SAP_NETWEAVER_740' OR 'SAP_NETWEAVER_750'.
        url-product = 'SAP_NETWEAVER'.
        version_pattern = '^7[.](00|01|02|03|30|31|40|50)([.]([0-9]{1,2}|latest))?$'.
      WHEN OTHERS.
        RETURN.
    ENDCASE.
    url-retry_url = |https://help.sap.com/docs/{ product_segment }/{ to_lower( document_package ) }/{ to_lower( document_page ) }.html|.

    DATA locale TYPE string.
    DATA state TYPE string.
    DATA version TYPE string.
    IF query IS NOT INITIAL.
      IF query(1) = '&' OR query CS '&&'.
        RETURN.
      ENDIF.
      DATA query_parts TYPE STANDARD TABLE OF string WITH EMPTY KEY.
      SPLIT query AT '&' INTO TABLE query_parts.
      DATA seen_ai TYPE abap_bool.
      DATA field TYPE string.
      DATA value TYPE string.
      DATA separators TYPE i.
      LOOP AT query_parts INTO DATA(part).
        FIND ALL OCCURRENCES OF '=' IN part MATCH COUNT separators.
        IF separators <> 1.
          RETURN.
        ENDIF.
        SPLIT part AT '=' INTO field value.
        CASE field.
          WHEN 'locale'.
            IF locale IS NOT INITIAL.
              RETURN.
            ENDIF.
            CASE value.
              WHEN 'en-US' OR 'en-GB' OR 'zh-CN' OR 'zh-TW' OR 'de-DE' OR 'ja-JP' OR 'fr-FR'
                OR 'it-IT' OR 'es-ES' OR 'ko-KR' OR 'pt-BR'.
                locale = value.
              WHEN OTHERS.
                RETURN.
            ENDCASE.
          WHEN 'state'.
            IF state IS NOT INITIAL OR value <> 'PRODUCTION'.
              RETURN.
            ENDIF.
            state = value.
          WHEN 'version'.
            IF version IS NOT INITIAL
               OR matches_pattern( iv_value = value iv_pattern = version_pattern ) = abap_false.
              RETURN.
            ENDIF.
            version = value.
          WHEN 'ai'.
            IF seen_ai = abap_true OR value <> 'true'.
              RETURN.
            ENDIF.
            seen_ai = abap_true.
          WHEN OTHERS.
            RETURN.
        ENDCASE.
      ENDLOOP.
    ENDIF.

    url-locale = locale.
    url-state = state.
    IF version IS NOT INITIAL.
      url-version_id = version.
      url-version = display_url_version( iv_product = url-product iv_value = version ).
    ENDIF.
    " 页面标识用于比较，有效原链接用于实际请求。
    url-official_url = iv_url.
    result = url.
  ENDMETHOD.

  METHOD same_variant.
    result = boolc( is_left-retry_url IS NOT INITIAL AND is_left-retry_url = is_right-retry_url
      AND is_left-version_id = is_right-version_id AND is_left-locale = is_right-locale
      AND is_left-state = is_right-state ).
  ENDMETHOD.

  METHOD search_words.
    result = to_upper( iv_text ).
    REPLACE ALL OCCURRENCES OF REGEX '[^A-Z0-9]+' IN result WITH ` `.
    CONDENSE result.
    result = ` ` && result && ` `.
    REPLACE ALL OCCURRENCES OF ` SAP HELP PORTAL ` IN result WITH ` `.
    REPLACE ALL OCCURRENCES OF ` SAP ONLINE HELP ` IN result WITH ` `.
    REPLACE ALL OCCURRENCES OF ` DELIVERIES ` IN result WITH ` DELIVERY `.
    REPLACE ALL OCCURRENCES OF ` ARCHIVING ` IN result WITH ` ARCHIVED `.
    REPLACE ALL OCCURRENCES OF ` ARCHIVE ` IN result WITH ` ARCHIVED `.
  ENDMETHOD.

  METHOD expected_title.
    DATA(catalog) = topics( ).
    LOOP AT catalog INTO DATA(topic) WHERE official_title = iv_terms.
      IF topic-official_title IS NOT INITIAL. result = search_words( topic-official_title ). ENDIF.
      EXIT.
    ENDLOOP.
  ENDMETHOD.

  METHOD matches_official_title.
    DATA(expected) = expected_title( iv_terms ).
    result = boolc( expected IS INITIAL OR expected = search_words( iv_title ) ).
  ENDMETHOD.

  METHOD select_candidate.
    CHECK strlen( iv_result ) <= 65536 AND iv_product IS NOT INITIAL AND iv_terms IS NOT INITIAL.
    TYPES: BEGIN OF ty_candidate,
             url TYPE string,
             title TYPE string,
             snippet TYPE string,
           END OF ty_candidate,
           ty_candidates TYPE STANDARD TABLE OF ty_candidate WITH EMPTY KEY,
           BEGIN OF ty_search_result,
             results TYPE ty_candidates,
           END OF ty_search_result.
    DATA response TYPE ty_search_result.
    TRY.
        zcl_llm_common=>from_json( EXPORTING json = iv_result CHANGING data = response ).
      CATCH cx_root.
        RETURN.
    ENDTRY.
    DATA terms TYPE SORTED TABLE OF string WITH UNIQUE KEY table_line.
    DATA words TYPE string_table.
    SPLIT search_words( iv_terms ) AT space INTO TABLE words.
    LOOP AT words INTO DATA(word) WHERE table_line IS NOT INITIAL.
      INSERT word INTO TABLE terms.
    ENDLOOP.
    DATA required TYPE i.
    required = ( lines( terms ) * 2 + 2 ) DIV 3.
    CHECK required > 0.
    DATA(exact_title) = expected_title( iv_terms ).
    DATA(exact_length) = strlen( exact_title ).
    DATA best_score TYPE i VALUE -1.
    LOOP AT response-results INTO DATA(entry) FROM 1 TO 5.
      DATA(candidate) = check_url( entry-url ).
      CHECK candidate-official_url IS NOT INITIAL AND candidate-product = iv_product
        AND strlen( entry-title ) BETWEEN 3 AND 250.
      IF iv_version IS NOT INITIAL AND candidate-version IS NOT INITIAL
        AND includes_version( iv_version = candidate-version iv_family = iv_version ) = abap_false
        AND includes_version( iv_version = iv_version iv_family = candidate-version ) = abap_false.
        CONTINUE.
      ENDIF.
      DATA(title) = search_words( entry-title ).
      DATA ranking_penalty TYPE i.
      CLEAR ranking_penalty.
      IF exact_title IS NOT INITIAL AND title <> exact_title.
        " 搜索有时只返回站点通用标题。只用摘要开头作为 URL 线索，正文另行核对标题。
        CHECK title CO space.
        DATA(lead) = entry-snippet.
        IF strlen( lead ) > 250. lead = lead(250). ENDIF.
        lead = search_words( lead ).
        CHECK strlen( lead ) >= exact_length.
        CHECK lead(exact_length) = exact_title.
        title = exact_title.
        ranking_penalty = 2.
      ENDIF.
      DATA(count) = 0.
      LOOP AT terms INTO word.
        IF title CS | { word } | OR title CS | { word }S | OR title CS | { word }ES |.
          ADD 1 TO count.
        ENDIF.
      ENDLOOP.
      CHECK count >= required.
      DATA(title_words) = title.
      CONDENSE title_words.
      SPLIT title_words AT space INTO TABLE words.
      DATA(score) = count * 10 - lines( words ) - ranking_penalty.
      IF iv_version IS NOT INITIAL AND candidate-version IS NOT INITIAL
        AND includes_version( iv_version = candidate-version iv_family = iv_version ) = abap_true.
        ADD 1 TO score.
      ENDIF.
      IF score > best_score.
        best_score = score.
        result = candidate-official_url.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD prepare.
    result-status = 'INVALID_INPUT'.
    IF strlen( iv_topic_id ) > 45 OR strlen( iv_product ) > 35
       OR strlen( iv_version ) > 25 OR strlen( iv_section ) > 20.
      result-message = '请使用已注册的公开 SAP 文档主题、产品、版本和章节。'.
      RETURN.
    ENDIF.

    DATA section TYPE string.
    DATA extraction_request TYPE string.
    section = to_upper( condense( iv_section ) ).
    CASE section.
      WHEN space.
        extraction_request = 'Extract the actual article text, including Prerequisites when present.'.
      WHEN 'PREREQUISITES'.
        extraction_request = 'Extract the actual Prerequisites section, including its heading and every prerequisite.'.
      WHEN 'PROCEDURE'.
        extraction_request = 'Extract the actual Procedure section, including its heading and the sequence of steps.'.
      WHEN 'PURPOSE'.
        extraction_request = 'Extract the actual Purpose or Use section, including its heading and paragraphs.'.
      WHEN 'DEFINITION'.
        extraction_request = 'Extract the actual Definition section with its heading and paragraphs.'.
      WHEN 'RESULT'.
        extraction_request = 'Extract the actual Result section with its heading and paragraphs.'.
      WHEN OTHERS.
        result-message = '支持的章节为 PURPOSE、DEFINITION、PREREQUISITES、PROCEDURE 和 RESULT。'.
        RETURN.
    ENDCASE.

    DATA url TYPE ty_url.
    IF iv_official_url IS NOT INITIAL.
      url = check_url( iv_official_url ).
      IF url-official_url IS INITIAL.
        result-message = '只支持指定 SAP 产品的 help.sap.com 官方文档 HTTPS 链接。'.
        RETURN.
      ENDIF.
    ENDIF.

    DATA topic_id TYPE string.
    topic_id = to_upper( condense( iv_topic_id ) ).
    DATA topic TYPE ty_topic.
    IF topic_id IS NOT INITIAL.
      DATA catalog TYPE ty_topics.
      catalog = topics( ).
      READ TABLE catalog WITH TABLE KEY id = topic_id INTO topic.
      IF sy-subrc <> 0.
        result-status = 'PRIVATE_OR_UNSUPPORTED_TOPIC'.
        result-message = '未识别为已注册的公开 SAP 文档主题。本次没有向外部服务发送请求。'.
        RETURN.
      ENDIF.
    ELSEIF url-official_url IS INITIAL.
      result-message = '请指定已注册的 SAP 文档主题或官方文档链接。'.
      RETURN.
    ENDIF.

    DATA product TYPE string.
    product = to_upper( condense( iv_product ) ).
    IF product IS INITIAL.
      product = url-product.
    ENDIF.
    IF url-product IS NOT INITIAL AND url-product <> product.
      result-message = '文档链接所属产品与指定产品不同。'.
      RETURN.
    ENDIF.

    DATA product_name TYPE string.
    DATA product_paths TYPE string.
    DATA search_site TYPE string VALUE 'site:help.sap.com'.
    DATA version_pattern TYPE string.
    CASE product.
      WHEN 'SAP_ERP'.
        product_name = 'SAP ERP'.
        product_paths = '/docs/SAP_ERP/ or /docs/SAP_ERP_SPV/'.
        search_site = 'site:help.sap.com/docs/SAP_ERP'.
        version_pattern = '^6[.]0( EHP[0-8])?( SP[0-9]{1,2})?$'.
      WHEN 'SAP_S4HANA_ON_PREMISE'.
        product_name = 'SAP S/4HANA on-premise'.
        product_paths = '/docs/SAP_S4HANA_ON-PREMISE/'.
        search_site = 'site:help.sap.com/docs/SAP_S4HANA_ON-PREMISE'.
        version_pattern = '^(1511|1610|1709|1809|1909|20[23][0-9])( (FPS|SPS)[0-9]{1,2})?$'.
      WHEN 'SAP_S4HANA_CLOUD'.
        product_name = 'SAP S/4HANA Cloud Public Edition'.
        product_paths = '/docs/SAP_S4HANA_CLOUD/'.
        search_site = 'site:help.sap.com/docs/SAP_S4HANA_CLOUD'.
        version_pattern = '^2[0-9](02|05|08|11)$'.
      WHEN 'SAP_NETWEAVER'.
        product_name = 'SAP NetWeaver'.
        product_paths = 'the SAP NetWeaver product documentation paths'.
        version_pattern = '^7[.](00|01|02|03|30|31|40|50)( SPS?[0-9]{1,2})?$'.
      WHEN OTHERS.
        result-message = '请指定 SAP_ERP、SAP_S4HANA_ON_PREMISE、SAP_S4HANA_CLOUD 或 SAP_NETWEAVER。'.
        RETURN.
    ENDCASE.

    DATA version TYPE string.
    version = to_upper( condense( iv_version ) ).
    IF version IS NOT INITIAL.
      IF version CN `ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789. `
         OR matches_pattern( iv_value = version iv_pattern = version_pattern ) = abap_false.
        result-message = '指定版本不是该 SAP 产品支持的文档版本格式。'.
        RETURN.
      ENDIF.
    ENDIF.
    IF url-version IS NOT INITIAL.
      " 链接提供了更具体的版本时，参数去除后的再取证也沿用原版本要求。
      IF version IS INITIAL OR includes_version( iv_version = url-version iv_family = version ) = abap_true.
        version = url-version.
      ELSEIF includes_version( iv_version = version iv_family = url-version ) = abap_false.
        IF iv_separate_search = abap_true. result-status = 'VERSION_CONFLICT'. ENDIF.
        result-message = '官方文档链接选择的版本与请求版本不同。'.
        RETURN.
      ENDIF.
    ELSEIF version IS INITIAL.
      version = url-version_id.
    ENDIF.
    IF version IS NOT INITIAL.
      product_name = |{ product_name } { version }|.
    ENDIF.

    result-status = 'OK'.
    result-product = product.
    result-version = version.
    result-official_url = url-official_url.
    result-topic_terms = topic-evidence_terms.
    IF result-topic_terms IS INITIAL.
      result-topic_terms = topic-search_terms.
    ENDIF.
    IF iv_separate_search = abap_true AND topic-official_title IS NOT INITIAL.
      result-topic_terms = topic-official_title.
    ENDIF.
    result-section = section.
    IF iv_separate_search = abap_false.
      " 保留已部署调用方的接口，直到它切换到分开搜索与提取。
      DATA safe_query TYPE string_table.
      IF url-official_url IS NOT INITIAL.
        IF url-locale IS NOT INITIAL. APPEND |locale={ url-locale }| TO safe_query. ENDIF.
        IF url-state IS NOT INITIAL. APPEND |state={ url-state }| TO safe_query. ENDIF.
        IF url-version_id IS NOT INITIAL. APPEND |version={ url-version_id }| TO safe_query. ENDIF.
        result-official_url = url-retry_url.
        IF safe_query IS NOT INITIAL.
          result-official_url = |{ url-retry_url }?{ concat_lines_of( table = safe_query sep = '&' ) }|.
          IF url-version_id IS INITIAL OR url-version IS NOT INITIAL. result-retry_url = url-retry_url. ENDIF.
        ENDIF.
        result-public_query = |For { product_name }, use tavily_extract_web_page with advanced depth only on this official SAP Help URL: |
          && |{ result-official_url }. Do not search or substitute another page. |
          && |{ extraction_request } Preserve the actual product and version labels.|.
      ELSE.
        result-public_query = |Call web_search_tavily exactly once with max_results=5, search_depth=basic, topic=general. |
          && |Search query: { search_site } { product_name } { topic-search_terms }. |
          && |Choose one help.sap.com article whose title and product match; use only { product_paths }. |
          && |Prefer its direct article URL without query parameters. If no article matches, finish with a brief status. |
          && |Call tavily_extract_web_page once with extract_depth=advanced on that single URL. |
          && |{ extraction_request } Preserve the actual product and version labels in the tool result. |
          && |Finish with one short status sentence; do not repeat the article or call any other tools.|.
      ENDIF.
    ELSEIF url-official_url IS NOT INITIAL.
      result-public_query =
        |For { product_name }, use tavily_extract_web_page with advanced depth only on this official SAP Help URL: | &&
        |{ url-official_url } . Call it exactly once. This is the extraction-only stage. | &&
        |Keep the exact URL and its query parameters. Do not search or substitute another page. | &&
        |{ extraction_request } Preserve product, release, language, headings and list order in the tool result. | &&
        |Finish with one short status sentence.|.
    ELSE.
      DATA(search_terms) = topic-search_terms.
      DATA(search_depth) = CONV string( 'basic' ).
      DATA(search_query) = |{ search_site } { product_name } { search_terms }|.
      IF topic-official_title IS NOT INITIAL.
        " 精确标题尽量让搜索返回标准正文，产品和版本在选页与回读时核实。
        search_depth = 'advanced'.
        search_query = |site:help.sap.com { product_name } "{ topic-official_title }"|.
      ENDIF.
      result-public_query =
        |Call web_search_tavily exactly once with max_results=5, search_depth={ search_depth }, topic=general. | &&
        |Search query: { search_query } | &&
        |Search only for official SAP Help articles within { product_paths }. | &&
        |This is the search-only stage. SAP selects an article from the actual tool result. | &&
        |Do not open a URL or call an extraction tool. Finish with one short status sentence.|.
    ENDIF.
    result-public_query = result-public_query &&
      ` Keep the lookup within public SAP Help. Do not search for or open SAP Notes, request SAP credentials, `
      && `or include SAP Note URLs in your answer. A Note number explicitly mentioned in the article may remain plain text.`.
  ENDMETHOD.
ENDCLASS.
