CLASS zcl_ai_tool_sap_help DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES zif_llm_tool.
    CONSTANTS gc_name TYPE string VALUE 'SEARCH_SAP_DOCS'.
  PRIVATE SECTION.
    TYPES ty_input TYPE zcl_ai_tool_search_sap_docs=>ty_input.
    TYPES ty_result TYPE zcl_ai_tool_search_sap_docs=>ty_result.
    DATA last_result TYPE zif_llm_tool=>tool_result.
    METHODS search IMPORTING input TYPE ty_input RETURNING VALUE(result) TYPE ty_result.
    METHODS valid_source IMPORTING source TYPE zcl_ai_sap_doc_evidence=>ty_source
      request TYPE zcl_ai_sap_doc_input=>ty_request RETURNING VALUE(valid) TYPE abap_bool.
ENDCLASS.

CLASS zcl_ai_tool_sap_help IMPLEMENTATION.
  METHOD zif_llm_tool~get_tool_details.
    DATA input TYPE ty_input.
    result-name = gc_name.
    result-type = zif_llm_tool=>type_function.
    result-description = 'Read public SAP Help article text directly from the official service for SAP standard rules. '
      && 'Use a catalog topic or the exact link supplied by the user. Do not send business data, internal objects or raw questions. '
      && 'Use only returned official text and distinguish the verified product/version from local SAP observations.'.
    result-parameters-data_desc ?= cl_abap_typedescr=>describe_by_data( input ).
    result-parameters-descriptions = VALUE #(
      ( fieldname = 'topic_id' description = 'Public SAP topic: ' && zcl_ai_sap_doc_input=>topic_choices( ) )
      ( fieldname = 'product' description = 'SAP_ERP, SAP_S4HANA_ON_PREMISE, SAP_S4HANA_CLOUD or SAP_NETWEAVER. A link identifies the product.' )
      ( fieldname = 'version' description = 'Requested release only, for example 6.0, 6.0 EHP8 or 2023. Leave empty if the supplied official URL already contains the requested version.' )
      ( fieldname = 'official_url' description = 'Exact user-supplied https://help.sap.com/docs/... topic URL. Keep language and release parameters.' )
      ( fieldname = 'section' description = 'PURPOSE, DEFINITION, PREREQUISITES, PROCEDURE or RESULT. Empty for the general topic.' ) ).
  ENDMETHOD.

  METHOD zif_llm_tool~execute.
    DATA input TYPE REF TO ty_input.
    DATA output TYPE REF TO ty_result.
    CREATE DATA output.
    TRY.
        input ?= data.
      CATCH cx_sy_move_cast_error.
        CLEAR input.
    ENDTRY.
    IF input IS BOUND.
      output->* = search( input->* ).
    ELSE.
      output->status = 'INVALID_INPUT'.
      output->message = '请选择公开 SAP Help 主题或官方正文链接。'.
    ENDIF.
    result = VALUE #( name = gc_name tool_call_id = tool_call_id data = output ).
    last_result = result.
  ENDMETHOD.

  METHOD zif_llm_tool~get_result.
    result = last_result.
  ENDMETHOD.

  METHOD search.
    DATA(version) = input-version.
    IF input-official_url IS NOT INITIAL AND version IS NOT INITIAL.
      DATA(link) = zcl_ai_sap_doc_input=>check_url( input-official_url ).
      IF link-version_id = to_lower( condense( version ) ).
        CLEAR version.
      ENDIF.
    ENDIF.
    DATA(request) = zcl_ai_sap_doc_input=>prepare(
      iv_topic_id = input-topic_id iv_product = input-product iv_version = version
      iv_official_url = input-official_url iv_section = input-section iv_separate_search = abap_true ).
    result-status = request-status.
    result-message = request-message.
    CHECK request-status = 'OK'.
    DATA(wire) = VALUE ty_input( topic_id = to_upper( condense( input-topic_id ) )
      product = request-product version = request-version official_url = request-official_url section = request-section ).
    result-topic_id = wire-topic_id.
    result-requested_product = wire-product.
    result-requested_version = wire-version.
    DATA received TYPE ty_result.
    TRY.
        DATA(response) = zcl_ai_astrbot_client=>fetch_knowledge(
          body = zcl_llm_common=>to_json( data = wire compress = abap_false ) official = abap_true ).
        result-http_status = response-code.
        IF response-code = 200 AND response-response IS NOT INITIAL AND strlen( response-response ) <= 100000.
          zcl_llm_common=>from_json( EXPORTING json = response-response CHANGING data = received ).
        ENDIF.
      CATCH cx_root.
        CLEAR received.
    ENDTRY.
    CASE received-status.
      WHEN 'OK'.
        LOOP AT received-sources INTO DATA(source).
          IF valid_source( source = source request = request ) = abap_true. APPEND source TO result-sources. ENDIF.
        ENDLOOP.
        IF result-sources IS INITIAL.
          result-status = 'NO_VERIFIED_BODY'.
          result-message = '官网回执未能核实请求对应的正文。'.
        ELSE.
          result-status = 'OK'.
          result-message = '已读取 SAP Help 官方正文。产品、版本和章节见来源。'.
        ENDIF.
      WHEN 'INVALID_INPUT' OR 'NO_MATCH' OR 'NO_VERIFIED_BODY' OR 'SECTION_UNVERIFIED' OR
           'VERSION_MISMATCH' OR 'VERSION_UNVERIFIED' OR 'LANGUAGE_MISMATCH' OR 'PRODUCT_MISMATCH' OR 'SAP_HELP_UNAVAILABLE'.
        result-status = received-status.
        result-message = received-message.
      WHEN OTHERS.
        result-status = COND #( WHEN result-http_status = 504 THEN 'TIMEOUT'
          WHEN result-http_status = 429 THEN 'BUSY' ELSE 'SAP_HELP_UNAVAILABLE' ).
        result-message = '本次未能通过 AstrBot 取得 SAP Help 官方正文。'.
    ENDCASE.
    result-attempts = received-attempts.
  ENDMETHOD.

  METHOD valid_source.
    DATA(actual) = zcl_ai_sap_doc_input=>check_url( source-url ).
    CHECK actual-official_url IS NOT INITIAL AND source-product = request-product AND source-product = actual-product
      AND source-title IS NOT INITIAL AND source-items IS NOT INITIAL AND source-content_form = 'OFFICIAL_HTML'.
    IF request-version IS NOT INITIAL.
      CHECK source-version IS NOT INITIAL AND source-version_status = 'VERIFIED'.
    ENDIF.
    IF request-section IS NOT INITIAL.
      CHECK source-section_kind = request-section AND source-section_heading IS NOT INITIAL.
    ENDIF.
    IF request-official_url IS NOT INITIAL.
      DATA(expected) = zcl_ai_sap_doc_input=>check_url( request-official_url ).
      DATA before TYPE string_table.
      DATA after TYPE string_table.
      SPLIT expected-retry_url AT '/' INTO TABLE before.
      SPLIT actual-retry_url AT '/' INTO TABLE after.
      CHECK before IS NOT INITIAL AND after IS NOT INITIAL
        AND before[ lines( before ) ] = after[ lines( after ) ].
      CHECK expected-version_id IS INITIAL OR expected-version_id = actual-version_id.
      CHECK expected-locale IS INITIAL OR ( expected-locale = actual-locale
        AND source-language_status = 'VERIFIED' AND source-language = expected-locale ).
    ENDIF.
    valid = abap_true.
  ENDMETHOD.
ENDCLASS.
